# Map system: Local, City and Global

How the Home map works today: what each level shows, where the data comes
from, how avatars are placed and drawn, and why. For MapLibre setup and
styles in general see `MapLibre.md`.

## 1. One map, two rungs

There is one MapLibre map (`lib/features/world/ui/pages/world_page.dart`) with two
zoom rungs (`MapZoomLevel`):

| Rung | Camera | What you see |
|---|---|---|
| **Local** | ~160 m across the short side, pitched 60°, turns with the compass | You, nearby people and NPCs, street level |
| **Global** | Zoom 3.0, flat, north up | Everyone in the world as a crowd of avatars |

**City level** is not a third rung: it is Global zoomed in (zoom ~6.5–10).
You get there by tapping a "more" marker (`MapMoreBadge.moreLabel`, no count; the camera flies to that city), tapping a
face (the camera centres on it), or pinching within Global. A tap on the
empty map while zoomed in flies back out to the world view
(`_backToWorldView` → `_settleGlobalInPlace`). Pinching across the rung line
switches between Local and Global.

Key numbers: `lib/core/constants/map_viewport_constants.dart`
(`worldZoom = 3.0`, `localViewportMeters = 160`, `localPitch = 60`).

## 2. Where the people come from

**Presence (who is on the map)**

- The app sends `update.users.list` over the WebSocket with `map: local` or
  `map: global` and the viewport. If the socket can't send right now, the
  same request goes over HTTP at once (`MapRealtimeTransport`,
  `RealtimeConnectionService.sendJsonNow`).
- Global asks for a box of ±4500 km round the camera centre
  (`worldPresenceHalfSpanMeters`); Local asks for ±300 m
  (`localNpcPresenceHalfSpanMeters`).
- The server answers with:
  - **Global:** people grouped in 5° cells ("piles"): a few faces per pile
    plus a count of everyone in the cell. Posters come first, then friends.
  - **Local:** NPC placements and nearby people.
- Friends get their exact location; the server snaps everyone else to a
  coarse grid, which is why a city's crowd arrives as a loose grid of points.
- Requests are debounced (350 ms) and repeated Global asks for the same
  place within 25 s are skipped.

**Posts** (`lib/features/posts/`)

- `GET /api/posts/grid/?south&west&north&east&grid=` once the camera rests
  (450 ms debounce), with a grid size picked from the view height; very
  small views use `GET /api/posts/`.
- Live events: `post_new` (friends, and anyone posting inside the map area
  that is open), `post_reply` (thread only), `post_expired`. The open area is
  kept registered on the server by `MapViewKeepalive` (`map.view.keepalive`,
  `map.view.closed`); details in [MAP_SOCIAL_POSTS.md](MAP_SOCIAL_POSTS.md).

## 3. How pins are drawn

All avatars are native MapLibre symbol layers fed with GeoJSON, owned by
`WorldNativeMarkerController` (`lib/features/world/services/`):

- **Sources:** solo pins (you, pinned players, Local people and NPCs),
  cluster pins (Global crowd faces and "more" markers), post bubbles
  (`WorldPostBubbleLayer`).
- **Pictures** are style images added with `addImage`. The Android map
  plugin decodes every PNG scaled by the screen density, so a 240 px image
  becomes an 840 px bitmap (~2.8 MB). So:
  - normal pins use 240 px images (`iconDecodeMaxPx`), needed for the big
    Local "me";
  - Global crowd faces use their 128 px picture as is (`crowdFaceImagePx`,
    ~0.8 MB each); each symbol carries its picture size (`imagePx`) so the
    loader image drawn in its place keeps the same size on screen.
  - Up to 160 avatar images stay on the map style (`maxStyleAvatarImages`);
    pictures in use are never removed.
- **Caches:** `NoaAvatarCache` (memory capped by bytes, and the downscaled
  map faces saved on disk), `WorldMarkerIconCache` (style images, failed
  pictures retried after 20 s, at most 3 rounds), `ProfileDetailCache`
  (profile card read kept 30 s, cleared on logout and after a wave), map
  tiles 160 MB on disk.

**No-flicker rules** (each fixed a flicker seen on device):

- `_setSource` never sends the same GeoJSON twice; every send restarts
  MapLibre's fade.
- A picture is added to the style once, even when several syncs overlap
  (`_iconAdds`).
- A Global crowd face is published only once its picture is on the style
  (or failed), never as a loader that then swaps; a face already drawn stays
  while its picture is retried.
