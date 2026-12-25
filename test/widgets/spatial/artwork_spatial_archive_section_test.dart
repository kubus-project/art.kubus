import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_upload_screen.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/spatial/artwork_spatial_archive_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/spatial_page_test_harness.dart';

void main() {
  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    testWidgets(
      'spatial archive CTA and history count render at ${size.width}px',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final api = BackendApiService();
        api.setAuthTokenForTesting(
          AccountSessionFixture.jwt(accountId: 'owner'),
        );
        addTearDown(() => api.setAuthTokenForTesting(null));
        final profile = ProfileProvider()
          ..setCurrentUser(
            UserProfile(
              id: 'owner',
              userId: 'owner',
              walletAddress: '',
              username: 'owner',
              displayName: 'Owner',
              bio: '',
              avatar: '',
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          );
        addTearDown(profile.dispose);
        final provider = ArtworkProvider();
        addTearDown(provider.dispose);
        provider.seedSpatialHistoryForTesting('art-1', _history());
        await tester.pumpWidget(
          spatialPageTestHarness(
            accountId: api.authAccountKey,
            profileProvider: profile,
            child: ChangeNotifierProvider.value(
              value: provider,
              child: MaterialApp(
                locale: const Locale('en'),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: ArtworkSpatialArchiveSection(
                      artwork: _artwork().copyWith(viewerIsOwner: true),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Packet section 5 uses the Model word for the spatial section.
        expect(find.text('Model'), findsOneWidget);
        expect(find.text('2 spatial captures'), findsOneWidget);
        expect(find.text('View in 3D'), findsOneWidget);
        expect(find.widgetWithText(KubusButton, 'View in 3D'), findsOneWidget,
            reason: 'R63.1 keeps the one ink action in this section');
        final l10n = AppLocalizations.of(
            tester.element(find.byType(ArtworkSpatialArchiveSection)))!;
        expect(
          find.widgetWithText(HomeLink, l10n.spatialArtworkAddUpdate),
          findsOneWidget,
          reason: 'R64 keeps the owner update action as a family text action',
        );
        expect(find.textContaining('Aug'), findsOneWidget);
      },
    );
  }

  // The upload entry is checked for the live account. While another account's
  // switch is pending the live token is still the old account's, so the check
  // must not run for it: a check keyed on the old account would keep the entry
  // visible for the switch, and the same key is never checked again. The check
  // reruns for the account that is stored, once the switch is over.
  group('uploadCheckFor', () {
    (String, String)? check({
      bool signedIn = true,
      bool switchPending = false,
      String live = 'owner',
      String artworkId = ArtworkSpatialUploadScreen.pilotArtworkId,
    }) =>
        uploadCheckFor(
          artworkId: artworkId,
          signedIn: signedIn,
          switchPending: switchPending,
          liveAccountKey: live,
        );

    test('checks the live account when no switch is pending', () {
      expect(
        check(),
        (ArtworkSpatialUploadScreen.pilotArtworkId, 'owner'),
        reason: 'the draft endpoint needs the canonical artwork id',
      );
    });

    test('runs no check while another account\'s switch is pending', () {
      expect(check(switchPending: true), isNull,
          reason: 'the live token is not the account the switch is for');
    });

    test('runs no check for a guest', () {
      expect(check(signedIn: false), isNull);
    });

    test('asks no upload access for another artwork', () {
      expect(check(artworkId: 'another-work'), isNull);
    });
  });

  test('an owner may capture without an artist profile', () {
    expect(
      canCaptureArtworkSpatialData(
        featureEnabled: true,
        signedIn: true,
        viewerIsOwner: true,
        isArtist: false,
        isInstitution: false,
      ),
      isTrue,
    );
  });

  testWidgets('successful empty archive leaves the section out (R61.2)',
      (tester) async {
    final provider = ArtworkProvider();
    provider.seedSpatialHistoryForTesting(
      'art-1',
      const ArtworkSpatialHistory(history: []),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ArtworkSpatialArchiveSection(
                artwork: _artwork().copyWith(spatialCaptureCount: 0),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Model'), findsNothing,
        reason: 'R61.2 leaves an empty public section out');
    expect(find.text('No spatial record yet.'), findsNothing);
    expect(find.text('Capture spatial data'), findsNothing);
  });

  testWidgets('a failed history keeps owner capture actions under the message',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final api = BackendApiService();
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'owner'));
    api.setHttpClient(MockClient((request) async => request.url.path
            .endsWith('/drafts/${ArtworkSpatialUploadScreen.pilotArtworkId}')
        ? http.Response(
            '{"success":true,"data":null}',
            200,
            headers: {'content-type': 'application/json'},
          )
        : http.Response('{}', 500)));
    final provider = ArtworkProvider(backendApi: api);
    // The read and its repeats run on real time.
    await tester.runAsync(() async {
      try {
        await provider
            .loadSpatialHistory(ArtworkSpatialUploadScreen.pilotArtworkId);
      } on Exception {
        // The provider records this failed read for the section below.
      }
    });
    final profile = ProfileProvider()
      ..setCurrentUser(
        UserProfile(
          id: 'owner',
          userId: 'owner',
          walletAddress: '',
          username: 'owner',
          displayName: 'Owner',
          bio: '',
          avatar: '',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );
    final artwork = _artwork().copyWith(
      id: ArtworkSpatialUploadScreen.pilotArtworkId,
      viewerIsOwner: true,
    );

    await tester.pumpWidget(
      spatialPageTestHarness(
        accountId: api.authAccountKey,
        profileProvider: profile,
        child: ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: SingleChildScrollView(
                child: ArtworkSpatialArchiveSection(artwork: artwork),
              ),
            ),
          ),
        ),
      ),
    );
    await _untilFailedReadShows(tester);

    final l10n = AppLocalizations.of(
        tester.element(find.byType(ArtworkSpatialArchiveSection)))!;
    // Packet section 5 names this section Model.
    final heading = find.text('Model');
    final message = find.text('This did not load.');
    final capture = find.text('Capture spatial data');
    expect(heading, findsOneWidget);
    expect(message, findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byIcon(Icons.view_in_ar_outlined), findsNothing);
    expect(capture, findsOneWidget,
        reason: 'the owner can still capture while the history is unavailable');
    expect(
        find.widgetWithText(HomeLink, 'Capture spatial data'), findsOneWidget,
        reason: 'R64 keeps owner capture available as a text action');
    expect(tester.getTopLeft(message).dy,
        greaterThan(tester.getTopLeft(heading).dy));
    expect(tester.getTopLeft(capture).dy,
        greaterThan(tester.getBottomRight(message).dy),
        reason: 'the capture action follows the message with section spacing');
    if (kIsWeb) {
      expect(find.text(l10n.spatialDraftUploadTitle), findsOneWidget,
          reason: 'the owner upload action stays below the failed read');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
    profile.dispose();
    api.setAuthTokenForTesting(null);
  });

  testWidgets('a failed history keeps the visitor heading and Retry message',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final api = BackendApiService();
    api.resetCredentialStoreForTesting();
    api.setHttpClient(MockClient((_) async => http.Response('{}', 500)));
    final provider = ArtworkProvider(backendApi: api);
    // The read and its repeats run on real time.
    await tester.runAsync(() async {
      try {
        await provider.loadSpatialHistory('art-1');
      } on Exception {
        // The provider records this failed read for the section below.
      }
    });
    final profile = ProfileProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: provider),
          ChangeNotifierProvider.value(value: profile),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ArtworkSpatialArchiveSection(artwork: _artwork()),
            ),
          ),
        ),
      ),
    );
    await _untilFailedReadShows(tester);

    expect(find.text('Model'), findsOneWidget,
        reason: 'packet section 5 uses the Model word');
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('This spatial archive is currently unavailable.'),
        findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(find.byIcon(Icons.view_in_ar_outlined), findsNothing);
    expect(find.text('Capture spatial data'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    // The guest read's wait for a stored session ends on the test clock.
    await tester.pump(const Duration(seconds: 2));
    provider.dispose();
    profile.dispose();
    api.setAuthTokenForTesting(null);
  });
}

