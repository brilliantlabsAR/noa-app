import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/utils/graph_auto_wire_live_result.dart';

void main() {
  group('GraphAutoWireLiveResult', () {
    test('staticTextTemplate returns body.message path for httpApi', () {
      expect(
        GraphAutoWireLiveResult.staticTextTemplate(
          nodeType: NodeTypeIds.httpApi,
          saveAs: 'api_response',
        ),
        '{{api_response.body.message}}',
      );
    });

    test('staticTextTemplate requires saveAs', () {
      expect(
        GraphAutoWireLiveResult.staticTextTemplate(
          nodeType: NodeTypeIds.httpApi,
          saveAs: null,
        ),
        isNull,
      );
    });

    test('firstScalarLeaf finds nested JSON title', () {
      expect(
        GraphAutoWireLiveResult.firstScalarLeaf(<String, dynamic>{
          'body': <String, dynamic>{
            'title': 'delectus aut autem',
            'completed': false,
          },
        }),
        'body.title',
      );
    });

    test('firstScalarLeaf skips statusCode and prefers body.message', () {
      expect(
        GraphAutoWireLiveResult.firstScalarLeaf(<String, dynamic>{
          'statusCode': 404,
          'body': <String, dynamic>{'message': 'webhook not registered'},
        }),
        'body.message',
      );
    });

    test('bestTextLeaf prefers a readable field over ids and status', () {
      expect(
        GraphAutoWireLiveResult.bestTextLeaf(<String, dynamic>{
          'statusCode': 200,
          'body': {
            'id': 'abc123',
            'ok': 'yes',
            'data': {'summary': 'Rain after 4 pm'},
            'title': 'Weather',
          },
        }),
        'body.title',
      );
    });

    test('bestTextLeaf falls back to the first value', () {
      expect(
        GraphAutoWireLiveResult.bestTextLeaf(<String, dynamic>{
          'body': {'temp': 21},
        }),
        'body.temp',
      );
    });
  });
}
