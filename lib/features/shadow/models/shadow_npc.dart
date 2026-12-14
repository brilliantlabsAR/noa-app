import 'dart:convert';

/// The freed shadow's picture while it is drawn (`picture` on
/// `shadow/current/` in `awaiting_name`).
class ShadowPicture {
  const ShadowPicture({required this.generationStatus, this.imageUrl});

  static const statusReady = 'ready';
  static const statusFailed = 'failed';

  /// `pending`, `ready` or `failed`. The server redraws a failed picture
  /// twice; after that it stays failed and the shadow is named without one.
  final String generationStatus;
  final String? imageUrl;

  bool get isReady =>
      generationStatus == statusReady && (imageUrl?.isNotEmpty ?? false);

  /// Nothing more to wait for: drawn, or given up on (named without one).
  bool get isSettled => isReady || generationStatus == statusFailed;

  static ShadowPicture? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    return ShadowPicture(
      generationStatus: ShadowNpc._str(json['generation_status']) ?? 'pending',
      imageUrl: ShadowNpc._str(json['image_url']),
    );
  }
}

/// A waiting shadow from `GET /api/game/shadow/current/`, the `shadow_npc`
/// push, or a valid `shadow_answer_result`.
class ShadowNpc {
  const ShadowNpc({
    required this.shadowId,
    required this.status,
    this.encounterName,
    this.topic,
    this.question,
    this.npcId,
    this.answer,
    this.npcText,
    this.firstWords,
    this.picture,
    this.options = const [],
    this.chosenIndex,
    this.isCorrect,
    this.correctOption,
    this.fact,
  });

  static const statusAsked = 'asked';
  static const statusAwaitingName = 'awaiting_name';
  static const statusVanished = 'vanished';

  final String shadowId;

  /// [statusAsked] (question open), [statusAwaitingName] (answered right,
  /// its picture drawing or drawn, the name owed) or [statusVanished]
  /// (answered wrong: it says the right answer and fades).
  final String status;

  /// The trivia question's four answers, already shuffled; the right one is
  /// not marked. The player's pick is sent by its position ("0"–"3").
  final List<String> options;

  /// After the answer: which one they picked, whether it was right, the
  /// right one, and the fact behind it.
  final int? chosenIndex;
  final bool? isCorrect;
  final String? correctOption;
  final String? fact;

  /// What the shadow is called while it is a shadow ("The Quiet Harbour").
  final String? encounterName;
  final String? topic;

  /// The trivia question.
  final String? question;

  /// The NPC it becomes (its picture is keyed by it).
  final String? npcId;
  final String? answer;

  /// The shadow's line after a valid answer ("I can feel my form…").
  final String? npcText;

  /// What it says once freed.
  final String? firstWords;
  final ShadowPicture? picture;

  bool get isAsked => status == statusAsked;
  bool get isAwaitingName => status == statusAwaitingName;
  bool get isVanished => status == statusVanished;

  /// Null when [json] has no usable `shadow_id`.
  static ShadowNpc? fromJson(Object? raw) {
    // A phone push carries nested objects as JSON text.
    var json = raw;
    if (json is String && json.trim().startsWith('{')) {
      try {
        json = jsonDecode(json);
      } catch (_) {
        return null;
      }
    }
    if (json is! Map) {
      return null;
    }
    final id = _str(json['shadow_id']);
    if (id == null) {
      return null;
    }
    return ShadowNpc(
      shadowId: id,
      status: _str(json['status']) ?? statusAsked,
      encounterName: _str(json['encounter_name']),
      topic: _str(json['topic']),
      question: _str(json['question']),
      npcId: _str(json['npc_id']),
      answer: _str(json['answer']),
      npcText: _str(json['npc_text']),
      firstWords: _str(json['first_words']),
      picture: ShadowPicture.fromJson(json['picture']),
      options: _options(json['options']),
      chosenIndex: _int(json['chosen_index']),
      isCorrect: _bool(json['is_correct']),
      correctOption: _str(json['correct_option']),
      fact: _str(json['fact']),
    );
  }

  ShadowNpc withPicture(ShadowPicture picture, {String? npcId}) => ShadowNpc(
    shadowId: shadowId,
    status: status,
    encounterName: encounterName,
    topic: topic,
    question: question,
    npcId: npcId ?? this.npcId,
    answer: answer,
    npcText: npcText,
    firstWords: firstWords,
    picture: picture,
    options: options,
    chosenIndex: chosenIndex,
    isCorrect: isCorrect,
    correctOption: correctOption,
    fact: fact,
  );

  /// A list, or a push's JSON text of one; blank entries dropped.
  static List<String> _options(Object? raw) {
    var value = raw;
    if (value is String && value.trim().startsWith('[')) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }
    if (value is! List) {
      return const [];
    }
    return List.unmodifiable([for (final o in value) ?_str(o)]);
  }

  static int? _int(Object? v) =>
      v is num ? v.toInt() : int.tryParse(v?.toString().trim() ?? '');

  static bool? _bool(Object? v) {
    if (v is bool) {
      return v;
    }
    final s = v?.toString().trim().toLowerCase();
    return s == 'true' ? true : (s == 'false' ? false : null);
  }

  static String? _str(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }
}

/// `shadow_name_result` on success: the freed, named NPC.
class ShadowNameResult {
  const ShadowNameResult({
    required this.npcId,
    this.name,
    this.firstWords,
    this.imageUrl,
    this.generationStatus,
  });

  final String npcId;
  final String? name;

  /// What it says once named (read aloud: it is no longer a shadow).
  final String? firstWords;
  final String? imageUrl;
  final String? generationStatus;

  static ShadowNameResult? fromJson(Map<String, dynamic> json) {
    final id = ShadowNpc._str(json['npc_id']);
    if (id == null) {
      return null;
    }
    return ShadowNameResult(
      npcId: id,
      name: ShadowNpc._str(json['name']),
      firstWords: ShadowNpc._str(json['first_words']),
      imageUrl: ShadowNpc._str(json['image_url']),
      generationStatus: ShadowNpc._str(json['generation_status']),
    );
  }
}
