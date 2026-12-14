import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/widgets/remote_network_image.dart';

/// `noa.event` `search_image` (or the older `image`) payload. Only the URL
/// (`image_url`, else `url`) is required; anything else the agent adds is
/// ignored.
class AgentImageEvent {
  const AgentImageEvent({
    required this.url,
    this.caption,
    this.source,
    this.sourcePageUrl,
    this.title,
    this.width,
    this.height,
  });

  final String url;
  final String? caption;

  /// Credit domain, e.g. "bbc.com".
  final String? source;

  /// Where the credit opens.
  final String? sourcePageUrl;

  /// Accessibility label.
  final String? title;

  /// Pixel size when the agent knows it; shapes the placeholder.
  final int? width;
  final int? height;

  /// Longest caption kept; the chat bubble is a picture first.
  static const int maxCaptionLength = 120;

  /// Null unless `url` is an absolute http(s) URL with a host.
  static AgentImageEvent? tryParse(Map<dynamic, dynamic> event) {
    final url = event['image_url'] ?? event['url'];
    if (url is! String) {
      return null;
    }
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    String? text(Object? value) {
      if (value is! String) {
        return null;
      }
      final t = value.trim();
      return t.isEmpty ? null : t;
    }

    var caption = text(event['caption']);
    if (caption != null && caption.length > maxCaptionLength) {
      caption = '${caption.substring(0, maxCaptionLength - 1)}…';
    }
    int? size(Object? value) {
      final n = value is num ? value.toInt() : int.tryParse('$value');
      return n != null && n > 0 ? n : null;
    }

    final page = text(event['source_page_url']);
    final pageUri = page == null ? null : Uri.tryParse(page);
    return AgentImageEvent(
      url: trimmed,
      caption: caption,
      source: text(event['source']),
      sourcePageUrl:
          pageUri != null &&
              (pageUri.scheme == 'https' || pageUri.scheme == 'http')
          ? page
          : null,
      title: text(event['title']),
      width: size(event['width']),
      height: size(event['height']),
    );
  }

  /// Host and path only — signed URLs carry credentials in the query.
  String get logLabel {
    final uri = Uri.parse(url);
    return '${uri.host}${uri.path}';
  }
}

final agentImagePresenterProvider = Provider<AgentImagePresenter>(
  AgentImagePresenter.new,
);

/// Shows pictures Noa sends for a turn: a chat row right away, and the
/// newest picture of each turn on Halo at once, also mid-reply (it shares
/// the link with Noa's voice). It stays up for at least [hold] and until
/// Noa stops speaking, then the glass goes back to what it should show now.
/// If something else takes the glass early, it is shown once more.
class AgentImagePresenter {
  AgentImagePresenter(this._ref);

  final Ref _ref;
  static final _log = Logger('AgentImagePresenter');

  /// Time the picture stays on Halo (agreed 5–7 s).
  static const Duration hold = Duration(seconds: 6);

  /// Glass busy for other reasons (an encounter) can run past the default
  /// 20 s wait.
  static const Duration glassWait = Duration(seconds: 60);

  static const Duration _holdPoll = Duration(milliseconds: 250);

  /// Shown less than this before Noa took the glass: show it again after.
  static const Duration _reshowIfShorterThan = Duration(seconds: 3);

  /// Safety cap for a stalled download. The chat row shows its loading
  /// placeholder meanwhile, and the picture stays up for the reply, so slow
  /// hosts (Wikimedia/IMDb making a thumbnail) are waited for, not dropped.
  static const Duration downloadTimeout = Duration(seconds: 60);

  /// Search pictures are up to ~5 MB; anything bigger is not one.
  static const int maxDownloadBytes = 8 * 1024 * 1024;

  /// Largest picture decoded (4096 × 4096). A small file can declare huge
  /// dimensions and exhaust memory when decoded.
  static const int maxPixels = 4096 * 4096;

  /// Wikimedia answers 403 without a User-Agent.
  static final String _userAgent = 'NoaApp (${Platform.operatingSystem})';

  /// Newest picture wins, on the phone and on Halo; an older one still
  /// downloading or waiting for the glass is dropped.
  int _generation = 0;

  void present(Map<dynamic, dynamic> event) {
    unawaited(_present(event));
  }

