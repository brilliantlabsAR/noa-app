/// What shapes the player's avatar (`GET /api/game/avatar/influences/`), for
/// the Attributes page: the latest daily looks, evolutions, the hatch and the
/// growth points per source. Counts and place names only, never what the
/// player said (on purpose).
class AvatarInfluences {
  const AvatarInfluences({
    this.daily = const [],
    this.evolutions = const [],
    this.hatch,
    this.growth,
    this.about = const {},
  });

  /// Newest first (last 3 days).
  final List<AvatarDailyLook> daily;

  /// Highest level first (last 5).
  final List<AvatarEvolutionInfluence> evolutions;
  final AvatarHatchInfluence? hatch;
  final AvatarGrowthInfluence? growth;

  /// One line per block (`daily`, `evolutions`, `hatch`, `growth`).
  final Map<String, String> about;

  bool get isEmpty =>
      daily.isEmpty && evolutions.isEmpty && hatch == null && growth == null;

  factory AvatarInfluences.fromJson(Map<String, dynamic> json) {
    final about = json['about'];
    final hatch = json['hatch'];
    final growth = json['growth'];
    return AvatarInfluences(
      daily: [
        for (final row in _maps(json['daily'])) AvatarDailyLook.fromJson(row),
      ],
      evolutions: [
        for (final row in _maps(json['evolutions']))
          AvatarEvolutionInfluence.fromJson(row),
      ],
      hatch: hatch is Map
          ? AvatarHatchInfluence.fromJson(hatch.cast<String, dynamic>())
          : null,
      growth: growth is Map
          ? AvatarGrowthInfluence.fromJson(growth.cast<String, dynamic>())
          : null,
      about: {
        if (about is Map)
          for (final e in about.entries)
            if (_text(e.value).isNotEmpty) e.key.toString(): _text(e.value),
      },
    );
  }
}

/// One day's look. [changed] false: the look was kept from an earlier day.
class AvatarDailyLook {
  const AvatarDailyLook({
    required this.date,
    required this.changed,
    this.fromDay,
    this.sources,
    this.costume = '',
    this.prop = '',
    this.expression = '',
  });

  final DateTime? date;
  final bool changed;

  /// The line from the day that made the look (null when kept).
  final String? fromDay;

  /// Null: no new data, or a day before counts were kept — hide the counts.
  final AvatarDaySources? sources;
  final String costume;
  final String prop;
  final String expression;

  factory AvatarDailyLook.fromJson(Map<String, dynamic> json) {
    final look = json['look'] is Map
        ? (json['look'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final sources = json['sources'];
    return AvatarDailyLook(
      date: DateTime.tryParse(_text(json['date'])),
      changed: json['changed'] == true,
      fromDay: _optional(json['from_day']),
      sources: sources is Map
          ? AvatarDaySources.fromJson(sources.cast<String, dynamic>())
          : null,
      costume: _text(look['costume']),
      prop: _text(look['prop']),
      expression: _text(look['expression']),
    );
  }
}

class AvatarDaySources {
  const AvatarDaySources({
    this.conversations = 0,
    this.captures = 0,
    this.places = const [],
  });

  final int conversations;
  final int captures;
  final List<String> places;

  factory AvatarDaySources.fromJson(Map<String, dynamic> json) {
    final places = json['places'];
    return AvatarDaySources(
      conversations: (json['conversations'] as num?)?.toInt() ?? 0,
      captures: (json['captures'] as num?)?.toInt() ?? 0,
      places: [
        if (places is List)
          for (final p in places)
            if (_text(p).isNotEmpty) _text(p),
      ],
    );
  }
}

/// One evolution: what changed and the player's answers that chose it.
class AvatarEvolutionInfluence {
  const AvatarEvolutionInfluence({
    required this.level,
    this.title,
    this.description,
    this.answers = const [],
  });

  final int level;
  final String? title;
  final String? description;
  final List<({String question, String answer})> answers;

  factory AvatarEvolutionInfluence.fromJson(Map<String, dynamic> json) {
    return AvatarEvolutionInfluence(
      level: (json['level'] as num?)?.toInt() ?? 0,
      title: _optional(json['title']),
      description: _optional(json['description']),
      answers: [
        for (final row in _maps(json['answers']))
          if (_text(row['answer']).isNotEmpty)
            (question: _text(row['question']), answer: _text(row['answer'])),
      ],
    );
  }
}

class AvatarHatchInfluence {
  const AvatarHatchInfluence({
    this.creature,
    this.color,
    this.playingStyle,
    this.summary,
  });

  final String? creature;
  final String? color;
  final String? playingStyle;
  final String? summary;

  factory AvatarHatchInfluence.fromJson(Map<String, dynamic> json) {
    return AvatarHatchInfluence(
      creature: _optional(json['creature']),
      color: _optional(json['color']),
      playingStyle: _optional(json['playing_style']),
      summary: _optional(json['summary']),
    );
  }
}

class AvatarGrowthInfluence {
  const AvatarGrowthInfluence({
    required this.level,
    required this.pointsToNextLevel,
    this.days = 7,
    this.sources = const [],
  });

  final int level;
  final double pointsToNextLevel;

  /// The window the [sources] sum (7).
  final int days;

  /// `source` is a fixed key (for icons), `label` the words to show.
  final List<({String source, String label, double points})> sources;

  factory AvatarGrowthInfluence.fromJson(Map<String, dynamic> json) {
    return AvatarGrowthInfluence(
      level: (json['level'] as num?)?.toInt() ?? 1,
      pointsToNextLevel:
          (json['points_to_next_level'] as num?)?.toDouble() ?? 0,
      days: (json['days'] as num?)?.toInt() ?? 7,
      sources: [
        for (final row in _maps(json['sources']))
          (
            source: _text(row['source']),
            label: _text(row['label']).isEmpty
                ? _text(row['source'])
                : _text(row['label']),
            points: (row['points'] as num?)?.toDouble() ?? 0,
          ),
      ],
    );
  }
}

String _text(Object? value) => (value ?? '').toString().trim();

String? _optional(Object? value) {
  final v = _text(value);
  return v.isEmpty ? null : v;
}

Iterable<Map<String, dynamic>> _maps(Object? value) sync* {
  if (value is! List) {
    return;
  }
  for (final item in value) {
    if (item is Map) {
      yield item.cast<String, dynamic>();
    }
  }
}
