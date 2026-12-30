import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/map/map_record_drawing.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';
import '../../support/profile_image_http_fixture.dart';
import '../../support/venue_photo.dart';

const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

// Packet 3.1: a venue without a loaded photograph opens on its drawing.
const _coverKey = ValueKey('venue-cover-drawing');
const _avatarKey = ValueKey('institution-profile-image');
const _mapKey = ValueKey('institution-open-on-map');
final List<String> _requestedPaths = <String>[];

Map<String, Object?> _payload({
  String type = 'museum',
  Object? kind = 'museum',
  String description = 'A synthetic profile for layout checks.',
  String address = 'Main Street 1, 1000 Ljubljana',
  double latitude = 46.0511,
  double longitude = 14.5051,
  String website = 'https://example.test',
  String? coverImageUrl,
  String? logoUrl,
  Map<String, Object?>? coverAttribution,
  Map<String, Object?>? logoAttribution,
  Map<String, Object?>? visitorAccess,
  List<Map<String, Object?>>? dataSources,
  int activeEvents = 0,
  int artworkViews = 0,
  int totalVisitors = 0,
  Map<String, Object?>? verifiedAccountProfile,
}) {
  return {
    'id': 'inst-layout',
    'name': 'Layout Museum',
    'description': description,
    'type': type,
    if (kind != null) 'kind': kind,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'contactEmail': '',
    'website': website,
    'disciplines': [
      {'code': 'painting', 'labelEn': 'Painting', 'labelSl': 'Slikarstvo'},
      {
        'code': 'cultural_heritage',
        'labelEn': 'Cultural heritage',
        'labelSl': 'Kulturna dediščina',
      },
    ],
    if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
    if (logoUrl != null) 'logoUrl': logoUrl,
    if (coverAttribution != null) 'coverAttribution': coverAttribution,
    if (logoAttribution != null) 'logoAttribution': logoAttribution,
    if (visitorAccess != null) 'visitorAccess': visitorAccess,
    if (dataSources != null) 'dataSources': dataSources,
    'stats': {
      'totalVisitors': totalVisitors,
      'activeEvents': activeEvents,
      'artworkViews': artworkViews,
      'revenue': 0,
      'visitorGrowth': 0,
      'revenueGrowth': 0,
    },
    'isVerified': false,
    if (verifiedAccountProfile != null)
      'verifiedAccountProfile': verifiedAccountProfile,
    'createdAt': '2026-07-01T10:00:00.000Z',
  };
}

const _osmDataSource = <String, Object?>{
  'id': 'osm',
  'attribution': '© OpenStreetMap contributors',
  'attributionLine': 'Data © OpenStreetMap contributors (ODbL)',
  'license': 'ODbL-1.0',
  'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
  'copyrightUrl': 'https://www.openstreetmap.org/copyright',
  'exportUrl': '/api/open-data/institutions-odbl.geojson',
  'sourceUrls': ['https://www.openstreetmap.org/node/1'],
  'fields': ['name', 'coordinates'],
};

