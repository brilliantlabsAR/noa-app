/// User-facing copy for pre-login / login model download (Apple §4.2.3(ii)).
abstract final class VasModelDownloadCopy {
  VasModelDownloadCopy._();

  static const String title = 'Set Up On-Device AI';

  static const String subtitle =
      'Download voice and vision models once for hands-free use with Halo '
      'or your phone\'s built-in microphone. '
      'For these features, audio and images are processed on your device '
      'and are not sent to the cloud.';

  static const String wifiRecommendation =
      'A Wi-Fi connection is recommended. If Wi-Fi is unavailable, downloads may use cellular data and may take several minutes.';

  static const String signInFooter =
      'You can sign in while the download continues. '
      'For best results, keep NOA open.';

  static const String sizeEstimating = 'Estimating download size…';

  static const String sizeTypicalFallback = 'Usually about 1–2 GB';

  static const String downloadSizePrefix = 'Download size:';

  static const String downloadedPrefix = 'Downloaded:';

  static const String downloadButton = 'Download';

  static const String skipButton = 'Skip';

  static const String hideButton = 'Hide';

  static const String skipForNowButton = 'Skip for now';

  static String downloadingPercent(int percent) => 'Downloading ($percent%)';
}
