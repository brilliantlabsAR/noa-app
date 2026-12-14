import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/catalog/node_capability_catalog.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/services/graph_auto_wire_service.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/utils/slot_ownership.dart';

/// Holds a fixed graph and applies `updateNode` locally (no server sync).
class _FakeGraph extends SimpleGraphNotifier {
  _FakeGraph(this._initial);

  final SimpleGraph _initial;

  @override
  SimpleGraph build(String programId) => _initial;

  @override
  void updateNode(
    String nodeId,
    Map<String, dynamic> patch, {
    bool persist = true,
  }) {
    final config = Map<String, dynamic>.from(patch['config'] as Map);
    state = state.copyWith(
      nodes: [
        for (final n in state.nodes)
          n.id == nodeId ? n.copyWith(config: config) : n,
      ],
    );
  }
}

SimpleNode _node(
  String id,
  String type,
  double y, [
  Map<String, dynamic> config = const {},
]) {
  return SimpleNode(
    id: id,
    type: type,
    label: id,
    config: config,
    position: Offset(0, y),
  );
}

SimpleGraph _chain(List<SimpleNode> nodes) {
  return SimpleGraph(
    nodes: nodes,
    edges: [
      for (var i = 1; i < nodes.length; i++)
        SimpleEdge(from: nodes[i - 1].id, to: nodes[i].id),
    ],
  );
}

/// Runs one auto-wire pass and returns the resulting config of [nodeId].
Map<String, dynamic> _wire(SimpleGraph graph, String nodeId) {
  final container = ProviderContainer(
    overrides: [
      simpleGraphNotifierProvider('p').overrideWith(() => _FakeGraph(graph)),
    ],
  );
  addTearDown(container.dispose);
  container.read(graphAutoWireServiceProvider).autoWireProgram('p');
  return container.read(simpleGraphProvider('p')).byId[nodeId]!.config;
}

String _slot(Map<String, dynamic> config, String field) =>
    config[field]?.toString() ?? '';

const _camera = {'category': 'camera'};
const _display = {'category': 'display'};

