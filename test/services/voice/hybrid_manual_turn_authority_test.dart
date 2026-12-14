import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/hybrid_manual_turn_authority.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

void main() {
  group('HybridManualTurnAuthority.mayConfigureManual', () {
    test('only hybrid + smartTurnReady', () {
      expect(
        HybridManualTurnAuthority.mayConfigureManual(
          mode: VoiceSessionMode.hybridListening,
          smartTurnReady: true,
        ),
        isTrue,
      );
      expect(
        HybridManualTurnAuthority.mayConfigureManual(
          mode: VoiceSessionMode.hybridListening,
          smartTurnReady: false,
        ),
        isFalse,
      );
      expect(
        HybridManualTurnAuthority.mayConfigureManual(
          mode: VoiceSessionMode.fullOnDevice,
          smartTurnReady: true,
        ),
        isFalse,
      );
    });
  });

  group('HybridManualTurnAuthority.mustCommitTurn', () {
    test('commits when manual configured even if Smart Turn dropped', () {
      expect(
        HybridManualTurnAuthority.mustCommitTurn(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: true,
          smartTurnReady: false,
        ),
        isTrue,
        reason: 'split-brain: agent still manual after DNN drop',
      );
    });

    test('commits when Smart Turn ready before configure sticks', () {
      expect(
        HybridManualTurnAuthority.mustCommitTurn(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: false,
          smartTurnReady: true,
        ),
        isTrue,
      );
    });

    test('never commits for fullOnDevice', () {
      for (final mode in [VoiceSessionMode.fullOnDevice]) {
        expect(
          HybridManualTurnAuthority.mustCommitTurn(
            mode: mode,
            manualConfigured: true,
            smartTurnReady: true,
          ),
          isFalse,
        );
      }
    });
  });

  group('HybridManualTurnAuthority.assumeServerAutomatic', () {
    test('false while manual configured', () {
      expect(
        HybridManualTurnAuthority.assumeServerAutomatic(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: true,
          smartTurnReady: false,
        ),
        isFalse,
      );
    });

    test('true for hybrid Stage 0', () {
      expect(
        HybridManualTurnAuthority.assumeServerAutomatic(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: false,
          smartTurnReady: false,
        ),
        isTrue,
      );
    });
  });

  group('HybridManualTurnAuthority.mustCancelOpenTurn', () {
    test('requires hybrid + configured + open', () {
      expect(
        HybridManualTurnAuthority.mustCancelOpenTurn(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: true,
          turnOpen: true,
        ),
        isTrue,
      );
      expect(
        HybridManualTurnAuthority.mustCancelOpenTurn(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: false,
          turnOpen: true,
        ),
        isFalse,
      );
      expect(
        HybridManualTurnAuthority.mustCancelOpenTurn(
          mode: VoiceSessionMode.fullOnDevice,
          manualConfigured: true,
          turnOpen: true,
        ),
        isFalse,
      );
    });
  });

  group('HybridManualTurnAuthority.keepManualWhileSmartTurnReloads', () {
    test('requires hybrid + manualConfigured + midTurn', () {
      expect(
        HybridManualTurnAuthority.keepManualWhileSmartTurnReloads(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: true,
          midTurn: true,
        ),
        isTrue,
      );
      expect(
        HybridManualTurnAuthority.keepManualWhileSmartTurnReloads(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: false,
          midTurn: true,
        ),
        isFalse,
        reason: 'LiveKit manual without VAS flag must revert',
      );
      expect(
        HybridManualTurnAuthority.keepManualWhileSmartTurnReloads(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: true,
          midTurn: false,
        ),
        isFalse,
      );
    });
  });

  group('HybridManualTurnAuthority.mustRevertManualOnSessionTeardown', () {
    test('true when hybrid owned manual — Phone→Halo must revert agent', () {
      expect(
        HybridManualTurnAuthority.mustRevertManualOnSessionTeardown(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: true,
        ),
        isTrue,
      );
    });

    test('false when flag never stuck or non-hybrid', () {
      expect(
        HybridManualTurnAuthority.mustRevertManualOnSessionTeardown(
          mode: VoiceSessionMode.hybridListening,
          manualConfigured: false,
        ),
        isFalse,
      );
      expect(
        HybridManualTurnAuthority.mustRevertManualOnSessionTeardown(
          mode: VoiceSessionMode.fullOnDevice,
          manualConfigured: true,
        ),
        isFalse,
      );
    });
  });
}
