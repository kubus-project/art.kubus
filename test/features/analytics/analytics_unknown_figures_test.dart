import 'package:art_kubus/features/analytics/analytics_metric_registry.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'figures_support.dart';

Finder _shown(String text) => find.descendant(
    of: find.byKey(const ValueKey<String>('analytics-chosen-figure')),
    matching: find.text(text));

Finder _row(String metricId, String text) => find.descendant(
    of: find.byKey(ValueKey<String>('analytics-figure-$metricId')),
    matching: find.text(text));

void main() {
  testWidgets('a figure nobody counted is a dash, a counted one is itself',
      (tester) async {
    await pumpFigures(tester, api: FiguresApi());
    expect(_row('followers', '7'), findsOneWidget);
    expect(_row('likesReceived', '\u2013'), findsOneWidget);
    // Asked for and absent from the answer means counted and none.
    expect(_shown('0'), findsNothing);
    expect(_row('posts', '0'), findsOneWidget);
  });

  testWidgets('when nothing loaded it is said once and both are read again',
      (tester) async {
    final api = FiguresApi()..offline = true;
    await pumpFigures(tester, api: api);
    final l10n = figuresWords(tester);
    final failed = find.text(l10n.commonDidNotLoad);
    expect(failed, findsOneWidget);
    expect(find.byType(KubusProblemLine), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.text(l10n.analyticsNothingInPeriod), findsNothing);
    expect(find.text(l10n.analyticsSectionInsights), findsNothing);
    expect(find.text(l10n.analyticsComparisonSectionTitle), findsNothing);
    api
      ..offline = false
      ..filled = true
      ..reads = 0
      ..periods = 0;
    await tester.tap(find.text(l10n.commonRetry));
    await settleFigures(tester);
    expect(api.reads, 1);
    expect(api.periods, 2);
    expect(failed, findsNothing);
    expect(find.text(l10n.analyticsComparisonTotal), findsOneWidget);
  });

  testWidgets('counts alone that did not load are said where they stand',
      (tester) async {
    final api = _CountsOffline(filled: true);
    await pumpFigures(tester, api: api);
    final l10n = figuresWords(tester);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('analytics-chosen-figure')),
        findsNothing);
    expect(
        find.byKey(const ValueKey<String>('analytics-chart')), findsOneWidget);
    api.counts = true;
    await tester.tap(find.text(l10n.commonRetry));
    await settleFigures(tester);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(_shown(AnalyticsMetricRegistry.formatCompact(1284, locale: 'en')),
        findsOneWidget);
  });

  testWidgets('a period that was read and is empty leaves the rest out',
      (tester) async {
    await pumpFigures(tester, api: FiguresApi());
    final l10n = figuresWords(tester);
    expect(find.text(l10n.analyticsNothingInPeriod), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('analytics-chart')), findsNothing);
    expect(find.text(l10n.analyticsSectionInsights), findsNothing);
    expect(find.text(l10n.analyticsComparisonSectionTitle), findsNothing);
  });
}

class _CountsOffline extends FiguresApi {
  _CountsOffline({super.filled});

  bool counts = false;

  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    if (!counts) throw StateError('offline');
    return super.fetchSnapshot(
      entityType: entityType,
      entityId: entityId,
      metrics: metrics,
      scope: scope,
    );
  }
}
