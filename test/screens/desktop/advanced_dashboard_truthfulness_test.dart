import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_artist_studio_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_institution_hub_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/profile_fixtures.dart';
import '../../support/verification_fixtures.dart';

class _StatsOn extends StatsProvider {
  _StatsOn({super.api});

  @override
  bool get analyticsBuildAvailable => true;
}

/// Returns every counter the backend knows, including the achievement
/// reward sum, whether or not the screen asked for it. The dashboards must
/// never present `achievementTokensTotal` as revenue or sales.
class _FakeStatsApi extends StatsApiService {
  int calls = 0;

  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    calls++;
    return StatsSnapshot(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metrics: metrics,
      counters: const <String, int>{
        'achievementTokensTotal': 1250,
        'eventsHosted': 3,
        'visitorsReceived': 42,
        'exhibitionArtworks': 7,
        'artworks': 5,
        'viewsReceived': 900,
        'likesReceived': 64,
      },
      generatedAt: DateTime.utc(2026, 9, 28),
    );
  }
}

UserProfile _owner({bool artist = false, bool institution = false}) {
  return UserProfile(
    id: ProfileFixtures.wallet,
    userId: ProfileFixtures.wallet,
    walletAddress: ProfileFixtures.wallet,
    username: 'galerija',
    displayName: 'Galerija Vžigalica',
    bio: '',
    avatar: '',
    isArtist: artist,
    isInstitution: institution,
    createdAt: ProfileFixtures.fetchedAt,
    updatedAt: ProfileFixtures.fetchedAt,
  );
}

http.Response _json(Object? body) => http.Response(
      jsonEncode(body),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

PortfolioProvider _emptyPortfolioProvider() {
  final api = BackendApiService();
  api.setAuthTokenForTesting('test-token');
  api.setHttpClient(
    MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/artworks' ||
          path == '/api/art-markers/mine' ||
          path == '/api/collections') {
        return _json(<String, Object?>{
          'success': true,
          'data': const <Object?>[],
        });
      }
      if (RegExp(r'^/api/profiles/[^/]+/artworks$').hasMatch(path)) {
        final relationship = request.url.queryParameters['relationship'];
        return _json(<String, Object?>{
          'success': true,
          'relationship': relationship,
          'data': const <Object?>[],
          'pagination': const <String, Object?>{
            'limit': 24,
            'offset': 0,
            'total': 0,
          },
        });
      }
      if (path == '/api/exhibitions') {
        return _json(<String, Object?>{
          'success': true,
          'data': <String, Object?>{'exhibitions': const <Object?>[]},
        });
      }
      throw StateError(
        'Unexpected request: ${request.method} ${request.url}',
      );
    }),
  );
  return PortfolioProvider(api: api);
}

Future<void> _pumpDashboard(
  WidgetTester tester, {
  required Widget child,
  required String onboardingKey,
  required UserProfile owner,
  required _FakeStatsApi api,
  List<InheritedProvider<Object?>> extraProviders = const [],
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    '${onboardingKey}_onboarding_completed': true,
  });
  final priorOnError = FlutterError.onError;
  final renderErrors = await pumpProductSurface(
    tester,
    size: const Size(1440, 900),
    signedInProfile: owner,
    extraProviders: [
      ChangeNotifierProvider<StatsProvider>(
        create: (_) => StatsProvider(api: api),
      ),
      ...extraProviders,
    ],
    child: child,
  );
  await tester.pump(const Duration(milliseconds: 200));
  // Restore before expect(): the harness collects errors until teardown,
  // and a failing expect under its handler hangs the binding.
  FlutterError.onError = priorOnError;
  expect(renderErrors, isEmpty);
}

void main() {
  test('institution dashboard metrics carry no revenue source', () {
    expect(
        institutionDashboardMetrics, isNot(contains('achievementTokensTotal')));
    expect(institutionDashboardMetrics, [
      'eventsHosted',
      'visitorsReceived',
      'exhibitionArtworks',
    ]);
  });

  testWidgets(
      'Institution desktop panel: no "Revenue", no KUB8, achievement '
      'reward sum never shown; programme counters are labelled truthfully',
      (tester) async {
    final api = _FakeStatsApi();
    await _pumpDashboard(
      tester,
      child: const DesktopInstitutionHubScreen(),
      onboardingKey: 'Institution Hub',
      owner: _owner(institution: true),
      api: api,
      // The counters stand on the hub of a member of an institution.
      extraProviders: [
        ChangeNotifierProvider<AccountVerificationProvider>.value(
          value: await readyVerificationProvider(
            verificationState(institutionIds: const ['inst-1']),
          ),
        ),
      ],
    );

    expect(api.calls, greaterThan(0), reason: 'panel reads real counters');
    expect(find.textContaining('Revenue'), findsNothing);
    expect(find.textContaining('KUB8'), findsNothing);
    expect(find.text('1250'), findsNothing);
    expect(find.text('0 KUB8'), findsNothing);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Programme page views'), findsOneWidget);
    expect(find.text('Visitors'), findsNothing,
        reason: 'page views are not physical visitors');
  });

  testWidgets('Artist Studio desktop panel: real counters sit below making',
      (tester) async {
    final api = _FakeStatsApi();
    final portfolio = _emptyPortfolioProvider();
    final verification = await readyVerificationProvider(
      verificationState(accountId: ProfileFixtures.wallet, artist: true),
    );
    addTearDown(portfolio.dispose);
    addTearDown(verification.dispose);
    await _pumpDashboard(
      tester,
      child: const DesktopArtistStudioScreen(),
      onboardingKey: 'Artist Studio',
      owner: _owner(artist: true),
      api: api,
      extraProviders: [
        // Studio reads nothing where usage numbers are off, as in a test build.
        ChangeNotifierProvider<StatsProvider>(
          create: (_) => _StatsOn(api: api),
        ),
        ChangeNotifierProvider<PortfolioProvider>.value(value: portfolio),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
          value: verification,
        ),
      ],
    );

    expect(api.calls, greaterThan(0), reason: 'studio reads its real counters');
    expect(find.textContaining('Sales'), findsNothing);
    expect(find.textContaining('KUB8'), findsNothing);
    expect(find.text('1250'), findsNothing);
    expect(find.text('No recent activity'), findsNothing);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('900'), findsOneWidget);
    expect(find.text('64'), findsOneWidget);

    final studio = find.byType(DesktopArtistStudioScreen);
    final l10n = AppLocalizations.of(tester.element(studio))!;
    expect(find.text(l10n.desktopArtistStudioStatArtworks), findsOneWidget);
    expect(find.text(l10n.desktopArtistStudioStatViews), findsOneWidget);
    expect(find.text(l10n.desktopArtistStudioStatLikes), findsOneWidget);
    await tester.ensureVisible(find.text('900'));
    await tester.pump();
    final making = tester.getRect(
      find.byKey(const ValueKey<String>('cube:studio-new-work')),
    );
    final firstNumber = tester.getRect(find.text('900'));
    expect(making.bottom, lessThan(firstNumber.top));
  });
}
