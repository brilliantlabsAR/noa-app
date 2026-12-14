/// One daily world chapter (`world_chapter` push data, or `chapter` from
/// `GET /api/game/world/chapters/latest/`): the same for every player on
/// the new app, written from the last day's events, read aloud.
class WorldChapter {
  const WorldChapter({
    required this.chapterId,
    required this.title,
    required this.text,
    this.number,
    this.date,
    this.imageUrl,
    this.teaserGoal,
    this.teaserRewardFirst = false,
  });

  final String chapterId;
  final String title;

  /// 80–110 words, written to be read aloud.
  final String text;
  final int? number;

  /// `YYYY-MM-DD`.
  final String? date;

  /// Signed for about an hour: re-read the route rather than keep the push's.
  final String? imageUrl;

  /// Today's ask from the chapter's closing teaser (`teaser.goal`):
  /// `shadow_freed`, `advice_given` or `connection`. The routes only; the
  /// push has none. What came of yesterday's is told in [text].
  final String? teaserGoal;

  /// The first player to do it is named in the next chapter.
  final bool teaserRewardFirst;

  static WorldChapter? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final id = _str(json['chapter_id']) ?? _str(json['id']);
    final title = _str(json['title']);
    final text = _str(json['text']);
    if (id == null || title == null || text == null) {
      return null;
    }
    final rawNumber = json['number'];
    final teaser = json['teaser'];
    return WorldChapter(
      chapterId: id,
      title: title,
      text: text,
      number: rawNumber is num
          ? rawNumber.toInt()
          : int.tryParse(rawNumber?.toString() ?? ''),
      date: _str(json['date']),
      imageUrl: _str(json['image_url']),
      teaserGoal: teaser is Map ? _str(teaser['goal']) : null,
      teaserRewardFirst: teaser is Map && teaser['reward_first'] == true,
    );
  }
}

String? _str(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
