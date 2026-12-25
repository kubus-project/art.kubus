import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';
import '../support/qa_font_loader.dart';

/// Inspectable visitor-profile frames. Set KUBUS_PROFILE_FRAMES to a folder to
/// write the requested 390, 900, 1440, and large-text frames there.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final frameRoot = Platform.environment['KUBUS_PROFILE_FRAMES'];
  if (frameRoot == null || frameRoot.isEmpty) {
    test(
      'profile page visual frames are opt-in',
      () {},
      skip: 'Set KUBUS_PROFILE_FRAMES to write profile screenshots.',
    );
    return;
  }

  late BackendApiService api;
  setUp(() {
    api = BackendApiService();
    api.setHttpClient(legacyProfileClient());
  });
  tearDown(() => api.setHttpClient(http.Client()));

  final output = Directory(frameRoot);
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    output.createSync(recursive: true);
  });

  testWidgets('writes the public profile visual matrix', (tester) async {
    const authored = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'profile-work-1',
        'title': 'River study',
        'artistName': 'Ana Kovač',
        'imageAuthor': 'Maja Novak',
        'imageLicense': 'CC BY-SA 4.0',
      },
      <String, dynamic>{
        'id': 'profile-work-2',
        'title': 'Night garden',
        'artistName': 'Ana Kovač',
      },
    ];
    const documented = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'profile-documented-1',
        'title': 'Wall by the river',
        'relationship': 'documented',
        'artistName': 'Maja Novak',
        'imageAuthor': 'Maja Novak',
        'imageLicense': 'CC BY-SA 4.0',
      },
    ];
    const collections = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'profile-collection-1',
        'name': 'Studies in place',
        'artworkCount': 4,
      },
    ];
    const events = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'profile-event-1',
        'title': 'Open studio',
        'startsAt': '2026-12-27T18:00:00Z',
        'locationName': 'Ljubljana',
      },
    ];
    final cases = <_ProfileScene>[
      _ProfileScene(
        'artist',
        ProfileFixtures.user(isArtist: true),
        artistArtworks: authored,
        documentedArtworks: documented,
        artistCollections: collections,
        artistEvents: events,
      ),
      _ProfileScene(
        'institution',
        ProfileFixtures.user(
          name: 'Muzej sodobne umetnosti Metelkova',
          username: 'msum_metelkova',
          isInstitution: true,
          isVerified: true,
        ),
        artistCollections: collections,
        artistEvents: events,
      ),
      _ProfileScene(
        'plain',
        ProfileFixtures.user(),
        publicStats: const <String, int>{
          'posts': 0,
          'followers': 0,
          'following': 0,
          'authoredArtworks': 0,
          'documentedArtworks': 0,
          'publicStreetArtAdded': 0,
        },
      ),
      _ProfileScene(
        'both',
        ProfileFixtures.user(
          isArtist: true,
          isInstitution: true,
          isVerified: true,
        ),
        artistArtworks: authored,
        documentedArtworks: documented,
        artistCollections: collections,
        artistEvents: events,
      ),
      _ProfileScene(
        'owner-view',
        ProfileFixtures.user(isArtist: true),
        viewerIsSubject: true,
        artistArtworks: authored,
        documentedArtworks: documented,
        artistCollections: collections,
        artistEvents: events,
      ),
      _ProfileScene(
        'private',
        ProfileFixtures.user(),
        outcome: Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
          const PublicEntityNotFound<ProfileCriticalPackage>(),
        ),
      ),
      _ProfileScene(
        'gone',
        ProfileFixtures.user(),
        outcome: Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
          const PublicEntityNotFound<ProfileCriticalPackage>(),
        ),
      ),
      _ProfileScene(
        'failed',
        ProfileFixtures.user(),
        outcome: Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>.value(
          const PublicEntityTransientFailure<ProfileCriticalPackage>(
            reason: 'visual fixture failure',
          ),
        ),
      ),
    ];
    const sizes = <Size>[
      Size(390, 844),
      Size(900, 1200),
      Size(1440, 900),
    ];
    const appearance = <({Brightness brightness, Locale locale})>[
      (brightness: Brightness.light, locale: Locale('en')),
      (brightness: Brightness.dark, locale: Locale('sl')),
      (brightness: Brightness.light, locale: Locale('sl')),
      (brightness: Brightness.dark, locale: Locale('en')),
    ];

    for (var sceneIndex = 0; sceneIndex < cases.length; sceneIndex++) {
      final scene = cases[sceneIndex];
      for (var sizeIndex = 0; sizeIndex < sizes.length; sizeIndex++) {
        final size = sizes[sizeIndex];
        for (var appearanceIndex = 0;
            appearanceIndex < appearance.length;
            appearanceIndex++) {
          final look = appearance[
              (sceneIndex + sizeIndex + appearanceIndex) % appearance.length];
          await _capture(
            tester,
            output,
            name: '${scene.name}-${size.width.toInt()}-'
                '${look.brightness.name}-${look.locale.languageCode}-'
                'variant$appearanceIndex',
            scene: scene,
            size: size,
            locale: look.locale,
            brightness: look.brightness,
          );
        }
      }
    }

    await _capture(
      tester,
      output,
      name: 'long-name-390-text2-dark-sl',
      scene: _ProfileScene(
        'long-name',
        ProfileFixtures.user(
          name: 'Ana Kovač Institute for Contemporary Muralism and Practice',
          username: ProfileFixtures.maxLengthUsername,
          isArtist: true,
          isVerified: true,
        ),
      ),
      size: const Size(390, 844),
      locale: const Locale('sl'),
      brightness: Brightness.dark,
      textScale: 2,
    );

    await _capture(
      tester,
      output,
      name: 'long-name-320-text2-dark-sl',
      scene: _ProfileScene(
        'long-name-narrow',
        ProfileFixtures.user(
          name: 'Ana KovaÄ Institute for Contemporary Muralism and Practice',
          username: ProfileFixtures.maxLengthUsername,
          isArtist: true,
          isVerified: true,
        ),
      ),
      size: const Size(320, 700),
      locale: const Locale('sl'),
      brightness: Brightness.dark,
      textScale: 2,
    );
  });
}

