import 'package:art_kubus/features/analytics/analytics_export.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('share summary text keeps the existing field order and wording', () {
    final l10n = AppLocalizationsEn();
    final expected = StringBuffer()
      ..writeln('Reach')
      ..writeln(l10n.analyticsShareMetricValue('Views'))
      ..writeln(l10n.analyticsSharePeriodValue('30D'))
      ..writeln(l10n.analyticsShareTotalValue('18'))
      ..writeln(l10n.analyticsShareChangeValue('+12.5%'));

    expect(
      AnalyticsExport.summaryText(
        title: 'Reach',
        metricLabel: 'Views',
        timeframe: '30d',
        totalValue: '18',
        changeValue: '+12.5%',
        l10n: l10n,
      ),
      expected.toString(),
    );
  });

  test('CSV text keeps bucket, value, previous order and missing zeros', () {
    expect(
      AnalyticsExport.csvText(
        labels: const <String>['2026-12-01', '2026-12-02'],
        values: const <double>[4, 0],
        previousValues: const <double>[2],
      ),
      'bucket,value,previous\n2026-12-01,4,2\n2026-12-02,0,0\n',
    );
  });
}
