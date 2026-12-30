// ignore_for_file: avoid_print

import 'dart:async';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Stub device controller so display tests do not pull MMKV / BLE deps.
class _StubDeviceController extends DeviceController {
  @override
  DeviceState build() => const DeviceState(device: null);
}

/// Halo whose Lua lines the test sends itself.
class _LineDevice extends Fake implements BrilliantDevice {
  final lines = StreamController<String>.broadcast();
  int listens = 0;

  @override
  Stream<String> get stringResponse {
    listens++;
    return lines.stream;
  }
}

/// Like the real controller: every Lua line also updates the device state,
/// from a listener that runs before the display's own.
class _LineDeviceController extends DeviceController {
  _LineDeviceController(this.device);

  final _LineDevice device;

  @override
  DeviceState build() {
    final sub = device.lines.stream.listen(
      (line) => state = state.copyWith(
        lastLuaMessage: line,
        luaMessageCount: state.luaMessageCount + 1,
      ),
    );
    ref.onDispose(sub.cancel);
    return DeviceState(device: device);
  }
}

/// Stub session coordinator: the real one listens to LiveKit / chat overlay,
/// which needs AppStorage and escapes as an async provider error.
class _StubBackgroundSessionCoordinator extends BackgroundSessionCoordinator {
  @override
  BackgroundSessionState build() => const BackgroundSessionState();
}