class _ProfileScene {
  const _ProfileScene(
    this.name,
    this.user, {
    this.viewerIsSubject = false,
    this.outcome,
    this.artistArtworks = const <Map<String, dynamic>>[],
    this.documentedArtworks = const <Map<String, dynamic>>[],
    this.artistCollections = const <Map<String, dynamic>>[],
    this.artistEvents = const <Map<String, dynamic>>[],
    this.publicStats,
  });

  final String name;
  final User user;
  final bool viewerIsSubject;
  final Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>? outcome;
  final List<Map<String, dynamic>> artistArtworks;
  final List<Map<String, dynamic>> documentedArtworks;
  final List<Map<String, dynamic>> artistCollections;
  final List<Map<String, dynamic>> artistEvents;
  final Map<String, int>? publicStats;
}

Future<void> _capture(
  WidgetTester tester,
  Directory output, {
  required String name,
  required _ProfileScene scene,
  required Size size,
  required Locale locale,
  required Brightness brightness,
  double textScale = 1,
}) async {
  final phone = size.width < 600;
  await pumpProfileSurface(
    tester,
    surface: phone ? ProfileSurface.mobilePublic : ProfileSurface.desktopPublic,
    user: scene.user,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    viewerIsSubject: scene.viewerIsSubject,
    phoneMenu: phone,
    loadOutcome: scene.outcome,
    publicStats: scene.publicStats,
    artistArtworks: scene.artistArtworks,
    documentedArtworks: scene.documentedArtworks,
    artistCollections: scene.artistCollections,
    artistEvents: scene.artistEvents,
    withAchievements: scene.name == 'artist' || scene.name == 'both',
    posts: scene.name == 'artist' || scene.name == 'both'
        ? ProfileFixtures.posts(
            authorId: scene.user.id, authorName: scene.user.name)
        : const <CommunityPost>[],
    paintGround: true,
    captureBoundaryKey: const ValueKey<String>('profile-frame-boundary'),
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey<String>('profile-frame-boundary')),
  );
  late final List<int> png;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    png = data!.buffer.asUint8List();
    image.dispose();
  });
  File('${output.path}/$name.png').writeAsBytesSync(png);
  await tester.pump(const Duration(seconds: 2));
}
