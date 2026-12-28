import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/badge_fixtures.dart';
import '../support/profile_fixtures.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/profile_screen_harness.dart';
import '../support/qa_font_loader.dart';

/// Full page length proof for the R76 own and visitor profile drawings.
/// Set KUBUS_PROFILE_FRAMES to a folder to write the 16 frames.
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

  final output = Directory(frameRoot);
  late BackendApiService api;
  late ProfileImageHttpFixture imageFixture;

  setUpAll(() async {
    imageFixture = ProfileImageHttpFixture();
    await imageFixture.prepare();
    await QaFontLoader.ensureLoaded();
    output.createSync(recursive: true);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api = BackendApiService();
    api.setHttpClient(legacyProfileClient());
  });
  tearDown(() {
    api.setHttpClient(http.Client());
  });

  testWidgets('writes the full R76 profile drawing matrix', (tester) async {
    final previousImageClient = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider =
        () => imageFixture.createHttpClient(null);
    final authored = _works(6);
    final documented = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'profile-documented-1',
        'title': 'Wall by the river',
        'relationship': 'documented',
        'markerType': 'street_art',
        'artistName': 'Maja Novak',
      },
      <String, dynamic>{
        'id': 'profile-documented-2',
        'title': 'Garden passage',
        'relationship': 'documented',
        'markerType': 'street_art',
      },
    ];
    final collections = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'profile-collection-1',
        'name': 'Studies in place',
        'artworkCount': 4,
      },
    ];
    final events = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'profile-event-1',
        'title': 'Open studio',
        'startsAt': '2026-12-27T18:00:00Z',
        'locationName': 'Ljubljana',
      },
    ];

    for (final own in <bool>[true, false]) {
      for (final desktop in <bool>[true, false]) {
        for (final covered in <bool>[true, false]) {
          for (final brightness in <Brightness>[
            Brightness.light,
            Brightness.dark,
          ]) {
            final who = own ? 'y' : 'p';
            final cover = covered ? 'cover' : 'bare';
            final surface = desktop ? 'd' : 'p';
            final look = brightness == Brightness.light ? 'light' : 'dark';
            await _capture(
              tester,
              output,
              api: api,
              name: '$who-$cover-$surface-$look',
              own: own,
              desktop: desktop,
              covered: covered,
              brightness: brightness,
              authored: authored,
              documented: documented,
              collections: collections,
              events: events,
            );
          }
        }
      }
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpProfileFrames(tester);
    await PublicFallbackService().resetForTesting();
    debugNetworkImageHttpClientProvider = previousImageClient;
  });
}

List<Map<String, dynamic>> _works(int count) => <Map<String, dynamic>>[
      for (var index = 0; index < count; index++)
        <String, dynamic>{
          'id': 'profile-work-$index',
          'title': 'Study $index',
          'artistName': 'Ana Kova\u010d',
        },
    ];

List<Map<String, dynamic>> _posts(User user) => <Map<String, dynamic>>[
      for (var index = 0; index < 3; index++)
        <String, dynamic>{
          'id': 'profile-post-$index',
          'content': 'Notes from the studio, post ${index + 1}.',
          'createdAt': DateTime.utc(2026, 12, 1 + index).toIso8601String(),
          'author': <String, dynamic>{
            'id': user.id,
            'displayName': user.name,
            'username': user.username,
            'isArtist': true,
          },
        },
    ];

class _CountedProfileProvider extends ProfileProvider {
  @override
  int? get knownPostsCount => 3;

  @override
  int? get knownFollowersCount => 1284;

  @override
  int? get knownFollowingCount => 312;

  @override
  int? get knownWorksCount => 6;

  @override
  int? get knownCollectionsCount => 1;
}

Future<void> _capture(
  WidgetTester tester,
  Directory output, {
  required BackendApiService api,
  required String name,
  required bool own,
  required bool desktop,
  required bool covered,
  required Brightness brightness,
  required List<Map<String, dynamic>> authored,
  required List<Map<String, dynamic>> documented,
  required List<Map<String, dynamic>> collections,
  required List<Map<String, dynamic>> events,
}) async {
  final user = ProfileFixtures.user(
    isArtist: true,
    postsCount: 3,
    coverImageUrl: covered ? 'https://media.example.test/wide.png' : null,
  ).copyWith(walletAddress: ProfileFixtures.wallet);
  final posts = _posts(user);

  // Each frame starts from nothing: the screens keep their first package.
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpProfileFrames(tester);

  api.setHttpClient(own
      ? legacyProfileClient((request) async {
          final path = request.url.path;
          final relationship = request.url.queryParameters['relationship'];
          final data = path == '/api/collections'
              ? collections
              : path == '/api/events'
                  ? events
                      .map(
                        (event) => <String, dynamic>{
                          ...event,
                          'createdBy': user.id,
                        },
                      )
                      .toList(growable: false)
                  : path == '/api/community/posts'
                      ? posts
                      : path == '/api/artworks'
                          ? authored
                          : path.startsWith('/api/profiles/') &&
                                  path.endsWith('/artworks') &&
                                  relationship == 'documented'
                              ? documented
                              : path.startsWith('/api/profiles/') &&
                                      path.endsWith('/artworks')
                                  ? authored
                                  : const <Map<String, dynamic>>[];
          final body = <String, Object?>{
            'data': data,
            if (relationship != null) 'relationship': relationship,
            if (request.url.queryParameters['authorProfileId'] != null)
              'appliedFilters': <String, Object?>{
                'authorProfileId':
                    request.url.queryParameters['authorProfileId'],
              },
            'pagination': <String, Object?>{
              'total': data.length,
              'limit': 200,
              'offset': 0,
            },
          };
          return http.Response(
            jsonEncode(body),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        })
      : legacyProfileClient());

  final size = desktop ? const Size(1440, 3200) : const Size(390, 3200);
  await pumpProfileSurface(
    tester,
    surface: own
        ? desktop
            ? ProfileSurface.desktopOwner
            : ProfileSurface.mobileOwner
        : desktop
            ? ProfileSurface.desktopPublic
            : ProfileSurface.mobilePublic,
    user: user,
    size: size,
    locale: const Locale('en'),
    brightness: brightness,
    phoneMenu: !desktop,
    withAchievements: true,
    posts: ProfileFixtures.posts(
      count: 3,
      authorId: user.id,
      authorName: user.name,
    )
        .map((post) => post.copyWith(likeCount: 4, commentCount: 1))
        .toList(growable: false),
    taskProvider: BadgeTasks(
      definitions: badgeDefinitions,
      progress: drawnProgress(),
    ),
    artistArtworks: authored,
    documentedArtworks: documented,
    artistCollections: collections,
    artistEvents: events,
    publicStats: const <String, int>{
      'posts': 3,
      'followers': 1284,
      'following': 312,
      'authoredArtworks': 6,
      'documentedArtworks': 2,
    },
    paintGround: true,
    injectedProfileProvider: own ? _CountedProfileProvider() : null,
    captureBoundaryKey: const ValueKey<String>('profile-frame-boundary'),
  );
  // Pictures decode and reads answer outside the fake clock.
  for (var round = 0; round < 6; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await pumpProfileFrames(tester, count: 3);
  }
  expectNoUnexpectedRenderErrors();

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
}
