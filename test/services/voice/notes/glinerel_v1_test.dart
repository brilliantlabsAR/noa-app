import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/notes/glinerel_v1.dart';

Map<String, dynamic> _entity(
  String label,
  int start,
  int end,
  double score, {
  String text = '',
}) => {
  'label': label,
  'start': start,
  'end': end,
  'text': text,
  'score': score,
};

Map<String, dynamic> _relation(
  String label,
  List<int> head,
  List<int> tail,
  double score,
) => {
  'label': label,
  'head': {'start': head[0], 'end': head[1], 'text': ''},
  'tail': {'start': tail[0], 'end': tail[1], 'text': ''},
  'score': score,
};

void main() {
  const line = 'I met Sarah at Google in Berlin';

  group('labels and calls', () {
    test('v1 has 5 entity and 15 relation labels, split 8 + 7', () {
      expect(GlinerelV1.entityLabels, hasLength(5));
      expect(GlinerelV1.relationLabels, hasLength(15));
      final calls = GlinerelV1.relationCalls;
      expect(calls[0], GlinerelV1.relationLabels.sublist(0, 8));
      expect(calls[1], GlinerelV1.relationLabels.sublist(8));
    });

    test('each call fits the model label slots', () {
      for (final relations in GlinerelV1.relationCalls) {
        expect(
          GlinerelV1.labelSlots(
            GlinerelV1.entityLabels.length,
            relations.length,
          ),
          lessThanOrEqualTo(GlinerelV1.maxLabelSlots),
        );
      }
    });

    test('infer input uses the floor and the agreed decode options', () {
      final input = GlinerelV1.inferInput(line, GlinerelV1.relationCalls[0]);
      expect(input['text'], line);
      expect(input['entity_threshold'], 0.2);
      expect(input['relation_threshold'], 0.2);
      expect(input['trim_punctuation'], isTrue);
      expect(input['merge_mentions'], isFalse);
      expect(input.containsKey('redact'), isFalse);
    });

    test('model_rev is the short pinned commit per platform', () {
      expect(GlinerelV1.modelRevFor(GlinerelV1.platformAndroid), '4a87f6c');
      expect(GlinerelV1.modelRevFor(GlinerelV1.platformIos), 'a9e63d6');
    });
  });

  group('buildBlock', () {
    test('header fields and span text from the line', () {
      final block = GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformAndroid,
        callOutputs: [
          {
            'entities': [_entity('person', 6, 11, 0.91, text: 'Sarah')],
            'relations': [
              _relation('works at', [6, 11], [15, 21], 0.62),
            ],
          },
        ],
      )!;
      expect(block['model'], 'TheStageAI/GLiNEREL-72m');
      expect(block['model_rev'], '4a87f6c');
      expect(block['platform'], 'android');
      expect(block['labels_version'], 'glinerel-v1');
      final entity = (block['entities'] as List).single as Map;
      expect(entity['text'], 'Sarah');
      expect(entity['start'], 6);
      expect(entity['end'], 11);
      final relation = (block['relations'] as List).single as Map;
      expect((relation['head'] as Map)['text'], 'Sarah');
      expect((relation['tail'] as Map)['text'], 'Google');
    });

    test('drops a span whose model text is not the text at its positions', () {
      final block = GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformAndroid,
        callOutputs: [
          {
            'entities': [
              _entity('person', 6, 11, 0.91, text: 'Sara'),
              _entity('organization or company', 15, 21, 0.8, text: 'Google'),
            ],
          },
        ],
      )!;
      final entity = (block['entities'] as List).single as Map;
      expect(entity['text'], 'Google');
    });

    test('ties keep a fixed relation order', () {
      Map<String, dynamic> run() => GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformAndroid,
        callOutputs: [
          {
            'relations': [
              _relation('works at', [6, 11], [15, 21], 0.5),
              _relation('located in', [15, 21], [25, 31], 0.5),
              _relation('member of', [6, 11], [15, 21], 0.5),
            ],
          },
        ],
      )!;
      final labels = [
        for (final r in run()['relations'] as List) (r as Map)['label'],
      ];
      expect(labels, ['member of', 'works at', 'located in']);
    });

    test('merges the two calls keeping the higher score', () {
      final block = GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformIos,
        callOutputs: [
          {
            'entities': [
              _entity('person', 6, 11, 0.5),
              _entity('organization or company', 15, 21, 0.88),
            ],
            'relations': [
              _relation('works at', [6, 11], [15, 21], 0.3),
            ],
          },
          {
            'entities': [_entity('organization or company', 6, 11, 0.7)],
            'relations': [
              _relation('works at', [6, 11], [15, 21], 0.6),
              _relation('member of', [6, 11], [15, 21], 0.4),
            ],
          },
        ],
      )!;
      final entities = (block['entities'] as List).cast<Map>();
      expect(entities, hasLength(2));
      expect(entities.first['label'], 'organization or company');
      expect(entities.first['score'], 0.7);
      final relations = (block['relations'] as List).cast<Map>();
      expect(relations, hasLength(2));
      final worksAt = relations.firstWhere((r) => r['label'] == 'works at');
      expect(worksAt['score'], 0.6);
    });

    test('keeps untyped relation ends out of entities', () {
      final block = GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformAndroid,
        callOutputs: [
          {
            'entities': <Object>[],
            'relations': [
              _relation('located in', [15, 21], [25, 31], 0.41),
            ],
          },
        ],
      )!;
      expect(block['entities'], isEmpty);
      expect(block['relations'], hasLength(1));
    });

    test('drops spans the server would reject', () {
      final block = GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformAndroid,
        callOutputs: [
          {
            'entities': [
              _entity('unknown label', 6, 11, 0.9),
              _entity('person', 6, 11, 0.1),
              _entity('person', 6, 11, 1.5),
              _entity('person', 11, 6, 0.9),
              _entity('person', 6, 99, 0.9),
              {'label': 'person', 'start': '6', 'end': 11, 'score': 0.9},
            ],
            'relations': [
              _relation('likes', [6, 11], [15, 21], 0.9),
            ],
          },
        ],
      )!;
      expect(block['entities'], isEmpty);
      expect(block['relations'], isEmpty);
    });

    test('accepts whole-number double positions from the channel', () {
      final block = GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformIos,
        callOutputs: [
          {
            'entities': [
              {'label': 'person', 'start': 6.0, 'end': 11.0, 'score': 0.9},
            ],
          },
        ],
      )!;
      expect((block['entities'] as List).single, containsPair('start', 6));
    });

    test('positions are UTF-16 and never split a surrogate pair', () {
      const emojiLine = '😀 Sarah';
      final block = GlinerelV1.buildBlock(
        text: emojiLine,
        platform: GlinerelV1.platformAndroid,
        callOutputs: [
          {
            'entities': [
              _entity('person', 3, 8, 0.9),
              _entity('person', 1, 8, 0.9),
            ],
          },
        ],
      )!;
      final entity = (block['entities'] as List).single as Map;
      expect(entity['text'], 'Sarah');
      expect(entity['start'], 3);
    });

    test('no block when over 64 items', () {
      final longLine = List.filled(70, 'Sam').join(' ');
      final entities = [
        for (var i = 0; i < 65; i++) _entity('person', i * 4, i * 4 + 3, 0.9),
      ];
      expect(
        GlinerelV1.buildBlock(
          text: longLine,
          platform: GlinerelV1.platformAndroid,
          callOutputs: [
            {'entities': entities},
          ],
        ),
        isNull,
      );
    });

    test('empty results still make a block', () {
      final block = GlinerelV1.buildBlock(
        text: line,
        platform: GlinerelV1.platformAndroid,
        callOutputs: [<String, dynamic>{}, <String, dynamic>{}],
      )!;
      expect(block['entities'], isEmpty);
      expect(block['relations'], isEmpty);
      expect(
        utf8.encode(jsonEncode(block)).length,
        lessThan(GlinerelV1.maxBlockBytes),
      );
    });
  });
}
