import 'package:art_kubus/features/analytics/analytics_presets.dart';
import 'package:art_kubus/features/analytics/analytics_time.dart';
import 'package:art_kubus/features/analytics/unified_analytics_screen.dart';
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
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';

class FiguresStats extends StatsProvider {
  FiguresStats(StatsApiService api) : super(api: api);
  @override
  bool get analyticsBuildAvailable => true;
}

class FiguresConfig extends ConfigProvider {
  FiguresConfig([this.on = true]);
  final bool on;
  @override
  bool get enableAnalytics => on;
}

class FiguresApi implements StatsApiService {
  FiguresApi({this.filled = false});

  /// Whether the periods hold anything.
  bool filled;
  bool offline = false;
  int reads = 0;
  int periods = 0;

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
      counters: filled
          ? const {
              'viewsReceived': 1284,
              'likesReceived': 96,
              'followers': 41,
              'posts': 7,
            }
          : const {'followers': 7},
      generatedAt: DateTime.now(),
    );
  }

  @override
  Future<StatsSnapshot> fetchOwnerSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String? groupBy,
  }) =>
      fetchSnapshot(
        entityType: entityType,
        entityId: entityId,
        metrics: metrics,
        scope: 'public',
        groupBy: groupBy,
        forceRefresh: true,
      );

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
    final window = AnalyticsTimeWindow.resolve(timeframe: timeframe);
    final current = DateTime.parse(to!).isAfter(window.previousTo);
    final end = DateTime.parse(to);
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
        if (filled)
          for (var i = 0; i < window.expectedPoints; i++)
            if (i % 5 != 3)
              StatsSeriesPoint(
                t: end.subtract(window.step * (i + 1)),
                v: current ? 2 + (i * 7) % 11 : 1 + (i * 5) % 9,
                g: null,
              ),
      ],
      generatedAt: DateTime.now(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The page as the app pushes it, for a signed-in owner.
Future<List<String>> pumpFigures(
  WidgetTester tester, {
  required FiguresApi api,
  bool on = true,
  Size size = const Size(390, 2400),
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  Widget? child,
  List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final stats = FiguresStats(api);
  addTearDown(stats.dispose);
  final config = FiguresConfig(on);
  addTearDown(config.dispose);
  final onError = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child ??
        const UnifiedAnalyticsScreen(
          presetKind: AnalyticsPresetKind.profile,
          availablePresetKinds: <AnalyticsPresetKind>[
            AnalyticsPresetKind.profile,
            AnalyticsPresetKind.community,
          ],
        ),
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    signedInProfile: qaOwner(isArtist: true),
    extraProviders: [
      ChangeNotifierProvider<ConfigProvider>.value(value: config),
      ChangeNotifierProvider<StatsProvider>.value(value: stats),
      ChangeNotifierProvider<AnalyticsFiltersProvider>(
          create: (_) => AnalyticsFiltersProvider()),
      ChangeNotifierProvider<AccountVerificationProvider>(
          create: (_) => AccountVerificationProvider()),
      ...extraProviders,
    ],
  );
  FlutterError.onError = onError;
  return errors;
}

AppLocalizations figuresWords(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(UnifiedAnalyticsScreen)))!;

/// Loading squares never settle, so a fixed number of frames.
Future<void> settleFigures(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}
