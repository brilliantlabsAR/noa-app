import 'dart:async';
import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';

import 'onboarding_progress_record.dart';

/// Device-local onboarding bundle keyed by API **user id** (same device,
/// switching accounts ⇒ separate blobs).
///
/// Future: pass getProfile JSON into [applyRemotePatch] to reconcile stage.
class OnboardingProgressLocalStore {
  OnboardingProgressLocalStore._();

  static final _log = Logger('OnboardingProgressLocalStore');

  static const _legacyNoaTutorialKey = 'noa_tutorial_v4';
  static const _legacyWorldDoneKey = 'post_tab_walkthrough_world_done_v1';
  static const _legacyMiniDoneKey = 'post_tab_walkthrough_mini_done_v1';
  static const _legacyWorldInviteKey =
      'post_tab_walkthrough_world_invite_cleared_v1';
  static const _legacyMiniInviteKey =
      'post_tab_walkthrough_mini_invite_cleared_v1';

  static Future<void> _queue = Future.value();

  static String _scopedKey(String userId) =>
      '${StorageKeys.onboardingBundlePrefix}$userId';

  static Future<T> _run<T>(Future<T> Function() fn) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        final r = await fn();
        if (!completer.isCompleted) {
          completer.complete(r);
        }
      } catch (e, st) {
        if (!completer.isCompleted) {
          completer.completeError(e, st);
        }
      }
    });
    return completer.future;
  }

  /// Load (and one-time migrate global legacy keys into this user).
  static Future<OnboardingProgressRecord> loadBundle(String userId) {
    return _run(() => _loadImpl(userId));
  }

  static Future<OnboardingProgressRecord> _loadImpl(String userId) async {
    final storage = AppStorage.instance;
    final raw = storage.getString(_scopedKey(userId));
    if (raw != null && raw.isNotEmpty) {
      try {
        return OnboardingProgressRecord.decode(raw);
      } catch (e) {
        _log.warning('Corrupt onboarding bundle for $userId: $e');
      }
    }

    var bundle = OnboardingProgressRecord.fresh();
    var migrated = false;

    final legacyNoa = storage.getString(_legacyNoaTutorialKey);
    if (legacyNoa != null && legacyNoa.isNotEmpty) {
      try {
        final map = jsonDecode(legacyNoa) as Map<String, dynamic>;
        bundle = bundle.copyWith(
          noaTutorial: NoaTutorialPersistSlice.fromJson(map),
        );
        migrated = true;
      } catch (e) {
        _log.fine('Legacy noa tutorial parse failed: $e');
      }
      await storage.delete(_legacyNoaTutorialKey);
    }

    final anyLegacyPost =
        storage.containsKey(_legacyWorldDoneKey) ||
        storage.containsKey(_legacyMiniDoneKey) ||
        storage.containsKey(_legacyWorldInviteKey) ||
        storage.containsKey(_legacyMiniInviteKey);

    if (anyLegacyPost) {
      final worldDone = storage.getBoolOrDefault(
        _legacyWorldDoneKey,
        fallback: false,
      );
      final miniDone = storage.getBoolOrDefault(
        _legacyMiniDoneKey,
        fallback: false,
      );
      final worldInv = storage.getBoolOrDefault(
        _legacyWorldInviteKey,
        fallback: false,
      );
      final miniInv = storage.getBoolOrDefault(
        _legacyMiniInviteKey,
        fallback: false,
      );
      bundle = bundle.copyWith(
        postTabWalkthrough: PostTabWalkthroughPersistSlice(
          worldCoachDone: worldDone,
          miniCoachDone: miniDone,
          worldInviteCleared: worldInv || worldDone,
          miniInviteCleared: miniInv || miniDone,
        ),
      );
      migrated = true;
      await storage.delete(_legacyWorldDoneKey);
      await storage.delete(_legacyMiniDoneKey);
      await storage.delete(_legacyWorldInviteKey);
      await storage.delete(_legacyMiniInviteKey);
    }

    if (migrated) {
      await storage.setString(
        _scopedKey(userId),
        OnboardingProgressRecord.encode(bundle),
      );
      _log.info('Migrated legacy onboarding prefs → user_onboarding_v1');
    }

    return bundle;
  }

  static Future<void> _writeBundleUnlocked(
    String userId,
    OnboardingProgressRecord b,
  ) async {
    await AppStorage.instance.setString(
      _scopedKey(userId),
      OnboardingProgressRecord.encode(b),
    );
  }

  static Future<void> saveBundle(String userId, OnboardingProgressRecord b) {
    return _run(() => _writeBundleUnlocked(userId, b));
  }

  static Future<void> saveNoaTutorialSlice(
    String userId,
    NoaTutorialPersistSlice slice,
  ) {
    return _run(() async {
      final current = await _loadImpl(userId);
      await _writeBundleUnlocked(userId, current.copyWith(noaTutorial: slice));
    });
  }

  static Future<void> saveJourneySlice(
    String userId,
    OnboardingJourneyPersistSlice slice,
  ) {
    return _run(() async {
      final current = await _loadImpl(userId);
      await _writeBundleUnlocked(userId, current.copyWith(journey: slice));
    });
  }

  static Future<void> savePostTabSlice(
    String userId,
    PostTabWalkthroughPersistSlice slice,
  ) {
    return _run(() async {
      final current = await _loadImpl(userId);
      await _writeBundleUnlocked(
        userId,
        current.copyWith(postTabWalkthrough: slice),
      );
    });
  }

  static Future<void> clearForUser(String userId) {
    return _run(() async {
      await AppStorage.instance.delete(_scopedKey(userId));
    });
  }

  static Future<void> applyRemotePatch(
    String userId,
    Map<String, dynamic>? remote,
  ) {
    return _run(() async {
      if (remote == null || remote.isEmpty) {
        return;
      }
      final bundle = await _loadImpl(userId);
      await _writeBundleUnlocked(userId, bundle.applyServerPatch(remote));
    });
  }
}
