import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/screens/web3/institution/institution_reach_screen.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'product_surface_harness.dart';
import 'verification_fixtures.dart';

const String reachAccount = 'reach-account-7';

UserProfile reachProfile() => UserProfile(
      id: 'reach-profile',
      userId: reachAccount,
      walletAddress: '',
      username: 'reach-account',
      displayName: 'Reach account',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    );

class ReachStats extends StatsApiService {
  ReachStats({
    this.failSnapshot = false,
    this.failSeries = false,
    this.zero = false,
    this.noCurrentGroups = false,
    this.rich = false,
    this.viewsUncounted = false,
    this.includeEngagement = false,
    this.onlyBefore = false,
  });

  /// A whole period of numbers, for the pictures.
  final bool rich;

  /// The server says it did not count the views.
  final bool viewsUncounted;

  /// Include one series-capable secondary count for accessibility tests.
  final bool includeEngagement;

  /// Everything happened in the period before this one.
  final bool onlyBefore;

  final bool failSnapshot;
  bool failSeries;
  final bool zero;
  final bool noCurrentGroups;
  final List<String> entityIds = <String>[];
  int snapshotRequests = 0;
  int seriesRequests = 0;

  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const <String>[],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    entityIds.add(entityId);
    snapshotRequests += 1;
    if (failSnapshot) throw StateError('read failed');
    return StatsSnapshot(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metrics: metrics,
      counters: <String, int>{
        'viewsReceived': zero ? 0 : (rich ? 12840 : 100),
        'eventsHosted': zero ? 0 : 2,
        'exhibitions': zero ? 0 : 1,
        if (includeEngagement) 'engagement': zero ? 0 : 9,
      },
      uncountedMetrics: <String>[
        if (viewsUncounted) 'viewsReceived',
        if (!includeEngagement) 'engagement',
        'exhibitionArtworks',
      ],
      generatedAt: DateTime.utc(2026, 12, 24),
    );
  }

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
    entityIds.add(entityId);
    seriesRequests += 1;
    if (failSeries) throw StateError('read failed');
    final start = DateTime.tryParse(from ?? '') ?? DateTime.utc(2026, 12, 1);
    final points = <StatsSeriesPoint>[];
    final end = DateTime.tryParse(to ?? '') ?? DateTime.now();
    final quiet = onlyBefore &&
        timeframe != 'all' &&
        end.isAfter(DateTime.now().subtract(const Duration(days: 2)));
    if (!zero && !quiet) {
      if (rich && timeframe != 'all') {
        final step = bucket == 'hour'
            ? const Duration(hours: 1)
            : const Duration(days: 1);
        var n = 0;
        for (var t = start; t.isBefore(end); t = t.add(step)) {
          n++;
          points.addAll(<StatsSeriesPoint>[
            StatsSeriesPoint(t: t, v: (n * 7) % 13, g: 'event'),
            StatsSeriesPoint(t: t, v: (n * 5) % 9, g: 'exhibition'),
            StatsSeriesPoint(t: t, v: (n * 3) % 17, g: 'artwork'),
            StatsSeriesPoint(t: t, v: n % 3, g: 'post'),
          ]);
        }
      } else if (timeframe == 'all') {
        points.addAll(<StatsSeriesPoint>[
          StatsSeriesPoint(
            t: DateTime.utc(2026, 1, 1),
            v: 6000,
            g: 'event',
          ),
          StatsSeriesPoint(
            t: DateTime.utc(2026, 1, 1),
            v: 6000,
            g: 'exhibition',
          ),
          StatsSeriesPoint(
            t: DateTime.utc(2026, 1, 1),
            v: 6000,
            g: 'artwork',
          ),
          StatsSeriesPoint(
            t: DateTime.utc(2026, 1, 1),
            v: 6000,
            g: 'post',
          ),
        ]);
      } else if (metric == 'viewsReceived' && !noCurrentGroups) {
        points.addAll(<StatsSeriesPoint>[
          StatsSeriesPoint(
              t: start.add(const Duration(hours: 1)), v: 3, g: 'event'),
          StatsSeriesPoint(
            t: start.add(const Duration(hours: 1)),
            v: 2,
            g: 'exhibition',
          ),
          StatsSeriesPoint(
            t: start.add(const Duration(hours: 1)),
            v: 4,
            g: 'artwork',
          ),
          StatsSeriesPoint(
              t: start.add(const Duration(hours: 1)), v: 1, g: 'post'),
        ]);
      } else {
        points.add(
          StatsSeriesPoint(
            t: start.add(const Duration(hours: 1)),
            v: 3,
            g: null,
          ),
        );
      }
    }
    return StatsSeries(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metric: metric,
      bucket: bucket,
      from: from == null ? null : DateTime.tryParse(from),
      to: to == null ? null : DateTime.tryParse(to),
      groupBy: groupBy,
      series: points,
      generatedAt: DateTime.utc(2026, 12, 24),
    );
  }
}

/// The numbers are part of this build, as in every released one.
class _Stats extends StatsProvider {
  _Stats(StatsApiService api) : super(api: api);

  @override
  bool get analyticsBuildAvailable => true;
}

class _Config extends ConfigProvider {
  @override
  bool get enableAnalytics => true;
}

/// Reach in one of its states, on the shared page surface.
Future<List<String>> mountReach(
  WidgetTester tester, {
  required Size size,
  UserProfile? profile,
  AccountVerificationProvider? verification,
  ReachStats? statsApi,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  double textScale = 1,
  bool embedded = false,
  GlobalKey? boundary,
}) async {
  final statsProvider = statsApi == null ? null : _Stats(statsApi);
  if (statsProvider != null) addTearDown(statsProvider.dispose);
  final extraProviders = <SingleChildWidget>[
    if (verification != null)
      ChangeNotifierProvider<AccountVerificationProvider>.value(
        value: verification,
      ),
    if (statsProvider != null)
      ChangeNotifierProvider<StatsProvider>.value(
        value: statsProvider,
      ),
    ChangeNotifierProvider<ConfigProvider>(create: (_) => _Config()),
    ChangeNotifierProvider<AnalyticsFiltersProvider>(
      create: (_) => AnalyticsFiltersProvider(),
    ),
  ];
  // The harness keeps Flutter's error handler; a failing check needs it back.
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    brightness: brightness,
    locale: locale,
    signedInProfile: profile,
    extraProviders: extraProviders,
    child: RepaintBoundary(
      key: boundary,
      child: InstitutionReachScreen(embedded: embedded),
    ),
    settle: const Duration(milliseconds: 100),
    textScale: textScale,
  );
  FlutterError.onError = prior;
  for (var index = 0; index < 6; index += 1) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return errors;
}

Future<AccountVerificationProvider> reachMember() async =>
    readyVerificationProvider(
      verificationState(
          accountId: reachAccount, institutionIds: const <String>['inst']),
    );
