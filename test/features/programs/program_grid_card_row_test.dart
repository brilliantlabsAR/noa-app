import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/ui/widgets/program_grid_card.dart';

void main() {
  const program = Program(
    id: 'p1',
    name: 'A very long mini app name that cannot fit on one row',
    likeCount: 7,
  );

  Widget host(
    double width, {
    Program app = program,
    ProgramGridCardMode mode = ProgramGridCardMode.store,
    Widget? tag,
    double textScale = 1,
    VoidCallback? onTap,
    VoidCallback? onHold,
  }) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: ProgramMiniAppGridLayout.rowHeight,
            child: ProgramGridCard(
              program: app,
              mode: mode,
              colorIndex: 4,
              tag: tag,
              onTap: onTap,
              onLongPress: onHold,
            ),
          ),
        ),
      ),
    ),
  );

  for (final width in [288.0, 398.0]) {
    testWidgets('row fits a ${width.toInt()} px list without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(host(width));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(program.name), findsOneWidget);
      expect(find.text('007'), findsOneWidget);
    });
  }

  testWidgets('tap and hold reach the card callbacks', (tester) async {
    var taps = 0;
    var holds = 0;
    await tester.pumpWidget(
      host(320, onTap: () => taps++, onHold: () => holds++),
    );
    await tester.tap(find.byType(ProgramGridCard));
    await tester.longPress(find.byType(ProgramGridCard));
    expect(taps, 1);
    expect(holds, 1);
  });

  testWidgets('list delegate is one full-width row per app', (tester) async {
    late SliverGridDelegate delegate;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            delegate = programMiniAppGridDelegate(context);
            return const SizedBox();
          },
        ),
      ),
    );
    final fixed = delegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(fixed.crossAxisCount, 1);
    expect(fixed.mainAxisExtent, ProgramMiniAppGridLayout.rowHeight);
  });

  testWidgets('largest text and an Update tag still fit a narrow row', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        288,
        textScale: 3,
        tag: const Text('Update', style: TextStyle(fontSize: 9)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Update'), findsOneWidget);
  });

  testWidgets('unpublished Library row fits and only holds work', (
    tester,
  ) async {
    var taps = 0;
    var holds = 0;
    await tester.pumpWidget(
      host(
        288,
        app: const Program(id: 'p2', name: 'Gone', parentUnpublished: true),
        mode: ProgramGridCardMode.library,
        textScale: 2,
        onTap: () => taps++,
        onHold: () => holds++,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Unpublished'), findsOneWidget);
    await tester.tap(find.byType(ProgramGridCard));
    await tester.longPress(find.text('Unpublished'));
    expect(taps, 0);
    expect(holds, 1);
  });

  double faceTop(WidgetTester tester) => tester
      .widget<AnimatedPositioned>(
        find.descendant(
          of: find.byType(ProgramGridCard),
          matching: find.byType(AnimatedPositioned),
        ),
      )
      .top!;

  testWidgets('the face sinks while pressed and comes back up', (tester) async {
    var taps = 0;
    await tester.pumpWidget(host(320, onTap: () => taps++));
    await tester.pumpAndSettle();
    expect(faceTop(tester), 0);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ProgramGridCard)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(faceTop(tester), ProgramMiniAppGridLayout.rowEdge - 1);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(faceTop(tester), 0);
    expect(taps, 1);
  });

  testWidgets('a blocked row does not press in', (tester) async {
    await tester.pumpWidget(
      host(
        320,
        app: const Program(id: 'p3', name: 'Gone', parentUnpublished: true),
        mode: ProgramGridCardMode.library,
        onTap: () {},
      ),
    );
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ProgramGridCard)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(faceTop(tester), 0);
    await gesture.up();
    await tester.pumpAndSettle();
  });
}
