import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/audio/loudness/halo_volume_loudness_map.dart';

part 'halo_volume_provider.g.dart';

@riverpod
class HaloVolume extends _$HaloVolume {
  static const String _prefsKey = StorageKeys.haloSpeakerVolume;
  // 70%: users raise it in Settings if they want louder.
  static const double _defaultValue = 0.7;

  // The saved value must be what build() returns: a state set inside build()
  // is replaced by build()'s return value, which reset every user to the
  // default on each launch.
  @override
  double build() {
    final vol = AppStorage.instance.getDouble(_prefsKey) ?? _defaultValue;
    // Old 0–150% values above 100% clamp to the new max.
    return HaloVolumeLoudnessMap.clampUiVolume(vol);
  }

  Future<void> setVolume(double volume) async {
    final clamped = HaloVolumeLoudnessMap.clampUiVolume(volume);
    state = clamped;
    await AppStorage.instance.setDouble(_prefsKey, clamped);
  }
}
