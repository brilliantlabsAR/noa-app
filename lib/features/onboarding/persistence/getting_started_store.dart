import 'dart:async';

import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/onboarding/models/getting_started_models.dart';

/// Per-user checklist progress. Items stay ticked once seen done (a story
/// that ended, or a match that finished, still counts).
abstract final class GettingStartedStore {
  static String _doneKey(String uid) =>
      '${StorageKeys.gettingStartedDonePrefix}$uid';
  static String _dismissedKey(String uid) =>
      '${StorageKeys.gettingStartedDismissedPrefix}$uid';

  static Set<GettingStartedItem> done(String uid) {
    final raw = AppStorage.instance.getString(_doneKey(uid)) ?? '';
    return raw
        .split(',')
        .map(GettingStartedItem.fromName)
        .whereType<GettingStartedItem>()
        .toSet();
  }

  static void saveDone(String uid, Set<GettingStartedItem> items) {
    unawaited(
      AppStorage.instance.setString(
        _doneKey(uid),
        items.map((i) => i.name).join(','),
      ),
    );
  }

  static bool dismissed(String uid) =>
      AppStorage.instance.getBool(_dismissedKey(uid)) ?? false;

  static void dismiss(String uid) {
    unawaited(AppStorage.instance.setBool(_dismissedKey(uid), true));
  }
}
