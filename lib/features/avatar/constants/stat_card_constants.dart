/// User-facing string constants for [PlayerStatCardOverlay] and related widgets.
///
/// Kept separate so copy changes never require touching layout code.
class StatCardConstants {
  StatCardConstants._();

  // ── Level ───────────────────────────────────────────────────────────────────

  /// Level string template shown in the stats box header. Replace %1 with the
  /// zero-padded level number (e.g. '01', '12').
  static const String levelTemplate = 'Lv. %1';

  /// Max-level footer copy.
  static const String maxLevelReached = 'Max level reached';

  /// Short max-level label in the hero ratio.
  static const String maxLevelShort = 'MAX';

  /// Segment count for the Growth bar.
  static const int growthBarSegmentCount = 10;

  /// Ideal segment width (shrinks on narrow layouts).
  static const double growthBarSegmentWidth = 15;

  /// Growth bar segment height.
  static const double growthBarSegmentHeight = 10;

  /// Gap between Growth bar segments.
  static const double growthBarSegmentGap = 2;

  // ── Stat row labels (Growth HUD) ────────────────────────────────────────────

  static const String statGrowth = 'Growth';

  // ── Attributes (text from /users/me) ────────────────────────────────────────

  /// Section heading for profile `character_bio`.
  static const String characterBioHeading = 'Character';

  // ── My NPCs (player-created, `player-npc/mine`) ─────────────────────────────

  /// Section heading for the player's created NPCs grid.
  static const String myNpcsHeading = 'My NPCs';

  /// A friend's card: the NPCs that friend created.
  static const String friendNpcsHeading = 'NPCs';

  /// Empty collection copy — how the first one comes (a freed shadow).
  static const String myNpcsEmpty =
      'No NPCs yet. Answer a shadow when one appears to set it free.';

  /// Generic load failure for the My NPCs collection.
  static const String myNpcsLoadFailed = 'Could not load your NPCs';

  /// Retry button label.
  static const String myNpcsRetry = 'Retry';

  /// Owner Delete on the My NPC card (`DELETE /api/game/player-npc/<id>/`).
  /// Off hides the whole ⋯ menu, for a backend without the endpoint.
  static const bool myNpcDeleteEnabled = true;

  static const String myNpcDeleteMenu = 'Delete';
  static const String myNpcDeleteTitle = 'Delete NPC?';
  static const String myNpcDeleteCancel = 'Cancel';
  static const String myNpcDeleteConfirm = 'Delete';
  static const String myNpcDeleted = 'NPC deleted';
  static const String myNpcDeleteFailed =
      'Could not delete this NPC. Try again.';

  static String myNpcDeleteBody(String name) =>
      '$name will be removed from the map for everyone. This cannot be undone.';

  // ── What shapes your avatar (`avatar/influences`) ───────────────────────────

  static const String influencesHeading = 'What shapes your avatar';

  /// A day with no new data: the look was kept.
  static const String influencesDayKept =
      'Nothing new that day, your look stayed the same';

  /// Tab labels (short: four share one pill row on a small phone).
  static const String influencesDailyTab = 'Daily';
  static const String influencesEvolutionsTab = 'Evolve';
  static const String influencesHatchTab = 'Hatch';
  static const String influencesGrowthTab = 'Growth';

  static String influencesYourAnswers(int count) =>
      count == 1 ? 'Your answer ▾' : 'Your $count answers ▾';
}
