import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/game/game_fcm_payload.dart';

/// Genesis V3 via Django async enqueue + FCM signal + profile from `/api/users/me/`.
final genesisServiceProvider = Provider<GenesisService>((ref) {
  return GenesisService(ref);
});

class GenesisService {
  GenesisService(this._ref);

  final Ref _ref;
  final _log = Logger('GenesisService');

  GameRepository get _game => _ref.read(gameRepositoryProvider);

  Future<GenesisV3StatusResponse> fetchStatus() async {
    final profile = await _requireProfile();
    return GenesisV3StatusResponse.fromProfile(profile);
  }

  /// Starts the hatch again after `genesis_hatch_failed` (or a hatch lost
  /// while the app was closed). Enqueue only: the answer is not re-scored and
  /// the backend ignores a repeat while a hatch runs, so nothing waits on the
  /// push — a repeat of it can be deduped away.
  Future<void> retryHatch({int? inAppNotificationId}) async {
    final enqueue = await _game.genesisInteract(
      onboardingStep: GenesisFcmTypes.hatchStep,
      inAppNotificationId: inAppNotificationId,
    );
    if (!enqueue.success) {
      throw StateError(
        enqueue.message.isNotEmpty ? enqueue.message : 'Hatch retry failed',
      );
    }
  }

  Future<GenesisV3InteractResponse> interact({
    required int onboardingStep,
    String? userResponse,
    int? inAppNotificationId,
  }) async {
    final enqueue = await _game.genesisInteract(
      onboardingStep: onboardingStep,
      userResponse: userResponse,
      inAppNotificationId: inAppNotificationId,
    );
    if (!enqueue.success) {
      throw StateError(
        enqueue.message.isNotEmpty
            ? enqueue.message
            : 'Genesis interact enqueue failed',
      );
    }

    // Match game flows — never hang on thinking dots if FCM never arrives.
    final event = await _ref
        .read(gameAsyncCoordinatorProvider.notifier)
        .waitFor(
          expectedTypes: {
            ...GenesisFcmTypes.interactCompletionTypes,
            GameFcmTypes.error,
          },
          timeout: gameFcmWaitDuration,
        );

    if (event.type == GameFcmTypes.error) {
      throw StateError('Genesis interact failed (FCM error)');
    }

    var parsed = GenesisV3InteractResponse.fromFcmMap(
      event.flat,
      submittedStep: onboardingStep,
    );

    // A refused name can also arrive as avatar_named. Its push already holds
    // the creature's line; the profile would not.
    if (event.type == GenesisFcmTypes.avatarNamed && !parsed.nameNotSaved) {
      try {
        final profile = await _ref.read(profileProvider.notifier).reload();
        parsed = GenesisV3InteractResponse.fromProfile(
          profile,
          submittedStep: onboardingStep,
          inboxNotificationId: parsed.inboxNotificationId,
        );
      } catch (e) {
        _log.warning('Genesis avatar_named: profile reload failed: $e');
      }
    }

    if (parsed.scenario == null &&
        parsed.systemResponse == null &&
        parsed.state == 'not_started') {
      _log.warning(
        'Genesis interact FCM missing scenario/system_response: type=${event.type}',
      );
    }

    return parsed;
  }

  Future<UserProfileDetail> _requireProfile() async {
    final cached = _ref.read(profileProvider).value;
    if (cached != null) {
      return cached;
    }
    return _ref.read(profileProvider.notifier).reload();
  }
}