/// Fresh container with no overrides.
/// deviceControllerProvider returns DeviceState(device: null) by default,
/// which is all we need for testing the state-machine paths that guard on null.
ProviderContainer makeContainer() {
  final container = ProviderContainer(
    overrides: [
      deviceControllerProvider.overrideWith(_StubDeviceController.new),
      backgroundSessionCoordinatorProvider.overrideWith(
        _StubBackgroundSessionCoordinator.new,
      ),
      glasslessModeNotifierProvider.overrideWithValue(false),
      bluetoothControllerProvider.overrideWithValue(
        const BluetoothControllerState(
          connectionState: BluetoothConnectionState.disconnected,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

DisplayController display(ProviderContainer c) =>
    c.read(displayControllerProvider.notifier);

// ─────────────────────────────────────────────────────────────────────────────
// Tests
// ─────────────────────────────────────────────────────────────────────────────

void main() {
  // Initialize Flutter platform binding so plugins (SharedPreferences, etc.)
  // that are transitively loaded by deviceControllerProvider don't throw.
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    // LiveKitController constructs PhoneMicService → AudioRecorder, whose
    // fire-and-forget `create` call otherwise escapes as an async
    // MissingPluginException and fails unrelated tests.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.llfbandit.record/messages'),
          (call) async => null,
        );
  });
  test(
    'a Lua line reaches the display although it updates the device state',
    () async {
      final device = _LineDevice();
      final c = ProviderContainer(
        overrides: [
          deviceControllerProvider.overrideWith(
            () => _LineDeviceController(device),
          ),
          backgroundSessionCoordinatorProvider.overrideWith(
            _StubBackgroundSessionCoordinator.new,
          ),
          glasslessModeNotifierProvider.overrideWithValue(false),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(device.lines.close);
      final logged = <String>[];
      final logs = Logger.root.onRecord.listen((r) => logged.add(r.message));
      addTearDown(logs.cancel);
      display(c);

      device.lines.add('AVC:shown');
      await Future<void>.delayed(Duration.zero);

      expect(c.read(deviceControllerProvider).luaMessageCount, 1);
      expect(logged.where((m) => m.contains('avatar card ack')), hasLength(1));
      expect(device.listens, 1);
    },
  );

  // ---------------------------------------------------------------------------
  // Group 1: resetForNewSession — state fields are observable via behaviour
  // ---------------------------------------------------------------------------
  group('resetForNewSession', () {
    test('does not throw', () {
      final c = makeContainer();
      expect(() => display(c).resetForNewSession(), returnsNormally);
    });

    test('calling twice does not throw', () {
      final c = makeContainer();
      expect(() {
        display(c).resetForNewSession();
        display(c).resetForNewSession();
      }, returnsNormally);
    });

    test(
      'setBaseLayout does not throw after reset (not blocked by stale state)',
      () async {
        final c = makeContainer();
        display(c).resetForNewSession();
        await expectLater(
          display(c).setBaseLayout(HaloLayout.textLayout),
          completes,
        );
      },
    );

    test('setBaseLayout can be called multiple times after reset', () async {
      final c = makeContainer();
      display(c).resetForNewSession();
      await display(c).setBaseLayout(HaloLayout.textLayout);
      await display(c).setBaseLayout(HaloLayout.speechLayout);
      await display(c).setBaseLayout(HaloLayout.textLayout);
      // No assertion needed — just verifying no crash
    });

    test('startSpeechWave does not throw after reset', () async {
      final c = makeContainer();
      display(c).resetForNewSession();
      await expectLater(display(c).startSpeechWave(), completes);
    });

    test('clearTextLock does not throw after reset', () {
      final c = makeContainer();
      display(c).resetForNewSession();
      expect(() => display(c).clearTextLock(), returnsNormally);
    });
  });

  // ---------------------------------------------------------------------------
  // Group 2: stopSpeechWave — belt-and-suspenders path (Issue 2a)
  // ---------------------------------------------------------------------------
  group('stopSpeechWave', () {
    test('does not throw when device is null (no device connected)', () async {
      final c = makeContainer();
      // No device: default DeviceController state has device = null.
      // The belt-and-suspenders branch should silently no-op via null check.
      await expectLater(display(c).stopSpeechWave(), completes);
    });

    test(
      'does not throw when called repeatedly without startSpeechWave',
      () async {
        final c = makeContainer();
        await display(c).stopSpeechWave();
        await display(c).stopSpeechWave();
        await display(c).stopSpeechWave();
      },
    );

    test(
      'can call startSpeechWave then stopSpeechWave without crash',
      () async {
        final c = makeContainer();
        await display(c).startSpeechWave();
        await display(c).stopSpeechWave();
      },
    );

    test(
      'stopSpeechWave after reset does not crash (belt-and-suspenders path)',
      () async {
        final c = makeContainer();
        // After reset, _displayState = idle, not agentSpeaking.
        // stopSpeechWave hits the else (belt-and-suspenders) branch.
        display(c).resetForNewSession();
        await expectLater(display(c).stopSpeechWave(), completes);
      },
    );

    test('multiple stop/start/stop cycles are stable', () async {
      final c = makeContainer();
      for (var i = 0; i < 3; i++) {
        await display(c).startSpeechWave();
        await display(c).stopSpeechWave();
        display(c).resetForNewSession();
      }
    });
  });

  // ---------------------------------------------------------------------------
  // Group 3: clearTextLock
  // ---------------------------------------------------------------------------
  group('clearTextLock', () {
    test('does not throw when idle', () {
      final c = makeContainer();
      expect(() => display(c).clearTextLock(), returnsNormally);
    });

    test('safe to call multiple times', () {
      final c = makeContainer();
      display(c).clearTextLock();
      display(c).clearTextLock();
      display(c).clearTextLock();
    });
  });

  // ---------------------------------------------------------------------------
  // Group 4: clearEncounterDisplay
  // ---------------------------------------------------------------------------
  group('clearEncounterDisplay', () {
    test('does not throw when device is null', () async {
      final c = makeContainer();
      // device is null by default → early return, no BLE send
      await expectLater(display(c).clearEncounterDisplay(), completes);
    });
  });

  // ---------------------------------------------------------------------------
  // Group 5: clearImageDisplay
  // ---------------------------------------------------------------------------
  group('clearImageDisplay', () {
    test('does not throw when device is null', () async {
      final c = makeContainer();
      await expectLater(display(c).clearImageDisplay(), completes);
    });
  });

  // ---------------------------------------------------------------------------
  // Group 6: sendRasterizedImage — queue serialization
  //
  // Without a connected device, sendRasterizedImage returns early. We verify
  // concurrent callers serialize through the display command queue without
  // leaving stale locked state after reset.
  // ---------------------------------------------------------------------------
  group('sendRasterizedImage guards', () {
    test(
      'sendRasterizedImage with null device is a no-op (early return)',
      () async {
        final c = makeContainer();
        // device == null → returns immediately without setting imageLocked
        await expectLater(
          display(c).sendRasterizedImage(
            // 1x1 white PNG (minimal valid image)
            _minimalPng(),
          ),
          completes,
        );
      },
    );

    test(
      'resetForNewSession during concurrent sends does not block later ops',
      () async {
        final c = makeContainer();
        final sendFuture = display(c).sendRasterizedImage(_minimalPng());
        display(c).resetForNewSession();
        await sendFuture;
        await expectLater(
          display(c).setBaseLayout(HaloLayout.textLayout),
          completes,
        );
        await expectLater(display(c).stopSpeechWave(), completes);
      },
    );

    test('concurrent image and wave commands complete without error', () async {
      final c = makeContainer();
      await Future.wait([
        display(c).sendRasterizedImage(_minimalPng()),
        display(c).startSpeechWave(),
        display(c).setBaseLayout(HaloLayout.speechLayout),
        display(c).stopSpeechWave(),
      ]);
    });
  });

  // ---------------------------------------------------------------------------
  // Group 7: setBaseLayout
  // ---------------------------------------------------------------------------
  group('setBaseLayout', () {
    test('all layout variants complete without error', () async {
      final c = makeContainer();
      for (final layout in HaloLayout.values) {
        await expectLater(display(c).setBaseLayout(layout), completes);
      }
    });

    test('repeated same-layout calls are idempotent', () async {
      final c = makeContainer();
      await display(c).setBaseLayout(HaloLayout.textLayout);
      await display(c).setBaseLayout(HaloLayout.textLayout);
      await display(c).setBaseLayout(HaloLayout.textLayout);
    });
  });

  // ---------------------------------------------------------------------------
  // Group 8: session-teardown + re-initialize sequence
  //    Simulates the disconnect/reconnect scenario that caused Issues 2b & 3d.
  // ---------------------------------------------------------------------------
  group('disconnect/reconnect session sequence', () {
    test(
      'reset → setBaseLayout works after state was set by startSpeechWave',
      () async {
        final c = makeContainer();
        // Simulate mid-session: agent was speaking
        await display(c).startSpeechWave();
        // Disconnect / teardown
        display(c).resetForNewSession();
        // Reconnect: setBaseLayout must not be blocked by stale agentSpeaking state
        await expectLater(
          display(c).setBaseLayout(HaloLayout.textLayout),
          completes,
          reason:
              'setBaseLayout must succeed after resetForNewSession, '
              'even if agentSpeaking was active before teardown',
        );
      },
    );

    test(
      'stopSpeechWave after reset does not block next layout change',
      () async {
        final c = makeContainer();
        await display(c).startSpeechWave();
        display(c).resetForNewSession();
        // Belt-and-suspenders path — no device to actually send to
        await display(c).stopSpeechWave();
        await expectLater(
          display(c).setBaseLayout(HaloLayout.speechLayout),
          completes,
        );
      },
    );

    test('multiple resets in sequence are safe', () {
      final c = makeContainer();
      for (var i = 0; i < 10; i++) {
        expect(() => display(c).resetForNewSession(), returnsNormally);
      }
    });
  });

  // ---------------------------------------------------------------------------
  // Layout cache / forceResync — battery-only black screen mitigations
  // ---------------------------------------------------------------------------
  group('invalidateLayoutCache and forceResyncDisplay', () {
    test('invalidateLayoutCache does not throw', () {
      final c = makeContainer();
      expect(
        () => display(c).invalidateLayoutCache(reason: 'test'),
        returnsNormally,
      );
    });

    test('forceResyncDisplay completes with no device', () async {
      final c = makeContainer();
      await expectLater(
        display(c).forceResyncDisplay(reason: 'test-no-device'),
        completes,
      );
    });

    test('forceResyncDisplay after invalidate completes', () async {
      final c = makeContainer();
      display(c).invalidateLayoutCache(reason: 'standby-wake');
      await expectLater(
        display(c).forceResyncDisplay(reason: 'DISPLAY_WAKE_FAIL'),
        completes,
      );
    });
  });

  group('mode-aware idle chrome', () {
    test('hybrid capturing flags complete with no device', () async {
      final c = makeContainer();
      await expectLater(
        display(c)
            .enterCapturingState(showListeningHint: true, capturingDot: true),
        completes,
      );
    });

    test('cloud capturing flags complete with no device', () async {
      final c = makeContainer();
      await expectLater(
        display(c)
            .enterCapturingState(showListeningHint: false, capturingDot: true),
        completes,
      );
    });

    test('cloud conversing rainbow completes with no device', () async {
      final c = makeContainer();
      await expectLater(
        display(c).enterConversingState(capturingDot: true),
        completes,
      );
    });

    test(
      'empty capturing pulse counts as capturing idle for standby',
      () async {
        final c = makeContainer();
        await display(c)
            .enterCapturingState(showListeningHint: true, capturingDot: true);
        expect(display(c).isShowingCapturingIdleHint(), isTrue);
      },
    );

    test('cloud pulse idle also counts as capturing idle', () async {
      final c = makeContainer();
      await display(c)
          .enterCapturingState(showListeningHint: false, capturingDot: true);
      expect(display(c).isShowingCapturingIdleHint(), isTrue);
    });

    test('conversing without pulse is not capturing idle', () async {
      final c = makeContainer();
      await display(c).enterConversingState(capturingDot: false);
      expect(display(c).isShowingCapturingIdleHint(), isFalse);
    });

    test('showUntriggeredListening completes without device', () async {
      final c = makeContainer();
      await expectLater(display(c).showUntriggeredListening(), completes);
    });

    test('showConversingListening completes without device', () async {
      final c = makeContainer();
      await expectLater(display(c).showConversingListening(), completes);
    });

    test('showConversingThinking completes without device', () async {
      final c = makeContainer();
      await expectLater(display(c).showConversingThinking(), completes);
    });

    test('showNoaSpeaking completes without device', () async {
      final c = makeContainer();
      await expectLater(display(c).showNoaSpeaking(), completes);
    });

    test('showNoteTakingCapturing completes without device', () async {
      final c = makeContainer();
      await expectLater(display(c).showNoteTakingCapturing(), completes);
    });
  });

  // A live memory capture owns the HUD. Rejoin health, standby wake and
  // app-resume all restore the capturing HUD generically; before the guard
  // they overwrote "Capturing for memory" with idle chrome and the two
  // writers alternated — the reported blinking / broken display.
  group('capturing HUD ownership during note-taking', () {
    test('enterCapturingState does not adopt the idle hint while capturing '
        'for memory', () async {
      final c = makeContainer();
      c.read(isNoteTakingActiveProvider.notifier).state = true;

      await display(c).showNoteTakingCapturing();
      await display(c).enterCapturingState();

      expect(
        display(c).isShowingCapturingIdleHint(),
        isFalse,
        reason: 'note HUD must survive a generic capturing restore',
      );
    });

    test(
      'enterCapturingState adopts the idle hint once the note ends',
      () async {
        final c = makeContainer();
        c.read(isNoteTakingActiveProvider.notifier).state = true;
        await display(c).showNoteTakingCapturing();

        c.read(isNoteTakingActiveProvider.notifier).state = false;
        await display(c).enterCapturingState();

        expect(display(c).isShowingCapturingIdleHint(), isTrue);
      },
    );

    test(
      'restoreCapturingHintNonBlocking is a no-op while a note is open',
      () async {
        final c = makeContainer();
        c.read(isNoteTakingActiveProvider.notifier).state = true;
        await display(c).showNoteTakingCapturing();

        await display(c).restoreCapturingHintNonBlocking(reason: 'test');

        expect(display(c).isShowingCapturingIdleHint(), isFalse);
      },
    );
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Returns the raw bytes of a minimal 1×1 white PNG.
/// Used to exercise sendRasterizedImage without needing external assets.
Uint8List _minimalPng() => Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
  0x00, 0x00, 0x00, 0x0D, // IHDR length
  0x49, 0x48, 0x44, 0x52, // IHDR
  0x00, 0x00, 0x00, 0x01, // width: 1
  0x00, 0x00, 0x00, 0x01, // height: 1
  0x08, 0x02, 0x00, 0x00, 0x00, // 8-bit RGB
  0x90, 0x77, 0x53, 0xDE, // IHDR CRC
  0x00, 0x00, 0x00, 0x0C, // IDAT length
  0x49, 0x44, 0x41, 0x54, // IDAT
  0x08, 0xD7, 0x63, 0xF8, 0xFF, 0xFF, 0x00, 0x05,
  0xFE, 0x02, 0xFE, 0xDC, // IDAT data (zlib: 1 white pixel)
  0xCC, 0x59, 0xE7, 0x86, // IDAT CRC
  0x00, 0x00, 0x00, 0x00, // IEND length
  0x49, 0x45, 0x4E, 0x44, // IEND
  0xAE, 0x42, 0x60, 0x82, // IEND CRC
]);
