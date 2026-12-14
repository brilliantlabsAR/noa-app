import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/tts_speed_constants.dart';
import 'package:noa/core/utils/user_prefs.dart';

/// Settings on-device speech speed. Read by the voice model per reply through
/// [UserPrefs.onDeviceTtsSpeed]; this notifier only drives the slider.
class TtsSpeedNotifier extends Notifier<double> {
  @override
  double build() => UserPrefs().onDeviceTtsSpeed;

  Future<void> setSpeed(double speed) async {
    final clamped = TtsSpeedConstants.clamp(speed);
    state = clamped;
    await UserPrefs().saveOnDeviceTtsSpeed(clamped);
  }
}

final ttsSpeedProvider = NotifierProvider<TtsSpeedNotifier, double>(
  TtsSpeedNotifier.new,
);
