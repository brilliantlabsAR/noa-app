import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/executors/simple_device_executor.dart';

void main() {
  group('SimpleDeviceExecutor.imuReadLua', () {
    test('direction: unset, camelCase and the older snake_case', () {
      for (final action in [null, 'getDirection', 'get_direction']) {
        final lua = SimpleDeviceExecutor.imuReadLua(action)!;
        expect(lua, contains('frame.imu.direction()'));
        expect(lua, contains('"heading"'));
      }
    });

    test('raw: camelCase and the older snake_case', () {
      for (final action in ['getRaw', 'get_raw']) {
        final lua = SimpleDeviceExecutor.imuReadLua(action)!;
        expect(lua, contains('frame.imu.raw()'));
        expect(lua, contains('"accelerometer"'));
        expect(lua, contains('"compass"'));
      }
    });

    test('prints values, never the table itself', () {
      final lua = SimpleDeviceExecutor.imuReadLua('getDirection')!;
      expect(lua, isNot(contains('print(frame.imu')));
    });

    test('actions the step does not run give null', () {
      expect(SimpleDeviceExecutor.imuReadLua('waitForTap'), isNull);
      expect(SimpleDeviceExecutor.imuReadLua('detect_gesture'), isNull);
    });
  });

  group('NodeDisplayRegistry.getNodeInfoForStep', () {
    test('device steps read as their category', () {
      expect(
        NodeDisplayRegistry.getNodeInfoForStep(NodeTypeIds.deviceControl, {
          'category': 'imu',
        })?.displayName,
        'Motion Sensor',
      );
      expect(
        NodeDisplayRegistry.getNodeInfoForStep(NodeTypeIds.deviceControl, {
          'category': 'camera',
        })?.displayName,
        'Take Photo',
      );
    });

    test('display or unknown category keeps Show on Glasses', () {
      for (final category in ['display', 'battery', null]) {
        expect(
          NodeDisplayRegistry.getNodeInfoForStep(NodeTypeIds.deviceControl, {
            'category': category,
          })?.displayName,
          'Show on Glasses',
        );
      }
    });
  });
}
