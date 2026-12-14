import 'package:flutter/painting.dart';
import 'package:logging/logging.dart';
import 'package:noa/widgets/noa_avatar_cache.dart';
import 'package:noa/widgets/remote_network_image.dart';

final _log = Logger('SessionImageCache');

/// Clears in-process + disk image caches used for avatars / remote art.
///
/// Call on logout and account switch so User B never sees User A's bitmaps.
Future<void> clearSessionImageCaches() async {
  RemoteNetworkImage.clearCache();
  await NoaAvatarCache.clear();
  try {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  } catch (e) {
    _log.fine('Flutter ImageCache clear failed: $e');
  }
}
