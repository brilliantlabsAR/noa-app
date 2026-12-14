import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/permissions/constants/permission_consent_copy.dart';
import 'package:noa/features/permissions/models/app_permission_kind.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'permission_consent_provider.g.dart';

class PermissionConsentState {
  final bool sheetCompleted;
  final bool showSheet;
  final bool isEvaluating;
  final Map<AppPermissionKind, bool> preferences;

  const PermissionConsentState({
    this.sheetCompleted = false,
    this.showSheet = false,
    this.isEvaluating = false,
    this.preferences = const {},
  });

  bool isOptedIn(AppPermissionKind kind) {
    return preferences[kind] ?? true;
  }

  PermissionConsentState copyWith({
    bool? sheetCompleted,
    bool? showSheet,
    bool? isEvaluating,
    Map<AppPermissionKind, bool>? preferences,
  }) {
    return PermissionConsentState(
      sheetCompleted: sheetCompleted ?? this.sheetCompleted,
      showSheet: showSheet ?? this.showSheet,
      isEvaluating: isEvaluating ?? this.isEvaluating,
      preferences: preferences ?? this.preferences,
    );
  }
}

/// In-app pre-consent sheet — records user intent before any OS permission rain.
@Riverpod(keepAlive: true)
class PermissionConsentNotifier extends _$PermissionConsentNotifier {
  bool _evaluationInFlight = false;

  @override
  PermissionConsentState build() {
    return PermissionConsentState(
      sheetCompleted: _readSheetCompleted(),
      preferences: _readPreferences(),
    );
  }

  AppStorage get _storage => AppStorage.instance;

  bool _readSheetCompleted() {
    return _storage.getBoolOrDefault(
      StorageKeys.permissionConsentSheetCompleted,
      fallback: false,
    );
  }

  Map<AppPermissionKind, bool> _readPreferences() {
    return {
      for (final kind in PermissionConsentCopy.sheetPermissions)
        kind: _readOptIn(kind),
    };
  }

  bool _readOptIn(AppPermissionKind kind) {
    final key = _storageKeyFor(kind);
    return _storage.getBoolOrDefault(key, fallback: true);
  }

  String _storageKeyFor(AppPermissionKind kind) {
    return switch (kind) {
      AppPermissionKind.notifications =>
        StorageKeys.permissionConsentNotificationsOptIn,
      AppPermissionKind.bluetooth =>
        StorageKeys.permissionConsentBluetoothOptIn,
      AppPermissionKind.microphone =>
        StorageKeys.permissionConsentMicrophoneOptIn,
      AppPermissionKind.locationWhenInUse =>
        StorageKeys.permissionConsentLocationOptIn,
    };
  }

  /// Whether the user opted in to [kind] after completing the sheet.
  bool isOptedIn(AppPermissionKind kind) {
    if (!state.sheetCompleted) {
      return true;
    }
    return state.isOptedIn(kind);
  }

  /// Shows the sheet unless this device already completed it for the current
  /// install session. Logout clears the flags, so a second account sees it
  /// again even when OS grants from the previous account remain.
  Future<void> evaluateAndMaybeShow() async {
    if (_evaluationInFlight) {
      return;
    }
    if (state.sheetCompleted) {
      return;
    }
    if (state.showSheet) {
      return;
    }

    _evaluationInFlight = true;
    state = state.copyWith(isEvaluating: true);

    try {
      if (_readSheetCompleted()) {
        state = state.copyWith(
          sheetCompleted: true,
          preferences: _readPreferences(),
          showSheet: false,
          isEvaluating: false,
        );
        return;
      }

      // Do not auto-skip when the OS already granted permissions. Those grants
      // are device-wide; a new account on this phone must still confirm intent.
      state = state.copyWith(
        preferences: _readPreferences(),
        showSheet: true,
        isEvaluating: false,
      );
    } finally {
      _evaluationInFlight = false;
      if (ref.mounted && state.isEvaluating) {
        state = state.copyWith(isEvaluating: false);
      }
    }
  }

  void setDraftPreference(AppPermissionKind kind, bool optedIn) {
    if (!state.showSheet) {
      return;
    }
    // Mandatory permissions (location) have no opt-out — the sheet shows a
    // Required pill instead of a toggle, so ignore any stray writes.
    if (PermissionConsentCopy.isRequired(kind)) {
      return;
    }
    final next = Map<AppPermissionKind, bool>.from(state.preferences);
    next[kind] = optedIn;
    state = state.copyWith(preferences: next);
  }

  /// Saves toggles + completed flag. Does **not** trigger OS permission dialogs.
  Future<void> completeSheet() async {
    if (!state.showSheet) {
      return;
    }
    final prefs = Map<AppPermissionKind, bool>.from(state.preferences);
    await _persistCompleted(prefs);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      sheetCompleted: true,
      showSheet: false,
      preferences: prefs,
    );
  }

  Future<void> _persistCompleted(Map<AppPermissionKind, bool> prefs) async {
    for (final entry in prefs.entries) {
      final value = PermissionConsentCopy.isRequired(entry.key) || entry.value;
      await _storage.setBool(_storageKeyFor(entry.key), value);
    }
    await _storage.setBool(StorageKeys.permissionConsentSheetCompleted, true);
    await _storage.setBool(StorageKeys.permissionModalPrompted, true);
  }

  /// Dev / QA reset — not wired to UI in this change.
  Future<void> resetForDebug() async {
    await _storage.delete(StorageKeys.permissionConsentSheetCompleted);
    for (final kind in PermissionConsentCopy.sheetPermissions) {
      await _storage.delete(_storageKeyFor(kind));
    }
    if (!ref.mounted) {
      return;
    }
    state = const PermissionConsentState();
  }
}
