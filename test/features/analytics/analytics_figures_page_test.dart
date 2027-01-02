import 'package:art_kubus/features/analytics/analytics_presets.dart';
import 'package:art_kubus/features/analytics/analytics_time.dart';
import 'package:art_kubus/features/analytics/unified_analytics_screen.dart';
import 'package:art_kubus/features/analytics/widgets/analytics_period_bars.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:art_kubus/features/analytics/widgets/analytics_period.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import 'figures_support.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

AnalyticsFiltersProvider _filters(WidgetTester tester) => tester
    .element(find.byType(UnifiedAnalyticsScreen))
    .read<AnalyticsFiltersProvider>();

const _profile = AnalyticsFiltersProvider.profileContextKey;

/// What was handed to the system's share sheet.
class _RecordingShare extends SharePlatform {
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return const ShareResult('done', ShareResultStatus.success);
  }
}

class _PeakFiguresApi extends FiguresApi {
  _PeakFiguresApi() : super(filled: true);

  @override
  Future<StatsSeries> fetchSeries({
    required String entityType,
    required String entityId,
    required String metric,
    String bucket = 'day',
    String timeframe = '30d',
    String? from,
    String? to,
    String? groupBy,
    String scope = 'public',
    bool forceRefresh = false,
  }) async {
    periods += 1;
    final window = AnalyticsTimeWindow.resolve(timeframe: timeframe);
    final end = DateTime.parse(to!).toUtc();
    final current = end.isAfter(window.previousTo);
    final endBucket = AnalyticsTimeWindow.bucketStartUtc(
      end.subtract(const Duration(microseconds: 1)),
      bucket,
    );
    final start = endBucket.subtract(window.step * (window.expectedPoints - 1));
    final peaks = timeframe == '90d'
        ? const <int>{6, 18, 30, 42, 54}
        : const <int>{8, 20};
    return StatsSeries(
      entityType: entityType,
      entityId: entityId,
      metric: metric,
      bucket: bucket,
      scope: scope,
      from: null,
      to: null,
      groupBy: groupBy,
      series: <StatsSeriesPoint>[
        for (var index = 0; index < window.expectedPoints; index++)
          StatsSeriesPoint(
            t: start.add(window.step * index),
            v: current && peaks.contains(index) ? 20 : 2 + index % 3,
            g: null,
          ),
      ],
      generatedAt: DateTime.utc(2026, 12, 30),
    );
  }
}

