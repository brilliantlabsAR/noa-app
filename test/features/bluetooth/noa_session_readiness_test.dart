import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/services/voice_activity_service.dart';

void main() {
  NoaSessionReadiness readiness({
    RoomConnectionStatus roomStatus = RoomConnectionStatus.disconnected,
    SessionPhase sessionPhase = SessionPhase.disconnected,
    bool isCaptureSessionActive = false,
    bool isMicUplinkActive = false,
    bool modelsLoading = false,
    bool haloBleActive = false,
    bool manuallyDisconnected = false,
    VoiceActivityPhase vasPhase = VoiceActivityPhase.inactive,
    bool glassless = false,
    bool modeSwitch = false,
    bool vasGatedSession = true,
    bool deviceInStandby = false,
  }) {
    return computeNoaSessionReadiness(
      roomStatus: roomStatus,
      sessionPhase: sessionPhase,
      isCaptureSessionActive: isCaptureSessionActive,
      isMicUplinkActive: isMicUplinkActive,
      modelsLoading: modelsLoading,
      haloBleActive: haloBleActive,
      manuallyDisconnected: manuallyDisconnected,
      vasPhase: vasPhase,
      glassless: glassless,
      modeSwitch: modeSwitch,
      vasGatedSession: vasGatedSession,
      deviceInStandby: deviceInStandby,
    );
  }

  group('computeNoaSessionReadiness', () {
    test('preparing shows Connecting… (not stuck On)', () {
      final r = readiness(roomStatus: RoomConnectionStatus.preparing);
      expect(r.compactLabel, 'Connecting…');
      expect(r.isStarting, isTrue);
      expect(r.isSessionReady, isFalse);
    });

    test('reconnecting shows Reconnecting… without alert semantics', () {
      final r = readiness(roomStatus: RoomConnectionStatus.reconnecting);
      expect(r.compactLabel, 'Reconnecting…');
      expect(r.fullLabel, 'Reconnecting…');
      expect(r.color, Colors.orange);
      expect(r.isStarting, isTrue);
      expect(r.isSessionReady, isFalse);
    });

    test('disconnected without join heuristic is Off', () {
      final r = readiness();
      expect(r.compactLabel, 'Off');
      expect(r.isSessionReady, isFalse);
    });

    test('disconnected with BLE + models loading shows Connecting…', () {
      final r = readiness(
        haloBleActive: true,
        modelsLoading: true,
        sessionPhase: SessionPhase.initializing,
      );
      expect(r.compactLabel, 'Connecting…');
      expect(r.isStarting, isTrue);
    });

    test('connected + capturing + VAS ready is On/Listening', () {
      final r = readiness(
        roomStatus: RoomConnectionStatus.connected,
        sessionPhase: SessionPhase.capturing,
        isCaptureSessionActive: true,
        isMicUplinkActive: true,
        vasPhase: VoiceActivityPhase.listening,
        glassless: true,
      );
      expect(r.isSessionReady, isTrue);
      expect(r.isStarting, isFalse);
      expect(r.compactLabel, 'On');
      expect(r.color, Colors.green);
    });

    test('connected but frame leaving is Starting…', () {
      final r = readiness(
        roomStatus: RoomConnectionStatus.connected,
        sessionPhase: SessionPhase.leaving,
        isCaptureSessionActive: true,
        isMicUplinkActive: true,
        vasPhase: VoiceActivityPhase.listening,
      );
      expect(r.isStarting, isTrue);
      expect(r.isSessionReady, isFalse);
    });

    test('failed is Failed', () {
      final r = readiness(roomStatus: RoomConnectionStatus.failed);
      expect(r.compactLabel, 'Failed');
      expect(r.isSessionReady, isFalse);
    });

    test(
      'connected + models loading stays Starting… (detail in model UI only)',
      () {
        final r = readiness(
          roomStatus: RoomConnectionStatus.connected,
          sessionPhase: SessionPhase.joining,
          modelsLoading: true,
          glassless: true,
        );
        expect(r.isStarting, isTrue);
        expect(r.compactLabel, 'Starting…');
        expect(r.fullLabel, 'Starting session…');
        expect(r.isSessionReady, isFalse);
      },
    );

    test('connected + device standby is Standby, not Starting…', () {
      final r = readiness(
        roomStatus: RoomConnectionStatus.connected,
        sessionPhase: SessionPhase.capturing,
        isCaptureSessionActive: false,
        vasPhase: VoiceActivityPhase.inactive,
        deviceInStandby: true,
      );
      expect(r.compactLabel, 'Standby');
      expect(r.fullLabel, 'Standby');
      expect(r.color, Colors.orange);
      expect(r.isStarting, isFalse);
      expect(r.isSessionReady, isFalse);
    });

    test('stale standby flag does not hide a live Halo conversation', () {
      final r = readiness(
        roomStatus: RoomConnectionStatus.connected,
        sessionPhase: SessionPhase.conversing,
        isCaptureSessionActive: true,
        isMicUplinkActive: true,
        vasPhase: VoiceActivityPhase.conversing,
        deviceInStandby: true,
      );
      expect(r.compactLabel, 'On');
      expect(r.fullLabel, 'Conversing');
      expect(r.color, Colors.green);
      expect(r.isSessionReady, isTrue);
    });

    test('disconnected + device standby is Off (charging room drop, not Connecting…)', () {
      final r = readiness(
        roomStatus: RoomConnectionStatus.disconnected,
        haloBleActive: true,
        modelsLoading: true,
        sessionPhase: SessionPhase.idle,
        deviceInStandby: true,
      );
      expect(r.compactLabel, 'Off');
      expect(r.fullLabel, 'Disconnected');
      expect(r.color, Colors.grey);
      expect(r.isStarting, isFalse);
      expect(r.isSessionReady, isFalse);
    });

    test('connecting + device standby is Connecting… (unplug rejoin)', () {
      final r = readiness(
        roomStatus: RoomConnectionStatus.connecting,
        deviceInStandby: true,
      );
      expect(r.compactLabel, 'Connecting…');
      expect(r.isStarting, isTrue);
      expect(r.isSessionReady, isFalse);
    });
  });
}
