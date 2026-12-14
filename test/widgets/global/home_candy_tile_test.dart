import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/widgets/global/home_candy_tile.dart';

void main() {
  Widget host(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('shows its label and runs the tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        HomeCandyTile(
          color: AppColors.primary,
          glyph: '👾',
          label: 'Play',
          onTap: () => taps++,
        ),
      ),
    );
    expect(find.text('Play'), findsOneWidget);
    await tester.tap(find.byType(HomeCandyTile));
    expect(taps, 1);
    expect(
      tester.getSize(find.byType(HomeCandyTile)).height,
      HomeCandyTile.height,
    );
  });

  testWidgets('a dot is announced; the semantic label wins over the label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        HomeCandyTile(
          color: AppColors.success,
          glyph: '🛠️',
          label: 'Apps',
          semanticLabel: 'MiniApps',
          dot: true,
          onTap: () {},
        ),
      ),
    );
    expect(find.bySemanticsLabel('MiniApps, something new'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a custom face replaces the glyph', (tester) async {
    await tester.pumpWidget(
      host(
        HomeCandyTile(
          color: AppColors.micError,
          label: 'Talk',
          onTap: () {},
          child: const Icon(Icons.error_outline_rounded),
        ),
      ),
    );
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  });
}
