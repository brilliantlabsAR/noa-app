import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/app_update_repository.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/models/api/app_version_check_response.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_update_provider.g.dart';

final _log = Logger('AppUpdateNotifier');

class AppUpdateState {
  final bool isChecking;
  final bool showForceUpdate;
  final bool showSoftUpdate;
  final AppVersionCheckResponse? response;

  const AppUpdateState({
    this.isChecking = false,
    this.showForceUpdate = false,
    this.showSoftUpdate = false,
    this.response,
  });

  bool get blocksApp => showForceUpdate;

  AppUpdateState copyWith({
    bool? isChecking,
    bool? showForceUpdate,
    bool? showSoftUpdate,
    AppVersionCheckResponse? response,
    bool clearResponse = false,
  }) {
    return AppUpdateState(
      isChecking: isChecking ?? this.isChecking,
      showForceUpdate: showForceUpdate ?? this.showForceUpdate,
      showSoftUpdate: showSoftUpdate ?? this.showSoftUpdate,
      response: clearResponse ? null : (response ?? this.response),
    );
  }
}

/// App Store / Play Store version gate — fail-open on network errors.
@Riverpod(keepAlive: true)
class AppUpdateNotifier extends _$AppUpdateNotifier {
  @override
  AppUpdateState build() {
    Future.microtask(checkForUpdate);
    return const AppUpdateState();
  }

  AppUpdateRepository get _repository => ref.read(appUpdateRepositoryProvider);

  /// Calls the public version-check endpoint using the installed build.
  Future<void> checkForUpdate() async {
    if (state.isChecking) {
      return;
    }
    state = state.copyWith(isChecking: true);

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final buildNumber = int.tryParse(packageInfo.buildNumber) ?? 0;
      final platform = Platform.isIOS ? 'ios' : 'android';

      final response = await _repository.checkVersion(
        platform: platform,
        currentVersion: packageInfo.version,
        currentBuild: buildNumber,
      );

      if (!ref.mounted) {
        return;
      }

      if (response == null) {
        _log.fine('Version check failed — continuing (fail open)');
        state = state.copyWith(
          isChecking: false,
          showForceUpdate: false,
          showSoftUpdate: false,
          clearResponse: true,
        );
        return;
      }

      final forceUpdate = response.forceUpdate;
      var softUpdate = response.softUpdate;

      if (forceUpdate && softUpdate) {
        softUpdate = false;
      }

      if (softUpdate && _isSoftDismissed(response)) {
        softUpdate = false;
      }

      _log.info(
        'Version check: force=$forceUpdate soft=$softUpdate '
        '(latest=${response.latestVersion}+${response.latestBuild})',
      );

      state = state.copyWith(
        isChecking: false,
        showForceUpdate: forceUpdate,
        showSoftUpdate: softUpdate,
        response: response,
      );
    } catch (e, st) {
      _log.warning('Version check error — continuing (fail open): $e', e, st);
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        isChecking: false,
        showForceUpdate: false,
        showSoftUpdate: false,
        clearResponse: true,
      );
    }
  }

  /// Persists soft-dismiss for the current latest version/build pair.
  Future<void> dismissSoftUpdate() async {
    final response = state.response;
    if (response == null) {
      state = state.copyWith(showSoftUpdate: false);
      return;
    }

    await AppStorage.instance.setString(
      StorageKeys.appUpdateSoftDismissedTarget,
      _dismissKey(response),
    );

    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(showSoftUpdate: false);
  }

  bool _isSoftDismissed(AppVersionCheckResponse response) {
    final stored = AppStorage.instance.getString(
      StorageKeys.appUpdateSoftDismissedTarget,
    );
    return stored == _dismissKey(response);
  }

  static String _dismissKey(AppVersionCheckResponse response) {
    return '${response.latestVersion}+${response.latestBuild}';
  }
}
