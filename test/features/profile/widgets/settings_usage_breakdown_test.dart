import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/profile/models/usage_today.dart';
import 'package:noa/features/profile/providers/usage_breakdown_provider.dart';
import 'package:noa/features/profile/widgets/settings_usage_breakdown.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/widgets/quota_usage_gauge.dart';

import '../usage_today_fixtures.dart';

class _FixedBreakdown extends UsageBreakdown {
  _FixedBreakdown(this.fixed);

  final UsageBreakdownState fixed;

  @override
  UsageBreakdownState build() => fixed;
}

const _plans = NoaPlanSummary(
  title: 'Noa Plus',
  detail: null,
  hasPaymentProblem: false,
  isAppStore: true,
  canBuyInApp: true,
  renewsWithAppStore: true,
);

UsageToday _usage(Map<String, dynamic> body) => UsageToday.tryParse(body)!;

Future<void> _pump(
  WidgetTester tester,
  UsageBreakdownState state, {
  NoaPlanSummary? plans,
  double textScale = 1,
  double width = 390,
  bool overLimit = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        usageBreakdownProvider.overrideWith(() => _FixedBreakdown(state)),
        noaPlanSummaryProvider.overrideWithValue(plans),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 800),
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width - 32,
                child: const SingleChildScrollView(
                  child: SettingsUsageBreakdown(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  if (overLimit) {
    ProviderScope.containerOf(
      tester.element(find.byType(SettingsUsageBreakdown)),
    ).read(quotaNotifierProvider.notifier).markExceeded();
    await tester.pump();
  }
}

void main() {
  group('usageAreaPercentLabel', () {
    test('rounds, shows <1% for a sliver, nothing for null', () {
      expect(usageAreaPercentLabel(null), isNull);
      expect(usageAreaPercentLabel(0), '0%');
      expect(usageAreaPercentLabel(0.004), '<1%');
      expect(usageAreaPercentLabel(0.005), '1%');
      expect(usageAreaPercentLabel(0.234), '23%');
      expect(usageAreaPercentLabel(1.0), '100%');
    });
  });

  testWidgets('rows show label, percent and the server detail', (tester) async {
    await _pump(tester, UsageBreakdownState(data: _usage(usageTodayBody())));

    expect(find.text('Noa'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('4 chats'), findsOneWidget);
    expect(find.text('Mini-apps'), findsOneWidget);
    expect(find.text('23%'), findsOneWidget);
    // Memory: 0% with a count is correct.
    expect(find.text('Memory'), findsOneWidget);
    expect(find.text('5 photos'), findsOneWidget);
    expect(find.text('0%'), findsNWidgets(2));
    expect(find.text('Game'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(4));
    expect(find.text("Can't update right now"), findsNothing);
    expect(find.textContaining(r'$'), findsNothing);
  });

  testWidgets('max plan: "No daily limit", rows keep detail, no percent', (
    tester,
  ) async {
    final body = usageTodayBody(
      usage: 0,
      plan: 'max',
      unlimited: true,
      noaShare: null,
      miniappsShare: null,
      memoryShare: null,
      gameShare: null,
    );
    await _pump(tester, UsageBreakdownState(data: _usage(body)));

    expect(find.text('No daily limit'), findsOneWidget);
    expect(find.text('4 chats'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('a null share on a normal plan hides only that percent', (
    tester,
  ) async {
    final body = usageTodayBody(noaShare: null);
    await _pump(tester, UsageBreakdownState(data: _usage(body)));

    expect(find.text('Noa'), findsOneWidget);
    expect(find.text('10%'), findsNothing);
    expect(find.text('23%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
  });

  testWidgets('stale keeps the numbers and says it cannot update', (
    tester,
  ) async {
    await _pump(
      tester,
      UsageBreakdownState(data: _usage(usageTodayBody()), stale: true),
    );

    expect(find.text('10%'), findsOneWidget);
    expect(find.text("Can't update right now"), findsOneWidget);
  });

  testWidgets('first read failed: only the short line, never zeros', (
    tester,
  ) async {
    await _pump(tester, const UsageBreakdownState(stale: true));

    expect(find.text("Can't update right now"), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('over the limit: message, and See plans only where sold', (
    tester,
  ) async {
    final over = UsageBreakdownState(
      data: _usage(usageTodayBody(usage: 1.0, exceeded: true)),
    );

    await _pump(tester, over, plans: _plans, overLimit: true);
    expect(find.textContaining('Daily limit reached'), findsOneWidget);
    expect(find.text('See plans'), findsOneWidget);

    await _pump(tester, over, overLimit: true);
    expect(find.textContaining('Daily limit reached'), findsOneWidget);
    expect(find.text('See plans'), findsNothing);

    final maxOver = UsageBreakdownState(
      data: _usage(usageTodayBody(usage: 1.0, exceeded: true, plan: 'max')),
    );
    await _pump(tester, maxOver, plans: _plans, overLimit: true);
    expect(find.text('See plans'), findsNothing);
  });

  testWidgets('narrow screen with large text lays out without overflow', (
    tester,
  ) async {
    await _pump(
      tester,
      UsageBreakdownState(
        data: _usage(usageTodayBody(usage: 1.0, exceeded: true)),
        stale: true,
      ),
      plans: _plans,
      textScale: 2,
      width: 320,
      overLimit: true,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Mini-apps'), findsOneWidget);
  });

  testWidgets('limit footer follows the bar total, not an old reply', (
    tester,
  ) async {
    // The reply said exceeded, then an upgrade lifted the block on the bar.
    await _pump(
      tester,
      UsageBreakdownState(
        data: _usage(usageTodayBody(usage: 1.0, exceeded: true)),
      ),
      plans: _plans,
    );
    expect(find.textContaining('Daily limit reached'), findsNothing);
    expect(find.text('See plans'), findsNothing);
  });

  testWidgets('a reply without areas says it cannot update', (tester) async {
    final body = usageTodayBody()..remove('areas');
    await _pump(tester, UsageBreakdownState(data: _usage(body)));

    expect(find.text("Can't update right now"), findsOneWidget);
  });

  testWidgets('the stale line stays while a retry is loading', (tester) async {
    await _pump(
      tester,
      UsageBreakdownState(
        data: _usage(usageTodayBody()),
        stale: true,
        loading: true,
      ),
    );

    expect(find.text("Can't update right now"), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('first load shows a spinner only', (tester) async {
    await _pump(tester, const UsageBreakdownState(loading: true));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text("Can't update right now"), findsNothing);
  });

  testWidgets('tappable gauge fits 320 wide at 200% text', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: QuotaUsageGauge(
                  compact: true,
                  outlined: false,
                  expanded: true,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('See plans meets the tap target guideline', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      UsageBreakdownState(data: _usage(usageTodayBody(usage: 1.0))),
      plans: _plans,
      overLimit: true,
    );

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('gauge shows a chevron only when given onTap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const QuotaUsageGauge(compact: true, outlined: false),
                QuotaUsageGauge(
                  compact: true,
                  outlined: false,
                  onTap: () => taps++,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.expand_more), findsOneWidget);
    await tester.tap(find.byIcon(Icons.expand_more));
    expect(taps, 1);
  });
}
