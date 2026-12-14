import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';

final _log = Logger('GlinerelV1');

/// The `glinerel-v1` on-device NLP block sent on `user_captured_speech`.
///
/// Mirrors Narrative's NLP contract on the server:
/// the server rejects the whole block when any rule here is broken, and the
/// line then takes the server's own extraction path. A change to a label, the
/// label order, the call split, the floor or the decode options is a new
/// `labels_version` and must be agreed with the server first.
abstract final class GlinerelV1 {
  GlinerelV1._();

  static const String labelsVersion = 'glinerel-v1';
  static const String modelRepo = ModelConstants.glinerelEnginesPath;
  static const String modelType = ModelConstants.glinerelModelType;
  static const String modelName = ModelConstants.glinerelModelName;

  /// The commits the model is started with on each platform (pinned on both,
  /// see [ModelConstants]). The server accepts only revisions it knows: send
  /// a new one to the server side before an SDK update that changes it ships.
  static const String androidRevision = ModelConstants.glinerelAndroidRevision;
  static const String iosRevision = ModelConstants.glinerelIosRevision;

  static const String platformAndroid = 'android';
  static const String platformIos = 'ios';

  /// Model threshold for entities and relations; the server applies its own
  /// 0.4 / 0.3 on top.
  static const double floor = 0.2;
  static const int maxItems = 64;
  static const int maxBlockBytes = 16 * 1024;

  /// One model call holds this many label slots (1 per entity label, 2 per
  /// relation label).
  static const int maxLabelSlots = 32;

  static const List<String> entityLabels = [
    'person',
    'city or country',
    'natural landmark',
    'building, venue or street',
    'organization or company',
  ];

  static const List<String> relationLabels = [
    'works at',
    'lives in',
    'visited',
    'located in',
    'studies at',
    'family of',
    'friend of',
    'partner of',
    'colleague of',
    'member of',
    'founded',
    'born in',
    'fan of',
    'owns',
    'made by',
  ];

  /// Relations per call: call A takes 1–8, call B takes 9–15.
  static const int _callASplit = 8;

  /// The relation labels of each of the two calls, in order.
  static List<List<String>> get relationCalls => [
    relationLabels.sublist(0, _callASplit),
    relationLabels.sublist(_callASplit),
  ];

  static int labelSlots(int entities, int relations) =>
      entities + 2 * relations;

  /// `QlipSdk.infer` input for one call on [text].
  static Map<String, dynamic> inferInput(String text, List<String> relations) {
    return <String, dynamic>{
      'text': text,
      'entities': entityLabels,
      'relations': relations,
      'entity_threshold': floor,
      'relation_threshold': floor,
      'trim_punctuation': true,
      'merge_mentions': false,
    };
  }

  /// Short commit sent as `model_rev`.
  static String modelRevFor(String platform) {
    final full = platform == platformIos ? iosRevision : androidRevision;
    return full.substring(0, 7);
  }

  /// Merges the two calls' outputs into the `nlp` block for [text].
  ///
  /// Spans the server would reject are left out. Returns null when the
  /// block as a whole would be rejected (too many items, too large), so the
  /// line goes without it.
  static Map<String, dynamic>? buildBlock({
    required String text,
    required String platform,
    required List<Map<String, dynamic>> callOutputs,
  }) {
    final entities = <String, _Entity>{};
    final relations = <String, _Relation>{};
    for (final output in callOutputs) {
      for (final raw in _list(output['entities'])) {
        final entity = _Entity.parse(raw, text);
        if (entity == null) {
          continue;
        }
        final key = '${entity.span.start}:${entity.span.end}';
        final kept = entities[key];
        if (kept == null || entity.score > kept.score) {
          entities[key] = entity;
        }
      }
      for (final raw in _list(output['relations'])) {
        final relation = _Relation.parse(raw, text);
        if (relation == null) {
          continue;
        }
        final key =
            '${relation.head.start}:${relation.head.end}|${relation.label}|'
            '${relation.tail.start}:${relation.tail.end}';
        final kept = relations[key];
        if (kept == null || relation.score > kept.score) {
          relations[key] = relation;
        }
      }
    }
    if (entities.length > maxItems || relations.length > maxItems) {
      return null;
    }
    final sortedEntities = entities.values.toList()
      ..sort((a, b) => a.span.compareTo(b.span));
    // Best first; ties in a fixed order so the same input sends the same JSON.
    final sortedRelations = relations.values.toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) {
          return byScore;
        }
        final byHead = a.head.compareTo(b.head);
        if (byHead != 0) {
          return byHead;
        }
        final byTail = a.tail.compareTo(b.tail);
        return byTail != 0 ? byTail : a.label.compareTo(b.label);
      });
    final block = <String, dynamic>{
      'model': modelRepo,
      'model_rev': modelRevFor(platform),
      'platform': platform,
      'labels_version': labelsVersion,
      'entities': [for (final e in sortedEntities) e.toJson()],
      'relations': [for (final r in sortedRelations) r.toJson()],
    };
    if (utf8.encode(jsonEncode(block)).length > maxBlockBytes) {
      return null;
    }
    return block;
  }

  static List<Map<dynamic, dynamic>> _list(Object? value) {
    if (value is! List) {
      return const [];
    }
    return [
      for (final item in value)
        if (item is Map) item,
    ];
  }

  static double? _score(Object? value) {
    if (value is! num) {
      return null;
    }
    final score = value.toDouble();
    // fp16 NPU scores can land a hair above 1; the server rejects > 1.
    if (score > 1 && score <= 1.0001) {
      return 1.0;
    }
    if (score.isNaN || score < floor || score > 1) {
      return null;
    }
    return score;
  }
}

