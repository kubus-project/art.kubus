import 'dart:convert';
import 'dart:ui' as ui;

import 'package:art_kubus/features/analytics/analytics_export.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/charts/square_bars.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

import '../../support/account_session_fixture.dart';
import '../../support/qa_font_loader.dart';
import '../../support/reach_harness.dart';

class _RecordingShare extends SharePlatform {
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return const ShareResult('file', ShareResultStatus.success);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('guest sees sign in and no wallet, token, DAO or connect copy',
      (tester) async {
    final errors = await mountReach(
      tester,
      size: const Size(390, 844),
    );
    expect(errors, isEmpty);
    expect(find.text('Sign in'), findsWidgets);

    final rendered = tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data ?? '')
        .join(' ')
        .toLowerCase();
    expect(rendered, isNot(contains('wallet')));
    expect(rendered, isNot(contains('token')));
    expect(rendered, isNot(contains('dao')));
    expect(rendered, isNot(contains('connect')));
  });

  testWidgets('uses the account id and never renders unknown totals as zero',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final api = ReachStats();
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: api,
    );
    expect(errors, isEmpty);

    expect(api.entityIds, isNotEmpty);
    expect(api.entityIds.every((id) => id == reachAccount), isTrue);
    expect(find.text('100'), findsOneWidget);
    expect(find.textContaining('Visitor'), findsNothing);
    expect(find.textContaining('works in exhibitions'), findsNothing);
    expect(find.textContaining('KUB8'), findsNothing);
    expect(find.textContaining('DAO'), findsNothing);
  });

  testWidgets('failed totals show Retry without a zero', (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(failSnapshot: true),
    );
    expect(errors, isEmpty);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    // A screen reader is told that the read failed.
    expect(
        find.ancestor(
            of: find.text('Retry'),
            matching: find.byWidgetPredicate((widget) =>
                widget is Semantics && widget.properties.liveRegion == true)),
        findsOneWidget);
    expect(find.text('0'), findsNothing);
    for (final heading in <String>['In all', 'Over time']) {
      expect(find.text(heading), findsNothing, reason: heading);
    }
    expect(find.byTooltip('Share the numbers'), findsNothing);
  });

  testWidgets('a failed series hides the reach page and Retry reads again',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final api = ReachStats(failSeries: true);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: api,
    );
    expect(errors, isEmpty);
    expect(api.snapshotRequests, greaterThan(0));
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('100'), findsNothing);
    expect(find.text('In all'), findsNothing);
    expect(find.text('Over time'), findsNothing);
    expect(
      find.text('Events and exhibitions your account hosts'),
      findsNothing,
    );
    expect(find.text('Where the views are'), findsNothing);
    expect(find.byType(SquareBars), findsNothing);
    expect(find.byTooltip('Share the numbers'), findsNothing);
    expect(find.text('Export as CSV'), findsNothing);

    final failedSeriesRequests = api.seriesRequests;
    final failedSnapshotRequests = api.snapshotRequests;
    api.failSeries = false;
    await tester.tap(find.text('Retry'));
    for (var index = 0; index < 8; index += 1) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(api.seriesRequests, greaterThan(failedSeriesRequests));
    expect(api.snapshotRequests, greaterThan(failedSnapshotRequests));
    expect(find.text('This did not load.'), findsNothing);
    expect(find.text('100'), findsOneWidget);
    expect(find.byType(SquareBars), findsOneWidget);
  });

  test('all-time reach fixtures include current totals for every kind',
      () async {
    final api = ReachStats(rich: true);
    final current = await api.fetchSeries(
      entityType: 'user',
      entityId: reachAccount,
      metric: 'viewsReceived',
      bucket: 'day',
      timeframe: '30d',
      from: '2026-11-25T00:00:00.000Z',
      to: '2026-12-25T00:00:00.000Z',
      groupBy: 'targetType',
      scope: 'private',
    );
    final allTime = await api.fetchSeries(
      entityType: 'user',
      entityId: reachAccount,
      metric: 'viewsReceived',
      bucket: 'month',
      timeframe: 'all',
      from: '2026-01-01T00:00:00.000Z',
      to: '2026-12-25T00:00:00.000Z',
      groupBy: 'targetType',
      scope: 'private',
    );
    final currentTotals = <String, int>{};
    final allTimeTotals = <String, int>{};
    for (final point in current.series) {
      final kind = point.g;
      if (kind != null) {
        currentTotals[kind] = (currentTotals[kind] ?? 0) + point.v;
      }
    }
    for (final point in allTime.series) {
      final kind = point.g;
      if (kind != null) {
        allTimeTotals[kind] = (allTimeTotals[kind] ?? 0) + point.v;
      }
    }

    expect(
      currentTotals.keys,
      unorderedEquals(
        const <String>['event', 'exhibition', 'artwork', 'post'],
      ),
    );
    for (final entry in currentTotals.entries) {
      expect(
        allTimeTotals[entry.key] ?? 0,
        greaterThanOrEqualTo(entry.value),
        reason: entry.key,
      );
    }
  });

  testWidgets('views of events and exhibitions name those two kinds only',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1600),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(),
    );
    expect(errors, isEmpty);
    expect(find.text('Where the views are'), findsOneWidget);
    expect(find.text('Works'), findsNothing);
    expect(find.text('Posts'), findsNothing);
    expect(find.text('30 days'), findsOneWidget);
    expect(find.text('30D'), findsNothing);
  });

  testWidgets('Slovene writes dates and percentages in the Slovene way',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1600),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(),
      locale: const Locale('sl'),
    );
    expect(errors, isEmpty);
    expect(find.text('30 dni'), findsOneWidget);
    expect(find.text('0,0\u00a0%'), findsOneWidget);
    final bars = tester.widget<SquareBars>(find.byType(SquareBars));
    expect(bars.labels, everyElement(isNot(contains('/'))));
  });

  testWidgets('Slovene share text and CSV use the 7-day chart labels',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1600),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(),
      locale: const Locale('sl'),
    );
    expect(errors, isEmpty);

    final filters = tester
        .element(find.byType(SquareBars))
        .read<AnalyticsFiltersProvider>();
    filters.setTimeframeFor(
      AnalyticsFiltersProvider.institutionContextKey,
      '7d',
    );
    for (var index = 0; index < 8; index += 1) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final bars = tester.widget<SquareBars>(find.byType(SquareBars));
    expect(bars.timeframe, '7d');
    expect(bars.labels, hasLength(7));
    expect(find.text('7 dni'), findsOneWidget);
    final sloveneWeekdays = <String>{
      for (var weekday = 1; weekday <= 7; weekday += 1)
        DateFormat.E('sl').format(DateTime.utc(2026, 12, 20 + weekday)),
    };
    expect(bars.labels, everyElement(isIn(sloveneWeekdays)));

    final l10n = AppLocalizationsSl();
    final shareText = AnalyticsExport.summaryText(
      title: l10n.hubCubeReach,
      metricLabel: l10n.reachViewsProgramme,
      timeframe: '7d',
      totalValue: '18',
      changeValue: '+12,5 %',
      l10n: l10n,
    );
    expect(
      shareText,
      contains(l10n.analyticsSharePeriodValue(l10n.reachPeriod7d)),
    );
    expect(shareText, isNot(contains('7D')));

    // The saved table names whole dates, not the short words of the drawing.
    final original = SharePlatform.instance;
    final share = _RecordingShare();
    SharePlatform.instance = share;
    addTearDown(() => SharePlatform.instance = original);
    await tester.tap(find.byTooltip(l10n.reachShareNumbers));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.reachExportCsv));
    await tester.pumpAndSettle();
    final bytes =
        await tester.runAsync(share.calls.single.files!.single.readAsBytes);
    final lines = utf8.decode(bytes!).trim().split('\n');
    expect(lines.first, contains('Datum,To obdobje,Prejšnje obdobje'));
    expect(lines.skip(1), hasLength(7));
    expect(
      lines.skip(1),
      everyElement(matches(RegExp(r'^\d{4}-\d{2}-\d{2},\d+,\d+$'))),
    );
  });

  testWidgets('selected totals expose selection without writing it in labels',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1600),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(includeEngagement: true),
    );
    expect(errors, isEmpty);
    final semantics = tester.ensureSemantics();
    final l10n = AppLocalizations.of(tester.element(find.byType(SquareBars)))!;

    void expectSelectedTotal(Finder finder, String itemLabel) {
      expect(finder, findsOneWidget);
      final node = tester.getSemantics(finder);
      expect(node.label, contains(itemLabel));
      expect(RegExp(r'\d').hasMatch(node.label), isTrue);
      expect(node.label.toLowerCase(), isNot(contains('selected')));
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.flagsCollection.isSelected, ui.Tristate.isTrue);
    }

    expectSelectedTotal(
      find.bySemanticsLabel(RegExp(', ${l10n.reachViewsProgramme}')),
      l10n.reachViewsProgramme,
    );
    await tester.tap(find.textContaining(l10n.analyticsMetricEngagementLabel));
    for (var index = 0; index < 8; index += 1) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expectSelectedTotal(
      find.bySemanticsLabel(RegExp(', ${l10n.analyticsMetricEngagementLabel}')),
      l10n.analyticsMetricEngagementLabel,
    );
    semantics.dispose();
  });

  testWidgets('Over time names the total selected above it', (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1600),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(includeEngagement: true),
    );
    expect(errors, isEmpty);

    Finder overTimeColumn() {
      final overTime = find.text('Over time');
      return find.ancestor(of: overTime, matching: find.byType(Column)).first;
    }

    String countUnderOverTime() {
      final words = tester
          .widgetList<Text>(
            find.descendant(
              of: overTimeColumn(),
              matching: find.byType(Text),
            ),
          )
          .map((text) => text.data ?? '')
          .toList();
      expect(words, hasLength(2));
      return words[1];
    }

    final firstCount = countUnderOverTime();
    final l10n = AppLocalizations.of(tester.element(find.byType(SquareBars)))!;
    final engagement = find.textContaining(l10n.analyticsMetricEngagementLabel);
    await tester.ensureVisible(engagement);
    await tester.tap(engagement);
    for (var index = 0; index < 8; index += 1) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final plotCount = find.descendant(
      of: overTimeColumn(),
      matching: find.text(l10n.analyticsMetricEngagementLabel),
    );
    expect(plotCount, findsOneWidget);
    expect(
      tester.getTopLeft(plotCount).dy,
      greaterThan(tester.getTopLeft(find.text(l10n.reachOverTime)).dy),
    );
    expect(countUnderOverTime(), l10n.analyticsMetricEngagementLabel);
    expect(countUnderOverTime(), isNot(firstCount));
  });

  testWidgets('successful all-zero reads have no chart', (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(zero: true),
    );
    expect(errors, isEmpty);
    expect(find.text('Nothing counted yet.'), findsOneWidget);
    expect(find.byType(SquareBars), findsNothing);
  });

  testWidgets('views nobody counted are not called nothing', (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(zero: true, viewsUncounted: true),
    );
    expect(errors, isEmpty);
    expect(find.text('Nothing counted yet.'), findsNothing);
  });

  testWidgets('the share sheet closes when another account signs in',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(),
    );
    expect(errors, isEmpty);
    await tester.tap(find.byTooltip('Share the numbers'));
    await tester.pumpAndSettle();
    expect(find.text('Export as CSV'), findsOneWidget);

    AccountSessionFixture.start(accountId: 'another-account');
    tester
        .element(find.byType(SquareBars))
        .read<ProfileProvider>()
        .setCurrentUser(reachProfile().copyWith(userId: 'another-account'));
    addTearDown(AccountSessionFixture.end);
    await tester.pumpAndSettle();
    expect(find.text('Export as CSV'), findsNothing);
  });

  testWidgets('the period sheet closes when another account signs in',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(),
    );
    expect(errors, isEmpty);
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(find.text('90 days'), findsOneWidget);

    AccountSessionFixture.start(accountId: 'another-account');
    tester
        .element(find.byType(SquareBars))
        .read<ProfileProvider>()
        .setCurrentUser(reachProfile().copyWith(userId: 'another-account'));
    addTearDown(AccountSessionFixture.end);
    await tester.pumpAndSettle();
    expect(find.text('90 days'), findsNothing);
  });

  testWidgets('views of the public work leave events and exhibitions out',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1600),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(),
    );
    expect(errors, isEmpty);
    final l10n = AppLocalizations.of(tester.element(find.byType(SquareBars)))!;
    final events = find.text(l10n.reachEventsLabel).evaluate().length;
    final exhibitions = find.text(l10n.reachExhibitionsLabel).evaluate().length;

    await tester.tap(find.textContaining(l10n.reachViewsAll));
    await tester.pumpAndSettle();
    expect(find.text(l10n.reachWorksLabel), findsOneWidget);
    expect(find.text(l10n.reachPostsLabel), findsOneWidget);
    expect(find.text(l10n.reachEventsLabel), findsNWidgets(events - 1));
    expect(
        find.text(l10n.reachExhibitionsLabel), findsNWidgets(exhibitions - 1));
  });

  testWidgets('a quiet period after a busy one can still be shared',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1600),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(onlyBefore: true),
    );
    expect(errors, isEmpty);
    await tester.tap(find.byTooltip('Share the numbers'));
    await tester.pumpAndSettle();
    expect(find.text('Export as CSV'), findsOneWidget);
  });

  testWidgets('empty target groups do not become zero breakdown rows',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(390, 1100),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(noCurrentGroups: true),
    );
    expect(errors, isEmpty);
    expect(find.text('Where the views are'), findsNothing);
  });

  testWidgets('desktop places the period facts and breakdown beside the chart',
      (tester) async {
    final verification = await reachMember();
    addTearDown(verification.dispose);
    final errors = await mountReach(
      tester,
      size: const Size(1440, 1000),
      profile: reachProfile(),
      verification: verification,
      statsApi: ReachStats(),
    );
    expect(errors, isEmpty);
    expect(find.byType(SquareBars), findsOneWidget);
    expect(find.text('Where the views are'), findsOneWidget);
    final chart = tester.getRect(find.byType(SquareBars));
    final facts = tester.getRect(find.text('This period'));
    expect(facts.left, greaterThan(chart.right));
    expect(facts.top, lessThan(chart.top));
  });
}
