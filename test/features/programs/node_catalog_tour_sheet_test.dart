import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/ui/widgets/node_catalog/node_catalog_detail_sheet.dart';
import 'package:noa/features/programs/ui/widgets/node_catalog/node_catalog_tour_sheet.dart';

void main() {
  group('NodeCatalogDetailSheet.userSettingsFor', () {
    test('Call API asks for method and URL, not wiring fields', () {
      final settings = NodeCatalogDetailSheet.userSettingsFor(
        NodeTypeIds.httpApi,
      );
      expect(settings, contains('URL'));
      expect(settings, contains('Request method (GET, POST…)'));
      expect(settings.any((s) => s.toLowerCase().contains('save')), isFalse);
    });

    test('Openclaw needs an access token', () {
      expect(
        NodeCatalogDetailSheet.userSettingsFor(NodeTypeIds.openclaw),
        containsAll(<String>['URL', 'Access token']),
      );
    });

    test('blocks wired from an earlier step list nothing to fill in', () {
      expect(NodeCatalogDetailSheet.userSettingsFor(NodeTypeIds.stt), isEmpty);
    });
  });

  group('NodeCatalogTourSheet', () {
    test('sections match the Add-Step palette', () {
      expect(
        NodeCatalogTourSheet.sections.toSet(),
        NodeDisplayRegistry.guidedPaletteCategories
            .where(
              (c) =>
                  NodeDisplayRegistry.getGuidedPaletteNodesByCategory(c)
                      .isNotEmpty,
            )
            .toSet(),
      );
    });

    testWidgets('shows the palette blocks and opens a block\'s details', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: NodeCatalogTourSheet())),
      );
      await tester.pump(const Duration(milliseconds: 600));

      final first = NodeDisplayRegistry.getGuidedPaletteNodesByCategory(
        NodeCatalogTourSheet.sections.first,
      ).first;
      expect(find.text(first.displayName), findsOneWidget);
      expect(find.text(NodeCatalogTourSheet.doneLabel), findsOneWidget);

      await tester.tap(find.text(first.displayName));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(NodeCatalogDetailSheet.needsTitle), findsOneWidget);
      expect(find.text(first.hardwareReq.label), findsOneWidget);
    });

    testWidgets('fits a small phone without overflow', (tester) async {
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: NodeCatalogTourSheet())),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      final info = NodeDisplayRegistry.getGuidedPaletteNodesByCategory(
        NodeCatalogTourSheet.sections.first,
      ).first;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NodeCatalogDetailSheet(info: info)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
  });
}
