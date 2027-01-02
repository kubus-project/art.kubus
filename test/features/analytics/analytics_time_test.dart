import 'package:art_kubus/features/analytics/analytics_time.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one year uses complete Monday-to-Monday weekly windows', () {
    final window = AnalyticsTimeWindow.resolve(
      timeframe: '1y',
      now: DateTime.utc(2026, 1, 4, 12),
    );

    expect(window.currentFrom.weekday, DateTime.monday);
    expect(window.previousFrom.weekday, DateTime.monday);
    expect(window.currentTo.difference(window.currentFrom).inDays, 364);
    expect(window.previousTo.difference(window.previousFrom).inDays, 364);

    final current = StatsSeries(
      entityType: 'profile',
      entityId: 'owner',
      scope: 'owner',
      metric: 'views',
      bucket: 'week',
      from: window.currentFrom,
      to: window.currentTo,
      groupBy: 'source',
      series: <StatsSeriesPoint>[
        StatsSeriesPoint(t: window.currentFrom, v: 3, g: 'first-week'),
      ],
      generatedAt: window.currentTo,
    );
    final summary = AnalyticsSeriesTools.summarize(
      current: current,
      previous: null,
      window: window,
    );

    expect(summary.currentTotal, 3);
    expect(summary.groupTotals['first-week'], 3);
  });

  test('the exported table names every period by its full date', () {
    AnalyticsTimeWindow window(String timeframe) => AnalyticsTimeWindow.resolve(
          timeframe: timeframe,
          now: DateTime.utc(2026, 12, 30, 12),
        );

    for (final timeframe in ['7d', '30d', '90d', '1y']) {
      final labels = window(timeframe).labels();
      expect(labels, hasLength(window(timeframe).expectedPoints));
      expect(labels, everyElement(matches(RegExp(r'^\d{4}-\d{2}-\d{2}$'))));
      expect(labels, orderedEquals([...labels]..sort()));
    }
    expect(window('24h').labels(),
        everyElement(matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$'))));
  });
}
