import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/features/programs/simple/utils/save_file_name.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Shares bytes via the system share sheet (same path as View Media → Save to phone).
///
/// On iOS/Android the user picks destination (Files, Drive, Photos, etc.) and
/// can rename before saving. Writes a temp file first — never app-sandbox-only.
abstract final class ShareBytesToPhone {
  /// Writes [bytes] to a temp file named [fileName], then opens the share sheet.
  static Future<ShareResult> share({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
    String? text,
    Rect? sharePositionOrigin,
  }) async {
    final safeName = SaveFileName.sanitize(fileName);
    final tempDir = await getTemporaryDirectory();
    final path = '${tempDir.path}/$safeName';
    await File(path).writeAsBytes(bytes, flush: true);

    final origin = sharePositionOrigin ?? _fallbackShareOrigin();

    return SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: mimeType, name: safeName)],
        text: text,
        sharePositionOrigin: origin,
      ),
    );
  }

  /// Saves a run output (photo, audio and/or text) via the share sheet.
  ///
  /// Photo → `.png`, audio → `.wav`; text rides along as share text, or is
  /// saved as `.txt` when it is the only output. Returns false when there is
  /// nothing to save. Used by View Media and the run popup.
  static Future<bool> shareMedia({
    Uint8List? imageBytes,
    Uint8List? audioBytes,
    String? text,
    Rect? sharePositionOrigin,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final files = <XFile>[];

    if (imageBytes != null && imageBytes.isNotEmpty) {
      final path = '${tempDir.path}/noa_media_$stamp.png';
      await File(path).writeAsBytes(imageBytes);
      files.add(
        XFile(path, mimeType: 'image/png', name: 'noa_image_$stamp.png'),
      );
    }
    if (audioBytes != null && audioBytes.isNotEmpty) {
      final path = '${tempDir.path}/noa_media_$stamp.wav';
      await File(path).writeAsBytes(audioBytes);
      files.add(
        XFile(path, mimeType: 'audio/wav', name: 'noa_audio_$stamp.wav'),
      );
    }

    final trimmed = text?.trim();
    final hasText = trimmed != null && trimmed.isNotEmpty;
    final origin = sharePositionOrigin ?? _fallbackShareOrigin();

    if (files.isNotEmpty) {
      await SharePlus.instance.share(
        ShareParams(
          files: files,
          text: hasText ? trimmed : null,
          sharePositionOrigin: origin,
        ),
      );
      return true;
    }
    if (!hasText) {
      return false;
    }
    final path = '${tempDir.path}/noa_media_$stamp.txt';
    await File(path).writeAsString(trimmed);
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(path, mimeType: 'text/plain', name: 'noa_text_$stamp.txt'),
        ],
        sharePositionOrigin: origin,
      ),
    );
    return true;
  }

  /// iPad share sheet requires a non-zero popover origin.
  static Rect _fallbackShareOrigin() {
    final ctx = app_router.RouterConfig.rootNavigatorKey.currentContext;
    if (ctx != null) {
      final box = ctx.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        return box.localToGlobal(Offset.zero) & box.size;
      }
      final size = MediaQuery.maybeSizeOf(ctx);
      if (size != null && size.width > 0 && size.height > 0) {
        return Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 2),
          width: 1,
          height: 1,
        );
      }
    }
    return const Rect.fromLTWH(0, 0, 1, 1);
  }
}
