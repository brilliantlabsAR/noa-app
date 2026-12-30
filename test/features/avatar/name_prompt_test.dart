import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_rules.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';

const _named = UserProfileDetail(
  userId: 'u1',
  name: 'Bramble',
  isUserOnboarded: true,
  genesisState: 'hatched',
  genesisOnboardingStep: 5,
);

UserProfileDetail _withName(String name) => _named.copyWith(name: name);

ApiException _api(int status, String code) => ApiException(
  type: ApiExceptionType.server,
  message: 'x',
  statusCode: status,
  errorCode: code,
);

class _FakeProfile extends Profile {
  _FakeProfile(this.profile);

  final UserProfileDetail? profile;

  @override
  Future<UserProfileDetail?> build() async => profile;
}

class _FakeManager extends ProfileManager {
  _FakeManager(this.replies);

  /// One reply per save: a [UserProfileDetail] or an error to throw.
  final List<Object> replies;
  final saved = <String>[];

  @override
  Future<UserProfileDetail> updateProfile(
    String userId,
    Map<String, dynamic> updates,
  ) async {
    saved.add(updates['name'] as String);
    final reply = replies.removeAt(0);
    if (reply is UserProfileDetail) {
      return reply;
    }
    throw reply;
  }
}

void main() {
  group('profileNeedsNewName', () {
    test('an empty name after avatar setup needs one', () {
      expect(profileNeedsNewName(_withName('')), isTrue);
      expect(profileNeedsNewName(_withName('  ')), isTrue);
    });

    test('the text "null" needs one', () {
      expect(profileNeedsNewName(_withName('null')), isTrue);
      expect(profileNeedsNewName(_withName('NULL')), isTrue);
    });

    test('a real name does not', () {
      expect(profileNeedsNewName(_named), isFalse);
    });

    test('a player still in setup is left to the naming step', () {
      expect(
        profileNeedsNewName(_withName('').copyWith(genesisOnboardingStep: 4)),
        isFalse,
      );
      expect(
        profileNeedsNewName(_withName('').copyWith(isUserOnboarded: false)),
        isFalse,
      );
      expect(profileNeedsNewName(null), isFalse);
    });
  });

  group('namePromptLineForSaveError', () {
    test('a refused name or blocked phrase asks for another', () {
      expect(
        namePromptLineForSaveError(_api(422, 'name_refused')),
        InteractionConstants.namePromptRefused,
      );
      expect(
        namePromptLineForSaveError(_api(422, 'validation_error')),
        InteractionConstants.namePromptRefused,
      );
    });

    test('a check that could not run says so', () {
      expect(
        namePromptLineForSaveError(_api(503, 'name_check_unavailable')),
        InteractionConstants.namePromptCheckUnavailable,
      );
    });

    test('anything else asks again', () {
      expect(
        namePromptLineForSaveError(ApiException.network()),
        InteractionConstants.namePromptSaveFailed,
      );
      expect(
        namePromptLineForSaveError(StateError('x')),
        InteractionConstants.namePromptSaveFailed,
      );
    });
  });

  group('NamePromptNotifier', () {
    ProviderContainer make(UserProfileDetail profile, _FakeManager manager) {
      final container = ProviderContainer(
        overrides: [
          profileProvider.overrideWith(() => _FakeProfile(profile)),
          profileManagerProvider.overrideWith(() => manager),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test(
      'opens on a tap, again after a close, and not for a player with a name',
      () {
        fakeAsync((async) {
          final named = make(_named, _FakeManager([]));
          named.read(profileProvider);
          async.flushMicrotasks();
          expect(
            named.read(namePromptNotifierProvider.notifier).start(),
            isFalse,
          );

          final c = make(_withName(''), _FakeManager([]));
          c.read(profileProvider);
          async.flushMicrotasks();
          final notifier = c.read(namePromptNotifierProvider.notifier);
          expect(notifier.start(), isTrue);
          expect(
            c.read(namePromptNotifierProvider).question,
            InteractionConstants.namePromptQuestion,
          );
          expect(notifier.start(), isFalse);
          notifier.dismiss();
          expect(notifier.start(), isTrue);
        });
      },
    );

    test('a refused name asks again, a good one is saved and closes', () {
      fakeAsync((async) {
        final manager = _FakeManager([
          _api(422, 'name_refused'),
          _withName('Bramble'),
        ]);
        final c = make(_withName(''), manager);
        c.read(profileProvider);
        async.flushMicrotasks();
        final notifier = c.read(namePromptNotifierProvider.notifier);
        notifier.start();

        notifier.submitAnswer('Bad Name');
        async.flushMicrotasks();
        expect(c.read(namePromptNotifierProvider).pendingCheck, isTrue);
        async.elapse(NamePromptNotifier.playerAnswerWindup);
        var state = c.read(namePromptNotifierProvider);
        expect(state.question, InteractionConstants.namePromptRefused);
        expect(state.pendingCheck, isFalse);
        expect(state.saved, isFalse);
        expect(state.isConversationActive, isTrue);

        notifier.submitAnswer('Bramble');
        async.elapse(NamePromptNotifier.playerAnswerWindup);
        state = c.read(namePromptNotifierProvider);
        expect(state.question, InteractionConstants.namePromptSaved('Bramble'));
        expect(state.saved, isTrue);
        expect(manager.saved, ['Bad Name', 'Bramble']);

        async.elapse(NamePromptNotifier.savedAutoClose);
        expect(
          c.read(namePromptNotifierProvider).isConversationActive,
          isFalse,
        );
      });
    });

    test('closing during a save does not reopen it', () {
      fakeAsync((async) {
        final c = make(_withName(''), _FakeManager([_withName('Bramble')]));
        c.read(profileProvider);
        async.flushMicrotasks();
        final notifier = c.read(namePromptNotifierProvider.notifier);
        notifier.start();
        notifier.submitAnswer('Bramble');
        notifier.dismiss();
        async.elapse(NamePromptNotifier.playerAnswerWindup);
        expect(
          c.read(namePromptNotifierProvider).isConversationActive,
          isFalse,
        );
      });
    });
  });
}