/// A span of the line in UTF-16 units (Dart `String` indices), with the text
/// at those positions taken from the line itself.
class _Span implements Comparable<_Span> {
  const _Span(this.start, this.end, this.text);

  final int start;
  final int end;
  final String text;

  static _Span? parse(Object? raw, String line) {
    if (raw is! Map) {
      return null;
    }
    final start = _index(raw['start']);
    final end = _index(raw['end']);
    if (start == null || end == null) {
      return null;
    }
    if (start < 0 || start >= end || end > line.length) {
      return null;
    }
    if (_splitsPair(line, start) || _splitsPair(line, end)) {
      return null;
    }
    final text = line.substring(start, end);
    // The model's own text must be what sits at its positions; if not, the
    // positions are in another unit and the span would be stored shifted.
    final modelText = raw['text'];
    if (modelText is String && modelText.isNotEmpty && modelText != text) {
      // Silent otherwise: a platform that normalises text would lose every
      // span without anyone noticing.
      _log.warning(
        '[NLP] span text mismatch at $start..$end — dropped '
        '(${modelText.length} vs ${text.length} chars)',
      );
      return null;
    }
    return _Span(start, end, text);
  }

  /// A whole-number position; the platform channel may send it as a double.
  static int? _index(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is double && value.isFinite && value == value.roundToDouble()) {
      return value.toInt();
    }
    return null;
  }

  /// True when [index] falls between the two halves of a surrogate pair.
  static bool _splitsPair(String line, int index) {
    if (index <= 0 || index >= line.length) {
      return false;
    }
    final before = line.codeUnitAt(index - 1);
    final at = line.codeUnitAt(index);
    return before >= 0xD800 && before <= 0xDBFF && at >= 0xDC00 && at <= 0xDFFF;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'start': start,
    'end': end,
    'text': text,
  };

  @override
  int compareTo(_Span other) {
    final byStart = start.compareTo(other.start);
    return byStart != 0 ? byStart : end.compareTo(other.end);
  }
}

class _Entity {
  const _Entity(this.label, this.span, this.score);

  final String label;
  final _Span span;
  final double score;

  static _Entity? parse(Map<dynamic, dynamic> raw, String line) {
    final label = raw['label'];
    if (label is! String || !GlinerelV1.entityLabels.contains(label)) {
      return null;
    }
    final score = GlinerelV1._score(raw['score']);
    final span = _Span.parse(raw, line);
    if (score == null || span == null) {
      return null;
    }
    return _Entity(label, span, score);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'label': label,
    ...span.toJson(),
    'score': score,
  };
}

class _Relation {
  const _Relation(this.label, this.head, this.tail, this.score);

  final String label;
  final _Span head;
  final _Span tail;
  final double score;

  static _Relation? parse(Map<dynamic, dynamic> raw, String line) {
    final label = raw['label'];
    if (label is! String || !GlinerelV1.relationLabels.contains(label)) {
      return null;
    }
    final score = GlinerelV1._score(raw['score']);
    final head = _Span.parse(raw['head'], line);
    final tail = _Span.parse(raw['tail'], line);
    if (score == null || head == null || tail == null) {
      return null;
    }
    return _Relation(label, head, tail, score);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'label': label,
    'head': head.toJson(),
    'tail': tail.toJson(),
    'score': score,
  };
}
