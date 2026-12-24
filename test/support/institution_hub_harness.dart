import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/account_verification.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/stats/stats_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import 'package:art_kubus/providers/stats_provider.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/stats_api_service.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_session_fixture.dart';
import 'product_surface_harness.dart';
import 'verification_fixtures.dart';

const String cukrarna = '11111111-1111-4111-8111-111111111111';
const String museum = '22222222-2222-4222-8222-222222222222';
const String region = '77777777-7777-4777-8777-777777777777';
const String house = '88888888-8888-4888-8888-888888888888';
const String modern = '99999999-9999-4999-8999-999999999999';

const Map<String, String> institutionNames = {
  cukrarna: 'Cukrarna',
  museum: 'Mestni muzej',
  region: 'Pokrajinski muzej',
  house: 'Invented house',
  modern: 'Museum of Contemporary Art',
};

/// The public and own-programme reads of the hub, answered from a list.
class HubServer {
  HubServer({
    this.events = const [],
    this.exhibitions = const [],
    this.failEvents = false,
    this.failExhibitions = false,
    this.hosted = const [],
    this.failHosted = false,
    this.venueShows = const [],
    this.failVenue = false,
    this.hold,
    this.holdWithdraw,
    this.promotion = 'on',
  });

  /// The promotion policy read: `on`, `off` or `refused`.
  String promotion;

  List<Map<String, Object?>> events;
  List<Map<String, Object?>> exhibitions;
  bool failEvents;
  bool failExhibitions;

  /// The answer of the event list asked for one host: the member's own.
  List<Map<String, Object?>> hosted;
  bool failHosted;

  /// The public shows of the venue asked for.
  List<Map<String, Object?>> venueShows;
  bool failVenue;

  /// When set, a withdrawal waits for it.
  Completer<void>? holdWithdraw;

  /// The addresses asked, with their query.
  final List<Uri> uris = <Uri>[];

  /// When set, both reads wait for it and answer with what stood at the call.
  Completer<void>? hold;
  final List<String> requests = <String>[];

  void install() {
    final api = BackendApiService();
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      requests.add('${request.method} $path');
      uris.add(request.url);
      const headers = {'content-type': 'application/json'};
      final programme =
          path.startsWith('/api/institutions/') && path.endsWith('/events');
      if (programme || path == '/api/exhibitions') {
        final failed = programme ? failEvents : failExhibitions;
        final body = jsonEncode(programme
            ? {
                'success': true,
                'events': events,
                'pagination': {'hasMore': false},
              }
            : {
                'success': true,
                'data': {'exhibitions': exhibitions},
              });
        await hold?.future;
        return failed
            ? http.Response('', 500, headers: headers)
            : http.Response.bytes(utf8.encode(body), 200, headers: headers);
      }
      if (path == '/api/app/promotion-config') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'enabled': promotion == 'on',
              'paymentMethods': {
                'fiat': {'enabled': promotion != 'refused'},
                'kub8': {'enabled': false},
              },
            },
          }),
          promotion == 'refused' ? 403 : 200,
          headers: headers,
        );
      }
      if (path == '/api/public-map/venues') {
        final id = request.url.queryParameters['institutionId'];
        return failVenue
            ? http.Response('', 500, headers: headers)
            : http.Response.bytes(
                utf8.encode(jsonEncode({
                  'success': true,
                  'data': {
                    'venues': [
                      if (venueShows.isNotEmpty)
                        {
                          'markerId': '33333333-3333-4333-8333-333333333333',
                          'institutionId': id,
                          'name': 'Cukrarna',
                          'lat': 46.05,
                          'lng': 14.5,
                          'items': venueShows,
                        },
                    ],
                  },
                })),
                200,
                headers: headers,
              );
      }
      if (path.endsWith('/withdraw')) {
        await holdWithdraw?.future;
        return http.Response('{"success":true}', 200, headers: headers);
      }
      if (path == '/api/events' &&
          request.url.queryParameters.containsKey('hostUserId')) {
        return failHosted
            ? http.Response('', 500, headers: headers)
            : http.Response.bytes(
                utf8.encode(jsonEncode({
                  'success': true,
                  'data': {'events': hosted},
                })),
                200,
                headers: headers,
              );
      }
      if (path == '/api/events') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'events': events}
          }),
          200,
          headers: headers,
        );
      }
      return http.Response('', 404, headers: headers);
    }));
    addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
  }
}

String _day(int offset) =>
    DateTime.now().toUtc().add(Duration(days: offset)).toIso8601String();

Map<String, Object?> openEvent(String id, String title) => {
      'id': id,
      'title': title,
      'starts_at': _day(-1),
      'ends_at': _day(2),
      'status': 'published',
    };

Map<String, Object?> openExhibition(
  String id,
  String title, {
  String? institution = cukrarna,
  int works = 8,
  String role = 'owner',
}) =>
    {
      'id': id,
      'title': title,
      'startsAt': _day(-5),
      'endsAt': _day(28),
      'status': 'published',
      'myRole': role,
      'artworkIds': [for (var i = 0; i < works; i++) 'work-$i'],
      if (institution != null)
        'venueInstitution': {'id': institution, 'name': 'Cukrarna'},
    };

