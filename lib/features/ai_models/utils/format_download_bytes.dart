/// Formats byte counts for download disclosure UI.
String formatDownloadBytes(int bytes) {
  if (bytes <= 0) {
    return '—';
  }
  if (bytes >= 1 << 30) {
    final gb = bytes / (1 << 30);
    return '${gb.toStringAsFixed(gb >= 10 ? 0 : 1)} GB';
  }
  if (bytes >= 1 << 20) {
    final mb = bytes / (1 << 20);
    return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  }
  if (bytes >= 1 << 10) {
    final kb = bytes / (1 << 10);
    return '${kb.toStringAsFixed(0)} KB';
  }
  return '$bytes B';
}

/// "420 MB of 1.2 GB (35%)"
String formatDownloadProgressLine({
  required int downloadedBytes,
  required int totalBytes,
  required int percent,
}) {
  if (totalBytes > 0) {
    return '${formatDownloadBytes(downloadedBytes)} of ${formatDownloadBytes(totalBytes)} ($percent%)';
  }
  return '$percent% complete';
}
