import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/utils/user_prefs.dart';

/// "Show my words on Halo" (Settings → Halo): while the user talks to Noa,
/// their newest words replace "Listening" on the Halo speech screen. Fed by
/// the on-device Whisper bubble (full on-device) and the cloud transcript
/// (hybrid); at most one write per [_gap] so it never crowds the link.
class ConversationCaptions {
  ConversationCaptions(this._ref);

  static const Duration _gap = Duration(milliseconds: 300);

  final Ref _ref;
  String _pending = '';
  Timer? _timer;
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);

  void onUserWords(String text) {
    bool enabled;
    try {
      enabled = UserPrefs().haloConversationCaptions;
    } catch (_) {
      return;
    }
    if (!enabled || text.trim().isEmpty) {
      return;
    }
    _pending = text;
    final wait = _gap - DateTime.now().difference(_lastSent);
    if (wait <= Duration.zero) {
      _flush();
    } else {
      _timer ??= Timer(wait, _flush);
    }
  }

  void _flush() {
    _timer = null;
    _lastSent = DateTime.now();
    final text = _pending;
    unawaited(
      _ref
          .read(displayControllerProvider.notifier)
          .showMyWordsWhileListening(text),
    );
  }

  void dispose() => _timer?.cancel();
}

final conversationCaptionsProvider = Provider<ConversationCaptions>((ref) {
  final captions = ConversationCaptions(ref);
  ref.onDispose(captions.dispose);
  return captions;
});
