import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/widgets/attributes_influences_section.dart';
import 'package:noa/models/game/avatar_influences.dart';

/// The shape `GET /api/game/avatar/influences/` returns (narrative
/// avatar_influences.py, sha 80c5f80).
Map<String, dynamic> _payload() => {
  'daily': [
    {
      'date': '2026-11-18',
      'changed': true,
      'from_day': 'A long walk on the beach at sunset.',
      'sources': {
        'conversations': 2,
        'captures': 1,
        'places': ['Boracay'],
      },
      'look': {
        'theme': 'beach',
        'costume': 'straw hat',
        'prop': 'surfboard',
        'expression': 'grinning',
      },
    },
    {
      'date': '2026-11-17',
      'changed': false,
      'from_day': null,
      'sources': null,
      'look': {'theme': '', 'costume': '', 'prop': '', 'expression': ''},
    },
  ],
  'evolutions': [
    {
      'level': 3,
      'category': 'form',
      'title': 'Wings unfurl',
      'description': 'Small wings grew on its back.',
      'feature': 'wings',
      'answers': [
        {'question': 'What do you dream of?', 'answer': 'Flying'},
      ],
      'evolved_at': '2026-11-10T08:00:00+00:00',
    },
  ],
  'hatch': {
    'creature': 'fox',
    'color': 'teal',
    'playing_style': 'curious',
    'summary': 'A curious teal fox.',
    'hatched_at': '2026-11-01T08:00:00+00:00',
  },
  'growth': {
    'level': 3,
    'total_points': 41.5,
    'points_into_level': 6.5,
    'points_to_next_level': 12,
    'days': 7,
    'sources': [
      {
        'source': 'daily_activity',
        'label': 'Conversations and captures',
        'points': 4,
      },
      {'source': 'shadow_npc', 'label': 'Freeing shadows', 'points': 0.5},
    ],
  },
  'about': {
    'daily': 'Each night your look changes from your real day.',
    'evolutions': 'Your answers decide what changes.',
    'hatch': 'Your hatch answers made the creature.',
    'growth': 'These gave you growth points in the last 7 days.',
  },
};

void main() {
  group('AvatarInfluences.fromJson', () {
    test('reads every block', () {
      final i = AvatarInfluences.fromJson(_payload());
      expect(i.daily, hasLength(2));
      expect(i.daily.first.changed, isTrue);
      expect(i.daily.first.sources!.places, ['Boracay']);
      expect(i.daily.first.costume, 'straw hat');
      expect(i.daily.last.changed, isFalse);
      expect(i.daily.last.sources, isNull);
      expect(i.evolutions.single.answers.single.answer, 'Flying');
      expect(i.hatch!.playingStyle, 'curious');
      expect(i.growth!.pointsToNextLevel, 12);
      expect(i.growth!.sources.last.points, 0.5);
      expect(i.about['growth'], startsWith('These gave'));
      expect(i.isEmpty, isFalse);
    });

    test('null hatch and missing blocks are fine', () {
      final i = AvatarInfluences.fromJson({'hatch': null, 'about': {}});
      expect(i.hatch, isNull);
      expect(i.daily, isEmpty);
      expect(i.isEmpty, isTrue);
    });
  });

  Widget host(double width, [Map<String, dynamic>? payload]) => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: SizedBox(
          width: width,
          child: AvatarInfluencesView(
            influences: AvatarInfluences.fromJson(payload ?? _payload()),
          ),
        ),
      ),
    ),
  );

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  for (final width in [280.0, 400.0]) {
    testWidgets('every tab fits ${width.toInt()} px', (tester) async {
      await tester.pumpWidget(host(width));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Daily first: short lines, counts with icons, the kept day.
      expect(find.text('straw hat'), findsOneWidget);
      expect(find.text('💬 2 · 📷 1 · 📍 Boracay'), findsOneWidget);
      expect(find.text(StatCardConstants.influencesDayKept), findsOneWidget);
      expect(find.text('Wings unfurl'), findsNothing);

      await openTab(tester, StatCardConstants.influencesEvolutionsTab);
      expect(tester.takeException(), isNull);
      expect(find.text('Wings unfurl'), findsOneWidget);
      expect(find.text('“Flying”'), findsNothing);
      expect(
        find.text(StatCardConstants.influencesYourAnswers(1)),
        findsOneWidget,
      );

      await openTab(tester, StatCardConstants.influencesHatchTab);
      expect(find.text('fox'), findsOneWidget);
      expect(find.text('teal'), findsOneWidget);
      // The summary repeats Character: left out.
      expect(find.text('A curious teal fox.'), findsNothing);

      await openTab(tester, StatCardConstants.influencesGrowthTab);
      expect(tester.takeException(), isNull);
      expect(find.text('Level 3 · 12 Growth to next level'), findsOneWidget);
      expect(find.text('+0.5'), findsOneWidget);
      expect(find.text('+4'), findsOneWidget);
    });
  }

  testWidgets('a tap opens an evolution with its answers', (tester) async {
    await tester.pumpWidget(host(320));
    await openTab(tester, StatCardConstants.influencesEvolutionsTab);
    await tester.tap(find.text('Wings unfurl'));
    await tester.pumpAndSettle();
    expect(find.text('What do you dream of?'), findsOneWidget);
    expect(find.text('“Flying”'), findsOneWidget);
  });

  testWidgets('a long day line is two lines until tapped', (tester) async {
    final long = ('Something happened. ' * 20).trim();
    final payload = _payload();
    ((payload['daily'] as List).first as Map)['from_day'] = long;
    await tester.pumpWidget(host(320, payload));
    await tester.pumpAndSettle();
    Text line() => tester.widget<Text>(find.text(long));
    expect(line().maxLines, 2);
    await tester.tap(find.text(long));
    await tester.pumpAndSettle();
    expect(line().maxLines, isNull);
  });

  testWidgets('ⓘ shows the tab’s about line', (tester) async {
    await tester.pumpWidget(host(320));
    await tester.pumpAndSettle();
    const about = 'Each night your look changes from your real day.';
    expect(find.text(about), findsNothing);
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text(about), findsOneWidget);
  });

  testWidgets('only parts with data get a tab', (tester) async {
    final payload = _payload()
      ..['daily'] = <Object>[]
      ..['evolutions'] = <Object>[]
      ..['hatch'] = null;
    await tester.pumpWidget(host(320, payload));
    await tester.pumpAndSettle();
    // One part: no tab row, its card straight away.
    expect(find.text(StatCardConstants.influencesDailyTab), findsNothing);
    expect(find.text('Level 3 · 12 Growth to next level'), findsOneWidget);
  });
}
