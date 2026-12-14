import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

/// Triggers Play's AI-pack cellular confirmation dialog from Dart.
///
/// The qlip SDK parks large AI-pack fetches with
/// `waiting_for_confirmation` / `waiting_for_wifi` on [QlipSdk.onProgress].
/// The app must call [showConfirmation] so Play can show its system UI;
/// approval resumes the fetch automatically.
abstract final class AiPackConfirmationBridge {
  AiPackConfirmationBridge._();

  static final _log = Logger('AiPackConfirmationBridge');
  static const _channel = MethodChannel('app/aipack');

  /// Returns whether Play reported a confirmation UI was shown.
  /// No-op (returns false) on non-Android.
  static Future<bool> showConfirmation() async {
    if (kIsWeb || !Platform.isAndroid) {
      return false;
    }
    try {
      final shown = await _channel.invokeMethod<bool>('showConfirmation');
      return shown ?? false;
    } on PlatformException catch (e, st) {
      _log.warning('showConfirmation failed: ${e.message}', e, st);
      return false;
    } on MissingPluginException catch (e, st) {
      _log.warning('showConfirmation channel missing: $e', e, st);
      return false;
    }
  }
}
