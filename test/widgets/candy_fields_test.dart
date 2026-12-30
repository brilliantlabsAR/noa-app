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

  group('CandyStyle.decorate (plain TextField)', () {
    InputDecorator decorator(WidgetTester tester) =>
        tester.widget<InputDecorator>(find.byType(InputDecorator));

    testWidgets('focus keeps the same candy border', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        _phone(
          TextField(
            focusNode: focus,
            decoration: CandyStyle.decorate(
              const InputDecoration(hintText: 'Enter URL'),
            ),
          ),
        ),
      );
      final decoration = decorator(tester).decoration;
      expect(decoration.enabledBorder, isA<CandyInputBorder>());
      expect(decoration.focusedBorder, decoration.enabledBorder);
      expect(decoration.filled, isFalse);
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('an error turns the edge red', (tester) async {
      await tester.pumpWidget(
        _phone(
          TextField(
            decoration: CandyStyle.decorate(
              const InputDecoration(errorText: 'Invalid JSON'),
            ),
          ),
        ),
      );
      final border =
          decorator(tester).decoration.errorBorder! as CandyInputBorder;
      expect(border.edgeColor, InputTheme.borderError);
      expect(border.face, CandyStyle.cream);
      expect(find.text('Invalid JSON'), findsOneWidget);
    });

    testWidgets('a disabled field fades its outline, as BaseInput', (
      tester,
    ) async {
      await tester.pumpWidget(
        _phone(
          TextField(
            enabled: false,
            decoration: CandyStyle.decorate(
              const InputDecoration(hintText: 'Locked'),
            ),
          ),
        ),
      );
      final border =
          decorator(tester).decoration.disabledBorder! as CandyInputBorder;
      expect(border.outlineColor.a, lessThan(0.5));
      expect(border, isNot(decorator(tester).decoration.enabledBorder));
    });

    testWidgets('leaves room for the edge under the text', (tester) async {
      final decoration = CandyStyle.decorate(
        const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        ),
      );
      expect(
        decoration.contentPadding,
        const EdgeInsets.fromLTRB(8, 6, 8, 6 + CandyStyle.edge),
      );
    });

    testWidgets('fits 320 dp at 200% text, error and counter below', (
      tester,
    ) async {
      await tester.pumpWidget(
        _phone(
          TextField(
            maxLength: 40,
            minLines: 3,
            maxLines: 12,
            decoration: CandyStyle.decorate(
              const InputDecoration(
                labelText: 'Custom Instructions',
                hintText: 'Describe what you want to change',
                errorText: 'Too long',
                suffixIcon: Icon(Icons.check_circle, size: 18),
              ),
            ),
          ),
          scale: 2,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      final field = tester.getRect(find.byType(EditableText));
      expect(
        tester.getTopLeft(find.text('Too long')).dy,
        greaterThan(field.bottom),
      );
      expect(find.text('0/40'), findsOneWidget);
    });

    testWidgets('a dense dropdown fits 320 dp at 200% text', (tester) async {
      await tester.pumpWidget(
        _phone(
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: 'showText',
            decoration: CandyStyle.decorate(
              const InputDecoration(isDense: true),
            ),
            items: const [
              DropdownMenuItem(value: 'showText', child: Text('Show text')),
            ],
            onChanged: (_) {},
          ),
          scale: 2,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
