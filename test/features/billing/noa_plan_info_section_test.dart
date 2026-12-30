import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/widgets/noa_plan_info_section.dart';

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  testWidgets('shows both plans with nothing to buy or select', (tester) async {
    await _pump(tester, const NoaPlanInfoSection());
    expect(find.text('Noa Plus'), findsOneWidget);
    expect(find.text('Noa Pro'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.textContaining('website'), findsNothing);
  });

  testWidgets('an App Store plan points to the iPhone', (tester) async {
    await _pump(
      tester,
      NoaAppleBilledNote(
        entitlement: NoaEntitlement.fromJson({
          'plan': 'plus',
          'source': 'apple',
        }),
      ),
    );
    expect(find.textContaining('billed by Apple'), findsOneWidget);
  });

  testWidgets('a website plan gets no Apple note', (tester) async {
    await _pump(
      tester,
      NoaAppleBilledNote(
        entitlement: NoaEntitlement.fromJson({
          'plan': 'plus',
          'source': 'airwallex',
        }),
      ),
    );
    expect(find.textContaining('billed by Apple'), findsNothing);
  });
}
