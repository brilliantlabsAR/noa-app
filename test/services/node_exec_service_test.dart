import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/utils/node_execute_type.dart';
import 'package:noa/services/node_exec_service.dart';

void main() {
  group('buildExecuteNodeJson', () {
    test('uses catalog type instead of ProgramNodeType enum name', () {
      const node = ProgramNode(
        id: 'node-1',
        type: ProgramNodeType.aiHandleMultimodal,
        label: 'Generate Cat Image',
        config: {'prompt': 'cat', 'saveAs': 'noa_result'},
      );

      final json = buildExecuteNodeJson(node, 'noaAi');

      expect(json['type'], 'noaAi');
      expect(json['type'], isNot('aiHandleMultimodal'));
      expect(json['id'], 'node-1');
      expect(json['label'], 'Generate Cat Image');
    });

    test('aiImage legacy maps to aiImageEdit in execute payload', () {
      const node = ProgramNode(
        id: 'img-1',
        type: ProgramNodeType.aiImageEdit,
        label: 'Generate',
        config: {'prompt': 'sunset'},
      );

      final catalog = NodeExecuteType.catalog(NodeTypeIds.aiImage);
      final json = buildExecuteNodeJson(node, catalog);

      expect(catalog, NodeTypeIds.aiImageEdit);
      expect(json['type'], NodeTypeIds.aiImageEdit);
      expect(json['type'], isNot(NodeTypeIds.noaAi));
    });

    test('resolved media bytes are not sent again in node.config', () {
      final audio = Uint8List(256000);
      final node = ProgramNode(
        id: 'ai-1',
        type: ProgramNodeType.aiHandleMultimodal,
        label: 'Noa AI',
        config: {
          'prompt': 'Summarise the transcript',
          'audioInputPath': audio,
          'imageInputPath': <int>[1, 2, 3],
          'inputPath': '[82, 73, 70, 70]',
        },
      );

      final json = buildExecuteNodeJson(node, 'noaAi');
      final config = json['config'] as Map<String, dynamic>;

      expect(config['prompt'], 'Summarise the transcript');
      expect(config.containsKey('audioInputPath'), isFalse);
      expect(config.containsKey('imageInputPath'), isFalse);
      expect(config.containsKey('inputPath'), isFalse);
      expect(jsonEncode(json).length, lessThan(1000));
      expect(node.config['audioInputPath'], same(audio));
    });

    test('media slot strings and other values are kept', () {
      const node = ProgramNode(
        id: 'ai-2',
        type: ProgramNodeType.aiHandleMultimodal,
        label: 'Noa AI',
        config: {
          'imageInputPath': 'photo',
          'audioInputPath': '{{Microphone.audioBytes}}',
          'temperature': 0.4,
          'tags': ['a', 'b'],
        },
      );

      final config =
          buildExecuteNodeJson(node, 'noaAi')['config'] as Map<String, dynamic>;

      expect(config['imageInputPath'], 'photo');
      expect(config['audioInputPath'], '{{Microphone.audioBytes}}');
      expect(config['temperature'], 0.4);
      expect(config['tags'], ['a', 'b']);
    });

    test('a media slot holding data other than bytes is kept', () {
      final config = executeConfigWithoutBytes({
        'inputPath': {'city': 'Berlin', 'photo': Uint8List(4)},
      });

      expect(config['inputPath'], {'city': 'Berlin'});
    });

    test('bytes nested in other config values are dropped', () {
      final config = executeConfigWithoutBytes({
        'extra': {'audioBytes': Uint8List(10), 'mime': 'audio/wav'},
        'list': [Uint8List(5), 'keep'],
        'raw': Uint8List(3),
      });

      expect(config['extra'], {'mime': 'audio/wav'});
      expect(config['list'], ['keep']);
      expect(config.containsKey('raw'), isFalse);
    });
  });
}
