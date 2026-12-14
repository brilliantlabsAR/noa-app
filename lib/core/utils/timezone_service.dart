import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

final _log = Logger('TimezoneService');

/// Centralized service that syncs the device timezone to the user's profile.
///
/// **Smart no-op guard**: only writes when the stored value differs from the
/// device value. Safe to call on every login and every cold start — it will
/// produce at most one profile PATCH per timezone change.
///
/// Concurrent callers share one in-flight sync (navigation shell + login).
///
/// Call site (works identically from [Ref] providers or [WidgetRef] widgets):
/// ```dart
/// await TimezoneService.sync(ref.read, userId);
/// ```
abstract final class TimezoneService {
  static Future<bool>? _syncInFlight;

  /// Resolves the device's IANA timezone name (e.g. `Asia/Kolkata`).
  ///
  /// Returns `null` on any platform error so callers can skip gracefully.
  static Future<String?> resolveDeviceTimezone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      return info.identifier;
    } catch (e) {
      _log.warning('Could not resolve device timezone: $e');
      return null;
    }
  }

  /// Syncs the device timezone to the profile for [userId].
  ///
  /// Returns `true` if a write was performed, `false` if already current.
  static Future<bool> sync(
    T Function<T>(ProviderListenable<T>) read,
    String userId, {
    UserProfileDetail? profile,
  }) {
    final existing = _syncInFlight;
    if (existing != null) {
      return existing;
    }

    final future = _syncOnce(read, userId, profile: profile);
    _syncInFlight = future;
    return future.whenComplete(() {
      if (identical(_syncInFlight, future)) {
        _syncInFlight = null;
      }
    });
  }

  static Future<bool> _syncOnce(
    T Function<T>(ProviderListenable<T>) read,
    String userId, {
    UserProfileDetail? profile,
  }) async {
    final deviceTz = await resolveDeviceTimezone();
    if (deviceTz == null || deviceTz.isEmpty) {
      _log.warning('syncTimezone: could not determine device timezone');
      return false;
    }

    final UserProfileDetail? cached = profile ?? read(profileProvider).value;
    final storedTz = cached?.timezone;

    if (storedTz == deviceTz) {
      _log.fine('syncTimezone: already current ($deviceTz), skipping');
      return false;
    }

    _log.info('syncTimezone: $storedTz → $deviceTz');
    try {
      await read(profileManagerProvider.notifier)
          .updateProfile(userId, {'timezone': deviceTz});
      return true;
    } catch (e, st) {
      // Non-fatal — do not fail login/session restore on timezone PATCH.
      _log.warning('Failed to sync timezone (non-fatal): $e', e, st);
      return false;
    }
  }
}
