@TestOn('browser')
library;

import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/record_page_memory.dart';
import 'package:art_kubus/core/url_coherence_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/artwork_comment.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/artwork_ar_config_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_settings_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/utils/artwork_navigation.dart';
import 'package:art_kubus/widgets/artwork_detail/artwork_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/artwork_page_fixture.dart'
    show ArtworkPageViewer, SampleProvider, VisitProviderFake, artworkKey;
import '../../support/product_surface_harness.dart';

const _postId = 'post-resize-1';

/// Tall enough for the links below the work to be laid out.
const _tallPhone = Size(390, 3200);
const _tallDesktop = Size(1200, 3200);

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() ready, {
  String reason = 'the expected page content should be visible',
}) async {
  for (var i = 0; i < 40; i++) {
    if (ready()) return;
    // A read made as the reader first loads the stored session.
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(ready(), isTrue, reason: reason);
}

Future<void> _resizeUntil(
  WidgetTester tester,
  Size size,
  bool Function() ready, {
  String reason = 'the resized page content should be visible',
}) async {
  tester.view.physicalSize = size;
  await _pumpUntil(tester, ready, reason: reason);
}

UrlCoherenceObserver _browserLocationObserver(
  PublicEntryNavigation navigation,
) =>
    UrlCoherenceObserver(
      enabled: true,
      entityUrls: navigation,
      currentBrowserUrl: () => navigation.browserUriForTesting?.toString(),
      report: (url) {
        navigation.browserUriForTesting = Uri.tryParse(url);
      },
    );

/// The address bar itself, which only the observer's report changes; not the
/// address the page would like to have.
Future<void> _waitForBrowserAt(WidgetTester tester, String address) =>
    _pumpUntil(
      tester,
      () =>
          PublicEntryNavigation.instance.browserUriForTesting?.toString() ==
          address,
      reason: 'the address bar should show $address',
    );

/// A page names its record once it has painted, which may be a frame later.
Future<void> _waitForVisibleEntity(WidgetTester tester, String address) =>
    _pumpUntil(
      tester,
      () => PublicEntryNavigation.instance.visibleEntityUrl == address,
      reason: 'the visible page should be $address',
    );

Future<void> _waitForNearbyLink(WidgetTester tester) => _pumpUntil(
      tester,
      () => find.text('Stone Gate').evaluate().length == 1,
      reason: 'the nearby work of the arrival should be linked once',
    );

Future<void> _waitForPost(WidgetTester tester, {required bool desktop}) async {
  await _pumpUntil(
    tester,
    () =>
        find.byType(PostDetailScreen).evaluate().isNotEmpty &&
        find.text('Resize post').evaluate().isNotEmpty &&
        (!desktop || find.byType(DesktopShell).evaluate().isNotEmpty),
  );
}

Future<void> _waitForArtwork(WidgetTester tester,
    {required bool desktop}) async {
  await _pumpUntil(
    tester,
    () =>
        find.byType(ArtworkDetailPage).evaluate().isNotEmpty &&
        find.text('Resize artwork').evaluate().isNotEmpty &&
        (!desktop || find.byType(DesktopShell).evaluate().isNotEmpty),
  );
}

UserProfile _reader(String id) => UserProfile(
      id: '$id-row',
      userId: id,
      walletAddress: 'fixture-$id-wallet',
      username: '$id-reader',
      displayName: 'Reader',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2025),
      updatedAt: DateTime.utc(2026),
    );

({
  ArtworkPageViewer profile,
  SampleProvider provider,
  VisitProviderFake attendance
}) _artworkFixture() {
  final profile = ArtworkPageViewer(true)
    ..setCurrentUser(_reader('art-reader'));
  final provider = SampleProvider()..viewer = profile;
  final attendance = VisitProviderFake(provider.calls);
  provider.visit = attendance;
  provider.seedArtworksForTesting(<Artwork>[
    Artwork(
      id: artworkKey,
      walletAddress: 'fixture-owner',
      title: 'Resize artwork',
      artist: 'Maker',
      description: 'A public work for the resize test.',
      position: const LatLng(46.051, 14.5088),
      rewards: 0,
      createdAt: DateTime.utc(2025),
    ),
  ]);
  provider.discussion = <ArtworkComment>[
    ArtworkComment(
      id: 'reply-target',
      artworkId: artworkKey,
      userId: 'other-account',
      userName: 'Neza',
      content: 'A note on the work.',
      createdAt: DateTime.utc(2025),
    ),
  ];
  return (profile: profile, provider: provider, attendance: attendance);
}

