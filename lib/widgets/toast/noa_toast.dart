import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/widgets/noa_avatar.dart';
import 'package:overlay_support/overlay_support.dart';

part 'noa_toast_views.dart';

/// What a toast is about: picks its emoji and the glow around the pill.
enum NoaToastKind { success, error, warning, info }

/// One message in the toast queue.
class NoaToastItem {
  NoaToastItem({
    required this.message,
    required this.kind,
    required this.duration,
    this.onTap,
    this.emoji,
    this.avatarUrl,
    this.avatarCacheKey,
    this.actionLabel,
    this.busy = false,
  }) : id = _next++;

  static int _next = 0;

  final int id;
  final String message;
  final NoaToastKind kind;
  final Duration duration;
  final VoidCallback? onTap;

  /// Shown at the start; defaults by [kind].
  final String? emoji;

  /// A message from a person: their avatar takes the emoji's place.
  final String? avatarUrl;
  final String? avatarCacheKey;

  /// Words on the pill at the end ("Open") when the toast can be opened;
  /// without it a small dot in the kind's colour sits there.
  final String? actionLabel;

  /// Something is still running: a spinner instead of the emoji, and the
  /// toast stays until [NoaToastProgress] ends it.
  final bool busy;

  /// Already seen on screen (peek or card): it does not slide in again when
  /// the stack shrinks back to it or a result takes its place.
  bool _entered = false;

  bool get hasAvatar => (avatarUrl?.trim() ?? '').isNotEmpty;

  String get glyph =>
      emoji ??
      switch (kind) {
        NoaToastKind.success => '✨',
        NoaToastKind.error => '😕',
        NoaToastKind.warning => '⚠️',
        NoaToastKind.info => '💬',
      };

  Color get glow => switch (kind) {
    NoaToastKind.success => AppColors.candyGreen,
    NoaToastKind.error => AppColors.micError,
    NoaToastKind.warning => AppColors.candyYellow,
    NoaToastKind.info => AppColors.candyBlue,
  };
}

/// The app's in-app toasts: one message is a "character peek" (the sender's
/// face slides in from the left and says it in a speech bubble); two or
/// more stack as white cards, newest on top, with "+N more".
/// Swipe up (or sideways) to dismiss, tap to open. Same on iOS and Android.
///
/// Use [LocalNotification] / showAppToast; they come here.
abstract final class NoaToasts {
  static final ValueNotifier<List<NoaToastItem>> items = ValueNotifier(
    const [],
  );
  static final Map<int, Timer> _timers = {};

  /// At most this many cards at once; the rest wait behind "+N more".
  static const int maxCards = 2;

  static void show(NoaToastItem item) {
    // Nothing to say: an empty bubble would only be a face.
    if (item.message.trim().isEmpty) {
      return;
    }
    _ensureHost();
    // One already sliding out is gone for good: the new one takes over
    // instead of reviving it as a card (with a fresh timer) behind it.
    for (final id in _leavingIds.toList()) {
      _timers.remove(id)?.cancel();
      _leaveHandlers.remove(id);
    }
    final current = [
      for (final i in items.value)
        if (!_leavingIds.contains(i.id)) i,
    ];
    _leavingIds.clear();
    // The same text twice in a row (a double tap, a repeated push) shows
    // once: the newer one takes its place, with its own tap and time.
    if (current.isNotEmpty && current.last.message == item.message) {
      _timers.remove(current.last.id)?.cancel();
      item._entered = current.last._entered;
      items.value = [...current.sublist(0, current.length - 1), item];
    } else {
      items.value = [...current, item];
    }
    _syncTimers();
  }

  /// A toast for something still running ("Loading voice models…"). It
  /// stays, with a spinner, until the returned handle ends it.
  static NoaToastProgress progress(String message) {
    final item = NoaToastItem(
      message: message,
      kind: NoaToastKind.info,
      duration: maxBusy,
      busy: true,
    );
    show(item);
    return NoaToastProgress._(item.id);
  }

  /// A running toast nobody ended goes away by itself after this long.
  static const Duration maxBusy = Duration(minutes: 2);

  /// Puts [item] where toast [id] is (the result where its progress was).
  /// If that one is gone (swiped away), the result still shows as new.
  static void _replace(int id, NoaToastItem item) {
    final current = items.value;
    final old = current.where((i) => i.id == id).firstOrNull;
    if (old == null) {
      show(item);
      return;
    }
    _timers.remove(id)?.cancel();
    // The result changes in place; the face does not slide in again.
    item._entered = old._entered;
    items.value = [
      for (final i in current)
        if (i.id == id) item else i,
    ];
    _syncTimers();
  }

  static void dismiss(int id) {
    _timers.remove(id)?.cancel();
    _leavingIds.remove(id);
    if (!items.value.any((i) => i.id == id)) {
      return;
    }
    items.value = [
      for (final i in items.value)
        if (i.id != id) i,
    ];
    _syncTimers();
  }