  Future<void> _present(Map<dynamic, dynamic> event) async {
    final image = AgentImageEvent.tryParse(event);
    if (image == null) {
      _log.info('[NOA_IMAGE] ignored — no usable http(s) url');
      return;
    }
    if (_userTurnStarted()) {
      _log.info('[NOA_IMAGE] dropped — a new user turn already started');
      return;
    }
    final turnId = _currentTurnId();
    final generation = ++_generation;
    // The row shows a placeholder at once (with the credit), and the picture
    // only once it downloaded and passed the checks; else the row goes.
    final chat = _ref.read(chatOverlayNotifierProvider.notifier);
    final rowId = chat.addAgentImage(
      url: image.url,
      caption: image.caption,
      source: image.source,
      sourceUrl: image.sourcePageUrl,
      title: image.title,
      width: image.width,
      height: image.height,
      replaceTurnImage: true,
      pending: true,
    );
    if (rowId == null) {
      _log.fine('[NOA_IMAGE] duplicate in this turn: ${image.logLabel}');
      return;
    }
    void dropRow(String reason) {
      _log.info('[NOA_IMAGE] $reason — nothing shown');
      if (_ref.mounted) {
        chat.removeMessage(rowId);
      }
    }

    final bytes = await RemoteNetworkImage.fetchBytes(
      image.url,
      userAgent: _userAgent,
      retryOnRefusal: true,
      timeout: downloadTimeout,
      maxBytes: maxDownloadBytes,
    );
    // A newer picture already took this row's place.
    if (!_ref.mounted || generation != _generation) {
      return;
    }
    if (bytes == null) {
      dropRow('download failed');
      return;
    }
    if (!await _sizeIsSafe(bytes)) {
      dropRow('not a picture or too many pixels');
      return;
    }
    if (!_ref.mounted || generation != _generation) {
      return;
    }
    if (_currentTurnId() != turnId || _userTurnStarted()) {
      dropRow('a new user turn started');
      return;
    }
    chat.markAgentImageReady(rowId);
    _log.info(
      '[NOA_IMAGE] ${image.logLabel} source=${image.source ?? '-'} '
      'caption=${image.caption != null}',
    );
    unawaited(_showOnHalo(bytes, generation, turnId));
  }

  /// Reads only the image header (no full decode).
  static Future<bool> _sizeIsSafe(Uint8List bytes) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      return descriptor.width * descriptor.height <= maxPixels;
    } catch (_) {
      return false;
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// The user is speaking again: a picture now belongs to the previous
  /// reply. (awaitingAgent is still the current reply — search pictures
  /// land then; a sent new turn is caught by the turn id check.)
  bool _userTurnStarted() {
    return _ref.read(conversationCoordinatorProvider) ==
        ConversationPhase.userSpeaking;
  }

  String? _currentTurnId() {
    final messages = _ref.read(chatOverlayNotifierProvider).messages;
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].isUser) {
        return messages[i].id;
      }
    }
    return null;
  }

  Future<void> _showOnHalo(
    Uint8List bytes,
    int generation,
    String? turnId,
  ) async {
    // Once the user talks again the picture belongs to an old answer: never
    // draw it over "Listening", or again after the next reply.
    bool wanted() =>
        _ref.mounted &&
        generation == _generation &&
        !_userTurnStarted() &&
        _currentTurnId() == turnId;

    final display = _ref.read(displayControllerProvider.notifier);
    if (!display.canSendToHaloDisplay) {
      return;
    }
    // Shown over Noa's voice and with the app in the background: the link
    // carries the strips beside the LC3 audio.
    await presentOnGlass(
      show: () => display.showImageWhenGlassFree(
        bytes,
        stillWanted: wanted,
        drawsOverConversation: true,
        overSpeech: true,
        inBackground: true,
        fullScreen: true,
        maxWait: glassWait,
        label: 'noa image',
      ),
      isOnGlass: () => display.isImageOnGlass,
      release: display.releaseImageHold,
      wanted: wanted,
      keepWhile: () => _ref.mounted && _ref.read(agentSpeakingProvider),
    );

    // Cut short by the user talking (not by a newer picture, which takes the
    // glass itself): clear it now instead of leaving it up.
    if (_ref.mounted && generation == _generation && display.isImageOnGlass) {
      await display.releaseImageHold();
    }
  }

  /// Show → hold (at least [holdFor], and while [keepWhile] is true) →
  /// release, with one re-show when something took the glass early. Split
  /// out so the timing can be tested without Halo.
  @visibleForTesting
  static Future<void> presentOnGlass({
    required Future<bool> Function() show,
    required bool Function() isOnGlass,
    required Future<void> Function() release,
    required bool Function() wanted,
    bool Function()? keepWhile,
    Duration holdFor = hold,
    Duration poll = _holdPoll,
    Duration reshowIfShorterThan = _reshowIfShorterThan,
  }) async {
    var reshown = false;
    while (true) {
      if (!await show()) {
        _log.info('[NOA_IMAGE] not shown on Halo');
        return;
      }
      // Time on screen counted in poll steps (testable without a clock).
      var onScreen = Duration.zero;
      var replaced = false;
      while (onScreen < holdFor || (keepWhile?.call() ?? false)) {
        await Future<void>.delayed(poll);
        onScreen += poll;
        if (!wanted()) {
          return;
        }
        if (!isOnGlass()) {
          replaced = true;
          break;
        }
      }
      if (!replaced) {
        await release();
        return;
      }
      if (reshown || onScreen >= reshowIfShorterThan) {
        return;
      }
      _log.info(
        '[NOA_IMAGE] replaced after ${onScreen.inMilliseconds}ms — '
        'showing it again',
      );
      reshown = true;
    }
  }
}
