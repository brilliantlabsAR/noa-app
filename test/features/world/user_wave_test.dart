import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/mappers/friend_api_mapper.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/features/world/services/user_wave_repository.dart';
import 'package:noa/features/world/widgets/profile_wave_button.dart';
import 'package:noa/models/user_wave.dart';

class _FakeWaves implements UserWaveRepository {
  _FakeWaves(this.answer);

  Object answer;
  final sent = <String>[];

  @override
  Future<UserWaveState> wave(String userId) async {
    sent.add(userId);
    final a = answer;
    if (a is ApiException) {
      throw a;
    }
    return a as UserWaveState;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('UserWaveState', () {
    test('no wave field: no state, so no button', () {
      expect(UserWaveState.tryParse(null), isNull);
      expect(UserWaveState.tryParse('x'), isNull);
      expect(UserWaveState.tryParse({'next_allowed_at': null}), isNull);
    });

    test('reads can_wave and next_allowed_at (Z or +00:00)', () {
      final a = UserWaveState.tryParse({
        'can_wave': false,
        'next_allowed_at': '2026-11-12T10:00:00Z',
      })!;
      expect(a.canWave, isFalse);
      expect(a.nextAllowedAt, DateTime.utc(2026, 11, 12, 10));
      final b = UserWaveState.tryParse({
        'can_wave': true,
        'next_allowed_at': '2026-11-12T10:00:00+00:00',
      })!;
      expect(b.canWave, isTrue);
    });

    test('waits until next_allowed_at, then can wave again', () {
      final s = UserWaveState(
        canWave: false,
        nextAllowedAt: DateTime.utc(2026, 11, 12, 10),
      );
      expect(s.canWaveAt(DateTime.utc(2026, 11, 12, 9, 59)), isFalse);
      expect(s.canWaveAt(DateTime.utc(2026, 11, 12, 10)), isTrue);
      expect(
        const UserWaveState(canWave: false).canWaveAt(DateTime.utc(2030)),
        isFalse,
      );
    });

    test('profile read: wave on the user or beside it', () {
      final inside = parseDiscoverUserJson({
        'userId': 'u1',
        'username': 'mia',
        'wave': {'can_wave': true, 'next_allowed_at': null},
      });
      expect(inside.wave?.canWave, isTrue);
      final beside = parseDiscoverUserJson({
        'user': {'userId': 'u1', 'username': 'mia'},
        'wave': {'can_wave': false, 'next_allowed_at': null},
      });
      expect(beside.wave?.canWave, isFalse);
      expect(
        parseDiscoverUserJson({'userId': 'u1', 'username': 'mia'}).wave,
        isNull,
      );
    });
  });

  group('wave push', () {
    Map<String, dynamic> wave(String sender, {String? id, String? at}) => {
      'type': UserWaveFcmTypes.wave,
      'id': ?id,
      'waved_at': ?at,
      'user': {'userId': sender, 'name': sender},
    };

    test('shows as a toast', () {
      expect(shouldShowUserFacingAlertBanner(UserWaveFcmTypes.wave), isTrue);
    });

    test('two wavers do not collapse; a twin does', () {
      String key(Map<String, dynamic> flat) =>
          userAlertBannerDedupeKey(type: UserWaveFcmTypes.wave, flat: flat);
      expect(key(wave('a', id: '1')), isNot(key(wave('b', id: '2'))));
      expect(key(wave('a', id: '1')), key(wave('a', id: '1')));
      // No id: who and when.
      expect(key(wave('a', at: 't1')), isNot(key(wave('b', at: 't1'))));
      expect(key(wave('a', at: 't1')), isNot(key(wave('a', at: 't2'))));
      // FCM sends `user` as JSON text: same wave, same key.
      expect(
        UserWaveFcmTypes.dedupeId({
          'type': UserWaveFcmTypes.wave,
          'waved_at': 't1',
          'user': '{"userId": "a", "name": "a"}',
        }),
        UserWaveFcmTypes.dedupeId(wave('a', at: 't1')),
      );
      expect(UserWaveFcmTypes.dedupeId({'type': 'friend_request'}), '');
    });
  });

  group('ProfileWaveButton', () {
    Future<_FakeWaves> pump(
      WidgetTester tester,
      UserWaveState state,
      Object answer,
    ) async {
      final fake = _FakeWaves(answer);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [userWaveRepositoryProvider.overrideWithValue(fake)],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: ProfileWaveButton(
                  userId: 'u1',
                  wave: state,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ),
      );
      return fake;
    }

    testWidgets('a tap waves once, then reads Waved', (tester) async {
      final fake = await pump(
        tester,
        const UserWaveState(canWave: true),
        const UserWaveState(canWave: false),
      );
      expect(find.text('👋 Wave'), findsOneWidget);
      await tester.tap(find.text('👋 Wave'));
      await tester.pumpAndSettle();
      expect(find.text('Waved 👋'), findsOneWidget);
      await tester.tap(find.text('Waved 👋'));
      await tester.pumpAndSettle();
      expect(fake.sent, ['u1']);
    });

    testWidgets('already waved: nothing is sent', (tester) async {
      final fake = await pump(
        tester,
        const UserWaveState(canWave: false),
        const UserWaveState(canWave: false),
      );
      await tester.tap(find.text('Waved 👋'));
      await tester.pumpAndSettle();
      expect(fake.sent, isEmpty);
    });

    testWidgets('too soon (429) ends as Waved, not an error', (tester) async {
      await pump(
        tester,
        const UserWaveState(canWave: true),
        ApiException.server(message: 'wave_too_soon', statusCode: 429),
      );
      await tester.tap(find.text('👋 Wave'));
      await tester.pumpAndSettle();
      expect(find.text('Waved 👋'), findsOneWidget);
    });

    testWidgets('turns back into Wave when the wait ends', (tester) async {
      await pump(
        tester,
        UserWaveState(
          canWave: false,
          nextAllowedAt: DateTime.now().toUtc().add(
            const Duration(milliseconds: 80),
          ),
        ),
        const UserWaveState(canWave: false),
      );
      expect(find.text('Waved 👋'), findsOneWidget);
      // The wall clock has to pass the wait too, not only the test clock.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('👋 Wave'), findsOneWidget);
    });
  });
}
