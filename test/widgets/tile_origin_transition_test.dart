import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/widgets/global/tile_origin_transition.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Animation<double> animation, {
    bool reduceMotion = false,
    GlobalKey? originKey,
  }) {
    return tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(400, 800),
          disableAnimations: reduceMotion,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              Positioned(
                left: 300,
                bottom: 0,
                child: SizedBox(key: originKey, width: 60, height: 60),
              ),
              TileOriginTransition(
                animation: animation,
                originKey: originKey,
                child: const SizedBox(key: Key('sheet'), height: 100),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Transform? sheetTransform(WidgetTester tester) {
    final found = find.ancestor(
      of: find.byKey(const Key('sheet')),
      matching: find.byType(Transform),
    );
    return found.evaluate().isEmpty ? null : tester.widget<Transform>(found);
  }

  testWidgets('mid-open: narrower, from the tile side', (tester) async {
    final tile = GlobalKey();
    await pump(tester, const AlwaysStoppedAnimation(0.3), originKey: tile);
    // The tile's spot is laid out after the first frame: build again.
    await pump(tester, const AlwaysStoppedAnimation(0.3), originKey: tile);
    final t = sheetTransform(tester)!;
    // Horizontal scale below 1: narrower than at rest.
    expect(t.transform.entry(0, 0), lessThan(1));
    // Tile centre at x = 330 of 400 → alignment x ≈ 0.65 (right side).
    expect((t.alignment! as Alignment).x, closeTo(0.65, 0.01));
  });

  double scaleX(WidgetTester tester) =>
      sheetTransform(tester)!.transform.entry(0, 0);

  testWidgets('fully open: identity, same tree as while opening', (
    tester,
  ) async {
    await pump(tester, kAlwaysCompleteAnimation);
    expect(scaleX(tester), 1);
  });

  testWidgets('Reduce Motion: no effect while it opens', (tester) async {
    await pump(tester, const AlwaysStoppedAnimation(0.3), reduceMotion: true);
    expect(scaleX(tester), 1);
  });

  testWidgets('the sheet keeps its state as the animation ends', (
    tester,
  ) async {
    final controller = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 100),
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: TileOriginTransition(
            animation: controller,
            child: const _Counter(),
          ),
        ),
      ),
    );
    final state = tester.state<_CounterState>(find.byType(_Counter));
    state.bump();
    controller.forward();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.state<_CounterState>(find.byType(_Counter)), same(state));
    expect(state.count, 1);
    controller.dispose();
  });

  testWidgets('no tile: grows from the middle', (tester) async {
    await pump(tester, const AlwaysStoppedAnimation(0.3));
    expect((sheetTransform(tester)!.alignment! as Alignment).x, 0);
  });
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  void bump() => setState(() => count++);

  @override
  Widget build(BuildContext context) => SizedBox(height: 10 + count * 0.0);
}
