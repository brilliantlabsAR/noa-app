/// Leading Google plus code, e.g. `G63G+MMM` or `7JWVG63G+MM`.
final RegExp _plusCode = RegExp(
  r'^[23456789CFGHJMPQRVWX]{2,8}\+[23456789CFGHJMPQRVWX]*[\s,]*',
  caseSensitive: false,
);

/// Short place line for an NPC card from the backend's `poi_name`.
///
/// Drops a leading plus code and keeps the first two comma parts:
/// `G63G+MMM, Sainik Farm, New Delhi, Delhi 110062, India` →
/// `Sainik Farm, New Delhi`. Returns null when nothing is left, so the
/// card hides the line instead of showing coordinates.
String? npcPlaceLabel(String? poiName) {
  final raw = poiName?.trim() ?? '';
  if (raw.isEmpty) {
    return null;
  }
  final parts = raw
      .replaceFirst(_plusCode, '')
      .split(',')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .take(2)
      .toList();
  if (parts.isEmpty) {
    return null;
  }
  return parts.join(', ');
}