/// The section reads once more when it opens; its loading picture never settles.
Future<void> _untilFailedReadShows(WidgetTester tester) async {
  for (var i = 0; i < 400; i++) {
    if (find.text('This did not load.').evaluate().isNotEmpty) break;
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Artwork _artwork() => Artwork(
      id: 'art-1',
      title: 'Layered wall',
      artist: 'Artist',
      description: 'Description',
      position: const LatLng(46.0569, 14.5058),
      rewards: 0,
      createdAt: DateTime.utc(2026, 1, 1),
      category: 'Mural',
      spatialCaptureCount: 2,
    );

ArtworkSpatialHistory _history() => ArtworkSpatialHistory(
      history: [
        ArtworkSpatialCapture(
          id: 'capture-current',
          artworkId: 'art-1',
          capturedAt: DateTime.utc(2026, 8, 11),
          publishedAt: DateTime.utc(2026, 8, 11),
          version: 1,
          variants: const [],
          isCurrent: true,
        ),
        ArtworkSpatialCapture(
          id: 'capture-old',
          artworkId: 'art-1',
          capturedAt: DateTime.utc(2026, 4, 4),
          publishedAt: DateTime.utc(2026, 4, 4),
          version: 1,
          variants: const [],
          isCurrent: false,
        ),
      ],
    );
