import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_session_service.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/encounter_models.dart';

class _CapturingEncounterController extends EncounterController {
  EncounterPayload? payload;

  @override
  Future<void> beginPvpTurnState({
    required EncounterPayload payload,
    required String sessionId,
    required String opponentId,
    String? challengeId,
    String? opponentNarrative,
    String? pvpContextNarrative,
    String? movePrompt,
    int roundIndex = 0,
    bool showIntroScreen = false,
    int? serverRound,
    String? serverPhase,
  }) async {
    this.payload = payload;
  }
}

class _FakeFriendsRepository implements FriendsRepository {
  _FakeFriendsRepository(this.avatar);

  final String? avatar;
  final List<String> fetched = [];

  @override
  Future<FriendSearchUser> fetchDiscoverUser(String userId) async {
    fetched.add(userId);
    final url = avatar;
    if (url == null) {
      throw Exception('offline');
    }
    return FriendSearchUser(userId: userId, username: 'hulk', avatar: url);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The quiz "Your Move" push from the 10-01 device log: ids and names, no
/// `avatars` block.
const _quizTurnFlat = {
  'type': 'challenge_turn',
  'format': 'quiz',
  'challenger_id': 'me',
  'defender_id': 'hulk',
  'opponent_name': "Alex's Hulk",
  'round': 1,
  'phase': 'initiator_turn',
};

Future<(EncounterPayload?, _FakeFriendsRepository)> _resume(
  Map<String, dynamic> flat, {
  String? fetchedAvatar,
}) async {
  final fake = _CapturingEncounterController();
  final repo = _FakeFriendsRepository(fetchedAvatar);
  final container = ProviderContainer(
    overrides: [
      encounterControllerProvider.overrideWith(() => fake),
      userIdProvider.overrideWithValue('me'),
      friendsRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  await container
      .read(pvpSessionServiceProvider)
      .resumeChallengeFromInboxPayload(
        challengeId: 'c1',
        sessionId: 's1',
        inboxFlat: flat,
        round: 1,
      );
  return (fake.payload, repo);
}

void main() {
  test('quiz push without avatars shows the fetched opponent avatar', () async {
    final (payload, repo) = await _resume(
      _quizTurnFlat,
      fetchedAvatar: 'https://cdn/hulk.png',
    );
    expect(payload?.opponent.imageUrl, 'https://cdn/hulk.png');
    expect(repo.fetched, ['hulk']);
  });

  test('server avatar keys win — no fetch', () async {
    final (payload, repo) = await _resume({
      ..._quizTurnFlat,
      'avatars': {
        'challenger_avatar': 'https://cdn/me.png',
        'defender_avatar': 'https://cdn/push-hulk.png',
      },
    }, fetchedAvatar: 'https://cdn/hulk.png');
    expect(payload?.opponent.imageUrl, 'https://cdn/push-hulk.png');
    expect(repo.fetched, isEmpty);
  });

  test('embryo only when nothing is known and the fetch fails', () async {
    final (payload, _) = await _resume(_quizTurnFlat);
    expect(
      payload?.opponent.imageUrl,
      AvatarConstants.pvcNpcDefaultAvatarAsset,
    );
  });
}