void main() {
  test('a change has its sign as the language writes it', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final sl = lookupAppLocalizations(const Locale('sl'));
    expect(analyticsChangeLabel(en, 12.5), '+12.5%');
    expect(analyticsChangeLabel(en, -12.5), '-12.5%');
    expect(analyticsChangeLabel(sl, -12.5), startsWith('\u221212,5'));
    expect(analyticsChangeLabel(en, 0), '0.0%');
    expect(analyticsChangeLabel(en, null), en.commonNotAvailableShort);
    expect(analyticsChangeLabel(en, null, missing: 'no figure'), 'no figure');
  });

  testWidgets('a row, and the sheet of every figure, choose the figure',
      (tester) async {
    await pumpFigures(tester, api: FiguresApi(filled: true));
    final l10n = figuresWords(tester);
    await tester.tap(_key('analytics-figure-followers'));
    await settleFigures(tester);
    expect(_filters(tester).metricFor(_profile), 'followers');
    expect(
      find.descendant(
          of: _key('analytics-chosen-figure'),
          matching: find.text(l10n.analyticsMetricFollowersLabel)),
      findsOneWidget,
    );

    await tester.tap(find.text(l10n.analyticsAllFigures));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(_key('analytics-option-engagement'), findsOneWidget);
    await tester.tap(_key('analytics-option-engagement'));
    await settleFigures(tester);
    expect(_filters(tester).metricFor(_profile), 'engagement');
    expect(_key('analytics-option-engagement'), findsNothing);
  });

  testWidgets('each of the five periods is chosen where it stands',
      (tester) async {
    await pumpFigures(tester, api: FiguresApi(filled: true));
    final l10n = figuresWords(tester);
    expect(find.byTooltip(l10n.analyticsTimeframeLabel7d), findsOneWidget);
    for (final timeframe in AnalyticsFiltersProvider.allowedTimeframes) {
      await tester.tap(_key('analytics-period-$timeframe'));
      await settleFigures(tester);
      expect(_filters(tester).timeframeFor(_profile), timeframe);
      expect(_key('analytics-chart'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('tablet: the figures and their history share one left edge',
      (tester) async {
    for (final width in const <double>[768, 834]) {
      await pumpFigures(tester,
          api: FiguresApi(filled: true), size: Size(width, 2400));
      final l10n = figuresWords(tester);
      final edge = KubusGrid.forWidth(width).readingX;
      expect(
          tester
              .getTopLeft(find.descendant(
                  of: _key('analytics-figure-followers'),
                  matching: find.text(l10n.analyticsMetricFollowersLabel)))
              .dx,
          closeTo(edge, .5));
      expect(tester.getTopLeft(_key('analytics-chart')).dx, closeTo(edge, .5));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('another set of figures is one choice away', (tester) async {
    await pumpFigures(tester, api: FiguresApi(filled: true));
    final l10n = figuresWords(tester);
    expect(_key('analytics-figure-comments'), findsNothing);
    await tester.tap(find.text(l10n.analyticsPresetCommunityScopeLabel));
    await settleFigures(tester);
    expect(_key('analytics-figure-comments'), findsOneWidget);
  });

  testWidgets('share and export hand over the figure that stands',
      (tester) async {
    final original = SharePlatform.instance;
    final share = _RecordingShare();
    SharePlatform.instance = share;
    addTearDown(() => SharePlatform.instance = original);
    await pumpFigures(tester, api: FiguresApi(filled: true));
    final l10n = figuresWords(tester);
    await tester.tap(find.byTooltip(l10n.commonShare));
    await settleFigures(tester);
    await tester.tap(find.byTooltip(l10n.analyticsExportAction));
    await settleFigures(tester);
    expect(share.calls, hasLength(2));
    expect(share.calls.first.text, contains(l10n.analyticsPresetProfileTitle));
    final file = share.calls.last.files!.single;
    expect(share.calls.last.fileNameOverrides!.single, endsWith('.csv'));
    final table = await tester.runAsync(file.readAsString);
    expect(table, contains('Date,This period,The period before'));
    expect(find.text(l10n.analyticsScopePrivateLabel), findsOneWidget);
  });

  testWidgets('arrow keys and a touch choose a column, and nothing moves',
      (tester) async {
    await pumpFigures(tester, api: FiguresApi(filled: true));
    final chart = _key('analytics-chart');
    final readout = _key('analytics-chart-readout');
    expect(readout, findsNothing);
    final before = tester.getRect(chart);

    await tester.tapAt(before.centerLeft + const Offset(1, 0));
    await tester.pump();
    expect(readout, findsOneWidget);
    final first = tester.widget<Text>(readout).data;
    expect(tester.getRect(chart), before);

    Focus.of(tester.element(chart)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(tester.widget<Text>(readout).data, isNot(first));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(tester.widget<Text>(readout).data, first);
  });

  testWidgets('a pull reads the counts and the period again', (tester) async {
    final api = FiguresApi(filled: true);
    await pumpFigures(tester, api: api, size: const Size(390, 844));
    await settleFigures(tester);
    api
      ..reads = 0
      ..periods = 0;
    await tester.fling(
        find.byType(CustomScrollView).first, const Offset(0, 500), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settleFigures(tester);
    expect(api.reads, 1);
    expect(api.periods, 2);
  });

  testWidgets('the chart is spoken as one summary', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpFigures(tester, api: FiguresApi(filled: true));
    final l10n = figuresWords(tester);
    expect(
      find.bySemanticsLabel(RegExp('${l10n.analyticsMetricViewsReceivedLabel}, '
          '${l10n.analyticsTimeframeLabel30d}: ')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets(
      'the dates under the chart end on the newest day, none overlapping',
      (tester) async {
    for (final size in const <Size>[
      Size(320, 844),
      Size(390, 844),
      Size(1440, 900),
    ]) {
      await pumpFigures(tester, api: FiguresApi(filled: true), size: size);
      await settleFigures(tester);
      final bars =
          tester.widget<AnalyticsPeriodBars>(find.byType(AnalyticsPeriodBars));
      expect(bars.axisLabels, hasLength(3));
      expect(
        bars.readout(bars.values.length - 1),
        startsWith(bars.axisLabels.last),
      );
      final dates = <Rect>[
        for (final label in bars.axisLabels)
          tester.getRect(find.descendant(
            of: find.byType(AnalyticsPeriodBars),
            matching: find.text(label),
          )),
      ];
      expect(dates[0].right, lessThanOrEqualTo(dates[1].left), reason: '$size');
      expect(dates[1].right, lessThanOrEqualTo(dates[2].left), reason: '$size');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('shared peaks name both days and trim five to the latest three',
      (tester) async {
    await pumpFigures(tester, api: _PeakFiguresApi());
    await settleFigures(tester);

    List<String> peakLabels() {
      final bars =
          tester.widget<AnalyticsPeriodBars>(find.byType(AnalyticsPeriodBars));
      final peak = bars.values.reduce((a, b) => a > b ? a : b);
      return <String>[
        for (var index = 0; index < bars.values.length; index++)
          if (bars.values[index] == peak) bars.readout(index).split(': ').first,
      ];
    }

    String peakDescription(String label) {
      final descriptions = tester
          .widgetList<Text>(find.descendant(
            of: _key('analytics-stands-out'),
            matching: find.byType(Text),
          ))
          .map((text) => text.data ?? '')
          .where((text) => text.contains(label))
          .toList();
      expect(descriptions, hasLength(1));
      return descriptions.single;
    }

    final twoDays = peakLabels();
    expect(twoDays, hasLength(2));
    final bothNamed = peakDescription(twoDays.first);
    expect(bothNamed, contains(twoDays.first));
    expect(bothNamed, contains(twoDays.last));

    await tester.tap(_key('analytics-period-90d'));
    await settleFigures(tester);
    final fiveDays = peakLabels();
    expect(fiveDays, hasLength(5));
    expect(
      peakDescription(fiveDays.last),
      figuresWords(tester).analyticsFindingPeakBody(
          '… ${fiveDays.sublist(fiveDays.length - 3).join(', ')}'),
    );
  });

  testWidgets('ninety columns fit 348 px at text scale 1.3', (tester) async {
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      final errors = await pumpFigures(
        tester,
        api: FiguresApi(filled: true),
        locale: locale,
        textScale: 1.3,
      );
      await tester.tap(_key('analytics-period-90d'));
      await settleFigures(tester);
      expect(
          tester
              .widget<AnalyticsPeriodBars>(find.byType(AnalyticsPeriodBars))
              .values,
          hasLength(90));
      expect(tester.getSize(_key('analytics-chart')).width, 348);
      expect(tester.takeException(), isNull);
      expect(errors, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final size in const <Size>[Size(390, 844), Size(1440, 900)]) {
    testWidgets(
        'switched off stands under its title, inside the margins: $size',
        (tester) async {
      final errors =
          await pumpFigures(tester, api: FiguresApi(), on: false, size: size);
      expect(errors, isEmpty);
      final l10n = figuresWords(tester);
      expect(
        find.byWidgetPredicate((w) =>
            w is KubusSquareTitle && w.title == l10n.analyticsFiguresTitle),
        findsOneWidget,
      );
      expect(find.byType(KubusEmptyState), findsOneWidget);
      final cube = tester.getRect(_key('kubus-empty-open-cube'));
      final words = tester.getRect(find
          .text(l10n.analyticsBlockedDisabledDescription, findRichText: true));
      for (final rect in <Rect>[cube, words]) {
        expect(rect.left, greaterThanOrEqualTo(21));
        expect(rect.right, lessThanOrEqualTo(size.width - 21));
      }
      expect(find.text(l10n.analyticsBlockedOpenSettings), findsOneWidget);
      expect(find.byTooltip(l10n.commonShare), findsNothing);
    });
  }

  testWidgets('under a page with its own head there is no second title',
      (tester) async {
    await pumpFigures(
      tester,
      api: FiguresApi(filled: true),
      child: const _Host(),
    );
    final l10n = figuresWords(tester);
    expect(
      find.byWidgetPredicate((w) =>
          w is KubusSquareTitle && w.title == l10n.analyticsFiguresTitle),
      findsNothing,
    );
    // The host's own Back, and no second one.
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(find.byTooltip(l10n.commonShare), findsOneWidget);
    expect(_key('analytics-chart'), findsOneWidget);
  });
}

class _Host extends StatelessWidget {
  const _Host();

  @override
  Widget build(BuildContext context) => const KubusPage(
        title: 'Studio',
        place: KubusPlace.studio,
        slivers: <Widget>[
          SliverFillRemaining(
            child: UnifiedAnalyticsScreen(
              presetKind: AnalyticsPresetKind.profile,
              embedded: true,
            ),
          ),
        ],
      );
}
