import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/controllers/display/display_layout_delays.dart';
import 'package:noa/controllers/display/hud_text_wrap.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/standby_coordinator.dart';

final _log = Logger('PostsHalo');

/// Shows a reply, DM or the daily post on Halo: `halo_text` ("Name: full
/// text"), the whole text, page by page. One at a time, in arrival order;
/// skipped while an encounter owns the glass or Halo is asleep on the
/// charger.
class PostsHaloCards {
  PostsHaloCards(this._ref);

  final Ref _ref;
  final Queue<String> _queue = Queue();
  bool _running = false;

  static const int maxChars = PostsConstants.haloMaxChars;

  static const Duration _refresh = PostsConstants.haloRefresh;

  void show(String haloText) {
    final text = haloText.trim();
    if (text.isEmpty) {
      return;
    }
    if (_queue.length >= PostsConstants.haloQueueMax) {
      _queue.removeFirst();
    }
    _queue.add(text);
    if (!_running) {
      unawaited(_drain());
    }
  }

  /// The text cut into glass pages (word-wrapped like the firmware does).
  static List<String> pages(String text) {
    final cols = HudTextWrap.maxColsFor(width: HudTextWrap.textBodyWidth);
    final perPage = HudTextWrap.maxLinesFor(height: HudTextWrap.textBodyHeight)
        .clamp(1, PostsConstants.haloLinesPerPage);
    final clipped = text.length > maxChars
        ? '${text.substring(0, maxChars - 1)}…'
        : text;
    final lines = HudTextWrap.wrap(
      clipped,
      maxCols: cols,
      maxLines: PostsConstants.haloWrapMaxLines,
    );
    return [
      for (var i = 0; i < lines.length; i += perPage)
        lines.sublist(i, (i + perPage).clamp(0, lines.length)).join('\n'),
    ];
  }

  /// How long a page stays: longer for more text, within bounds.
  static Duration dwellFor(String page) {
    final ms =
        PostsConstants.haloDwellBase.inMilliseconds +
        page.length * PostsConstants.haloDwellPerChar.inMilliseconds;
    return Duration(
      milliseconds: ms.clamp(
        PostsConstants.haloDwellMin.inMilliseconds,
        PostsConstants.haloDwellMax.inMilliseconds,
      ),
    );
  }

  Future<void> _drain() async {
    _running = true;
    try {
      while (_queue.isNotEmpty && _ref.mounted) {
        await _showOne(_queue.removeFirst());
      }
    } finally {
      _running = false;
    }
  }

  bool _glassFree() {
    try {
      return _ref.mounted &&
          _ref.read(encounterControllerProvider).status == EncounterStatus.idle;
    } catch (e) {
      _log.fine('state unreadable: $e');
      return false;
    }
  }

  Future<void> _showOne(String text) async {
    if (!_glassFree()) {
      _log.info('[POSTS] Halo card skipped — encounter open');
      return;
    }
    if (_ref.read(haloChargingSleepProvider).isAsleep) {
      _log.info('[POSTS] Halo card skipped — charging sleep');
      return;
    }
    final standbyPhase = _ref.read(standbyCoordinatorProvider).phase;
    if (standbyPhase == StandbyCoordinatorPhase.entering ||
        standbyPhase == StandbyCoordinatorPhase.waking) {
      _log.info('[POSTS] Halo card skipped — standby changing');
      return;
    }
    final standby = _ref.read(standbyCoordinatorProvider.notifier);
    final display = _ref.read(displayControllerProvider.notifier);
    var woke = false;
    try {
      if (standby.isInStandby) {
        if (!await standby.wakeForGlance()) {
          _log.info('[POSTS] Halo card skipped — standby wake refused');
          return;
        }
        woke = true;
      }
      final all = pages(text);
      for (var i = 0; i < all.length; i++) {
        final page = all[i];
        final dwell = dwellFor(page);
        DateTime? end;
        // The dwell starts once the page is up (the glass may make it wait).
        while (end == null || DateTime.now().isBefore(end)) {
          if (!_glassFree()) {
            return;
          }
          final shown = await display.showTextWhenGlassFree(
            page,
            stillWanted: _glassFree,
          );
          if (!shown && end == null) {
            _log.info('[POSTS] Halo page ${i + 1}/${all.length} not shown');
            return;
          }
          end ??= DateTime.now().add(dwell);
          final left = end.difference(DateTime.now());
          await Future<void>.delayed(left < _refresh ? left : _refresh);
        }
      }
      _log.info('[POSTS] Halo card shown (${all.length} pages)');
    } catch (e) {
      _log.warning('[POSTS] Halo card failed: $e');
    } finally {
      // Signed out meanwhile: leave the glass alone.
      if (woke && _ref.mounted) {
        // Let the last page be read before the glass goes dark again.
        await Future<void>.delayed(DisplayLayoutDelays.textLockRevert);
        if (_glassFree()) {
          await standby.reenterStandbyAfterGlance();
        } else {
          await standby.exitStandbyForUserInteraction();
        }
      }
    }
  }
}
