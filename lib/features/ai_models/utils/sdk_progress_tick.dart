abstract final class SdkProgressTick {
  SdkProgressTick._();

  static bool hasBytes(int? downloadedBytes, int? totalBytes) {
    return downloadedBytes != null || totalBytes != null;
  }

  static bool shouldPublish({
    required double progress,
    required int lastKnownPct,
    int? downloadedBytes,
    int? priorDownloadedBytes,
  }) {
    if (progress >= 1.0) {
      return true;
    }
    final pct = (progress * 100).toInt();
    if (pct - lastKnownPct >= 1) {
      return true;
    }
    return downloadedBytes != null && downloadedBytes != priorDownloadedBytes;
  }
}
