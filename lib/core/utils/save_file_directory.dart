import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Resolves save_file [directory] config to a writable folder per platform.
abstract final class SaveFileDirectory {
  /// Safe default for new save_file nodes (Documents works on all platforms).
  static const String defaultChoice = 'documents';

  /// Normalizes mini-app / editor directory strings.
  static String normalizeChoice(String? raw) {
    final trimmed = (raw ?? defaultChoice).trim().toLowerCase();
    if (trimmed.isEmpty) {
      return defaultChoice;
    }
    const allowed = {'documents', 'downloads', 'temp'};
    if (allowed.contains(trimmed)) {
      return trimmed;
    }
    return defaultChoice;
  }

  /// Returns an existing (or newly created) directory for [choice].
  static Future<Directory> resolve(String? choice) async {
    final normalized = normalizeChoice(choice);
    final dir = await _directoryForChoice(normalized);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<Directory> _directoryForChoice(String choice) async {
    switch (choice) {
      case 'temp':
        return getTemporaryDirectory();
      case 'downloads':
        return _resolveDownloads();
      case 'documents':
      default:
        return getApplicationDocumentsDirectory();
    }
  }

  /// Android → public Download when available; iOS/macOS → app Documents/Downloads.
  static Future<Directory> _resolveDownloads() async {
    if (Platform.isAndroid) {
      final publicDownload = Directory('/storage/emulated/0/Download');
      if (publicDownload.existsSync()) {
        return publicDownload;
      }
      final external = await getExternalStorageDirectory();
      if (external != null) {
        return external;
      }
      return getApplicationDocumentsDirectory();
    }

    if (Platform.isIOS || Platform.isMacOS) {
      // iOS sandbox has no shared Downloads folder like Android; keep files under
      // Documents/Downloads (visible in the Files app) and always create it.
      final docs = await getApplicationDocumentsDirectory();
      return Directory('${docs.path}/Downloads');
    }

    final systemDownloads = await getDownloadsDirectory();
    if (systemDownloads != null) {
      return systemDownloads;
    }
    return getApplicationDocumentsDirectory();
  }
}
