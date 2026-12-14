import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/device_constants.dart';

/// Dev Tools firmware AEC A/B. Not persisted: every app launch and every Halo
/// (re)connect starts at [HaloAecTune.defaults], matching `main.lua`, which
/// resets the firmware tune when the script starts.
class HaloAecTuneNotifier extends Notifier<HaloAecTune> {
  @override
  HaloAecTune build() {
    ref.listen<String?>(
      deviceControllerProvider.select((s) => s.device?.uuid),
      (previous, next) {
        if (previous != next) {
          state = HaloAecTune.defaults;
        }
      },
    );
    return HaloAecTune.defaults;
  }

  Future<void> apply(HaloAecTune tune) async {
    state = tune;
    await ref.read(deviceControllerProvider.notifier).setHaloAecTune(tune);
  }
}

final haloAecTuneProvider = NotifierProvider<HaloAecTuneNotifier, HaloAecTune>(
  HaloAecTuneNotifier.new,
);
