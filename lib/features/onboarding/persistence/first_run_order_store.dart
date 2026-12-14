import 'dart:async';

import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';

/// Which first-run order an account is on, per user id.
///
/// Short order (fresh accounts): no page tours — Genesis Q1–Q4 → Halo /
/// phone setup → talk + voice note while hatching → naming → MiniApps →
/// map card. Accounts that already started the older tour-first order never
/// switch, so nobody is moved mid-way.
///
/// Plain storage (no provider) so the walkthrough and the guide can both read
/// it without depending on each other.
abstract final class FirstRunOrderStore {
  static String _key(String userId) =>
      '${StorageKeys.firstRunShortOrderPrefix}$userId';
  static String _startedAtKey(String userId) =>
      '${StorageKeys.firstRunShortOrderStartedAtPrefix}$userId';

  static bool isShortOrder(String? userId) {
    if (userId == null || userId.isEmpty) {
      return false;
    }
    return AppStorage.instance.getBool(_key(userId)) ?? false;
  }

  static void markShortOrder(String userId) {
    if (startedAt(userId) == null) {
      unawaited(
        AppStorage.instance.setString(
          _startedAtKey(userId),
          DateTime.now().toUtc().toIso8601String(),
        ),
      );
    }
    unawaited(AppStorage.instance.setBool(_key(userId), true));
  }

  /// When this account started the short first run. Anything the user made
  /// after it is theirs (starter programs on a new account are older).
  static DateTime? startedAt(String userId) {
    final raw = AppStorage.instance.getString(_startedAtKey(userId));
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// The guide has not started for this user (no step saved, or still
  /// [FirstRunGuideStep.none]).
  static bool guideNotStarted(String userId) {
    final raw = AppStorage.instance.getString(
      '${StorageKeys.firstRunGuidePrefix}$userId',
    );
    return FirstRunGuideStep.fromName(raw) == FirstRunGuideStep.none;
  }
}
