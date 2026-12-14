import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A spotlight's target tap runs the target's own action, so the player
/// never has to tap twice (once to clear the coach, once for the button).
/// The coach cannot reach a widget's private handler, so it bumps a tick and
/// the widget that owns the button listens and runs its own tap — the same
/// shape as `playHubOpenRequestProvider`.
class CoachTargetActionRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() {
    state = state + 1;
  }
}

/// Phone track: the "Start Voice Session" button in Settings.
final phoneStartVoiceRequestProvider =
    NotifierProvider<CoachTargetActionRequest, int>(
      CoachTargetActionRequest.new,
    );

/// Both tracks: the "Start" of the voice enrollment card in Settings.
final speakerEnrollStartRequestProvider =
    NotifierProvider<CoachTargetActionRequest, int>(
      CoachTargetActionRequest.new,
    );
