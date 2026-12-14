import 'package:noa/services/voice/voice_session_mode.dart';

/// Pure rules for hybrid LiveKit manual turn protocol (testable).
///
/// Invariant: if the agent is in `configure_turns(manual)`, the client must
/// `commit_turn` (or explicitly revert to automatic). Cancel alone is not enough.
class HybridManualTurnAuthority {
  HybridManualTurnAuthority._();

  /// May call `configure_turns(manual)` — hybrid + Smart Turn ready only.
  static bool mayConfigureManual({
    required VoiceSessionMode mode,
    required bool smartTurnReady,
  }) {
    return mode == VoiceSessionMode.hybridListening && smartTurnReady;
  }

  /// Client must seal with `commit_turn` while manual or Smart Turn is active.
  static bool mustCommitTurn({
    required VoiceSessionMode mode,
    required bool manualConfigured,
    required bool smartTurnReady,
  }) {
    if (mode != VoiceSessionMode.hybridListening) {
      return false;
    }
    return manualConfigured || smartTurnReady;
  }

  /// Safe to assume server automatic endpointing (no commit_turn).
  static bool assumeServerAutomatic({
    required VoiceSessionMode mode,
    required bool manualConfigured,
    required bool smartTurnReady,
  }) {
    if (mode != VoiceSessionMode.hybridListening) {
      return true;
    }
    return !manualConfigured && !smartTurnReady;
  }

  /// Send `cancel_turn` while an open manual turn exists.
  static bool mustCancelOpenTurn({
    required VoiceSessionMode mode,
    required bool manualConfigured,
    required bool turnOpen,
  }) {
    if (mode != VoiceSessionMode.hybridListening || !turnOpen) {
      return false;
    }
    return manualConfigured;
  }

  /// Keep manual only when this session already owns sealing.
  static bool keepManualWhileSmartTurnReloads({
    required VoiceSessionMode mode,
    required bool manualConfigured,
    required bool midTurn,
  }) {
    if (mode != VoiceSessionMode.hybridListening || !midTurn) {
      return false;
    }
    return manualConfigured;
  }

  /// Phone→Halo / glassless teardown must revert agent if client owned manual.
  /// Clearing the local flag without this leaves the agent manual with no owner.
  static bool mustRevertManualOnSessionTeardown({
    required VoiceSessionMode mode,
    required bool manualConfigured,
  }) {
    return mode == VoiceSessionMode.hybridListening && manualConfigured;
  }
}
