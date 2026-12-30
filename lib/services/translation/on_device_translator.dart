import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

/// Whether the phone can translate a language pair by itself.
enum OnDeviceTranslationStatus {
  /// Both languages are on the phone: translate now, offline.
  installed,

  /// Supported, but a language still has to be downloaded (Android: the app
  /// can do it; iPhone: Settings → Apps → Translate).
  downloadable,

  /// This phone cannot translate the pair.
  unsupported,

  /// The phone could after a system update (iPhone before iOS 26).
  needsNewerOs,
}

/// On-phone translation: Google ML Kit on Android, Apple's Translation
/// framework on iOS 26+ (native bridges `OnDeviceTranslationBridge`). Text
/// never leaves the phone. Languages are codes like "en", "es".
class OnDeviceTranslator {
  static final _log = Logger('OnDeviceTranslator');
  static const _channel = MethodChannel(
    'xyz.brilliant.noa/on_device_translation',
  );

  Future<OnDeviceTranslationStatus> status(String source, String target) async {
    try {
      final value = await _channel.invokeMethod<String>('status', {
        'source': source,
        'target': target,
      });
      return switch (value) {
        'installed' => OnDeviceTranslationStatus.installed,
        'downloadable' => OnDeviceTranslationStatus.downloadable,
        'needs_newer_os' => OnDeviceTranslationStatus.needsNewerOs,
        _ => OnDeviceTranslationStatus.unsupported,
      };
    } catch (e) {
      _log.fine('status $source→$target failed: $e');
      return OnDeviceTranslationStatus.unsupported;
    }
  }

  /// Downloads what the pair needs (Android). False on iOS, which only
  /// downloads through its own Settings.
  Future<bool> download(
    String source,
    String target, {
    required bool wifiOnly,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('download', {
            'source': source,
            'target': target,
            'wifiOnly': wifiOnly,
          }) ??
          false;
    } catch (e) {
      _log.warning('download $source→$target failed: $e');
      return false;
    }
  }

  /// iPhone: Apple's own "download these languages?" sheet, shown after the
  /// user taps Download. True when the languages are ready afterwards.
  Future<bool> requestDownload(String source, String target) async {
    try {
      return await _channel.invokeMethod<bool>('requestDownload', {
            'source': source,
            'target': target,
          }) ??
          false;
    } catch (e) {
      _log.warning('requestDownload $source→$target failed: $e');
      return false;
    }
  }

  /// Throws when the phone cannot translate it.
  Future<String> translate(String source, String target, String text) async {
    final result = await _channel.invokeMethod<String>('translate', {
      'source': source,
      'target': target,
      'text': text,
    });
    return result ?? '';
  }

  Future<void> close() async {
    try {
      await _channel.invokeMethod<void>('close');
    } catch (_) {}
  }
}

final onDeviceTranslatorProvider = Provider<OnDeviceTranslator>(
  (ref) => OnDeviceTranslator(),
);
