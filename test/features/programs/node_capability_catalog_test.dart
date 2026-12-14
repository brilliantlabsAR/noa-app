import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_config_classes.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/programs/catalog/node_capability_catalog.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';

void main() {
  group('NodeCapabilityCatalog', () {
    test('every NodeConfigRegistry type has catalog metadata', () {
      for (final type in NodeConfigRegistry.availableTypes) {
        expect(NodeCapabilityCatalog.isRegistered(type), isTrue, reason: type);
        final fields = NodeCapabilityCatalog.slotFieldsFor(type);
        expect(fields, isA<List<String>>(), reason: type);
      }
    });

    test('deviceControl microphone exposes audioBytes templates', () {
      const mic = SimpleNode(
        id: 'mic1',
        type: 'deviceControl',
        label: 'Microphone',
        config: {
          GuidedEditorKeys.category: GuidedEditorKeys.categoryMicrophone,
        },
      );
      final keys = NodeCapabilityCatalog.availableTemplateKeysFor(mic);
      expect(keys, contains(NodeOutputKeys.audioBytes));
      expect(keys, contains('Microphone.audioBytes'));
    });

    test('pickFile exposes only the kind it picks', () {
      const image = SimpleNode(
        id: 'p1',
        type: 'pickFile',
        label: 'Pick File',
        config: {'fileKind': 'image', 'prompt': 'Choose a sprite'},
      );
      final imageKeys = NodeCapabilityCatalog.availableTemplateKeysFor(image);
      expect(imageKeys, contains('Pick File.imageBytes'));
      expect(imageKeys, contains('Pick File.fileName'));
      expect(imageKeys, isNot(contains('Pick File.fileText')));

      const text = SimpleNode(
        id: 'p2',
        type: 'pickFile',
        label: 'Pick File',
        config: {'fileKind': 'text'},
      );
      final textKeys = NodeCapabilityCatalog.availableTemplateKeysFor(text);
      expect(textKeys, contains('Pick File.fileText'));
      expect(textKeys, isNot(contains('Pick File.imageBytes')));
    });

    test('pickFile prompt is a picker label, not an input slot', () {
      expect(NodeCapabilityCatalog.slotFieldsFor('pickFile'), isEmpty);
    });

    test('pickFile keeps fileKind image through normalize', () {
      final normalized = ProgramConstants.normalizeNodePayload('pickFile', {
        'fileKind': 'image',
        'prompt': 'Choose a sprite',
      });
      expect(normalized.type, 'pickFile');
      expect(normalized.config['fileKind'], 'image');
      expect(normalized.config['prompt'], 'Choose a sprite');
    });
  });

  group('ProgramConstants.normalizeNodePayload', () {
    test('preserves canonical saveFile type', () {
      final normalized = ProgramConstants.normalizeNodePayload('saveFile', {
        'fileName': 'photo.jpg',
      });
      expect(normalized.type, 'saveFile');
      expect(NodeCapabilityCatalog.isRegistered(normalized.type), isTrue);
    });

    test('fills displayAction on display deviceControl nodes', () {
      final normalized = ProgramConstants.normalizeNodePayload(
        'deviceControl',
        {'category': 'display'},
      );
      expect(normalized.type, 'deviceControl');
      // camelCase since the 59d2fa3d config migration (show_text → showText).
      expect(normalized.config['displayAction'], 'showText');
    });
  });

  group('validateGraphIssues', () {
    test('accepts canonical saveFile node type', () {
      const save = SimpleNode(
        id: 'save1',
        type: 'saveFile',
        label: 'Save Result',
        config: {'fileName': 'out.jpg', 'inputPath': '{{Edit.imageBytes}}'},
      );
      const graph = SimpleGraph(nodes: [save]);
      final issues = SimpleProgramExecutor.validateGraphIssues(graph);
      expect(
        issues.where((i) => i.field == 'type'),
        isEmpty,
        reason: issues.map((i) => i.message).join('; '),
      );
    });

    test('accepts {{Microphone.audioBytes}} when mic is upstream in order', () {
      const mic = SimpleNode(
        id: 'mic1',
        type: 'deviceControl',
        label: 'Microphone',
        config: {
          GuidedEditorKeys.category: GuidedEditorKeys.categoryMicrophone,
        },
      );
      const stt = SimpleNode(
        id: 'stt1',
        type: 'stt',
        label: 'SpeechToText',
        config: {'audioInputPath': '{{Microphone.audioBytes}}'},
      );
      const graph = SimpleGraph(
        nodes: [mic, stt],
        edges: [
          SimpleEdge(from: 'mic1', to: 'stt1', fromPort: 'out', toPort: 'in'),
        ],
      );

      final issues = SimpleProgramExecutor.validateGraphIssues(graph);
      expect(issues, isEmpty);
    });

    test('accepts {{Camera.imageBytes}} when camera is upstream in order', () {
      const cam = SimpleNode(
        id: 'cam1',
        type: 'deviceControl',
        label: 'Camera',
        config: {GuidedEditorKeys.category: GuidedEditorKeys.categoryCamera},
      );
      const caption = SimpleNode(
        id: 'cap1',
        type: 'caption',
        label: 'DescribeImage',
        config: {'imageInputPath': '{{Camera.imageBytes}}'},
      );
      const graph = SimpleGraph(
        nodes: [cam, caption],
        edges: [
          SimpleEdge(from: 'cam1', to: 'cap1', fromPort: 'out', toPort: 'in'),
        ],
      );

      final issues = SimpleProgramExecutor.validateGraphIssues(graph);
      expect(issues, isEmpty);
    });

    test('rejects Caption with no image source', () {
      const caption = SimpleNode(
        id: 'cap1',
        type: 'caption',
        label: 'DescribeImage',
        config: {},
      );
      const graph = SimpleGraph(nodes: [caption]);

      final issues = SimpleProgramExecutor.validateGraphIssues(graph);
      expect(issues.where((i) => i.field == 'imageInputPath'), isNotEmpty);
    });

    test('rejects STT when microphone is downstream', () {
      const stt = SimpleNode(
        id: 'stt1',
        type: 'stt',
        label: 'SpeechToText',
        config: {'audioInputPath': '{{Microphone.audioBytes}}'},
      );
      const mic = SimpleNode(
        id: 'mic1',
        type: 'deviceControl',
        label: 'Microphone',
        config: {
          GuidedEditorKeys.category: GuidedEditorKeys.categoryMicrophone,
        },
      );
      const graph = SimpleGraph(
        nodes: [stt, mic],
        edges: [
          SimpleEdge(from: 'stt1', to: 'mic1', fromPort: 'out', toPort: 'in'),
        ],
      );

      final issues = SimpleProgramExecutor.validateGraphIssues(graph);
      expect(issues, isNotEmpty);
    });
  });
}
