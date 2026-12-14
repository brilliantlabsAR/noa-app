import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/image_scene_gate_service.dart';

/// Fake native slot: tracks whether the model is really started.
class _FakeNative {
  bool native = false;
  int starts = 0;
  int stops = 0;
  final List<String> events = [];

  Future<void> start() async {
    await Future<void>.delayed(Duration.zero);
    starts += 1;
    native = true;
    events.add('start');
  }

  Future<void> stop() async {
    await Future<void>.delayed(Duration.zero);
    stops += 1;
    native = false;
    events.add('stop');
  }

  Future<String> infer() async {
    await Future<void>.delayed(Duration.zero);
    if (!native) {
      throw Exception('Unknown model: gemma_embed');
    }
    events.add('infer');
    return 'ok';
  }
}

bool _isUnknown(Object e) => e.toString().contains('Unknown model');

void main() {
  group('SerialModelSlot', () {
    late _FakeNative fake;
    late SerialModelSlot slot;

    setUp(() {
      fake = _FakeNative();
      slot = SerialModelSlot(start: fake.start, stop: fake.stop);
    });

    test('concurrent ensureLoaded starts the model once', () async {
      await Future.wait([slot.ensureLoaded(), slot.ensureLoaded()]);
      expect(fake.starts, 1);
      expect(slot.isLoaded, isTrue);
    });

    test('unload waits for an in-flight infer', () async {
      await slot.ensureLoaded();
      final gate = Completer<void>();
      final inferDone = slot.run(() async {
        await gate.future;
        return fake.infer();
      });
      final unloadDone = slot.unload();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(fake.stops, 0);
      gate.complete();
      expect(await inferDone, 'ok');
      expect(await unloadDone, isTrue);
      expect(fake.events, ['start', 'infer', 'stop']);
      expect(slot.isLoaded, isFalse);
    });

    test('infer queued behind an unload restarts the model first', () async {
      // Field race: drain finally unloads while the next frame's embed runs.
      await slot.ensureLoaded();
      final unloadDone = slot.unload();
      final inferDone = slot.run(fake.infer, isUnloadedError: _isUnknown);
      expect(await unloadDone, isTrue);
      expect(await inferDone, 'ok');
      expect(fake.events, ['start', 'stop', 'start', 'infer']);
      expect(slot.isLoaded, isTrue);
    });

    test('park queued behind a slow start, then reload, never stops', () async {
      // 03:41 log: capture stop during a 92 s Gemma start, then capture
      // restart. Park keeps the native model so the reload is a quick unpark.
      final parks = <bool>[];
      final parkedAtStart = <bool>[];
      late SerialModelSlot parkSlot;
      parkSlot = SerialModelSlot(
        start: () async {
          parkedAtStart.add(parkSlot.isParked);
          await fake.start();
        },
        stop: fake.stop,
        park: () async {
          parks.add(true);
          return true;
        },
      );
      final firstStart = parkSlot.ensureLoaded();
      final parkDone = parkSlot.unload(parkOnly: true);
      final reload = parkSlot.ensureLoaded();
      await Future.wait([firstStart, parkDone, reload]);
      expect(await parkDone, isTrue);
      expect(parks, hasLength(1));
      expect(fake.stops, 0);
      expect(parkedAtStart, [false, true]);
      expect(parkSlot.isLoaded, isTrue);
      expect(parkSlot.isParked, isFalse);
    });

    test('full unload stops a parked slot', () async {
      final parkSlot = SerialModelSlot(
        start: fake.start,
        stop: fake.stop,
        park: () async => true,
      );
      await parkSlot.ensureLoaded();
      expect(await parkSlot.unload(parkOnly: true), isTrue);
      expect(fake.stops, 0);
      expect(await parkSlot.unload(), isTrue);
      expect(fake.stops, 1);
      expect(parkSlot.isParked, isFalse);
    });

    test('unload is skipped while held and runs after release', () async {
      await slot.ensureLoaded();
      slot.acquire();
      expect(await slot.unload(), isFalse);
      expect(fake.stops, 0);
      slot.release();
      expect(await slot.unload(), isTrue);
      expect(fake.stops, 1);
    });

    test('unknown model recovers once by reloading', () async {
      await slot.ensureLoaded();
      fake.native = false; // native slot freed behind our back
      var retries = 0;
      final out = await slot.run(
        fake.infer,
        isUnloadedError: _isUnknown,
        onRetry: (_) => retries += 1,
      );
      expect(out, 'ok');
      expect(retries, 1);
      expect(fake.starts, 2);
      expect(slot.isLoaded, isTrue);
    });

    test('second unknown model failure rethrows without looping', () async {
      await slot.ensureLoaded();
      var calls = 0;
      await expectLater(
        slot.run<String>(() async {
          calls += 1;
          throw Exception('Unknown model: gemma_embed');
        }, isUnloadedError: _isUnknown),
        throwsA(isA<Exception>()),
      );
      expect(calls, 2);
      // Chain still usable after a failure.
      expect(await slot.unload(), isTrue);
    });

    test('failed start leaves the slot unloaded and retryable', () async {
      var fail = true;
      final flaky = SerialModelSlot(
        start: () async {
          if (fail) {
            throw Exception('start failed');
          }
        },
        stop: () async {},
      );
      await expectLater(flaky.ensureLoaded(), throwsA(isA<Exception>()));
      expect(flaky.isLoaded, isFalse);
      fail = false;
      await flaky.ensureLoaded();
      expect(flaky.isLoaded, isTrue);
    });
  });
}
