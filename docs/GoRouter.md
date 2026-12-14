# GoRouter and swipe navigation

Goal
- Deep-linkable **two-tab** app: Home (`/avatar`) and MiniApps (`/tools`).
- Horizontal swipe between tabs; URL reflects the active tab.
- Home embeds the map with **Local ↔ Global** pinch zoom (not a third Worlds tab).

Files
- Routes: `lib/core/router/router_config.dart`. Path constants:
  `lib/core/router/route_constants.dart`.
- Tabs: `lib/features/navigation/ui/pages/swipe_tabs_page.dart`.

Key Concepts
- `ShellRoute` (`NavigationShell`) → one `/:tab(tools|avatar|home)` route →
  `SwipeTabsPage`, a `PageView` (Home | MiniApps).
- Sync PageView settle ↔ `context.go` for `/avatar` and `/tools`.
- Legacy `/world` and `/home` redirect to `/avatar`.
- Settings / notifications / Attributes / combat overlays sit on the shell above the map.

URL Structure
- `/avatar` — Home (map Local/Global, bubble, overlays)
- `/tools` — MiniApps (Library / Store)
- `/world`, `/home` — redirects → `/avatar`
- `/splash`, `/welcome`, `/login`, `/cloud-ai-consent` — before the shell
- `/plans` — plans page, full screen above the shell
- `/tools/programs/:programId` — program editor, full screen above the shell

Deep Linking
- `/tools/store/:programId` and `/store/:programId` redirect to `/tools` and
  open that Store listing there. A bare `/store` lands on `/avatar`.
- `?overlay=settings` on a tab path opens the settings overlay after landing.

State & History
- PageView + AutomaticKeepAlive keeps Home map and MiniApps warm while switching.
- Settings is an in-shell overlay, not a tab.

Notes
- No bottom navigation bar; header brand (NOA) toggles settings on Home.
- Encounter / Genesis force return to Home when active off-tab.