void _serve(
  Map<String, Object?> institution, {
  List<Uri>? requestedUrls,
  http.Client? client,
}) {
  _requestedPaths.clear();
  BackendApiService().setHttpClient(client ??
      MockClient((request) async {
        _requestedPaths.add(request.url.path);
        requestedUrls?.add(request.url);
        final data = request.url.path == '/api/institutions'
            ? {
                'success': true,
                'institutions': [institution],
              }
            : {
                'success': true,
                'data': {'events': <Object>[]},
              };
        return http.Response(
          jsonEncode(data),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }));
}

Future<List<String>> _pump(
  WidgetTester tester, {
  required Map<String, Object?> institution,
  // Tall: what follows the record opening on a phone (R77) starts under the fold.
  Size size = const Size(390, 2400),
  Locale locale = const Locale('en'),
  double textScale = 1,
  List<Uri>? requestedUrls,
  SavedItemsProvider? savedItems,
  MapDeepLinkProvider? mapDeepLinks,
  http.Client? client,
  UserProfile? signedInProfile,
  Widget Function(Widget screen)? around,
}) async {
  _serve(institution, requestedUrls: requestedUrls, client: client);
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    textScale: textScale,
    signedInProfile: signedInProfile,
    extraProviders: [
      if (savedItems != null)
        ChangeNotifierProvider<SavedItemsProvider>.value(value: savedItems),
      if (mapDeepLinks != null)
        ChangeNotifierProvider<MapDeepLinkProvider>.value(value: mapDeepLinks),
    ],
    child: (around ?? (screen) => screen)(
        const InstitutionDetailScreen(institutionId: 'inst-layout')),
  );
  FlutterError.onError = prior;
  await tester.pump();
  return errors;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProfileImageHttpFixture images;

  setUpAll(() async {
    images = ProfileImageHttpFixture();
    await images.prepare();
    images.registerImage(
      'cover.jpg',
      await images.imageBytes(width: 960, height: 720),
    );
  });

  setUp(() async {
    await PublicFallbackService().resetForTesting();
    AccountCacheStore.discardQueueForTesting();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
    // Signing in starts reading the preferences in real time; the test's own
    // clock is a pretended one and would wait for that read for ever.
    await SharedPreferences.getInstance();
  });

  tearDown(() async {
    debugNetworkImageHttpClientProvider = null;
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
    await PublicFallbackService().resetForTesting();
  });

  testWidgets('kind chip shows a localized English label, not the raw code', (
    tester,
  ) async {
    final errors = await _pump(tester, institution: _payload());
    // The first page of the file reads the public snapshot in real time.
    for (var i = 0; i < 40 && find.text('Museum').evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(errors, isEmpty);
    expect(find.text('Museum'), findsOneWidget);
    expect(find.text('museum'), findsNothing);
  });

  for (final (width, state, coverUrl) in const <(double, String, String?)>[
    (320, 'shown', 'https://example.test/cover.jpg'),
    (390, 'shown', 'https://example.test/cover.jpg'),
    (320, 'failed', 'https://example.test/failure.png'),
    (390, 'failed', 'https://example.test/failure.png'),
    (320, 'absent', null),
    (390, 'absent', null),
    (1440, 'shown', 'https://example.test/cover.jpg'),
  ]) {
    testWidgets('$state institution cover keeps one address at $width',
        (tester) async {
      final previousImageClient = debugNetworkImageHttpClientProvider;
      debugNetworkImageHttpClientProvider = () => images.createHttpClient(null);
      try {
        final errors = await _pump(
          tester,
          size: Size(width, width >= 760 ? 1200 : 2400),
          institution: _payload(coverImageUrl: coverUrl),
        );
        for (var frame = 0; frame < 8; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(errors, isEmpty);
        expect(find.text('Main Street 1, 1000 Ljubljana'), findsOneWidget);
        if (width < 760) expect(find.byKey(_mapKey), findsOneWidget);
        if (state == 'shown') {
          expect(
            find.byType(Image).evaluate().where((element) {
              final image = element.widget as Image;
              return image.image is NetworkImage;
            }),
            isNotEmpty,
          );
        } else if (state == 'failed') {
          expect(
              find.textContaining(AppLocalizations.of(
                tester.element(find.byType(InstitutionDetailScreen)),
              )!
                  .stateReadFailedTitle),
              findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      } finally {
        debugNetworkImageHttpClientProvider = previousImageClient;
      }
    });
  }

  testWidgets('a failed institution read uses one record-edge scroll owner',
      (tester) async {
    final errors = await _pump(
      tester,
      size: const Size(390, 900),
      institution: _payload(),
      client: MockClient((_) async => http.Response('{}', 503)),
    );
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(errors, isEmpty);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(InstitutionDetailScreen)),
    )!;
    final sentence = find.text(l10n.stateReadFailedSentence);
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(sentence, findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(tester.getRect(sentence).left, closeTo(21, 1));
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (label, size) in const <(String, Size)>[
    ('320 square', Size(320, 320)),
    ('390 phone', Size(390, 320)),
    ('1440 short desktop', Size(1440, 400)),
  ]) {
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final status in const <int>[404, 503]) {
        testWidgets(
            'institution $status action survives drag at $label in ${locale.languageCode} with large text',
            (tester) async {
          var reads = 0;
          final places = <KubusPlace>[];
          final errors = await _pump(
            tester,
            size: size,
            locale: locale,
            textScale: 2,
            institution: _payload(),
            client: MockClient((_) async {
              reads++;
              return http.Response('{}', status);
            }),
            around: (screen) => DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openPlace: places.add,
              openNotifications: () {},
              openFunctionsPanel: (_, {Widget? content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: true,
              child: screen,
            ),
          );
          for (var frame = 0; frame < 8; frame++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(errors, isEmpty);
          final l10n = AppLocalizations.of(
            tester.element(find.byType(InstitutionDetailScreen)),
          )!;
          final action = find.text(
            status == 404 ? l10n.commonOpenMap : l10n.commonRetry,
            // Under the title of a low window: reached by scrolling.
            skipOffstage: false,
          );
          expect(action, findsOneWidget);
          final scrollable = find
              .ancestor(of: action, matching: find.byType(Scrollable))
              .first;
          await tester.dragUntilVisible(
            action,
            scrollable,
            const Offset(0, -80),
          );
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          await tester.tap(action.hitTestable());
          for (var frame = 0; frame < 12; frame++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          if (status == 404) {
            expect(places, contains(KubusPlace.map));
          } else {
            expect(reads, greaterThan(1));
          }
          expect(tester.takeException(), isNull);
          expect(errors, isEmpty);
          // An answered 503 starts the health timer of the public snapshot.
          await PublicFallbackService().resetForTesting();
        });
      }
    }
  }

  testWidgets('loaded, missing and failed institution states share one edge',
      (tester) async {
    Future<double> readLeft(Size size, {int? failureStatus}) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      // A place read before stays readable; each reading starts without one.
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final errors = await _pump(
        tester,
        size: size,
        institution: _payload(dataSources: [_osmDataSource]),
        client: failureStatus == null
            ? null
            : MockClient((_) async => http.Response('{}', failureStatus)),
      );
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(errors, isEmpty);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(InstitutionDetailScreen)),
      )!;
      final target = failureStatus == 404
          ? find.text(l10n.publicEntityGoneReason)
          : failureStatus == null
              // The first line under the opening: the page's reading edge.
              ? find.textContaining('OpenStreetMap contributors')
              : find.text(l10n.stateReadFailedSentence);
      expect(target, findsOneWidget);
      return tester.getRect(target).left;
    }

    for (final width in const <double>[390, 768, 1440, 2000]) {
      final size = Size(width, width > 1000 ? 900 : 1200);
      final loaded = await readLeft(size);
      final missing = await readLeft(size, failureStatus: 404);
      final failed = await readLeft(size, failureStatus: 503);
      // What did not come stands on the edge of every family page. A loaded
      // record has the edge of its own drawing from the tablet up.
      final reading =
          KubusGrid.outside(width) + KubusGrid.forWidth(width).readingX;
      expect(missing, closeTo(reading, 1), reason: 'missing at $width');
      expect(failed, closeTo(reading, 1), reason: 'failed at $width');
      final drawn = switch (KubusGrid.forWidth(width)) {
        KubusGrid(isPhone: true) => reading,
        KubusGrid(isDesktop: true) => KubusGrid.outside(width) +
            RecordOpeningGeometry.desktop(
              width: width.clamp(0, KubusGrid.widest),
              aspectRatio: 16 / 9,
              artwork: false,
            ).contentLeft,
        _ => loaded,
      };
      expect(loaded, closeTo(drawn, 1), reason: 'loaded at $width');
      await PublicFallbackService().resetForTesting();
    }
  });

  testWidgets('kind chip shows the Slovene label in sl', (tester) async {
    final errors = await _pump(
      tester,
      institution: _payload(kind: 'arts_centre'),
      locale: const Locale('sl'),
    );
    expect(errors, isEmpty);
    expect(find.text('Umetniški center'), findsOneWidget);
    expect(find.text('arts_centre'), findsNothing);
  });

  testWidgets('every kind code has a label, including other', (tester) async {
    for (final entry in {
      'gallery': 'Gallery',
      'exhibition_space': 'Exhibition space',
      'cultural_centre': 'Cultural centre',
      'other': 'Other venue',
    }.entries) {
      final errors = await _pump(
        tester,
        institution: _payload(kind: entry.key),
      );
      expect(errors, isEmpty, reason: entry.key);
      expect(find.text(entry.value), findsOneWidget, reason: entry.key);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('payloads without kind fall back to the legacy type guess', (
    tester,
  ) async {
    final errors = await _pump(
      tester,
      institution: _payload(type: 'gallery', kind: null),
    );
    expect(errors, isEmpty);
    expect(find.text('Gallery'), findsOneWidget);
  });

  testWidgets('credit line names author, licence and source as links', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await serveVenuePhoto(tester);
    final errors = await _pump(
      tester,
      institution: _payload(
        coverImageUrl: 'https://example.test/cover.jpg',
        coverAttribution: {
          'credit': 'Synthetic photographer',
          'sourceUrl': 'https://example.test/source',
          'licenseUrl': 'https://creativecommons.org/licenses/by-sa/4.0/',
        },
      ),
    );
    await settleVenuePhoto(tester);
    expect(errors, isEmpty);
    expect(find.text('Cover photo: Synthetic photographer'), findsOneWidget);
    expect(find.text('CC BY-SA 4.0'), findsOneWidget);
    expect(find.text('Source'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Photo licence CC BY-SA 4.0, opens in browser'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Photo source, opens in browser'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('institution-image-credits')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets(
    'credit without a known licence URL still offers a licence link',
    (tester) async {
      await serveVenuePhoto(tester);
      final errors = await _pump(
        tester,
        institution: _payload(
          coverImageUrl: 'https://example.test/cover.jpg',
          coverAttribution: {
            'credit': 'Archive',
            'licenseUrl': 'https://example.test/license',
          },
        ),
      );
      await settleVenuePhoto(tester);
      expect(errors, isEmpty);
      expect(find.text('Cover photo: Archive'), findsOneWidget);
      expect(find.text('Licence'), findsOneWidget);
      expect(find.text('Source'), findsNothing);
    },
  );

  testWidgets(
      'wide institution opening uses the record square and keeps its credit',
      (tester) async {
    final errors = await _pump(
      tester,
      size: const Size(1440, 900),
      institution: _payload(
        coverImageUrl: 'https://example.test/never.jpg',
        coverAttribution: {'credit': 'Synthetic photographer'},
      ),
    );
    expect(errors, isEmpty);
    final cover = tester.getRect(find.byKey(_coverKey));
    expect(cover.left, closeTo(419, 1));
    expect(cover.width, closeTo(437, 1));
    expect(cover.height, closeTo(437, 1));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('venue-name'))).dx,
      closeTo(920, 1),
    );
    // No credit for a photograph that is not shown.
    expect(find.textContaining('Cover photo'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await serveVenuePhoto(tester);
    await _pump(
      tester,
      size: const Size(1440, 900),
      institution: _payload(
        coverImageUrl: 'https://example.test/cover.jpg',
        coverAttribution: {'credit': 'Synthetic photographer'},
      ),
    );
    await settleVenuePhoto(tester);
    final photo = tester.getRect(
      find.byKey(const ValueKey<String>('record-opening-picture')),
    );
    expect(photo.left, 0);
    // R48.3: the credit stands once under the picture, with no button over it.
    expect(find.byKey(const ValueKey('institution-cover-credit-button')),
        findsNothing);
    expect(find.text('Cover photo: Synthetic photographer'), findsOneWidget);
    expect(
        tester.getTopLeft(find.text('Cover photo: Synthetic photographer')).dy,
        greaterThanOrEqualTo(photo.bottom));
  });

  testWidgets('the logo mark stays with the institution name without a cover', (
    tester,
  ) async {
    final errors = await _pump(
      tester,
      institution: _payload(
        coverImageUrl: 'https://example.test/unread.jpg',
        logoUrl: 'https://example.test/logo.jpg',
      ),
    );
    expect(errors, isEmpty);
    // The logo remains a separate mark under the name; it is not the profile
    // picture shown in the square.
    expect(find.byKey(_avatarKey), findsNothing);
    final mark =
        tester.getRect(find.byKey(const ValueKey('institution-logo-mark')));
    final cover = tester.getRect(find.byKey(_coverKey));
    expect(mark.size, const Size(55, 55));
    expect(cover.left, closeTo(21, 1));
    expect(cover.width, closeTo(348, 1));
    expect(cover.height, closeTo(348, 1));
    expect(
        mark.top,
        greaterThan(
            tester.getRect(find.byKey(const ValueKey('venue-name'))).bottom));
    // The separate logo retains its proportions.
    final image = tester.widget<KubusCachedImage>(
      find.descendant(
        of: find.byKey(const ValueKey('institution-logo-mark')),
        matching: find.byType(KubusCachedImage),
      ),
    );
    expect(image.fit, BoxFit.contain);
  });

  testWidgets('a manager picture wins while the logo keeps its own credit',
      (tester) async {
    final errors = await _pump(tester, institution: {
      ..._payload(
        logoUrl: 'https://example.test/logo.png',
        logoAttribution: {'credit': 'Synthetic studio'},
      ),
      'avatarUrl': 'https://example.test/portrait.png',
    });
    expect(errors, isEmpty);
    final avatar = tester.widget<AvatarWidget>(find.byKey(_avatarKey));
    expect(avatar.avatarUrl, 'https://example.test/portrait.png');
    expect(find.text('Logo: Synthetic studio'), findsOneWidget);
    expect(find.byKey(const ValueKey('institution-logo-mark')), findsOneWidget);
  });

  testWidgets('a logo identical to the cover is not repeated as an avatar', (
    tester,
  ) async {
    final errors = await _pump(
      tester,
      institution: _payload(
        coverImageUrl: 'https://example.test/same.jpg',
        logoUrl: 'https://example.test/same.jpg',
      ),
    );
    expect(errors, isEmpty);
    // Neither a mark nor a portrait repeats the cover file (packet 3.1).
    expect(find.byKey(const ValueKey('institution-logo-mark')), findsNothing);
    expect(find.byKey(_avatarKey), findsNothing);
  });

  testWidgets('without images the drawing stands without a broken icon', (
    tester,
  ) async {
    final errors = await _pump(tester, institution: _payload());
    expect(errors, isEmpty);
    expect(find.byKey(_coverKey), findsOneWidget);
    expect(find.byType(AvatarWidget), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsNothing);
    expect(find.byType(MapRecordDrawing), findsOneWidget);
    expect(
      find.byKey(const ValueKey('institution-image-credits')),
      findsNothing,
    );
  });

  testWidgets('institution More runs the shared save action once', (
    tester,
  ) async {
    final savedItems = _RecordingInstitutionSavedItems();
    final errors = await _pump(
      tester,
      institution: _payload(),
      savedItems: savedItems,
    );
    expect(errors, isEmpty);

    expect(find.byKey(const ValueKey<String>('institution_save_action_button')),
        findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('institution-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save institution'));
    await tester.pumpAndSettle();

    expect(savedItems.setCalls, 1);
    expect(savedItems.isInstitutionSaved('inst-layout'), isTrue);
    await tester.tap(find.byKey(const ValueKey<String>('institution-more')));
    await tester.pumpAndSettle();
    expect(find.text('Remove institution from saved items'), findsOneWidget);
  });

  testWidgets('opening directions and website each call their handler once',
      (tester) async {
    final routes = <String>[];
    final mapDeepLinks = _RecordingMapDeepLinks();
    addTearDown(mapDeepLinks.dispose);
    final launcher = _RecordingUrlLauncher();
    final originalLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);

    final errors = await _pump(
      tester,
      size: const Size(1440, 900),
      institution: _payload(),
      mapDeepLinks: mapDeepLinks,
      around: (screen) => DesktopShellScope(
        pushScreen: (_) {},
        popScreen: () {},
        navigateToRoute: routes.add,
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: true,
        child: screen,
      ),
    );
    expect(errors, isEmpty);

    await tester.tap(
      find.byKey(const ValueKey<String>('institution-website-action')),
    );
    await tester.pumpAndSettle();
    expect(launcher.launches, hasLength(1));
    expect(launcher.launches.single.$1, 'https://example.test');

    // Directions are offered here; the map has a link of its own.
    await tester.tap(
      find.byKey(const ValueKey<String>('institution-directions-action')),
    );
    await tester.pumpAndSettle();
    expect(mapDeepLinks.calls, 0);
    final googleMaps =
        find.byKey(const ValueKey('navigation-option-googleMaps'));
    expect(googleMaps, findsOneWidget);
    Navigator.of(tester.element(googleMaps)).pop();
    await tester.pumpAndSettle();
    expect(googleMaps, findsNothing);

    await tester.tap(find.byKey(_mapKey));
    await tester.pump();
    expect(mapDeepLinks.calls, 1);
    expect(routes, ['/explore']);
    expect(mapDeepLinks.takeShellRequest()!.target.subjectId, 'inst-layout');
  });

  testWidgets(
    'approved visitor information renders hours, admission and booking',
    (tester) async {
      final errors = await _pump(
        tester,
        institution: _payload(
          visitorAccess: {
            'status': 'approved',
            'sourceUrl': 'https://example.test/visit',
            'verifiedAt': '2026-11-02T12:00:00.000Z',
            'visitorInfo': {
              'openingHoursText': 'Tue-Sun 10:00-18:00',
              'admission': 'mixed',
              'accessibilityNote': 'Step-free entrance.',
            },
            'bookingUrl': 'https://example.test/book',
          },
        ),
      );
      expect(errors, isEmpty);
      expect(
        find.byKey(const ValueKey('institution-visit-section')),
        findsOneWidget,
      );
      expect(
          find.byWidgetPredicate(
              (w) => w is KubusSquareTitle && w.title == 'Visit'),
          findsOneWidget);
      // R77, the page without a photograph: the name comes right under the
      // drawing, and the hours follow it with their label.
      expect(find.text('Opening hours'), findsOneWidget);
      final name = tester.getRect(find.text('Layout Museum').first);
      final drawing =
          tester.getRect(find.byKey(const ValueKey('venue-cover-drawing')));
      expect(name.top, greaterThan(drawing.bottom));
      expect(tester.getRect(find.text('Tue-Sun 10:00-18:00')).top,
          greaterThan(name.bottom));
      expect(find.text('Free and paid'), findsOneWidget);
      expect(find.text('Step-free entrance.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('institution-booking-link')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('institution-visitor-source-link')),
        findsOneWidget,
      );
    },
  );

  testWidgets('no approved visitor information hides the visit section', (
    tester,
  ) async {
    final errors = await _pump(tester, institution: _payload());
    expect(errors, isEmpty);
    expect(
      find.byKey(const ValueKey('institution-visit-section')),
      findsNothing,
    );
    expect(find.text('Opening hours'), findsNothing);
  });

  testWidgets('missing optional fields remove their rows', (tester) async {
    final errors = await _pump(
      tester,
      institution: _payload(
        description: '',
        address: '',
        website: '',
        latitude: 0,
        longitude: 0,
        kind: null,
        type: 'institution',
      ),
    );
    expect(errors, isEmpty);
    expect(find.byKey(_mapKey), findsNothing);
    expect(find.byIcon(Icons.place_outlined), findsNothing);
    expect(find.byIcon(Icons.open_in_new), findsNothing);
    expect(find.text('Painting'), findsOneWidget);
  });

  testWidgets('stats show artwork views and visitors only when non-zero', (
    tester,
  ) async {
    var errors = await _pump(tester, institution: _payload());
    expect(errors, isEmpty);
    expect(find.text('Artwork views'), findsNothing);
    expect(find.text('Visitors'), findsNothing);
    expect(find.text('Active events'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    errors = await _pump(tester, institution: _payload(activeEvents: 2));
    expect(errors, isEmpty);
    expect(find.text('Artwork views'), findsNothing);
    expect(find.text('Visitors'), findsNothing);
    expect(
      find.text('Active events'),
      findsNothing,
      reason: 'activeEvents is an unsupported placeholder on the API',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    errors = await _pump(tester, institution: _payload(artworkViews: 5));
    expect(errors, isEmpty);
    expect(find.text('Artwork views'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('Active events'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    errors = await _pump(tester, institution: _payload(totalVisitors: 3));
    expect(errors, isEmpty);
    expect(find.text('Visitors'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('institution page omits events until it can show its events', (
    tester,
  ) async {
    final errors = await _pump(tester, institution: _payload());
    expect(errors, isEmpty);
    expect(find.text('Events'), findsNothing);
    expect(
      _requestedPaths,
      isNot(contains('/api/institutions/inst-layout/events')),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    final slErrors = await _pump(
      tester,
      institution: _payload(),
      locale: const Locale('sl'),
    );
    expect(slErrors, isEmpty);
    expect(find.text('Dogodki'), findsNothing);
  });

  testWidgets('a long description wraps without overflow', (tester) async {
    final sentence = 'This sentence keeps the reading column honest. ';
    final errors = await _pump(
      tester,
      institution: _payload(description: sentence * 20),
    );
    expect(errors, isEmpty);
    expect(find.textContaining('reading column honest'), findsOneWidget);
  });
  testWidgets(
    'OpenStreetMap-derived data is credited with licence and download',
    (tester) async {
      final handle = tester.ensureSemantics();
      final launcher = _RecordingUrlLauncher();
      final originalLauncher = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = originalLauncher);
      final requestedUrls = <Uri>[];
      final errors = await _pump(
        tester,
        institution: _payload(
          dataSources: [
            {..._osmDataSource, 'licenseUrl': null, 'exportUrl': null},
          ],
        ),
        requestedUrls: requestedUrls,
      );
      expect(errors, isEmpty);
      expect(
        find.byKey(const ValueKey('institution-data-sources')),
        findsOneWidget,
      );
      expect(find.text('Data sources'), findsOneWidget);
      expect(
        find.text('Data © OpenStreetMap contributors (ODbL)'),
        findsOneWidget,
      );
      expect(find.text('ODbL 1.0 licence'), findsOneWidget);
      expect(find.text('OpenStreetMap copyright'), findsOneWidget);
      expect(
        find.text('Download OpenStreetMap-derived data (ODbL)'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Download OpenStreetMap-derived data (ODbL), opens in browser',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('ODbL 1.0 licence, opens in browser'),
        findsOneWidget,
      );
      expect(launcher.launches, isEmpty);
      expect(
        requestedUrls.any(
          (uri) => uri.path == InstitutionDataSource.openStreetMapExportPath,
        ),
        isFalse,
      );

      final licenceButton = find.ancestor(
        of: find.text('ODbL 1.0 licence'),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(licenceButton);
      await tester.pump();
      await tester.tap(licenceButton);
      await tester.pump();

      expect(launcher.launches, [
        (
          'https://opendatacommons.org/licenses/odbl/1-0/',
          PreferredLaunchMode.externalApplication,
        ),
      ]);

      final exportButton = find.ancestor(
        of: find.text('Download OpenStreetMap-derived data (ODbL)'),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(exportButton);
      await tester.pump();
      await tester.tap(exportButton);
      await tester.pump();
      final apiBase = Uri.parse(AppConfig.baseApiUrl);
      final expectedExportUrl = Uri(
        scheme: 'https',
        host: apiBase.host,
        port: apiBase.hasPort ? apiBase.port : null,
        path: InstitutionDataSource.openStreetMapExportPath,
      );
      expect(launcher.launches, [
        (
          'https://opendatacommons.org/licenses/odbl/1-0/',
          PreferredLaunchMode.externalApplication,
        ),
        (expectedExportUrl.toString(), PreferredLaunchMode.externalApplication),
      ]);
      handle.dispose();
    },
  );

  testWidgets('the OpenStreetMap credit is shown in Slovene too', (
    tester,
  ) async {
    final errors = await _pump(
      tester,
      institution: _payload(dataSources: const [_osmDataSource]),
      locale: const Locale('sl'),
    );
    expect(errors, isEmpty);
    expect(find.text('Viri podatkov'), findsOneWidget);
    expect(
      find.text('Podatki © sodelavci OpenStreetMap (ODbL)'),
      findsOneWidget,
    );
    expect(find.text('Licenca ODbL 1.0'), findsOneWidget);
    expect(
      find.text('Prenesi podatke, izpeljane iz OpenStreetMap (ODbL)'),
      findsOneWidget,
    );
  });

  testWidgets('late account follow status cannot undo a confirmed follow', (
    tester,
  ) async {
    const accountId = '33333333-1234-4123-8123-333333333333';
    final statusReadStarted = Completer<void>();
    final releaseStatusRead = Completer<void>();
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/institutions') {
        return http.Response(
          jsonEncode({
            'success': true,
            'institutions': [
              _payload(
                verifiedAccountProfile: const {
                  'profileId': accountId,
                  'userId': accountId,
                  'displayName': 'Linked artist',
                  'allowMessages': false,
                },
              ),
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path == '/api/community/follow/account/$accountId/status') {
        // Only the read started before the tap is stale. The follow response
        // lacks counters, so the subsequent read confirms the new state.
        if (statusReadStarted.isCompleted) {
          return http.Response('{"success":true,"isFollowing":true}', 200);
        }
        statusReadStarted.complete();
        await releaseStatusRead.future;
        return http.Response('{"success":true,"isFollowing":false}', 200);
      }
      if (request.method == 'POST' &&
          path == '/api/community/follow/account/$accountId') {
        return http.Response(
          '{"success":true,"isFollowing":true,"changed":true}',
          200,
        );
      }
      return http.Response('{"success":true,"data":[]}', 200);
    });
    addTearDown(() {
      if (!releaseStatusRead.isCompleted) releaseStatusRead.complete();
      client.close();
    });

    final errors = await _pump(
      tester,
      institution: _payload(
        verifiedAccountProfile: const {
          'profileId': accountId,
          'userId': accountId,
          'displayName': 'Linked artist',
          'allowMessages': false,
        },
      ),
      client: client,
      signedInProfile: qaOwner(),
    );
    expect(errors, isEmpty);
    await statusReadStarted.future;

    final follow = find.text('Follow account');
    expect(follow, findsOneWidget);
    await tester.ensureVisible(follow);
    await tester.tap(follow);
    await tester.pumpAndSettle();
    expect(find.text('Unfollow account'), findsOneWidget);

    releaseStatusRead.complete();
    await tester.pumpAndSettle();
    expect(find.text('Unfollow account'), findsOneWidget);
    expect(find.text('Follow account'), findsNothing);
  });

  testWidgets('institution follow state reloads after a direct account switch',
      (tester) async {
    const accountId = '33333333-1234-4123-8123-333333333333';
    final initialReadStarted = Completer<void>();
    final switchedReadStarted = Completer<void>();
    var statusReads = 0;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/institutions') {
        return http.Response(
          jsonEncode({
            'success': true,
            'institutions': [
              _payload(
                verifiedAccountProfile: const {
                  'profileId': accountId,
                  'userId': accountId,
                  'displayName': 'Linked artist',
                  'allowMessages': false,
                },
              ),
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path == '/api/community/follow/account/$accountId/status') {
        statusReads++;
        if (statusReads == 1) {
          initialReadStarted.complete();
          return http.Response('{"success":true,"isFollowing":false}', 200);
        }
        if (!switchedReadStarted.isCompleted) {
          switchedReadStarted.complete();
        }
        return http.Response('{"success":true,"isFollowing":true}', 200);
      }
      return http.Response('{"success":true,"data":[]}', 200);
    });
    addTearDown(client.close);

    final errors = await _pump(
      tester,
      institution: _payload(
        verifiedAccountProfile: const {
          'profileId': accountId,
          'userId': accountId,
          'displayName': 'Linked artist',
          'allowMessages': false,
        },
      ),
      client: client,
      signedInProfile: qaOwner(),
    );
    expect(errors, isEmpty);
    await initialReadStarted.future;
    await tester.pumpAndSettle();
    expect(find.text('Follow account'), findsOneWidget);

    AccountIdentity.setAccountKey('account-b');
    await AccountIdentity.notifyChanged();
    await switchedReadStarted.future;
    await tester.pumpAndSettle();
    expect(find.text('Unfollow account'), findsOneWidget);
    expect(find.text('Follow account'), findsNothing);
  });

  testWidgets('no credit appears when no shown fact came from OpenStreetMap', (
    tester,
  ) async {
    final errors = await _pump(tester, institution: _payload());
    expect(errors, isEmpty);
    expect(
      find.byKey(const ValueKey('institution-data-sources')),
      findsNothing,
    );
    expect(find.textContaining('OpenStreetMap'), findsNothing);
  });
}

class _RecordingInstitutionSavedItems extends SavedItemsProvider {
  bool saved = false;
  int setCalls = 0;

  @override
  bool isInstitutionSaved(String institutionId) => saved;

  @override
  Future<void> setInstitutionSaved(
    String institutionId,
    bool isSaved, {
    DateTime? timestamp,
    String? title,
    String? subtitle,
    String? imageUrl,
    String? authorId,
    String? authorName,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    setCalls += 1;
    saved = isSaved;
    notifyListeners();
  }
}

class _RecordingUrlLauncher extends UrlLauncherPlatform {
  final List<(String, PreferredLaunchMode)> launches =
      <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url, options.mode));
    return true;
  }
}

class _RecordingMapDeepLinks extends MapDeepLinkProvider {
  int calls = 0;

  @override
  void showOnMap(MapShellRequest request) {
    calls++;
    super.showOnMap(request);
  }
}
