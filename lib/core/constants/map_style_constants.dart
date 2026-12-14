/// MapLibre style for the world/home map: Noa's bundled open style on the
/// public OpenFreeMap tile server (tiles.openfreemap.org, no account or key).
/// To use your own OpenMapTiles server, change the two URLs in
/// [openStyleAsset].
abstract final class MapStyleConstants {
  MapStyleConstants._();

  /// Bundled style: OpenMapTiles vector tiles from OpenFreeMap in Noa's
  /// blues, no labels.
  static const String openStyleAsset = 'assets/map/noa_open_style.json';

  /// States and provinces (Natural Earth admin-1, public domain) for the
  /// zoomed-out patchwork on [openStyleAsset].
  static const String openRegionsAsset = 'assets/map/noa_regions.geojson';

  /// Font for the map's own text (a selected pin's name). The tile server's
  /// glyphs have no "Open Sans", MapLibre's default.
  static const List<String> labelFont = ['Noto Sans Regular'];

  /// Full MapLibre style loaded by [MapLibreMap].
  static const String styleUrl = openStyleAsset;

  /// The style's sea, lake and river fill layer ([openStyleAsset]): the
  /// Global crowd keeps faces off it when zoomed in.
  static const String waterLayerId = 'water';

  /// Credit shown on the map, as the OpenStreetMap and OpenMapTiles licences
  /// ask. Same words as the style's source attribution.
  static const String creditText =
      '© OpenStreetMap contributors © OpenMapTiles';

  /// One-line form of [creditText] for the chip on the map. "© OpenStreetMap"
  /// is an accepted form in OSM's attribution guidelines.
  static const String creditShortText = '© OpenStreetMap © OpenMapTiles';

  /// Where the credit links: OpenStreetMap's licence page.
  static const String creditUrl = 'https://www.openstreetmap.org/copyright';
}
