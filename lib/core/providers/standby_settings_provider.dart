import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'standby_settings_provider.g.dart';

/// Dev-configurable VAS voice-idle standby settings (persisted in MMKV).
class StandbySettings {
  const StandbySettings({
    required this.silenceTimeout,
    required this.listenOnWake,
  });

  final Duration silenceTimeout;
  final bool listenOnWake;

  StandbySettings copyWith({Duration? silenceTimeout, bool? listenOnWake}) {
    return StandbySettings(
      silenceTimeout: silenceTimeout ?? this.silenceTimeout,
      listenOnWake: listenOnWake ?? this.listenOnWake,
    );
  }
}

@Riverpod(keepAlive: true)
class StandbySettingsNotifier extends _$StandbySettingsNotifier {
  @override
  StandbySettings build() {
    final prefs = UserPrefs();
    return StandbySettings(
      silenceTimeout: Duration(
        seconds: prefs.standbySilenceTimeoutSec.clamp(
          StandbyConfig.devMinSilenceTimeoutSec,
          StandbyConfig.devMaxSilenceTimeoutSec,
        ),
      ),
      listenOnWake: prefs.standbyListenOnWake,
    );
  }

  Future<void> setSilenceTimeoutSec(int seconds) async {
    final clamped = seconds.clamp(
      StandbyConfig.devMinSilenceTimeoutSec,
      StandbyConfig.devMaxSilenceTimeoutSec,
    );
    state = state.copyWith(silenceTimeout: Duration(seconds: clamped));
    await UserPrefs().saveStandbySilenceTimeoutSec(clamped);
  }

  Future<void> setListenOnWake(bool value) async {
    state = state.copyWith(listenOnWake: value);
    await UserPrefs().saveStandbyListenOnWake(value);
  }
}
