import 'package:art_kubus/features/analytics/analytics_export.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

class _RecordingShare extends SharePlatform {
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return const ShareResult('file', ShareResultStatus.success);
  }
}

void main() {
  testWidgets('Export hands over a file, not a text', (tester) async {
    final original = SharePlatform.instance;
    final share = _RecordingShare();
    SharePlatform.instance = share;
    addTearDown(() => SharePlatform.instance = original);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => AnalyticsExport.exportCsv(
              context,
              title: 'Figures',
              metricLabel: 'Views: posts / works',
              labels: const <String>['1 Dec', '2 Dec, noon'],
              values: const <double>[4, 0],
              previousValues: const <double>[2, 1],
              hasData: true,
            ),
            child: const Text('Export'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Export'));
    await tester.pump();
    final sent = share.calls.single;
    expect(sent.text, isNull);
    expect(sent.fileNameOverrides, ['Figures Views posts works.csv']);
    final file = sent.files!.single;
    expect(file.mimeType, 'text/csv');
    final bytes = await tester.runAsync(file.readAsBytes);
    expect(
        utf8.decode(bytes!),
        endsWith('Date,This period,The period before\n1 Dec,4,2\n'
            '"2 Dec, noon",0,1\n'));
    expect(sent.sharePositionOrigin, isNotNull);
  });

  test('share summary text keeps the existing field order and wording', () {
    final l10n = AppLocalizationsEn();
    final expected = StringBuffer()
      ..writeln('Reach')
      ..writeln(l10n.analyticsShareMetricValue('Views'))
      ..writeln(l10n.analyticsSharePeriodValue('30 days'))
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

  test('the period stands in words in both languages', () {
    expect(
      [
        for (final timeframe in const ['24h', '7d', '30d', '90d', '1y'])
          analyticsPeriodWords(AppLocalizationsSl(), timeframe),
      ],
      ['24 ur', '7 dni', '30 dni', '90 dni', '1 leto'],
    );
  });

  test('CSV text keeps date, value, previous order and missing zeros', () {
    expect(
      AnalyticsExport.csvText(
        labels: const <String>['2026-12-01', '2026-12-02'],
        values: const <double>[4, 0],
        previousValues: const <double>[2],
        l10n: AppLocalizationsSl(),
      ),
      'Datum,To obdobje,Prejšnje obdobje\n'
      '2026-12-01,4,2\n2026-12-02,0,0\n',
    );
  });
}