void main() {
  group('slot types', () {
    test('a Generate Image output is an image, never text', () {
      expect(
        NodeCapabilityCatalog.outputKeyMatchesSlot(
          'editedImage',
          GuidedEditorKeys.slotTypeImage,
          'aiImageEdit',
        ),
        isTrue,
      );
      expect(
        NodeCapabilityCatalog.outputKeyMatchesSlot(
          'editedImage',
          GuidedEditorKeys.slotTypeText,
          'aiImageEdit',
        ),
        isFalse,
      );
    });

    test('a caption is text, not an image', () {
      expect(
        NodeCapabilityCatalog.outputKeyMatchesSlot(
          'caption',
          GuidedEditorKeys.slotTypeImage,
          'caption',
        ),
        isFalse,
      );
      expect(
        NodeCapabilityCatalog.outputKeyMatchesSlot(
          'caption',
          GuidedEditorKeys.slotTypeText,
          'caption',
        ),
        isTrue,
      );
    });

    test('a transcript is text, not audio', () {
      expect(
        NodeCapabilityCatalog.outputKeyMatchesSlot(
          'transcript',
          GuidedEditorKeys.slotTypeAudio,
          'stt',
        ),
        isFalse,
      );
      expect(
        NodeCapabilityCatalog.outputKeyMatchesSlot(
          'transcript',
          GuidedEditorKeys.slotTypeText,
          'stt',
        ),
        isTrue,
      );
    });
  });

  group('Show on Glasses shows what the step before made', () {
    test('Camera → Ask Noa → Show: text wired, no photo', () {
      final config = _wire(
        _chain([
          _node('cam', 'deviceControl', 0, _camera),
          _node('ai', 'noaAi', 100),
          _node('show', 'deviceControl', 200, _display),
        ]),
        'show',
      );
      expect(_slot(config, 'textInputPath'), isNotEmpty);
      expect(_slot(config, 'imageInputPath'), isEmpty);
    });

    test('Camera → Show: photo wired, no text', () {
      final config = _wire(
        _chain([
          _node('cam', 'deviceControl', 0, _camera),
          _node('show', 'deviceControl', 100, _display),
        ]),
        'show',
      );
      expect(_slot(config, 'imageInputPath'), isNotEmpty);
      expect(_slot(config, 'textInputPath'), isEmpty);
    });

    test('an old auto-filled photo from further back is cleared', () {
      final config = _wire(
        _chain([
          _node('cam', 'deviceControl', 0, _camera),
          _node('ai', 'noaAi', 100),
          _node('show', 'deviceControl', 200, {
            ..._display,
            'imageInputPath': '{{imageBytes}}',
            GuidedEditorKeys.autoSlotsKey: ['imageInputPath'],
          }),
        ]),
        'show',
      );
      expect(_slot(config, 'imageInputPath'), isEmpty);
      expect(
        config[GuidedEditorKeys.autoSlotsKey] as List,
        isNot(contains('imageInputPath')),
      );
    });

    test('a photo the user picked is kept', () {
      final config = _wire(
        _chain([
          _node('cam', 'deviceControl', 0, _camera),
          _node('ai', 'noaAi', 100),
          _node('show', 'deviceControl', 200, {
            ..._display,
            'imageInputPath': '{{imageBytes}}',
          }),
        ]),
        'show',
      );
      expect(_slot(config, 'imageInputPath'), '{{imageBytes}}');
    });

    test('Camera → Generate Image → Show: the edited image, not the photo', () {
      final config = _wire(
        _chain([
          _node('cam', 'deviceControl', 0, _camera),
          _node('edit', 'aiImageEdit', 100),
          _node('show', 'deviceControl', 200, _display),
        ]),
        'show',
      );
      expect(_slot(config, 'imageInputPath'), contains('editedImage'));
    });
  });

  group('Describe Image wires from the photo before it', () {
    test('Camera → Describe Image: photo wired', () {
      final config = _wire(
        _chain([
          _node('cam', 'deviceControl', 0, _camera),
          _node('cap', 'caption', 100),
        ]),
        'cap',
      );
      expect(_slot(config, 'imageInputPath'), contains('imageBytes'));
    });

    test('Camera → Describe Image → Show: the caption text, no photo', () {
      final config = _wire(
        _chain([
          _node('cam', 'deviceControl', 0, _camera),
          _node('cap', 'caption', 100),
          _node('show', 'deviceControl', 200, _display),
        ]),
        'show',
      );
      expect(_slot(config, 'textInputPath'), contains('caption'));
      expect(_slot(config, 'imageInputPath'), isEmpty);
    });
  });

  test('a cleared slot stays empty', () {
    final config = _wire(
      _chain([
        _node('ai', 'noaAi', 0),
        _node('show', 'deviceControl', 100, {
          ..._display,
          GuidedEditorKeys.userClearedKey: ['textInputPath'],
        }),
      ]),
      'show',
    );
    expect(_slot(config, 'textInputPath'), isEmpty);
  });

  group('SlotOwnership.runtimeMayFill', () {
    test('empty and auto-filled slots may be filled', () {
      expect(SlotOwnership.runtimeMayFill({}, 'imageInputPath'), isTrue);
      expect(
        SlotOwnership.runtimeMayFill({
          'imageInputPath': '{{imageBytes}}',
          GuidedEditorKeys.autoSlotsKey: ['imageInputPath'],
        }, 'imageInputPath'),
        isTrue,
      );
    });

    test('cleared and user-picked slots are left alone', () {
      expect(
        SlotOwnership.runtimeMayFill({
          GuidedEditorKeys.userClearedKey: ['imageInputPath'],
        }, 'imageInputPath'),
        isFalse,
      );
      expect(
        SlotOwnership.runtimeMayFill({
          'imageInputPath': '{{photo.imageBytes}}',
        }, 'imageInputPath'),
        isFalse,
      );
    });
  });
}
