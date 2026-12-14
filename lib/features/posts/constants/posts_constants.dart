/// Posts & Chat numbers, in one place. The server's own limits arrive in
/// `GET /api/posts/me/`; these are the fallbacks until it answers, and the
/// app-side timings.
abstract final class PostsConstants {
  PostsConstants._();

  // ── Server limits (noaapi defaults; `/posts/me/` wins) ─────────────────

  /// Characters in a post or a reply.
  static const int postMaxChars = 500;

  /// Characters in a DM.
  static const int dmMaxChars = 1000;

  /// A post lives this long after its last reply.
  static const Duration postTtl = Duration(hours: 24);

  // ── Map ───────────────────────────────────────────────────────────────

  /// The server's smallest grid step (degrees, ~1 km): a Local-sized area,
  /// loaded as a post list so each post gets its own bubble.
  static const double localGridStep = 0.01;

  /// Areas up to this span (degrees, ~5 km) list every post with its own
  /// bubble; wider ones use the server's grid.
  static const double listModeMaxSpan = 0.05;

  /// The same area is not asked again sooner than this (the camera rests
  /// often while following the player).
  static const Duration sameAreaFresh = Duration(minutes: 1);

  /// A Local list area is asked this much bigger than the screen on every
  /// side, as a share of the screen's longer side. Compass turns (up to
  /// about 35 degrees) and GPS drift then stay inside what was loaded and
  /// do not refetch; a real pan or zoom still leaves it.
  static const double localAreaPadFraction = 0.25;

  /// Server grid steps (degrees) by the area's height in degrees: the
  /// first step whose span the area exceeds; [localGridStep] below them
  /// all. Bigger cells when zoomed out keep Global one bubble per area.
  static const List<({double overSpan, double step})> gridSteps = [
    (overSpan: 60, step: 10),
    (overSpan: 25, step: 5),
    (overSpan: 8, step: 2),
    (overSpan: 3, step: 1),
    (overSpan: 0.8, step: 0.25),
    (overSpan: 0.15, step: 0.05),
  ];

  /// Posts the server sends per grid cell (the newest).
  static const int cellMaxPosts = 5;

  /// Bubble collision order: mine, friends, everyone; newer first within.
  /// Ages are capped so the groups never mix.
  static const int bubbleAgeCapMinutes = 9999;

  /// The ring is redrawn in this many steps over a post's life.
  static const int bubbleRingSteps = 12;

  /// Rings shrink and ended posts drop off on this tick.
  static const Duration bubbleClock = Duration(minutes: 1);

  // ── Halo ──────────────────────────────────────────────────────────────

  /// Longest text paged on Halo (a 1000-character DM would page for
  /// minutes).
  static const int haloMaxChars = 280;

  /// Lines per Halo page (fewer than the glass fits, to read at a glance).
  static const int haloLinesPerPage = 4;

  /// Cards waiting for the glass; older ones drop first.
  static const int haloQueueMax = 5;

  /// A page stays this long: [haloDwellBase] + [haloDwellPerChar] × length,
  /// between [haloDwellMin] and [haloDwellMax].
  static const Duration haloDwellBase = Duration(milliseconds: 1500);
  static const Duration haloDwellPerChar = Duration(milliseconds: 60);
  static const Duration haloDwellMin = Duration(seconds: 3);
  static const Duration haloDwellMax = Duration(seconds: 7);

  /// Status text reverts after 3 s on the glass; a longer page is re-sent
  /// just before.
  static const Duration haloRefresh = Duration(milliseconds: 2500);

  /// Characters of a chat's last message in the chats list.
  static const int chatPreviewChars = 80;

  /// Lines of a post in a list (Latest posts, an area's posts) before "…";
  /// opening it shows the whole post.
  static const int listPostLines = 4;

  /// Back in the app: chats (and the unread dot) are asked again when the
  /// last load is older than this. Messages missed while the socket was
  /// down show up without opening Chats.
  static const Duration chatsResumeRefresh = Duration(seconds: 30);

  /// Wrapped lines considered before paging (well past [haloMaxChars]).
  static const int haloWrapMaxLines = 200;

  // ── Developer demo ────────────────────────────────────────────────────

  /// Replies / messages per page in the demo (the server's page size).
  static const int demoPageSize = 10;
}
