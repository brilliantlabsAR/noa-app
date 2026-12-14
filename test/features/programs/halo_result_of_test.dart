import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_config_values.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';

void main() {
  // JPEG signature, enough for the image check.
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0]);

  SimpleNode node(String type, [Map<String, dynamic> config = const {}]) =>
      SimpleNode(id: 'n', type: type, label: type, config: config);

  test('camera photo counts as the result image', () {
    final camera = node(NodeTypeIds.deviceControl, {
      NodeFieldKeys.category: NodeConfigValues.categoryCamera,
    });
    final r = SimpleProgramExecutor.haloResultOf(camera, {
      'success': true,
      'imageBytes': jpeg,
    });
    expect(r.image, jpeg);
    expect(r.text, isNull);
  });

  test('generated image wins over text from the same step', () {
    final r = SimpleProgramExecutor.haloResultOf(node(NodeTypeIds.noaAi), {
      'imageBytes': jpeg,
      'text': 'a lamp',
    });
    expect(r.image, isNotNull);
    expect(r.text, isNull);
  });

  test('text step without an image gives its text', () {
    final r = SimpleProgramExecutor.haloResultOf(node(NodeTypeIds.aiText), {
      'text': 'Alex rocks',
    });
    expect(r.image, isNull);
    expect(r.text, 'Alex rocks');
  });

  test('steps that make nothing showable give nothing', () {
    final tts = SimpleProgramExecutor.haloResultOf(node(NodeTypeIds.tts), {
      'text': 'spoken',
    });
    expect(tts.image, isNull);
    expect(tts.text, isNull);
    final display = SimpleProgramExecutor.haloResultOf(
      node(NodeTypeIds.deviceControl, {
        NodeFieldKeys.category: NodeConfigValues.categoryDisplay,
      }),
      {'imageBytes': jpeg},
    );
    expect(display.image, isNull);
  });
}
