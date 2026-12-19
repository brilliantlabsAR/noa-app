import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/legacy_node_type_ids.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/services/halo_step_needs.dart';
import 'package:noa/features/programs/services/mini_app_phone_mic.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/executors/simple_device_executor.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/services/route_aware_sound_service.dart';

class _NoHalo extends DeviceController {
  @override
  DeviceState build() => const DeviceState(device: null);
}

class _QuietSounds extends RouteAwareSoundService {
  _QuietSounds(super.ref);

  @override
  void play(String assetPath, {double volume = 1.0}) {}
}

/// Hands back fixed PCM instead of opening a mic.
class _FakePhoneMic extends MiniAppPhoneMic {
  _FakePhoneMic(super.ref);

  Duration? asked;

  @override
  Future<Uint8List> record({
    required Duration duration,
    required bool Function() cancelled,
  }) async {
    asked = duration;
    return Uint8List.fromList(List<int>.filled(3200, 1));
  }
}

SimpleNode _device(String id, String category, [Map<String, dynamic>? more]) =>
    SimpleNode(
      id: id,
      type: NodeTypeIds.deviceControl,
      label: id,
      config: {'category': category, ...?more},
    );

void main() {
  group('HaloStepNeeds', () {
    test('only Take Photo and Motion Sensor need a Halo', () {
      expect(HaloStepNeeds.needsHalo(_device('a', 'camera')), isTrue);
      expect(HaloStepNeeds.needsHalo(_device('a', 'imu')), isTrue);
      expect(HaloStepNeeds.needsHalo(_device('a', 'microphone')), isFalse);
      expect(HaloStepNeeds.needsHalo(_device('a', 'display')), isFalse);
      expect(
        HaloStepNeeds.needsHalo(
          const SimpleNode(id: 'a', type: NodeTypeIds.noaAi, label: 'a'),
        ),
        isFalse,
      );
      expect(
        HaloStepNeeds.needsHalo(
          const SimpleNode(id: 'a', type: LegacyNodeTypeIds.camera, label: 'a'),
        ),
        isTrue,
      );
    });

    test('first Halo-only step, named in the message', () {
      final step = HaloStepNeeds.firstHaloOnlyStep([
        _device('mic', 'microphone'),
        _device('cam', 'camera'),
        _device('imu', 'imu'),
      ]);
      expect(step?.id, 'cam');
      expect(
        HaloStepNeeds.connectMessage(step!),
        'Take Photo needs your Halo. Connect it to run this app.',
      );
      expect(
        HaloStepNeeds.firstHaloOnlyStep([
          _device('mic', 'microphone'),
          _device('show', 'display'),
        ]),
        isNull,
      );
    });
  });

  group('no Halo connected', () {
    late ProviderContainer container;
    late _FakePhoneMic mic;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          deviceControllerProvider.overrideWith(_NoHalo.new),
          routeAwareSoundServiceProvider.overrideWith(_QuietSounds.new),
          miniAppPhoneMicProvider.overrideWith(
            (ref) => mic = _FakePhoneMic(ref),
          ),
        ],
      );
      addTearDown(container.dispose);
    });

    SimpleDeviceExecutor executor() =>
        container.read(simpleDeviceExecutorProvider);

    test('Record Audio records from the phone as a WAV', () async {
      final result = await executor().executeDeviceControl(
        _device('mic', 'microphone', {
          'audioAction': 'record',
          'recordDuration': 3,
          'returnAudioBytes': true,
        }),
        {},
        isCancelled: () => false,
      );
      expect(mic.asked, const Duration(seconds: 3));
      expect(result['source'], 'phone');
      final wav = result['audioBytes'] as Uint8List;
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(wav.length, 3200 + 44);
    });

    test('Show on Glasses goes to the phone and passes the text on', () async {
      final result = await executor().executeDeviceControl(
        _device('show', 'display', {
          'displayAction': 'showText',
          'textInputPath': 'Hello there',
        }),
        {},
        isCancelled: () => false,
      );
      expect(result['text'], 'Hello there');
      expect(result[NodeOutputKeys.shownOn], NodeOutputKeys.shownOnPhone);
    });

    test('Show on Glasses with nothing to show still fails clearly', () {
      expect(
        executor().executeDeviceControl(
          _device('show', 'display', {'displayAction': 'showText'}),
          {},
          isCancelled: () => false,
        ),
        throwsA(predicate((e) => e.toString().contains('Nothing to show'))),
      );
    });
  });
}