- During our own camera flights the crowd keeps its layout (`_cameraFlights`
  counter, `_syncZoomFor`), so nothing moves under the moving camera.

## 4. Local level

- Camera follows you, pitched 60° and turned by the compass; pins far ahead
  are drawn smaller (`WorldMarkerMetrics.perspectiveScale`).
- **Your avatar** is the big pin in the middle (240 px image at icon size 1).
- **People and NPCs right round you** (closer than 130 px on screen) would be
  drawn over you, so they stand on a circle of 6 places round you instead,
  each in the free place nearest their real direction, kept until they leave
  or clearly cross to the other side (`LocalPeerSlots`). More than 6: the
  rest go into a "more" marker that opens the list of everyone round you, NPCs
  included.
- **Piles further away** (several on nearly the same spot) are fanned out
  side by side (`LocalStackFan`, up to 4, 58 px apart).
- NPC challenge invites show a "!" badge on the NPC.
- Only the drawing moves; cards, distances and "See on map" use real
  positions.

## 5. Global level: the crowd

Goal: a lively world map where every avatar stands on its own country, near
its real place, never overlapping, and nobody stands in the sea.

Code: `lib/features/world/utils/map_crowd_layout.dart` (entry point
`MapCrowdLayout.place`), `map_crowd_spiral.dart` (placement),
`map_crowd_blocks.dart` (blocks, land and water checks),
`map_crowd_placement.dart` (result types), and
`world_native_geojson.dart` (`buildCrowdSpecs`, `buildCrowdMoreSpecs`).

**Blocks.** The world is cut into 10° squares. A block is one country's land
inside one square, so a big country has several blocks and a tiny country is
one small block. Each block picks the biggest face size at which everyone in
it fits: 44, 38, 32 or 28 px (`crowdBlockFacePx`).

**Who goes first.** Smallest blocks choose spots first, so a tiny country
(Singapore, Bahrain, Qatar) is never crowded out by a big neighbour. Inside
a block, posters come first, then friends, then everyone else; among those,
people who already had a spot keep it before newcomers.

**Placing a face.**

1. **People at sea** (outside any country) move to the nearest land within
   3° (`MapCrowdBlocks.nearestLand`). Further out (a ship) they stay put.
2. **Tighter crowds:** people within 2.5 face widths of each other (chained,
   so a city is one group) are drawn halfway toward their group's middle,
   at most 1.5 face widths (`_gather`). Each face stays on its person's side
   of the city.
3. **Spiral:** the face stands on that point if it is free, else on the
   nearest free spot of a sunflower spiral round it (spots 0.3 of a face
   apart, up to 420 px away). A spot must be on the person's own country and
   2 px clear of every other face on the map (`_Occupancy`, wraps across the
   date line), and clear of your pin and its name.
4. **Tiny country:** if nobody in it finds a spot, its first person still
   stands on their point or within about one face of it, so a country with
   people is never empty.
5. **Full block:** whoever is left goes into one "more" marker in a spot of its
   own (it may stand off land: it is not a person). On the map it shows a
   thin "⋯" ("show more") with no number. The server's
   uncounted people add to the same "more" marker. Tapping it flies to that city.
6. **Paint cap:** at most 200 faces are drawn; anyone past it is counted in
   their block's "more" marker.

**Drawn as offsets.** Each face's GeoJSON point is its person's real point,
and the face is drawn its step aside as a screen offset (`icon-offset`).
Zooming keeps faces beside their people instead of sliding. MapLibre stores
icon corners as 16-bit numbers of 1/32 px of the image, so a step too long
(`offsetFits`) is drawn at its spot with no offset instead, or the face
would stretch across the map.

**When it is laid out again.**

- The layout zoom is rounded down to half steps (`layoutZoom`).
- Zooming in, the crowd keeps its layout until the camera rests, then lays
  out once for the new step. Zooming out, it follows at each half step so
  faces never pile up.
- A block whose people did not change is reused as is, unless one of its
  faces or its "more" now collides with another block's, or stands on drawn
  water (city level).
- Speed (Mac test runs; a phone is slower): nothing changed under 1 ms; a
  world of 150 people 1–9 ms; one very busy 10° block up to ~40 ms, once per
  half step.

## 6. City level (Global zoomed in)

- **"more" tap:** flies to the middle of that block's people at a zoom that
  fits them all, from 6.5 (people spread over a country) to 10 (all in one
  city) (`MapCrowdPlacement.cityView`). There the crowd has room for
  everyone who was in the "more" marker.
- **Face tap:** opens the profile card and centres the camera on the face as
  drawn, keeping the zoom.
