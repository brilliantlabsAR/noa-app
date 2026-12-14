import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

/// Which country each [cellDegrees] square (0.05°, about 5 km) of the
/// world belongs to (0 for sea), from Natural Earth's 1:50m countries (public domain), built by
/// `scripts/map/build_country_grid.py` into [assetPath]. The Global crowd
/// uses it to fill each country's land with its own people and to keep
/// avatars off the sea.
class MapCountryGrid {
  MapCountryGrid._(
    this._rowStart,
    this._runCol,
    this._runId,
    this.cols,
    this.rows,
    this.cellDegrees,
  );

  static final _log = Logger('MapCountryGrid');

  static const String assetPath = 'assets/map/noa_countries.bin';

  // The squares are kept as runs of one country along each row (a flat
  // 0.05° grid would take 26 MB): row r's runs are [_rowStart[r],
  // _rowStart[r + 1]), each starting at column [_runCol] with [_runId].
  final Uint32List _rowStart;
  final Uint16List _runCol;
  final Uint8List _runId;
  final int cols;
  final int rows;
  final double cellDegrees;

  static MapCountryGrid? _loaded;
  static Future<MapCountryGrid?>? _loading;

  /// The grid once [load] has finished, else null (callers then place
  /// avatars without it).
  static MapCountryGrid? get current => _loaded;

  /// Reads the grid once, decoding off the UI isolate. Null when the asset
  /// cannot be read; the map then works without it.
  static Future<MapCountryGrid?> load() {
    final done = _loaded;
    if (done != null) {
      return Future.value(done);
    }
    return _loading ??= () async {
      try {
        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final grid = await compute(decode, bytes);
        _loaded = grid;
        _log.info('country grid ready (${grid.cols}×${grid.rows})');
        return grid;
      } catch (e, st) {
        _log.warning('country grid not loaded', e, st);
        _loading = null;
        return null;
      }
    }();
  }

  /// Reads the file format written by `build_country_grid.py`.
  @visibleForTesting
  static MapCountryGrid decode(Uint8List bytes) {
    final view = ByteData.sublistView(bytes);
    if (bytes.length < 12 ||
        String.fromCharCodes(bytes.sublist(0, 4)) != 'NOAC' ||
        view.getUint8(4) != 1) {
      throw const FormatException('not a NOAC v1 country grid');
    }
    final cols = view.getUint16(5, Endian.little);
    final rows = view.getUint16(7, Endian.little);
    final cell = view.getUint16(9, Endian.little) / 1000;
    // A run of the file may go on into the next rows: split at each row's
    // end. At most one extra run per row.
    final fileRuns = (bytes.length - 12) ~/ 3;
    final runCol = Uint16List(fileRuns + rows);
    final runId = Uint8List(fileRuns + rows);
    final rowStart = Uint32List(rows + 1);
    var n = 0;
    var row = 0;
    var col = 0;
    for (var p = 12; p + 3 <= bytes.length; p += 3) {
      final id = view.getUint8(p);
      var left = view.getUint16(p + 1, Endian.little);
      while (left > 0) {
        if (row >= rows) {
          throw const FormatException('country grid runs past its end');
        }
        if (col == 0) {
          rowStart[row] = n;
        }
        final take = left < cols - col ? left : cols - col;
        runCol[n] = col;
        runId[n] = id;
        n++;
        col += take;
        left -= take;
        if (col == cols) {
          row++;
          col = 0;
        }
      }
    }
    if (row != rows || col != 0) {
      throw FormatException('country grid has $row of $rows rows');
    }
    rowStart[rows] = n;
    return MapCountryGrid._(
      rowStart,
      Uint16List.fromList(runCol.sublist(0, n)),
      Uint8List.fromList(runId.sublist(0, n)),
      cols,
      rows,
      cell,
    );
  }

  /// The country at a point: 0 for sea, else a number that is the same for
  /// every square of one country.
  int countryAt(double lat, double lng) {
    final row = ((90 - lat) / cellDegrees).floor().clamp(0, rows - 1);
    var lng0 = (lng + 180) % 360;
    if (lng0 < 0) {
      lng0 += 360;
    }
    final col = (lng0 / cellDegrees).floor().clamp(0, cols - 1);
    // The last run of the row starting at or before [col].
    var lo = _rowStart[row];
    var hi = _rowStart[row + 1] - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_runCol[mid] <= col) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return _runId[lo];
  }

  bool isLand(double lat, double lng) => countryAt(lat, lng) != 0;
}
