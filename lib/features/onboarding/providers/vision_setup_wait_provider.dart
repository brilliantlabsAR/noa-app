import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Setup's wait for the vision download after voice enrollment gave up
/// (download stalled without an error, or took far too long). Setup then
/// finishes; vision keeps loading in the background and is ready later.
///
/// Set by the journey's wait cap, read by the journey and the tutorial
/// bubble so both stop waiting together.
class VisionSetupWaitGaveUpNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool gaveUp) {
    if (state != gaveUp) {
      state = gaveUp;
    }
  }
}

final visionSetupWaitGaveUpProvider =
    NotifierProvider<VisionSetupWaitGaveUpNotifier, bool>(
      VisionSetupWaitGaveUpNotifier.new,
    );
