import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/constants/welcome_intro_copy.dart';
import 'package:noa/features/onboarding/models/getting_started_models.dart';
import 'package:noa/features/onboarding/providers/getting_started_provider.dart';
import 'package:noa/features/onboarding/providers/welcome_intro_provider.dart';
import 'package:noa/features/onboarding/ui/pages/welcome_page.dart';
import 'package:noa/features/onboarding/widgets/getting_started_sheet.dart';

class _UnseenWelcome extends WelcomeIntroSeen {
  @override
  bool build() => false;
}

class _FixedChecklist extends GettingStartedNotifier {
  @override
  GettingStartedState build() => const GettingStartedState(
    eligible: true,
    done: {GettingStartedItem.talkToNoa, GettingStartedItem.hatchAvatar},
  );
}

/// Small (iPhone SE) and large (Pro Max) phones. Overflow throws in tests.
const _sizes = [Size(320, 568), Size(430, 932)];

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  for (final size in _sizes) {
    testWidgets('welcome shows Ask / Make / Play without overflow at $size', (
      tester,
    ) async {
      await _setSize(tester, size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            welcomeIntroSeenProvider.overrideWith(_UnseenWelcome.new),
          ],
          child: const MaterialApp(home: WelcomePage()),
        ),
      );
      // Let the staggered fade-ins finish.
      await tester.pump(const Duration(seconds: 4));

      expect(find.text(WelcomeIntroCopy.askTitle), findsOneWidget);
      expect(find.text(WelcomeIntroCopy.makeTitle), findsOneWidget);
      expect(find.text(WelcomeIntroCopy.playTitle), findsOneWidget);
      expect(find.text(WelcomeIntroCopy.getStarted), findsOneWidget);
      expect(find.text(WelcomeIntroCopy.haveAccount), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('checklist sheet lists every row without overflow at $size', (
      tester,
    ) async {
      await _setSize(tester, size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [gettingStartedProvider.overrideWith(_FixedChecklist.new)],
          child: MaterialApp(
            home: Scaffold(
              body: GettingStartedSheet(onItem: (_) {}, onHide: () {}),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('2 of ${GettingStartedItem.displayOrder.length} done'),
        findsOneWidget,
      );
      for (final item in GettingStartedItem.displayOrder) {
        expect(find.text(item.title), findsOneWidget);
      }
      // Story Mode is retired: no story row.
      expect(find.text(GettingStartedItem.startStory.title), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
