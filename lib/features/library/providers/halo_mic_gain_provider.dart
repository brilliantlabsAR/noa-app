import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/device_constants.dart';

/// Dev Tools Halo mic gain (-10..10). Not persisted: every app launch and
/// every Halo (re)connect starts at [HaloMicGain.defaultGain], matching the
/// value baked into `main.lua`, so a test setting can never leak into normal
/// use.
class HaloMicGainNotifier extends Notifier<int> {
  @override
  int build() {
    // Script restarts at its default on a new device — mirror that here.
    ref.listen<String?>(
      deviceControllerProvider.select((s) => s.device?.uuid),
      (previous, next) {
        if (previous != next) {
          state = HaloMicGain.defaultGain;
        }
      },
    );
    return HaloMicGain.defaultGain;
  }

  /// Clamp, remember, and push to the glasses (no-op without a Halo).
  Future<void> apply(int gain) async {
    final clamped = gain.clamp(HaloMicGain.min, HaloMicGain.max);
    state = clamped;
    await ref.read(deviceControllerProvider.notifier).setHaloMicGain(clamped);
  }

  Future<void> step(int delta) => apply(state + delta);

  Future<void> reset() => apply(HaloMicGain.defaultGain);
}

final haloMicGainProvider = NotifierProvider<HaloMicGainNotifier, int>(
  HaloMicGainNotifier.new,
);

/// True when a Halo is bound to the device controller (gain can be sent).
final haloMicGainAvailableProvider = Provider<bool>((ref) {
  return ref.watch(
    deviceControllerProvider.select(
      (s) => s.device?.type == BrilliantDeviceType.halo,
    ),
  );
});