  /// A peek on screen registers how it leaves (face slides back out); the
  /// timer uses it. Without one (a card in the stack) it just goes.
  static final Map<int, VoidCallback> _leaveHandlers = {};

  /// Time up, sliding out now: never shown again or given a new timer.
  static final Set<int> _leavingIds = {};

  static void _expire(int id) {
    _timers.remove(id);
    final leave = _leaveHandlers[id];
    if (leave != null) {
      _leavingIds.add(id);
      leave();
    } else {
      dismiss(id);
    }
  }

  /// Only toasts on screen count down; ones waiting behind "+N more" start
  /// their time when they come into view, so none expires unseen.
  static void _syncTimers() {
    final list = items.value;
    final visible = list.length <= maxCards
        ? list
        : list.sublist(list.length - maxCards);
    final visibleIds = {for (final i in visible) i.id};
    for (final id in _timers.keys.toList()) {
      if (!visibleIds.contains(id)) {
        _timers.remove(id)?.cancel();
      }
    }
    for (final item in visible) {
      if (_leavingIds.contains(item.id)) {
        continue;
      }
      _timers[item.id] ??= Timer(item.duration, () => _expire(item.id));
      // Seen as a card counts as seen: no slide-in when it is alone again.
      if (list.length > 1) {
        item._entered = true;
      }
    }
  }

  /// One overlay for the app's life (it draws nothing while empty). Asked
  /// for on every show: a [ModalKey] makes overlay_support hand back the
  /// one already up (any other key tears it down and builds a new one, so
  /// the pill grew again under the finger), and in release a call made
  /// before OverlaySupport is mounted quietly returns nothing, so the next
  /// call simply tries again.
  static final Key _hostKey = ModalKey('noa_toast_host');

  static void _ensureHost() {
    showOverlay(
      (context, _) => const _NoaToastHost(),
      key: _hostKey,
      duration: Duration.zero,
      animationDuration: Duration.zero,
      reverseAnimationDuration: Duration.zero,
    );
  }
}

/// Ends a [NoaToasts.progress] toast: with a result, or silently. Later
/// calls do nothing, so every exit of the work can call one safely.
class NoaToastProgress {
  NoaToastProgress._(this._id);

  final int _id;
  bool _ended = false;

  /// The spinner turns into ✓ and [message], then leaves like any toast.
  void done(String message) => _end(
    NoaToastItem(
      message: message,
      kind: NoaToastKind.success,
      duration: const Duration(seconds: 3),
      emoji: '✅',
    ),
  );

  void fail(String message) => _end(
    NoaToastItem(
      message: message,
      kind: NoaToastKind.error,
      duration: const Duration(seconds: 6),
    ),
  );

  /// Takes the toast away without a result (another message says it).
  void dismiss() {
    if (_ended) {
      return;
    }
    _ended = true;
    NoaToasts.dismiss(_id);
  }

  void _end(NoaToastItem result) {
    if (_ended) {
      return;
    }
    _ended = true;
    NoaToasts._replace(_id, result);
  }
}

class _NoaToastHost extends StatelessWidget {
  const _NoaToastHost();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<NoaToastItem>>(
      valueListenable: NoaToasts.items,
      builder: (context, list, _) {
        final top = MediaQuery.viewPaddingOf(context).top;
        // Nothing is ever drawn over the status bar, on any phone: iOS keeps
        // touches in that strip (the island, status bar taps), so a toast
        // there could not be tapped or swiped. Everything is clipped below
        // it, swipe-away included.
        final shown = list.length <= 1
            ? list
            : list.sublist(
                list.length - NoaToasts.maxCards.clamp(1, list.length),
              );
        final waiting = list.length - shown.length;
        final Widget content;
        if (list.isEmpty) {
          content = const SizedBox.shrink(key: ValueKey('none'));
        } else if (list.length == 1) {
          // One toast peeks in from the left; only its face and bubble
          // take touches, the map beside them stays tappable.
          content = Align(
            key: ValueKey('peek-${list.single.id}'),
            alignment: Alignment.topLeft,
            child: _Swipeable(
              item: list.single,
              child: _CharacterPeek(item: list.single),
            ),
          );
        } else {
          content = Align(
            key: const ValueKey('stack'),
            alignment: Alignment.topCenter,
            child: _Stack(items: shown, waiting: waiting),
          );
        }
        return Padding(
          padding: EdgeInsets.only(top: top),
          child: ClipRect(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, left: 12, right: 12),
              child: Material(
                type: MaterialType.transparency,
                // One toast ↔ the stack ↔ nothing crossfade instead of
                // jumping; a result replacing a spinner fades in place.
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  layoutBuilder: (current, previous) =>
                      Stack(children: [...previous, ?current]),
                  child: content,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
