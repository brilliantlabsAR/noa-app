import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/widgets/otp_code_fields.dart';

void main() {
  group('otpDigitsOnly', () {
    test('keeps digits and caps length', () {
      expect(otpDigitsOnly('123456', maxLength: 6), '123456');
      expect(otpDigitsOnly('123456789', maxLength: 6), '123456');
    });

    test('strips paste punctuation and spaces', () {
      expect(otpDigitsOnly('12 34-56', maxLength: 6), '123456');
    });

    test('ignores non-digits', () {
      expect(otpDigitsOnly('12ab34', maxLength: 6), '1234');
      expect(otpDigitsOnly('abc', maxLength: 6), '');
    });
  });

  group('OtpCodeFields', () {
    testWidgets('typing 6 digits calls onCompleted once', (tester) async {
      var completed = 0;
      String latest = '';

      await tester.pumpWidget(
        _host(
          OtpCodeFields(
            autofocus: false,
            onChanged: (code) => latest = code,
            onCompleted: () => completed++,
          ),
        ),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('otp-hidden-input')),
        '123456',
      );
      await tester.pump();

      expect(latest, '123456');
      expect(completed, 1);
      expect(_state(tester).value, '123456');
    });

    testWidgets(
      'backspace on last digit then empty slot clears previous digit',
      (tester) async {
        await tester.pumpWidget(_host(const OtpCodeFields(autofocus: false)));
        await tester.pump();

        final hidden = find.byKey(const Key('otp-hidden-input'));
        await tester.enterText(hidden, '123456');
        await tester.pump();
        expect(_state(tester).value, '123456');

        await _setEditingValue(
          tester,
          const TextEditingValue(
            text: '12345',
            selection: TextSelection.collapsed(offset: 5),
          ),
        );
        expect(_state(tester).value, '12345');

        await _setEditingValue(
          tester,
          const TextEditingValue(
            text: '1234',
            selection: TextSelection.collapsed(offset: 4),
          ),
        );
        expect(_state(tester).value, '1234');
      },
    );

    testWidgets('typing over a middle digit replaces that slot', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const OtpCodeFields(autofocus: false)));
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('otp-hidden-input')),
        '123456',
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('otp-slot-2')));
      await tester.pump();

      final controller = tester
          .widget<TextField>(find.byKey(const Key('otp-hidden-input')))
          .controller!;
      expect(
        controller.selection,
        const TextSelection(baseOffset: 2, extentOffset: 3),
      );

      await _setEditingValue(
        tester,
        const TextEditingValue(
          text: '129456',
          selection: TextSelection.collapsed(offset: 3),
        ),
      );

      expect(_state(tester).value, '129456');
    });

    testWidgets('paste with spaces and dashes fills digits only', (
      tester,
    ) async {
      String latest = '';
      var completed = 0;

      await tester.pumpWidget(
        _host(
          OtpCodeFields(
            autofocus: false,
            onChanged: (code) => latest = code,
            onCompleted: () => completed++,
          ),
        ),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('otp-hidden-input')),
        '12 34-56',
      );
      await tester.pump();

      expect(latest, '123456');
      expect(completed, 1);
      expect(_state(tester).value, '123456');
    });

    testWidgets('non-digits are ignored', (tester) async {
      String latest = '';
      var completed = 0;

      await tester.pumpWidget(
        _host(
          OtpCodeFields(
            autofocus: false,
            onChanged: (code) => latest = code,
            onCompleted: () => completed++,
          ),
        ),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('otp-hidden-input')),
        '12ab3c',
      );
      await tester.pump();

      expect(latest, '123');
      expect(completed, 0);
      expect(_state(tester).value, '123');
    });
  });
}

Widget _host(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

OtpCodeFieldsState _state(WidgetTester tester) {
  return tester.state<OtpCodeFieldsState>(find.byType(OtpCodeFields));
}

Future<void> _setEditingValue(
  WidgetTester tester,
  TextEditingValue value,
) async {
  await tester.showKeyboard(find.byKey(const Key('otp-hidden-input')));
  tester.testTextInput.updateEditingValue(value);
  await tester.idle();
  await tester.pump();
}