/// A show at the venue, as the public venue read answers it.
Map<String, Object?> venueShow(String id, String title, {String? status}) => {
      'id': id,
      'type': 'exhibition',
      'title': title,
      'startsOn': _day(-5).split('T').first,
      'endsOn': _day(28).split('T').first,
      'scheduleStatus': status ?? 'scheduled',
    };

/// One of the member's own events, as the public list answers it.
Map<String, Object?> hostedEvent(
  String id,
  String title, {
  String host = 'acc-test',
  String? venue,
}) =>
    {
      ...openEvent(id, title),
      'host': <String, Object?>{'id': host},
      if (venue != null)
        'venue': <String, Object?>{'id': venue, 'name': 'Elsewhere'},
    };

class _Markers implements MarkerBackendApi {
  _Markers(this.count);

  final int count;

  @override
  String? getAuthToken() => 'token';

  @override
  Future<List<ArtMarker>> getMyArtMarkers() async => [
        for (var i = 0; i < count; i++)
          ArtMarker.fromMap({
            'id': 'marker-$i',
            'name': 'Marker $i',
            'latitude': 46.05,
            'longitude': 14.5,
          }),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stats extends StatsApiService {
  _Stats(this.fails);

  final bool fails;

  @override
  Future<StatsSnapshot> fetchSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
    bool forceRefresh = false,
  }) async {
    if (fails) throw StateError('offline');
    return StatsSnapshot(
      entityType: entityType,
      entityId: entityId,
      scope: scope,
      metrics: metrics,
      counters: const {
        'eventsHosted': 12,
        'visitorsReceived': 2416,
        'exhibitionArtworks': 37,
      },
      generatedAt: DateTime.utc(2026, 12, 23),
    );
  }
}

UserProfile hubOwner({String account = 'acc-test', String wallet = ''}) =>
    UserProfile(
      id: account,
      userId: account,
      walletAddress: wallet,
      username: 'maja',
      displayName: 'Maja Novak',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026, 9, 1),
      updatedAt: DateTime.utc(2026, 9, 1),
    );

class HubScene {
  HubScene(this.profile, this.verification);

  final ProfileProvider profile;
  final AccountVerificationProvider verification;
}

/// Pumps the hub in the app's providers and theme. Fixed pumps: a loading mark
/// may be standing.
Future<HubScene> pumpHub(
  WidgetTester tester, {
  required AccountVerificationProvider verification,
  HubServer? server,
  UserProfile? user,
  bool signedIn = true,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  int markers = 6,
  bool statsFail = false,
  Key? boundary,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'Institution Hub_onboarding_completed': true,
  });
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final owner = signedIn ? user ?? hubOwner() : null;
  final profile = ProfileProvider();
  if (!signedIn) AccountSessionFixture.end();
  (server ?? HubServer()).install();

  // The island's inset stands for the desktop shell around the page.
  final Widget page = size.width >= KubusIslandMetrics.uprightFrom
      ? KubusIslandScope(
          uprightInset: KubusIslandMetrics.uprightInset(size.width),
          openPlaces: () {},
          child: const InstitutionHub(),
        )
      : const InstitutionHub();

  final previousOnError = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    signedInProfile: owner,
    profileProvider: profile,
    extraProviders: [
      ChangeNotifierProvider<AccountVerificationProvider>.value(
        value: verification,
      ),
      ChangeNotifierProvider<StatsProvider>(
        create: (_) => StatsProvider(api: _Stats(statsFail)),
      ),
      ChangeNotifierProvider<AnalyticsFiltersProvider>(
        create: (_) => AnalyticsFiltersProvider(),
      ),
      ChangeNotifierProvider<PromotionProvider>(
        create: (_) => PromotionProvider(),
      ),
      ChangeNotifierProvider<MarkerManagementProvider>(
        // The app starts it with the account, not the page.
        create: (_) =>
            MarkerManagementProvider(api: _Markers(markers))..initialize(),
      ),
    ],
    child:
        boundary == null ? page : RepaintBoundary(key: boundary, child: page),
    settle: const Duration(milliseconds: 100),
  );
  await settleHub(tester);
  FlutterError.onError = previousOnError;
  expect(errors, isEmpty);
  return HubScene(profile, verification);
}

Future<void> settleHub(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A member of [institutions], with the answer already read.
Future<AccountVerificationProvider> memberOf(
  List<String> institutions, {
  String account = 'acc-test',
}) =>
    readyVerificationProvider(
      AccountVerificationState.tryParse(<String, Object?>{
        'accountId': account,
        'walletLinked': false,
        'artist': <String, Object?>{'effective': false, 'application': null},
        'institution': <String, Object?>{
          'available': true,
          'memberships': [
            for (final id in institutions)
              <String, Object?>{
                'memberId': 'member-$id',
                'institutionId': id,
                'institutionName': institutionNames[id],
                'role': 'owner',
                'permissions': const <String>[
                  'institution.view',
                  'institution.manage',
                  'institution.administer',
                  'institution.own',
                ],
                'institution': const <String, Object?>{
                  'listed': true,
                  'officialAccountVerified': false,
                },
              },
          ],
          'claims': const <Object?>[],
          'presenceRequests': const <Object?>[],
          'legacyRoleWithoutMembership': false,
        },
      }),
    );
