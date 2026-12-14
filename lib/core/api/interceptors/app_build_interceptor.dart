import 'dart:io';

import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Tags every API request with this build, so the server can tell builds
/// apart (e.g. send new game features only to builds that know them, while
/// older builds keep the old behaviour). Older builds never send it.
class AppBuildInterceptor extends Interceptor {
  static const String buildHeader = 'X-App-Build';
  static const String platformHeader = 'X-App-Platform';

  static Future<String>? _build;

  static Future<String> _readBuild() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.buildNumber.trim();
    } catch (_) {
      return '';
    }
  }

  /// This build's two headers. Also sent on the realtime socket handshake,
  /// so the server counts the map and socket events as this build's too.
  static Future<Map<String, String>> headers() async {
    final build = await (_build ??= _readBuild());
    return {
      if (build.isNotEmpty) buildHeader: build,
      platformHeader: Platform.isIOS ? 'ios' : 'android',
    };
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.headers.addAll(await headers());
    handler.next(options);
  }
}
