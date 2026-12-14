/// One row of the Home "Getting started" checklist (short first run only).
///
/// Persisted by name — append only, never rename. The sheet shows them in
/// [displayOrder].
enum GettingStartedItem {
  talkToNoa,
  hatchAvatar,

  /// Retired (no system NPCs on the map any more). Kept so saved ticks
  /// still parse; never shown.
  meetCharacter,
  battleFriend,
  makeMiniApp,

  /// Retired (Story Mode is gone). Kept so saved ticks still parse; never
  /// shown.
  startStory,
  exploreWorld,
  checkStats;

  /// Order in the sheet: map and stats sit with the other Home basics.
  static const List<GettingStartedItem> displayOrder = [
    talkToNoa,
    hatchAvatar,
    exploreWorld,
    checkStats,
    // meetCharacter: retired (no system NPCs on the map), never shown.
    battleFriend,
    makeMiniApp,
    // startStory: retired, never shown.
  ];

  static GettingStartedItem? fromName(String raw) {
    for (final item in values) {
      if (item.name == raw) {
        return item;
      }
    }
    return null;
  }

  String get title => switch (this) {
    GettingStartedItem.talkToNoa => 'Talk to Noa',
    GettingStartedItem.hatchAvatar => 'Hatch your avatar',
    GettingStartedItem.meetCharacter => 'Meet a character',
    GettingStartedItem.battleFriend => 'Battle a friend in trivia',
    GettingStartedItem.makeMiniApp => 'Make a mini app',
    GettingStartedItem.startStory => 'Start your story',
    GettingStartedItem.exploreWorld => 'Explore the world map',
    GettingStartedItem.checkStats => "See your avatar's stats",
  };

  /// One line under the title saying how to do it.
  String get hint => switch (this) {
    GettingStartedItem.talkToNoa => 'Tap 👋 below and say hi.',
    GettingStartedItem.hatchAvatar => 'Answer the questions and name it.',
    GettingStartedItem.meetCharacter =>
      'Characters appear near you on the map. Walk up and tap one.',
    GettingStartedItem.battleFriend =>
      'Tap 👥 People, add a friend, then challenge them.',
    GettingStartedItem.makeMiniApp =>
      'Tap here, give it a name and say what it does.',
    GettingStartedItem.startStory => 'Start a story together with Noa.',
    GettingStartedItem.exploreWorld =>
      'Pinch out on the map to see everyone. Pinch in to come back.',
    GettingStartedItem.checkStats => 'Tap your avatar for your stats.',
  };

  /// One-time tip the first time the user gets there on their own.
  String? get firstUseTip => switch (this) {
    GettingStartedItem.exploreWorld =>
      'This is the world map — friends and people far away show up here. '
          'Tap 👥 People to find friends, and pinch in to come back.',
    GettingStartedItem.checkStats => "Your avatar's stats grow as you play.",
    _ => null,
  };

  /// Section of the welcome screen this belongs to.
  String get pillar => switch (this) {
    GettingStartedItem.talkToNoa => 'ASK',
    GettingStartedItem.makeMiniApp => 'MAKE',
    _ => 'PLAY',
  };
}

class GettingStartedState {
  const GettingStartedState({
    this.eligible = false,
    this.dismissed = false,
    this.done = const {},
  });

  /// Short-first-run account past the closing map card.
  final bool eligible;

  /// "Hide" tapped in the sheet.
  final bool dismissed;
  final Set<GettingStartedItem> done;

  /// Only rows still in the sheet count (an old "Start your story" tick
  /// must not finish or block the list).
  int get doneCount =>
      done.where(GettingStartedItem.displayOrder.contains).length;
  int get total => GettingStartedItem.displayOrder.length;
  bool get allDone => doneCount >= total;

  /// The Home chip shows only while there is something left to do.
  bool get showOnHome => eligible && !dismissed && !allDone;
}
