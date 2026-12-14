import 'package:noa/services/app_overlay_manager.dart';

/// Who asked for the overlay: a push / signal / timer, or the user's finger.
enum OverlayOpenSource { auto, userTap }

/// What the coordinator does with an open request. One overlay at a time:
/// a free screen opens, an idle overlay is closed first, a busy one is never
/// pulled from under the user — automatic arrivals wait in the chip, a tap
/// asks "Leave?".
enum OverlayGateDecision {
  /// Nothing is open — open now.
  open,

  /// The same kind is already up; its owner handles the refresh.
  alreadyOpen,

  /// Another overlay is open but idle — close it, then open.
  replace,

  /// Another overlay is busy and the request came from a signal — queue it.
  queue,

  /// Another overlay is busy and the user tapped — ask before leaving.
  askLeave,
}

/// Pure decision, no side effects; unit-tested in overlay_gate_test.dart.
OverlayGateDecision decideOverlayOpen({
  required ActiveOverlayKind active,
  required bool activeBusy,
  required ActiveOverlayKind requested,
  required OverlayOpenSource source,
}) {
  if (active == ActiveOverlayKind.none) {
    return OverlayGateDecision.open;
  }
  if (active == requested) {
    return OverlayGateDecision.alreadyOpen;
  }
  if (!activeBusy) {
    return OverlayGateDecision.replace;
  }
  return source == OverlayOpenSource.userTap
      ? OverlayGateDecision.askLeave
      : OverlayGateDecision.queue;
}
