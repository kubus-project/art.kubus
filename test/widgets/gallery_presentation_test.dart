import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/gallery_presentation.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/detail/gallery_presentation.dart';
import 'package:art_kubus/widgets/detail/record_columns.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/qa_font_loader.dart';

const host = '11111111-1111-4111-8111-111111111111';
const allowed = '22222222-2222-4222-8222-222222222222';
const denied = '33333333-3333-4333-8333-333333333333';

class _SignedIn extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

http.Response _json(Map<String, dynamic> data, [int status = 200]) {
  return http.Response(jsonEncode(data), status, headers: {
    'content-type': 'application/json',
    'cache-control': 'private, no-store'
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  late BackendApiService api;

  setUp(() {
    api = BackendApiService();
    SharedPreferences.setMockInitialValues({});
    api.setAuthTokenForTesting(null);
  });
  tearDown(() => api.setHttpClient(http.Client()));

  Future<void> render(
    WidgetTester tester, {
    required Size extent,
    required Brightness brightness,
    required Locale locale,
    bool exhibition = false,
    bool worksWall = false,
    bool record = false,
    bool signedIn = false,
    VoidCallback? onRetry,
  }) async {
    Widget columns(Widget child) =>
        record ? RecordColumns(child: child) : child;
    Widget account(Widget child) => signedIn
        ? ChangeNotifierProvider<ProfileProvider>(
            create: (_) => _SignedIn(), child: child)
        : child;
    tester.view.physicalSize = extent;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      account(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            child: GalleryHostScope(
              type: exhibition
                  ? GalleryHostType.exhibition
                  : GalleryHostType.profile,
              hostId: host,
              builder: (_) => columns(GalleryPanel(
                exhibitionDetail: exhibition,
                worksWall: worksWall,
                onRetry: onRetry,
                fallback: const Text('Legacy work'),
              )),
            ),
          ),
        ),
      )),
    );
    await tester.pumpAndSettle();
  }

  final cases = [
    (
      GalleryMode.wall,
      const Size(320, 720),
      Brightness.light,
      const Locale('en')
    ),
    (
      GalleryMode.rooms,
      const Size(393, 844),
      Brightness.dark,
      const Locale('sl')
    ),
    (
      GalleryMode.field,
      const Size(1440, 900),
      Brightness.dark,
      const Locale('en')
    ),
  ];
  for (final (mode, size, brightness, locale) in cases) {
    testWidgets('${mode.name} renders public content without overflow',
        (tester) async {
      final paths = <String>[];
      api.setHttpClient(MockClient((request) async {
        paths.add(request.url.path);
        expect(request.headers.keys.map((key) => key.toLowerCase()),
            isNot(contains('authorization')));
        if (request.url.path.endsWith('/gallery')) {
          return _json({
            'success': true,
            'data': {
              'source': 'postgresql',
              'publishedRevision': 4,
              'layout': GalleryLayout(
                mode: mode,
                artworkOrder: const [allowed, denied],
                artworkSizes: const {},
                leadArtworkId: allowed,
                sectionOrder: const [
                  'identity',
                  'work',
                  'stats',
                  'activity',
                  'recognition',
                  'publicArt'
                ],
                hiddenSections: const [],
              ).toJson(),
              'items': [
                {'type': 'artwork', 'id': allowed},
                {'type': 'artwork', 'id': denied},
              ],
            },
          });
        }
        final id = request.url.pathSegments.last;
        expect(request.url.queryParameters['currentMedia'], 'true');
        return _json({
          'success': true,
          'source': 'postgresql',
          'mode': 'current-media',
          'current': true,
          'publicMediaAllowed': id == allowed,
          'data': {
            'id': id,
            'title': id == allowed
                ? 'An intentionally long artwork title for narrow screens'
                : 'Held artwork',
            'artist': 'Synthetic artist',
            'description': 'Documentation for the gallery.',
            'latitude': 46.0,
            'longitude': 14.0,
          },
        });
      }));
      await render(tester,
          extent: size, brightness: brightness, locale: locale);
      expect(find.textContaining('An intentionally long artwork title'),
          findsOneWidget);
      expect(find.text('Held artwork'), findsNothing);
      expect(find.text('Legacy work'), findsNothing);
      expect(find.byType(GalleryCurateButton), findsNothing);
      expect(paths.where((path) => path.endsWith('/draft')), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'curated profile wall keeps its order, also for a work with no picture',
      (tester) async {
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/gallery')) {
        return _json({
          'success': true,
          'data': {
            'source': 'postgresql',
            'publishedRevision': 4,
            'layout': const GalleryLayout(
              mode: GalleryMode.rooms,
              artworkOrder: [denied, allowed],
              artworkSizes: {},
              leadArtworkId: allowed,
              sectionOrder: [
                'identity',
                'work',
                'stats',
                'activity',
                'recognition',
                'publicArt'
              ],
              hiddenSections: [],
            ).toJson(),
            'items': [
              {'type': 'artwork', 'id': allowed},
              {'type': 'artwork', 'id': denied},
            ],
          },
        });
      }
      final id = request.url.pathSegments.last;
      return _json({
        'success': true,
        'source': 'postgresql',
        'mode': 'current-media',
        'current': true,
        'publicMediaAllowed': true,
        'data': {
          'id': id,
          'title': id == allowed ? 'Credited image' : 'Drawing only',
          'artist': 'Fixture artist',
          'description': '',
          if (id == allowed) 'imageUrl': 'https://example.test/$id.png',
        },
      });
    }));

    await render(
      tester,
      extent: const Size(390, 844),
      brightness: Brightness.light,
      locale: const Locale('en'),
      worksWall: true,
    );

    expect(find.byType(ArtworkWall), findsNothing);
    expect(tester.getTopLeft(find.text('Drawing only')).dx,
        lessThan(tester.getTopLeft(find.text('Credited image')).dx));
    expect(find.byKey(const ValueKey('artwork-wall-drawing:$denied:light')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('artwork-wall-drawing:$allowed:light')),
        findsNothing);
    expect(find.byType(KubusCachedImage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in const <double>[390, 768, 1440, 2000]) {
    testWidgets('a venue word leaves Curate gallery whole at $width',
        (tester) async {
      const layout = GalleryLayout(
        mode: GalleryMode.wall,
        artworkOrder: [allowed],
        artworkSizes: {},
        leadArtworkId: null,
        sectionOrder: [
          'identity',
          'work',
          'stats',
          'activity',
          'recognition',
          'publicArt'
        ],
        hiddenSections: [],
      );
      const items = [
        {'type': 'artwork', 'id': allowed}
      ];
      AccountSessionFixture.start(accountId: 'account-a');
      addTearDown(AccountSessionFixture.end);
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/draft')) {
          return _json({
            'success': true,
            'data': {
              'revision': 1,
              'publishedRevision': 1,
              'draft': layout.toJson(),
              'defaultLayout': layout.toJson(),
              'canPublish': true,
              'items': items,
              'unavailableArtworkIds': <String>[],
            },
          });
        }
        if (request.url.path.endsWith('/gallery')) {
          return _json({
            'success': true,
            'data': {
              'source': 'postgresql',
              'publishedRevision': 1,
              'layout': layout.toJson(),
              'items': items,
            },
          });
        }
        return _json({
          'success': true,
          'source': 'postgresql',
          'mode': 'current-media',
          'current': true,
          'publicMediaAllowed': true,
          'data': {'id': allowed, 'title': 'Mural', 'artist': 'Fixture'},
        });
      }));
      await render(
        tester,
        extent: Size(width, 900),
        brightness: Brightness.light,
        locale: const Locale('sl'),
        worksWall: true,
        record: true,
        signedIn: true,
      );

      final label = find.descendant(
          of: find.byType(GalleryCurateButton),
          matching: find.byType(RichText));
      expect(label, findsOneWidget);
      final line = tester.renderObject<RenderParagraph>(label);
      expect(line.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(line.size.width),
          reason: 'no word is cut');
      // The narrow column of a tablet has room for its two words only.
      if (width != 768) {
        expect(line.size.height, lessThan(line.preferredLineHeight * 1.5));
      }
      final button = tester.getRect(find.byType(GalleryCurateButton));
      expect(button.left, greaterThanOrEqualTo(0));
      expect(button.right, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('9 and 14: exhibition Works falls on the phone and names a fault',
      (tester) async {
    var fail = true;
    api.setHttpClient(MockClient((request) async {
      if (fail) return _json({'success': false, 'error': 'down'}, 503);
      return _json({
        'success': true,
        'data': {
          'source': 'postgresql',
          'publishedRevision': 1,
          'layout': const GalleryLayout(
            mode: GalleryMode.wall,
            artworkOrder: [],
            artworkSizes: {},
            leadArtworkId: null,
            sectionOrder: [
              'identity',
              'work',
              'stats',
              'activity',
              'recognition',
              'publicArt'
            ],
            hiddenSections: [],
          ).toJson(),
          'items': [],
        },
      });
    }));
    await render(tester,
        extent: const Size(390, 844),
        brightness: Brightness.light,
        locale: const Locale('en'),
        exhibition: true);
    expect(tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).slant,
        KubusSlant.falling);
    expect(find.text('Works could not be loaded.'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Works could not be loaded.'), findsNothing);
  });

  for (final width in [320.0, 390.0, 900.0]) {
    testWidgets(
        'exhibition wall at $width keeps the published order and media gate',
        (tester) async {
      final ids = [
        for (var i = 0; i < 4; i++) 'aaaaaaaa-bbbb-4444-8111-00000000000$i'
      ];
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/gallery')) {
          expect(request.url.path, '/api/exhibitions/$host/gallery');
          return _json({
            'success': true,
            'data': {
              'source': 'postgresql',
              'publishedRevision': 3,
              'layout': GalleryLayout(
                mode: GalleryMode.wall,
                artworkOrder: ids.reversed.toList(),
                artworkSizes: const {},
                leadArtworkId: null,
                sectionOrder: const ['identity', 'program', 'artworks'],
                hiddenSections: const [],
              ).toJson(),
              'items': [
                for (final id in [...ids, denied]) {'type': 'artwork', 'id': id}
              ],
            }
          });
        }
        final id = request.url.pathSegments.last;
        expect(request.url.queryParameters['currentMedia'], 'true');
        return _json({
          'success': true,
          'source': 'postgresql',
          'mode': 'current-media',
          'current': true,
          'publicMediaAllowed': id != denied,
          'data': {
            'id': id,
            'title': 'Work ${ids.indexOf(id)}',
            'artist': 'Fixture',
            'latitude': 46.0,
            'longitude': 14.0
          }
        });
      }));
      await render(tester,
          extent: Size(width, 900),
          brightness: Brightness.light,
          locale: const Locale('sl'),
          exhibition: true);
      expect(
          tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
          'Dela');
      expect(find.text('Work -1'), findsNothing);
      expect(find.text('Legacy work'), findsNothing);
      final offsets = [
        for (final i in [3, 2, 1, 0]) tester.getTopLeft(find.text('Work $i'))
      ];
      expect(offsets[0].dx, lessThan(offsets[1].dx));
      if (width >= 900) {
        expect(offsets[2].dx, greaterThan(offsets[1].dx));
        expect(offsets[3].dx, greaterThan(offsets[2].dx));
      } else {
        expect(offsets[2].dx, offsets[0].dx);
        expect(offsets[2].dy, greaterThan(offsets[0].dy));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'an unconfigured exhibition wall continues under each picture with equal gaps',
      (tester) async {
    const ids = <String>[
      'aaaaaaaa-bbbb-4444-8111-000000000000',
      'aaaaaaaa-bbbb-4444-8111-000000000001',
      'aaaaaaaa-bbbb-4444-8111-000000000002',
      'aaaaaaaa-bbbb-4444-8111-000000000003',
      'aaaaaaaa-bbbb-4444-8111-000000000004',
      'aaaaaaaa-bbbb-4444-8111-000000000005',
      'aaaaaaaa-bbbb-4444-8111-000000000006',
      'aaaaaaaa-bbbb-4444-8111-000000000007',
    ];
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/gallery')) {
        return _json({
          'success': true,
          'data': {
            'source': 'postgresql',
            'publishedRevision': 3,
            'layout': GalleryLayout(
              mode: GalleryMode.wall,
              artworkOrder: ids,
              artworkSizes: const {},
              leadArtworkId: null,
              sectionOrder: const ['identity', 'program', 'artworks'],
              hiddenSections: const [],
            ).toJson(),
            'items': [
              for (final id in ids) {'type': 'artwork', 'id': id}
            ],
          },
        });
      }
      final id = request.url.pathSegments.last;
      expect(request.url.queryParameters['currentMedia'], 'true');
      return _json({
        'success': true,
        'source': 'postgresql',
        'mode': 'current-media',
        'current': true,
        'publicMediaAllowed': true,
        'data': {
          'id': id,
          'title': ids.indexOf(id) == 0
              ? List.filled(24, 'Exhibition').join(' ')
              : 'Work ${ids.indexOf(id)}',
          'artist': 'Fixture',
          'latitude': 46.0,
          'longitude': 14.0,
        },
      });
    }));
    await render(
      tester,
      extent: const Size(900, 900),
      brightness: Brightness.light,
      locale: const Locale('en'),
      exhibition: true,
    );

    final tiles = [
      for (final id in ids) tester.getRect(find.byKey(ValueKey<String>(id)))
    ];
    for (var column = 0; column < 4; column++) {
      expect(
        tiles[column + 4].top - tiles[column].bottom,
        closeTo(21, 0.5),
        reason: 'the second picture in column $column follows its own first',
      );
    }
    for (var column = 0; column < 3; column++) {
      expect(tiles[column + 1].left - tiles[column].right, closeTo(21, 0.5));
    }
    expect(tester.takeException(), isNull);
  });

  for (final (name, exhibition) in [('profile', false), ('exhibition', true)]) {
    testWidgets('a $name work that could not be read is said, with Retry',
        (tester) async {
      const held = '44444444-4444-4444-8444-444444444444';
      var down = true;
      var hostAsked = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.endsWith('/gallery')) {
          return _json({
            'success': true,
            'data': {
              'source': 'postgresql',
              'publishedRevision': 3,
              'layout': const GalleryLayout(
                mode: GalleryMode.wall,
                artworkOrder: [allowed, held, denied],
                artworkSizes: {},
                leadArtworkId: null,
                sectionOrder: [
                  'identity',
                  'work',
                  'stats',
                  'activity',
                  'recognition',
                  'publicArt'
                ],
                hiddenSections: [],
              ).toJson(),
              'items': [
                for (final id in [allowed, held, denied])
                  {'type': 'artwork', 'id': id}
              ],
            },
          });
        }
        final id = request.url.pathSegments.last;
        if (id == held && down) {
          return _json({'success': false, 'error': 'down'}, 503);
        }
        return _json({
          'success': true,
          'source': 'postgresql',
          'mode': 'current-media',
          'current': true,
          'publicMediaAllowed': id != denied,
          'data': {
            'id': id,
            'title': id == held ? 'Second work' : 'First work',
            'artist': 'Fixture',
            'latitude': 46.0,
            'longitude': 14.0,
          },
        });
      }));
      await render(tester,
          extent: const Size(390, 1600),
          brightness: Brightness.light,
          locale: const Locale('en'),
          exhibition: exhibition,
          worksWall: !exhibition,
          onRetry: () => hostAsked++);
      expect(find.text('First work'), findsOneWidget);
      expect(find.text('Second work'), findsNothing);
      expect(find.text('Some works could not be loaded.'), findsOneWidget);

      down = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Second work'), findsOneWidget);
      expect(hostAsked, 1, reason: 'the page reads its own list again too');
      // The one the public may not see is left out without a word.
      expect(find.text('Some works could not be loaded.'), findsNothing);
    });
  }

  testWidgets('current host denial never falls back to legacy artwork',
      (tester) async {
    api.setHttpClient(MockClient((_) async => _json({
          'success': false,
          'errorCode': 'GALLERY_NOT_FOUND',
        }, 404)));
    await render(
      tester,
      extent: const Size(320, 720),
      brightness: Brightness.light,
      locale: const Locale('en'),
    );
    expect(find.text('Legacy work'), findsNothing);
    expect(find.text('Gallery unavailable.'), findsOneWidget);
  });
}
