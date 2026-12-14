import 'package:flutter/services.dart' show rootBundle;
import 'package:logging/logging.dart';
import 'package:maplibre/maplibre.dart';
import 'package:noa/core/constants/map_style_constants.dart';

final _log = Logger('WorldRegionLayer');

/// States and provinces as a patchwork of Noa blues on the zoomed-out map.
///
/// The open tiles carry borders as lines, not filled regions. Shapes come
/// from Natural Earth admin-1 (public domain), simplified and bundled; each
/// region has a colour index `c` (0–4) that differs from its neighbours. The fill sits under the water and
/// fades out by city zoom, where roads take over.
class WorldRegionLayer {
  static const String sourceId = 'noa-regions';
  static const String layerId = 'noa-regions-fill';

  /// First layer of the open style drawn above the land colour.
  static const String belowLayerId = 'park';

  static String? _geoJson;

  Future<void> attachStyle(StyleController style) async {
    try {
      final data = _geoJson ??= await rootBundle.loadString(
        MapStyleConstants.openRegionsAsset,
      );
      await style.sources.add(
        GeoJsonSource.data(id: sourceId, data: GeoJsonData.text(data)),
      );
      await style.layers.add(
        StyleLayer.fromJson(const {
          'id': layerId,
          'type': 'fill',
          'source': sourceId,
          'maxzoom': 9,
          'paint': {
            'fill-color': [
              'match',
              ['get', 'c'],
              0,
              '#7FAAE6',
              1,
              '#8DB4EB',
              2,
              '#9BBEF0',
              3,
              '#72A0E0',
              '#A8C7F3',
            ],
            'fill-opacity': [
              'interpolate',
              ['linear'],
              ['zoom'],
              6,
              1,
              9,
              0,
            ],
          },
        }),
        belowLayerId: belowLayerId,
      );
    } catch (e, st) {
      // Already on this style (style reused) or the asset is missing: the
      // map still works with the flat land colour.
      _log.fine('region layer not added', e, st);
    }
  }
}
