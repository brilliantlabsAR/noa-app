/// Charging deep-sleep is a separate lifecycle from voice-idle standby.
enum HaloChargingSleepPhase { idle, onCharger, awaitingTap }

class HaloChargingSleepState {
  const HaloChargingSleepState({
    this.phase = HaloChargingSleepPhase.idle,
    this.chargerPlugged = false,
  });

  final HaloChargingSleepPhase phase;
  final bool chargerPlugged;

  bool get isIdle => phase == HaloChargingSleepPhase.idle;

  bool get isOnCharger => phase == HaloChargingSleepPhase.onCharger;

  bool get awaitingTap => phase == HaloChargingSleepPhase.awaitingTap;

  bool get isAsleep => !isIdle;

  HaloChargingSleepState copyWith({
    HaloChargingSleepPhase? phase,
    bool? chargerPlugged,
  }) {
    return HaloChargingSleepState(
      phase: phase ?? this.phase,
      chargerPlugged: chargerPlugged ?? this.chargerPlugged,
    );
  }
}

/// Drop LiveKit while Halo is on the charger. Phone mode never uses this.
bool shouldLeaveLiveKitForChargingSleep({required bool glassless}) {
  return !glassless;
}

/// Rejoin the room on unplug while Halo stays dark until a button tap.
bool shouldRejoinLiveKitAfterChargerUnplug({
  required bool glassless,
  required bool chargingSleepAsleep,
  required bool manuallyDisconnected,
  bool liveKitPausedForCharging = false,
}) {
  if (glassless) {
    return false;
  }
  if (manuallyDisconnected) {
    return false;
  }
  if (!chargingSleepAsleep && !liveKitPausedForCharging) {
    return false;
  }
  return true;
}

/// Keep LiveKit parked on BLE reconnect only while charging hold is active.
bool shouldHonourChargingPauseOnBleReconnect({
  required bool liveKitPausedForCharging,
  required bool chargingSleepAsleep,
}) {
  return liveKitPausedForCharging && chargingSleepAsleep;
}

/// Interval photos must not poke Halo while charging-sleep owns the glasses.
bool shouldSkipPhotoCaptureForChargingHold({
  required bool glassless,
  required bool isCharging,
  bool chargingSleepAsleep = false,
}) {
  if (glassless) {
    return false;
  }
  return isCharging || chargingSleepAsleep;
}
