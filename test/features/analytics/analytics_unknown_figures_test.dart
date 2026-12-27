import 'package:art_kubus/features/analytics/analytics_presets.dart';
import 'package:art_kubus/features/analytics/unified_analytics_screen.dart';
import 'package:art_kubus/features/analytics/widgets/analytics_overview_grid.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

class _Stats extends StatsProvider {
  _Stats(StatsApiService api) : super(api: api);
  @override
  bool get analyticsBuildAvailable => true;
}

class _Asked extends ConfigProvider {
  @override
  bool get enableAnalytics => true;
}

class _Api implements StatsApiService {
  bool offline = false;
  int reads = 0;

  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    reads++;
    if (offline) throw StateError('offline');
    return StatsSnapshot(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metrics: const ['posts'],
      counters: const {'followers': 7},
      generatedAt: DateTime.now(),
    );
  }

  int periods = 0;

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
    if (offline) throw StateError('offline');
    periods++;
    return StatsSeries(
      entityType: entityType,
      entityId: entityId,
      metric: metric,
      bucket: bucket,
      scope: scope,
      from: null,
      to: null,
      groupBy: groupBy,
      series: const [],
      generatedAt: DateTime.now(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AppLocalizations> _open(WidgetTester tester, _Api api) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final stats = _Stats(api);
  addTearDown(stats.dispose);
  final config = _Asked();
  addTearDown(config.dispose);
  final onError = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child:
        const UnifiedAnalyticsScreen(presetKind: AnalyticsPresetKind.profile),
    size: const Size(390, 2400),
    signedInProfile: qaOwner(isArtist: true),
    extraProviders: [
      ChangeNotifierProvider<ConfigProvider>.value(value: config),
      ChangeNotifierProvider<StatsProvider>.value(value: stats),
      ChangeNotifierProvider<AnalyticsFiltersProvider>(
          create: (_) => AnalyticsFiltersProvider()),
      ChangeNotifierProvider<AccountVerificationProvider>(
          create: (_) => AccountVerificationProvider()),
    ],
  );
  FlutterError.onError = onError;
  return AppLocalizations.of(
      tester.element(find.byType(UnifiedAnalyticsScreen)))!;
}

void main() {
  testWidgets('a figure nobody counted is a dash, a counted one is itself',
      (tester) async {
    await _open(tester, _Api());
    Finder shown(String text) => find.descendant(
        of: find.byType(AnalyticsOverviewGrid), matching: find.text(text));
    expect(shown('7'), findsOneWidget);
    expect(shown('\u2013'), findsWidgets);
    // Asked for and absent from the answer means counted and none.
    expect(shown('0'), findsOneWidget);
  });

  testWidgets('figures that did not load are said and read again',
      (tester) async {
    final api = _Api()..offline = true;
    final l10n = await _open(tester, api);
    expect(find.byType(AnalyticsOverviewGrid), findsNothing);
    final failed = find.text(l10n.commonDidNotLoad);
    expect(failed, findsNWidgets(2), reason: 'the figures and the trend');
    expect(find.text('0'), findsNothing);
    api
      ..offline = false
      ..reads = 0;
    await tester.tap(find.text(l10n.commonRetry).first);
    await tester.pump();
    await tester.pump();
    expect(api.reads, 1);
    expect(find.byType(AnalyticsOverviewGrid), findsOneWidget);
    expect(failed, findsOneWidget);
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(api.periods, 2);
    expect(failed, findsNothing);
    expect(find.text(l10n.analyticsComparisonTotal), findsOneWidget);
  });
}
