import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/input_theme.dart';
import 'package:noa/widgets/candy/candy.dart';
import 'package:noa/widgets/components/base_input.dart';
import 'package:noa/widgets/otp_code_fields.dart';
import 'package:noa/widgets/otp_code_slot.dart';

/// A small phone (320 dp) with the page's side padding, at [scale] text.
Widget _phone(Widget child, {double scale = 1, ThemeData? theme}) {
  return MaterialApp(
    theme: theme,
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(320, 640),
        textScaler: TextScaler.linear(scale),
      ),
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Center(child: child),
        ),
      ),
    ),
  );
}

/// The outlines BaseInput draws (edge and face).
List<BoxDecoration> _baseInputFaces(WidgetTester tester) => [
  for (final w in tester.widgetList<Container>(
    find.descendant(
      of: find.byType(BaseInput),
      matching: find.byType(Container),
    ),
  ))
    if (w.decoration is BoxDecoration) w.decoration! as BoxDecoration,
  for (final w in tester.widgetList<DecoratedBox>(
    find.descendant(
      of: find.byType(BaseInput),
      matching: find.byType(DecoratedBox),
    ),
  ))
    if (w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).border != null)
      w.decoration as BoxDecoration,
];

void main() {
  setUp(() {
    // 320 x 640 logical at 1x.
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(320, 640);
    view.devicePixelRatio = 1;
  });

  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  group('OTP boxes', () {
    for (final variant in OtpCodeFieldsVariant.values) {
      testWidgets('${variant.name}: fit 320 dp at 200% text', (tester) async {
        await tester.pumpWidget(
          _phone(
            OtpCodeFields(
              autofocus: false,
              initialValue: '123456',
              variant: variant,
            ),
            scale: 2,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(CandyFieldFace), findsNWidgets(6));
        expect(
          find.descendant(
            of: find.byType(OtpCodeSlot),
            matching: find.text('6'),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('digits stay dark on the cream face in dark mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        _phone(
          const OtpCodeFields(autofocus: false, initialValue: '1'),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump();
      final digit = tester.widget<Text>(
        find.descendant(of: find.byType(OtpCodeSlot), matching: find.text('1')),
      );
      expect(digit.style?.color, CandyStyle.inkOn(CandyStyle.cream));
    });
  });

  group('BaseInput', () {
    testWidgets('focus keeps the same dark outline', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        _phone(BaseInput(focusNode: focus, hintText: 'your@email.com')),
      );
      final before = _baseInputFaces(tester).map((d) => d.border).toList();
      focus.requestFocus();
      await tester.pumpAndSettle();
      final after = _baseInputFaces(tester).map((d) => d.border).toList();
      expect(after, before);
      final side = (after.first! as Border).top;
      expect(side.color, AppColors.overlayBubbleBorder);
      expect(side.width, CandyStyle.outline);
    });

    testWidgets('an error turns the edge red, not the outline', (tester) async {
      await tester.pumpWidget(
        _phone(const BaseInput(hintText: 'email', errorText: 'Bad email')),
      );
      final faces = _baseInputFaces(tester);
      expect(faces.first.color, InputTheme.borderError);
      for (final f in faces) {
        expect((f.border! as Border).top.color, AppColors.overlayBubbleBorder);
      }
      expect(find.text('Bad email'), findsOneWidget);
    });

    testWidgets('fits 320 dp at 200% text', (tester) async {
      await tester.pumpWidget(
        _phone(
          const BaseInput(labelText: 'New Name', errorText: 'Name taken'),
          scale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
