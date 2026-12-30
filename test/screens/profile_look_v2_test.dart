// Package V2 (29 December 2026): people's pages.
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/profile_fixtures.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/profile_screen_harness.dart';
import '../support/qa_font_loader.dart';

const _large = ValueKey<String>('profile-opening-large-portrait');
const _name = ValueKey<String>('profile-opening-name');
const _actions = ValueKey<String>('profile-opening-actions');
const _figures = ValueKey<String>('profile-opening-figures');

List<Map<String, dynamic>> _works(int count) => <Map<String, dynamic>>[
      for (var i = 0; i < count; i++)
        <String, dynamic>{
          'id': 'v2-work-$i',
          'title': 'Work $i',
          'category': 'installation',
          'metadata': <String, dynamic>{'year': '2026'},
          'artistName': 'Recorded Maker',
        },
    ];

const _collections = <Map<String, dynamic>>[
  <String, dynamic>{'id': 'c1', 'name': 'Doors', 'artwork_count': 4},
];

Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    ProfilePackageService.clearMemoryCacheForTesting();
  });
  tearDown(ProfilePackageService.clearMemoryCacheForTesting);

  testWidgets('a tablet shows the person beside a portrait of half the page',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(isArtist: true),
      size: const Size(768, 1024),
    );
    final portrait = tester.getRect(find.byKey(_large));
    final name = tester.getRect(find.byKey(_name));
    final actions = tester.getRect(find.byKey(_actions));
    final figures = tester.getRect(find.byKey(_figures));
    expect(portrait.left, closeTo(40, .5));
    expect(portrait.width, closeTo((768 - 80 - 21) / 2, .5));
    expect(name.left, closeTo(portrait.right + 21, .5));
    expect(name.top, lessThan(portrait.bottom));
    expect(actions.top, lessThan(portrait.bottom));
    expect(actions.right, closeTo(728, .5));
    expect(figures.right, closeTo(728, .5));
    await _done(tester);
  });

  testWidgets('a tablet page with a cover keeps the margin of 40',
      (tester) async {
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(() async {
      await fixture.prepare();
      fixture.registerImage(
        'c.png',
        await fixture.imageBytes(width: 1920, height: 1080),
      );
    });
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    addTearDown(() => debugNetworkImageHttpClientProvider = previous);
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(
        isArtist: true,
        coverImageUrl: 'https://media.example.test/c.png',
      ),
      size: const Size(834, 3200),
      artistArtworks: _works(3),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    final portrait = tester.getRect(
        find.byKey(const ValueKey<String>('profile-opening-portrait')));
    final actions = tester.getRect(find.byKey(_actions));
    final works = tester
        .getRect(find.byKey(const ValueKey<String>('profile-opening-works')));
    expect(portrait.left, closeTo(40, .5));
    expect(actions.left, closeTo(40, .5));
    expect(actions.right, closeTo(794, .5));
    expect(works.left, closeTo(40, .5));
    expect(works.right, closeTo(794, .5));
    await _done(tester);
    debugNetworkImageHttpClientProvider = previous;
  });

  testWidgets('works on the maker\'s page say kind and year, not the maker',
      (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(isArtist: true),
      size: const Size(390, 3200),
      artistArtworks: _works(3),
    );
    expect(find.text('Installation, 2026'), findsNWidgets(3));
    expect(find.text('Recorded Maker'), findsNothing);
    await _done(tester);
  });

  for (final (surface, width) in const [
    (ProfileSurface.mobileOwner, 390.0),
    (ProfileSurface.desktopOwner, 1440.0),
  ]) {
    testWidgets('own works say kind and year on $surface', (tester) async {
      final api = BackendApiService();
      api.setHttpClient(legacyProfileClient((request) async => http.Response(
            jsonEncode(<String, Object?>{
              'data': request.url.path.endsWith('/artworks') &&
                      (request.url.queryParameters['relationship'] ??
                              'authored') ==
                          'authored'
                  ? _works(3)
                  : <Object>[],
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          )));
      addTearDown(() => api.setHttpClient(createPlatformHttpClient()));
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: Size(width, 4200),
      );
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Installation, 2026'), findsNWidgets(3));
      expect(find.text('Recorded Maker'), findsNothing);
      await _done(tester);
    });
  }

  testWidgets('more works than are drawn: the count stands in the link',
      (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProfileArtworkWallSection(
            items: _works(3),
            totalCount: 30,
            onViewAll: () => opened = true,
            onOpen: (_) {},
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('View all (30)'));
    await tester.tap(find.text('View all (30)'));
    expect(opened, isTrue);
    await _done(tester);
  });

  for (final (label, works) in const [('with', 3), ('without', 0)]) {
    testWidgets('desktop, no posts, $label works: the word and one top line',
        (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        user: ProfileFixtures.user(isArtist: true),
        size: const Size(1440, 3200),
        artistArtworks: _works(works),
        artistCollections: _collections,
        publicStats: <String, int>{
          'authoredArtworks': works,
          'documentedArtworks': 0,
        },
      );
      final empty = tester.getRect(find.text('No posts yet.'));
      final collections = tester.getRect(find.text('Collections'));
      expect(collections.top, closeTo(empty.top, 4));
      expect(
        find.byWidgetPredicate(
          (w) => w is KubusSquareTitle && w.title == 'Posts',
        ),
        findsOneWidget,
      );
      await _done(tester);
    });
  }
}
