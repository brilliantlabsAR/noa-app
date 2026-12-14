import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/widgets/encounter_cinematic_text.dart';
import 'package:noa/widgets/line_reveal_text.dart';

const _text =
    'I have got this warm cup of Yunnan coffee safely cradled in my '
    'branches, and your idea to gift it is a really sweet one.';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(
      body: Center(child: SizedBox(width: 200, child: child)),
    ),
  ),
);

void main() {
  Widget sideBySide(int revealedChars) => _host(
    Column(
      children: [
        LineRevealText(
          key: const ValueKey('reveal'),
          text: _text,
          style: const TextStyle(fontSize: 14),
          revealedChars: revealedChars,
        ),
        const Text(
          _text,
          key: ValueKey('plain'),
          style: TextStyle(fontSize: 14),
        ),
        const Text('x', key: ValueKey('one'), style: TextStyle(fontSize: 14)),
      ],
    ),
  );

  testWidgets('starts one line tall at the full width', (tester) async {
    await tester.pumpWidget(sideBySide(0));
    final reveal = tester.getSize(find.byKey(const ValueKey('reveal')));
    final plain = tester.getSize(find.byKey(const ValueKey('plain')));
    final one = tester.getSize(find.byKey(const ValueKey('one')));
    expect(reveal.width, plain.width);
    expect(reveal.height, one.height);
    expect(plain.height, greaterThan(one.height));
  });

  testWidgets('grows with each line until it matches a plain Text', (
    tester,
  ) async {
    await tester.pumpWidget(sideBySide(0));
    final start = tester.getSize(find.byKey(const ValueKey('reveal'))).height;

    await tester.pumpWidget(sideBySide(200));
    // Mid-fade: taller than one line, not yet the full text.
    await tester.pump(const Duration(milliseconds: 100));
    final mid = tester.getSize(find.byKey(const ValueKey('reveal'))).height;
    final full = tester.getSize(find.byKey(const ValueKey('plain'))).height;
    expect(mid, greaterThan(start));
    expect(mid, lessThan(full));

    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('reveal'))),
      tester.getSize(find.byKey(const ValueKey('plain'))),
    );
  });

  testWidgets('Reduce Motion shows reached lines at full height at once', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const Column(
          children: [
            LineRevealText(key: ValueKey('reveal'), text: _text),
            Text(_text, key: ValueKey('plain')),
          ],
        ),
        reduceMotion: true,
      ),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('reveal'))),
      tester.getSize(find.byKey(const ValueKey('plain'))),
    );
  });

  testWidgets('reads the full text to screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(const LineRevealText(text: _text, revealedChars: 3)),
    );
    expect(find.bySemanticsLabel(_text), findsOneWidget);
    handle.dispose();
  });

  testWidgets('works inside IntrinsicHeight (chat bubbles)', (tester) async {
    await tester.pumpWidget(
      _host(const IntrinsicHeight(child: LineRevealText(text: _text))),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('stops animating once every reached line has faded in', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const LineRevealText(text: _text, revealedChars: 10)),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(const LineRevealText(text: _text, revealedChars: 200)),
    );
    // pumpAndSettle times out if the ticker keeps running.
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('lines already seen before a rebuild do not fade in again', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const LineRevealText(text: _text, revealedChars: 200)),
    );
    // A fresh reveal fades its lines in: the ticker asks for frames.
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      _host(
        const LineRevealText(
          key: ValueKey('rebuilt'),
          text: _text,
          revealedChars: 200,
          shownChars: 200,
        ),
      ),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a held last line shows once streaming goes quiet', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const LineRevealText(text: _text, holdLastLine: true)),
    );
    await tester.pumpAndSettle();
    // Still held: nothing is fading.
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(
      LineRevealText.holdLastLineMax + const Duration(milliseconds: 50),
    );
    // Released: the last line starts its fade.
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a streaming reply can grow and then settle', (tester) async {
    await tester.pumpWidget(
      _host(
        const LineRevealText(
          text: 'First words of',
          holdLastLine: true,
          fadeNewLines: true,
        ),
      ),
    );
    await tester.pumpWidget(
      _host(
        const LineRevealText(
          text: _text,
          holdLastLine: true,
          fadeNewLines: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(const LineRevealText(text: _text, fadeNewLines: false)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('EncounterCinematicText still reports typing complete', (
    tester,
  ) async {
    var done = false;
    await tester.pumpWidget(
      _host(
        EncounterCinematicText(
          text: 'Short line.',
          typingSyncDuration: const Duration(milliseconds: 300),
          onTypingComplete: () => done = true,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(find.byType(LineRevealText), findsOneWidget);
  });

  testWidgets(
    'EncounterCinematicText waits for the last line to fade in before '
    'reporting typing complete',
    (tester) async {
      var done = false;
      await tester.pumpWidget(
        _host(
          EncounterCinematicText(
            text: 'Short line.',
            typingSyncDuration: const Duration(milliseconds: 220),
            onTypingComplete: () => done = true,
          ),
        ),
      );
      // Lead-in (100 + 300 ms) plus 11 characters at 20 ms: all typed.
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(done, isFalse);
      await tester.pump(LineRevealText.defaultLineFade);
      expect(done, isTrue);
      await tester.pumpAndSettle();
    },
  );
}
