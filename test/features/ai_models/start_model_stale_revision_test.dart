import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

const _old = 'b8c25f0ac5949a5f28a0c9d55d052477f11df567';
const _new = 'a7b31970466b3afed4ef3e40645f11c315dfd939';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('qlip_sdk');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Installed revision per model name, as the native getModelInfo reports.
  late Map<String, String?> installed;
  late List<String> calls;
  var infoThrows = false;
  late Set<String> incomplete;

  setUp(() {
    QlipSdk.resetRevisionChecksForTest();
    installed = {};
    calls = [];
    infoThrows = false;
    incomplete = {};
    messenger.setMockMethodCallHandler(channel, (call) async {
      final name = (call.arguments as Map?)?['model_name'] as String?;
      calls.add('${call.method}:$name');
      switch (call.method) {
        case 'getModelInfo':
          if (infoThrows) {
            throw PlatformException(code: 'QLIP_SDK_ERROR');
          }
          if (!installed.containsKey(name)) {
            return null;
          }
          return {
            'modelName': name,
            'revision': installed[name],
            'complete': !incomplete.contains(name),
          };
        case 'removeModel':
          installed.remove(name);
          return {'removed': true, 'retainedSharedFiles': false};
        case 'startModel':
          return {'status': 'ready'};
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> start(String name, String revision) => QlipSdk.startModel(
    modelType: 'lfm-vl',
    modelName: name,
    enginesPath: 'TheStageAI/LFM2.5-VL-450M',
    revision: revision,
  );

  test('isStaleRevision compares full commits only', () {
    expect(QlipSdk.isStaleRevision(installed: _old, pinned: _new), isTrue);
    expect(QlipSdk.isStaleRevision(installed: _new, pinned: _new), isFalse);
    expect(QlipSdk.isStaleRevision(installed: null, pinned: _new), isFalse);
    expect(QlipSdk.isStaleRevision(installed: 'main', pinned: _new), isFalse);
    expect(QlipSdk.isStaleRevision(installed: _old, pinned: 'main'), isFalse);
  });

  test('startModel removes an older install first, once per run', () async {
    installed['vlm'] = _old;
    await start('vlm', _new);
    await start('vlm', _new);
    expect(calls, [
      'getModelInfo:vlm',
      'removeModel:vlm',
      'startModel:vlm',
      'startModel:vlm',
    ]);
  });

  test('a current install or no install starts without removal', () async {
    installed['vlm'] = _new;
    await start('vlm', _new);
    await start('whisper', _new);
    expect(calls.where((c) => c.startsWith('removeModel')), isEmpty);
    expect(calls.where((c) => c.startsWith('startModel')), hasLength(2));
  });

  test(
    'a branch pin (Nemotron pipeline, Android-style) never removes',
    () async {
      installed['notes'] = _old;
      await start('notes', 'main');
      expect(calls.where((c) => c.startsWith('removeModel')), isEmpty);
    },
  );

  test('a half-downloaded copy of the current pin is cleared', () async {
    installed['vlm'] = _new;
    incomplete.add('vlm');
    await start('vlm', _new);
    expect(calls, ['getModelInfo:vlm', 'removeModel:vlm', 'startModel:vlm']);
  });

  test('a failing revision check still starts the model', () async {
    infoThrows = true;
    await start('vlm', _new);
    expect(calls.last, 'startModel:vlm');
    expect(calls.where((c) => c.startsWith('removeModel')), isEmpty);
  });
}
