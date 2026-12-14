import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/interceptors/app_build_interceptor.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/models/api/halo_connection_promo.dart';

final _log = Logger('DevicesRepository');

/// FCM device registration via Django REST.
class DevicesRepository extends BaseRepository {
  DevicesRepository({required ApiClient apiClient}) : super(apiClient);

  /// Registers this phone's push target, its Firebase Installation ID [fid].
  /// The server then drops this phone's old FCM token row, so an update
  /// never gets each push twice.
  Future<void> registerFcmInstallationId({
    required String fid,
    String? deviceId,
  }) async {
    final deviceType = Platform.isIOS ? 'ios' : 'android';
    final resolvedDeviceId = deviceId ?? await resolveDeviceId();

    // The build rides in the headers too; the body is the server's fallback
    // so pushes for new features reach this device (build 104+ only).
    final appBuild = await AppBuildInterceptor.headers();
    final body = <String, dynamic>{
      'fid': fid,
      'device_type': deviceType,
      if (appBuild[AppBuildInterceptor.buildHeader] != null)
        'app_build': appBuild[AppBuildInterceptor.buildHeader],
      'app_platform': appBuild[AppBuildInterceptor.platformHeader],
      if (resolvedDeviceId != null && resolvedDeviceId.isNotEmpty)
        'device_id': resolvedDeviceId,
    };

    _log.info('Registering FCM FID ($deviceType build=${body['app_build']})');

    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.fcmRegister,
      data: body,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        _log.info('FCM FID registered (target_kind=${data['target_kind']})');
        return;
      case ApiError(:final exception):
        _log.warning('FCM register failed: $exception');
        throw exception;
    }
  }

  /// Tells the backend this account just connected to the Halo [eui]
  /// (`frame.get_eui()`); it records the Halo and grants any promo the
  /// connection earns. Returns the account's active promos from Halo
  /// connections. Throws on failure (the caller retries next connection).
  Future<List<HaloConnectionPromo>> reportHaloConnected({
    required String eui,
    required String firmwareVersion,
  }) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.haloConnected,
      data: {'eui': eui, 'firmwareVersion': firmwareVersion},
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return HaloConnectionPromo.listFrom(data['promos']);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// This install's id for FCM register and auth logout: the vendor id on
  /// iOS; on Android a random id made once per install and kept on the
  /// phone. Android's `AndroidDeviceInfo.id` is the OS build id
  /// (`ro.build.id`), the same on every phone with that Android update, and
  /// the server drops other users' push rows with the same device id, so
  /// phones on one update kept removing each other's pushes.
  static Future<String?> resolveDeviceId() async {
    try {
      if (Platform.isAndroid) {
        await AppStorage.init();
        final storage = AppStorage.instance;
        return await installId(
          read: () => storage.getString(StorageKeys.androidInstallId),
          write: (id) => storage.setString(StorageKeys.androidInstallId, id),
        );
      }
      if (Platform.isIOS) {
        final info = await DeviceInfoPlugin().iosInfo;
        return info.identifierForVendor;
      }
    } catch (e) {
      _log.fine('Could not resolve device id: $e');
    }
    return null;
  }

  /// The saved install id, or a new random one that is saved first.
  @visibleForTesting
  static Future<String> installId({
    required String? Function() read,
    required Future<void> Function(String id) write,
    Random? random,
  }) async {
    final saved = read();
    if (saved != null && saved.isNotEmpty) {
      return saved;
    }
    final rng = random ?? Random.secure();
    final hex = [
      for (var i = 0; i < 16; i++)
        rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    final id = 'android-$hex';
    await write(id);
    return id;
  }
}

final devicesRepositoryProvider = Provider<DevicesRepository>((ref) {
  return DevicesRepository(apiClient: ref.read(apiClientProvider));
});