- **Empty-map tap:** flies back out to the world view over the same place.
- **Panning** keeps the zoom you are at (`_panZoom`); it used to snap back to
  the world view.
- **Water:** from zoom 6 the country grid's 5 km squares are too coarse for
  a coast, so a face's spot must also not be on water as the map draws it
  (the style's `water` layer, queried with `featuresAtPoint`;
  `WorldNativeMarkerCrowd.drawnWater`). Answers are cached per 4 px.
  Off-screen spots can't be checked, so each time the camera rests zoomed in
  the crowd is checked again (`recheckDrawnWater`) and any face now on water
  is moved.

## 7. Post bubbles

- On Global a bubble sits over its author's face as drawn
  (`crowdHeadOf` → `PostMapBubble.at` / `shiftByPostId`), including the
  bigger selected face and your own pin.
- Bubbles follow faces as soon as new pins are published
  (`onFacesPublished`), not after every picture has loaded.
- When the author has no face drawn (inside a "more" marker, not sent by the server,
  moved since posting), the bubble sits at the post's saved place.

## 8. The country grid

**`assets/map/noa_countries.bin`** says which country each 0.05° square
(~5 km) of the world belongs to (0 = sea). 7200 × 3600 squares, stored as
runs of one country per row: 316 KB on disk, ~330 KB in memory, ~30 ns per
lookup. Loaded once in the background (`MapCountryGrid.load`); until then
the crowd is laid out without it, then again.

**`scripts/map/build_country_grid.py`** builds it from Natural Earth 1:50m
Admin 0 Countries (GeoJSON). A square belongs to a country when its centre
is inside the country's outline, or a coastline point falls in it (keeps
tiny islands). No sea margin is added. Runs in ~1 s:

```bash
python3 -I scripts/map/build_country_grid.py <ne_50m_admin_0_countries.geojson> assets/map/noa_countries.bin
```

**Licence:** Natural Earth is public domain: free for any use, no credit
needed. The visible tiles are OpenStreetMap data (ODbL); the app shows
"© OpenStreetMap © OpenMapTiles". Natural Earth draws disputed areas by who
controls them in practice; the grid only decides which country's crowd a
face joins and is never shown.

## 9. Key files

| Area | File |
|---|---|
| Page, camera, taps, rungs | `lib/features/world/ui/pages/world_page.dart` |
| Pins, sources, pictures, sync | `lib/features/world/services/world_native_marker_controller.dart` |
| Crowd reads for the page (bubbles, taps, water) | `lib/features/world/services/world_native_marker_crowd.dart` |
| Crowd layout | `lib/features/world/utils/map_crowd_layout.dart`, `map_crowd_spiral.dart`, `map_crowd_blocks.dart`, `map_crowd_placement.dart` |
| GeoJSON specs | `lib/features/world/utils/world_native_geojson.dart` |
| Local placement | `lib/features/world/utils/local_peer_slots.dart`, `local_stack_fan.dart` |
| Country grid | `lib/features/world/services/map_country_grid.dart`, `assets/map/noa_countries.bin`, `scripts/map/build_country_grid.py` |
| Pictures and caches | `lib/features/world/services/world_marker_icon_cache.dart`, `lib/widgets/noa_avatar_cache.dart`, `lib/features/world/services/profile_detail_cache.dart` |
| Post bubbles | `lib/features/world/services/world_post_bubble_layer.dart`, `lib/features/posts/providers/post_map_bubbles_provider.dart` |
| Constants | `lib/core/constants/map_viewport_constants.dart`, `lib/core/constants/map_style_constants.dart`, `lib/features/world/constants/map_cluster_constants.dart`, `map_native_layer_constants.dart` |

Tests: `test/features/world/map_crowd_layout_test.dart`,
`world_native_geojson_crowd_test.dart`, `map_country_grid_test.dart`,
`world_marker_icon_cache_test.dart`, `profile_detail_cache_test.dart`,
`test/widgets/noa_avatar_cache_test.dart`.

## 10. Known limits

- A city split by a 10° line is gathered as two halves.
- Drawn-water checks need the map tiles loaded; right after a fly a face
  may sit on water until the camera rests and the check runs again.
- The Great Lakes count as US/Canada land in the country grid, so a face can
  stand on a lake shore at the world view.
- `world_page.dart` and `world_native_marker_controller.dart` are well past
  ~300 lines and should be split.
- Panning on Global writes the camera twice per frame (centre, then zoom for
  iOS); the zoom write could be iOS-only.