void main() {
  final navigation = PublicEntryNavigation.instance;

  setUp(() {
    navigation.resetForTest();
    navigation.clock = DateTime.now;
    RecordPageMemory.resetForTest();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Never the real server: this runs in a browser with a network.
    BackendApiService()
        .setHttpClient(MockClient((_) async => http.Response('{}', 404)));
  });

  tearDown(() {
    navigation.resetForTest();
    navigation.clock = DateTime.now;
    RecordPageMemory.resetForTest();
    BackendApiService().setHttpClient(http.Client());
  });

  testWidgets('a phone post keeps its words through Settings and both resizes',
      (tester) async {
    final browserUri = Uri.parse('/en/posts/$_postId/?ref=share#details');
    final target = const ShareDeepLinkParser().parse(browserUri)!;
    navigation.browserUriForTesting = browserUri;
    final takeover = PublicEntityTakeoverProvider()
      ..seed(
        initialUri: Uri.parse('/en/posts/$_postId'),
        entryUri: browserUri,
        target: target,
      );
    final deepLinks = DeepLinkProvider()..setPending(target);
    final mapDeepLinks = MapDeepLinkProvider();
    final observer = _browserLocationObserver(navigation);
    addTearDown(takeover.dispose);
    addTearDown(deepLinks.dispose);
    addTearDown(mapDeepLinks.dispose);
    addTearDown(observer.dispose);
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts/$_postId') {
        return http.Response(
          '{"success":true,"data":{"id":"$_postId",'
          '"authorName":"Post author","content":"Resize post",'
          '"createdAt":"2026-12-20T12:00:00.000Z"}}',
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/community/posts/$_postId/comments') {
        return http.Response('{"success":true,"data":[]}', 200,
            headers: const {'content-type': 'application/json'});
      }
      return http.Response('{}', 200,
          headers: const {'content-type': 'application/json'});
    }));

    final reportError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(390, 844),
      signedInProfile: _reader('post-reader'),
      useLiveMediaQuery: true,
      child: const MainApp(),
      navigatorObservers: [observer],
      extraProviders: [
        ChangeNotifierProvider<MapDeepLinkProvider>.value(value: mapDeepLinks),
        ChangeNotifierProvider<DeepLinkProvider>.value(value: deepLinks),
        ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: takeover,
        ),
        ChangeNotifierProvider<ActivationPromptProvider>(
          create: (_) => ActivationPromptProvider(),
        ),
      ],
    );
    // From here on a failed expectation must say what it expected.
    FlutterError.onError = reportError;
    expect(errors, isEmpty);
    await _waitForPost(tester, desktop: false);
    expect(navigation.visibleEntityUrl, browserUri.toString());
    final field = find.byKey(
      const ValueKey<String>('post-comment-composer-field'),
    );
    await tester.enterText(field, 'Kept through Settings and resize');

    await _resizeUntil(
      tester,
      const Size(1200, 900),
      () =>
          find.byType(DesktopShell).evaluate().isNotEmpty &&
          find.text('Resize post').evaluate().isNotEmpty,
    );
    await _waitForPost(tester, desktop: true);
    expect(tester.widget<TextField>(field).controller!.text,
        'Kept through Settings and resize');
    expect(navigation.visibleEntityUrl, browserUri.toString());

    await tester.tap(find.byKey(const Key('island_settings')));
    await _pumpUntil(
      tester,
      () => find.byType(DesktopSettingsScreen).evaluate().isNotEmpty,
    );
    await tester.tap(find.byKey(const Key('page_back')));
    await _waitForPost(tester, desktop: true);
    expect(tester.widget<TextField>(field).controller!.text,
        'Kept through Settings and resize');

    await _resizeUntil(
      tester,
      const Size(390, 844),
      () =>
          find.byType(DesktopShell).evaluate().isEmpty &&
          find.text('Resize post').evaluate().isNotEmpty,
    );
    await _waitForPost(tester, desktop: false);
    expect(tester.widget<TextField>(field).controller!.text,
        'Kept through Settings and resize');
    expect(navigation.visibleEntityUrl, browserUri.toString());
    expect(
      ModalRoute.of(tester.element(find.byType(PostDetailScreen)))
          ?.settings
          .name,
      browserUri.toString(),
      reason: 'the observer leaves the named post route current on phone',
    );
    await tester.pump();
    expect(navigation.visibleEntityUrl, browserUri.toString());
    await _waitForBrowserAt(tester, browserUri.toString());
    expect(errors, isEmpty);
  });

  testWidgets(
      'an expired artwork entry keeps its one view and nearby link after widening and Slovene Settings',
      (tester) async {
    const englishPath = '/en/artworks/$artworkKey';
    final browserUri = Uri.parse('$englishPath?ref=share#details');
    final target = const ShareDeepLinkParser().parse(browserUri)!;
    final start = DateTime.utc(2026, 12, 29, 8);
    var now = start;
    navigation.clock = () => now;
    navigation.browserUriForTesting = browserUri;
    final takeover = PublicEntityTakeoverProvider()
      ..seed(
        initialUri: Uri.parse(englishPath),
        entryUri: browserUri,
        target: target,
      );
    takeover.validateBootstrap(
      raw: <String, dynamic>{
        'version': 2,
        'identity': <String, dynamic>{
          'type': 'artwork',
          'id': artworkKey,
          'locale': 'en',
          'canonicalPath': englishPath,
        },
        'revision': List.filled(64, 'e').join(),
        'generatedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(minutes: 10)).toIso8601String(),
        'presentation': <String, dynamic>{
          'version': 2,
          'type': 'artwork',
          'id': artworkKey,
          'locale': 'en',
          'canonicalPath': englishPath,
          'links': <String, dynamic>{
            'nearbyArtworks': <dynamic>[
              <String, dynamic>{
                'title': 'Stone Gate',
                'url': '/en/artworks/a1'
              },
            ],
          },
        },
      },
      initialUri: Uri.parse(englishPath),
      target: target,
      now: start,
    );
    final deepLinks = DeepLinkProvider()..setPending(target);
    final observer = _browserLocationObserver(navigation);
    final fixture = _artworkFixture();
    final viewed = <String>[];
    ArtworkDetailPage.artworkViewedRecorderForTesting = viewed.add;
    addTearDown(() {
      takeover.dispose();
      deepLinks.dispose();
      observer.dispose();
      fixture.profile.dispose();
      fixture.provider.dispose();
      fixture.attendance.dispose();
      ArtworkDetailPage.artworkViewedRecorderForTesting = null;
    });

    final reportError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: _tallPhone,
      profileProvider: fixture.profile,
      signedInProfile: fixture.profile.currentUser,
      useLiveMediaQuery: true,
      child: const MainApp(),
      navigatorObservers: [observer],
      extraProviders: [
        ChangeNotifierProvider<DeepLinkProvider>.value(value: deepLinks),
        ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: takeover,
        ),
        ChangeNotifierProvider<ArtworkProvider>.value(value: fixture.provider),
        ChangeNotifierProvider<MapDeepLinkProvider>.value(
          value: fixture.provider.map,
        ),
        ChangeNotifierProvider<AttendanceProvider>.value(
          value: fixture.attendance,
        ),
        ChangeNotifierProvider<ArtworkArConfigProvider>(
          create: (_) => ArtworkArConfigProvider(),
        ),
        ChangeNotifierProvider<ActivationPromptProvider>(
          create: (_) => ActivationPromptProvider(),
        ),
      ],
    );
    // From here on a failed expectation must say what it expected.
    FlutterError.onError = reportError;
    expect(errors, isEmpty);
    await _waitForArtwork(tester, desktop: false);
    expect(viewed, <String>[artworkKey]);
    expect(
        fixture.provider.calls.where((call) => call == 'view'), hasLength(1));
    await _waitForNearbyLink(tester);
    await _waitForBrowserAt(tester, browserUri.toString());

    now = start.add(const Duration(minutes: 11));
    await _resizeUntil(
      tester,
      _tallDesktop,
      () =>
          find.byType(DesktopShell).evaluate().isNotEmpty &&
          find.text('Resize artwork').evaluate().isNotEmpty,
    );
    await _waitForArtwork(tester, desktop: true);
    expect(viewed, <String>[artworkKey]);
    expect(
        fixture.provider.calls.where((call) => call == 'view'), hasLength(1));
    await _waitForNearbyLink(tester);
    expect(
      takeover.publicLinksForCanonicalPath(
        type: 'artwork',
        id: artworkKey,
        pathname: englishPath,
      )?['nearbyArtworks'],
      isA<List<dynamic>>(),
    );

    final english =
        AppLocalizations.of(tester.element(find.byType(ArtworkDetailPage)))!;
    await tester.tap(find.byKey(const Key('island_settings')));
    await _pumpUntil(
      tester,
      () => find.byType(DesktopSettingsScreen).evaluate().isNotEmpty,
    );
    await tester
        .tap(find.byKey(const ValueKey<String>('settings_category_looks')));
    await _pumpUntil(
      tester,
      () => find.text(english.settingsPageSl).evaluate().isNotEmpty,
    );
    await tester.tap(find.text(english.settingsPageSl));
    await _pumpUntil(
      tester,
      () =>
          Localizations.localeOf(
            tester.element(find.byType(DesktopSettingsScreen)),
          ).languageCode ==
          'sl',
    );
    await tester.tap(find.byKey(const Key('page_back')));
    await _pumpUntil(
      tester,
      () =>
          find.byType(ArtworkDetailPage).evaluate().isNotEmpty &&
          Localizations.localeOf(tester.element(find.byType(ArtworkDetailPage)))
                  .languageCode ==
              'sl' &&
          find.text('Stone Gate').evaluate().isNotEmpty,
    );
    expect(viewed, <String>[artworkKey]);
    expect(
        fixture.provider.calls.where((call) => call == 'view'), hasLength(1));
    const slovene = '/sl/umetnine/$artworkKey?ref=share#details';
    await _waitForVisibleEntity(tester, slovene);
    await _waitForBrowserAt(tester, slovene);
    expect(
      takeover.publicLinksForCanonicalPath(
        type: 'artwork',
        id: artworkKey,
        pathname: '/sl/umetnine/$artworkKey',
      )?['nearbyArtworks'],
      isA<List<dynamic>>(),
    );

    fixture.provider.notifyListeners();
    await tester.pump();
    await _waitForVisibleEntity(tester, slovene);
    await _waitForBrowserAt(tester, slovene);
    await _resizeUntil(
      tester,
      _tallPhone,
      () =>
          find.byType(DesktopShell).evaluate().isEmpty &&
          find.text('Resize artwork').evaluate().isNotEmpty,
    );
    await _waitForArtwork(tester, desktop: false);
    await _waitForVisibleEntity(tester, slovene);
    await _waitForBrowserAt(tester, slovene);
    expect(
      ModalRoute.of(tester.element(find.byType(ArtworkDetailPage)))
          ?.settings
          .name,
      browserUri.toString(),
      reason: 'the phone route keeps the address the visitor came with',
    );
    await _waitForNearbyLink(tester);

    await _resizeUntil(
      tester,
      _tallDesktop,
      () =>
          find.byType(DesktopShell).evaluate().isNotEmpty &&
          find.text('Resize artwork').evaluate().isNotEmpty,
    );
    await _waitForArtwork(tester, desktop: true);
    await _waitForVisibleEntity(tester, slovene);
    await _waitForBrowserAt(tester, slovene);
    await _waitForNearbyLink(tester);
    await tester.tap(find.byKey(const Key('page_back')));
    // Home keeps a moving mark while it reads, so it never settles here.
    await _pumpUntil(
      tester,
      () =>
          find.byType(ArtworkDetailPage).evaluate().isEmpty &&
          find.byType(DesktopHomeScreen).hitTestable().evaluate().isNotEmpty,
      reason: 'Back leaves the artwork for Home',
    );
    expect(errors, isEmpty);
  });

  testWidgets('desktop Home reopen uses a bare address and keeps the words',
      (tester) async {
    final browserUri = Uri.parse('/en/artworks/$artworkKey/?ref=share#details');
    final target = const ShareDeepLinkParser().parse(browserUri)!;
    navigation.browserUriForTesting = browserUri;
    final takeover = PublicEntityTakeoverProvider()
      ..seed(
        initialUri: Uri.parse('/en/artworks/$artworkKey'),
        entryUri: browserUri,
        target: target,
      );
    final deepLinks = DeepLinkProvider()..setPending(target);
    final observer = _browserLocationObserver(navigation);
    final fixture = _artworkFixture();
    addTearDown(() {
      takeover.dispose();
      deepLinks.dispose();
      observer.dispose();
      fixture.profile.dispose();
      fixture.provider.dispose();
      fixture.attendance.dispose();
    });
    final reportError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1200, 900),
      profileProvider: fixture.profile,
      signedInProfile: fixture.profile.currentUser,
      useLiveMediaQuery: true,
      child: const MainApp(),
      navigatorObservers: [observer],
      extraProviders: [
        ChangeNotifierProvider<DeepLinkProvider>.value(value: deepLinks),
        ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: takeover,
        ),
        ChangeNotifierProvider<ArtworkProvider>.value(value: fixture.provider),
        ChangeNotifierProvider<MapDeepLinkProvider>.value(
          value: fixture.provider.map,
        ),
        ChangeNotifierProvider<AttendanceProvider>.value(
          value: fixture.attendance,
        ),
        ChangeNotifierProvider<ArtworkArConfigProvider>(
          create: (_) => ArtworkArConfigProvider(),
        ),
        ChangeNotifierProvider<ActivationPromptProvider>(
          create: (_) => ActivationPromptProvider(),
        ),
      ],
    );
    // From here on a failed expectation must say what it expected.
    FlutterError.onError = reportError;
    expect(errors, isEmpty);
    await _waitForArtwork(tester, desktop: true);
    expect(navigation.visibleEntityUrl, browserUri.toString());
    final compose = find.byKey(const Key('work-compose'));
    await tester.ensureVisible(compose);
    await tester.pump();
    await tester.tap(compose);
    await _pumpUntil(
        tester, () => find.byType(TextField).evaluate().isNotEmpty);
    final editor = find.byType(TextField);
    await tester.enterText(editor, 'Words remain after Home');

    await tester.tap(find.byKey(const Key('page_back')));
    await _pumpUntil(
      tester,
      () =>
          find.byType(DesktopHomeScreen).evaluate().isNotEmpty &&
          find.byType(ArtworkDetailPage).evaluate().isEmpty,
    );
    expect(navigation.entryOwns(artworkKey), isFalse);

    await openArtwork(
      tester.element(find.byType(DesktopHomeScreen)),
      artworkKey,
      source: 'desktop_home_rail',
    );
    await _waitForArtwork(tester, desktop: true);
    expect(navigation.visibleEntityUrl, '/en/artworks/$artworkKey');
    final reopenedEditor = find.byType(TextField);
    expect(reopenedEditor, findsOneWidget);
    expect(
      tester.widget<TextField>(reopenedEditor).controller!.text,
      'Words remain after Home',
    );
    expect(errors, isEmpty);
  });
}
