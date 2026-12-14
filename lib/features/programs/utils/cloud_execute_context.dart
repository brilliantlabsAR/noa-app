/// Keys and merge helper for cloud node-execute `context`.
///
/// noaapi reads [tzOffsetMin] from the execute request context (not node
/// config). Older builds omit it and the server falls back to UTC.
abstract final class CloudExecuteContext {
  CloudExecuteContext._();

  static const String tzOffsetMin = 'tzOffsetMin';
  static const String lat = 'lat';
  static const String lon = 'lon';
  static const String place = 'place';

  /// Copies [context] and adds timezone (always) plus optional geo.
  ///
  /// [lat]/[lon] are omitted unless both are present. [place] is omitted when
  /// null or blank.
  static Map<String, dynamic> withUserTz(
    Map<String, dynamic> context, {
    required int tzOffsetMin,
    double? lat,
    double? lon,
    String? place,
  }) {
    final merged = Map<String, dynamic>.from(context);
    merged[CloudExecuteContext.tzOffsetMin] = tzOffsetMin;
    if (lat != null && lon != null) {
      merged[CloudExecuteContext.lat] = lat;
      merged[CloudExecuteContext.lon] = lon;
    }
    final trimmedPlace = place?.trim() ?? '';
    if (trimmedPlace.isNotEmpty) {
      merged[CloudExecuteContext.place] = trimmedPlace;
    }
    return merged;
  }
}
