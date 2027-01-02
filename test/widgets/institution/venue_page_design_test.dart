// The venue page's design points after the first frames (0.8.10, venue review):
// the visit column, the address block, one column line, the credit's dots, an
// empty Works section, the imported logo and the state frames.

import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/programme_load_failure.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/product_surface_harness.dart';
import '../../support/profile_image_http_fixture.dart';
import '../../support/qa_font_loader.dart';

const _id = '75af266c-2605-41e9-a508-49529c419116';
const _unread = '11111111-2222-4333-8444-555555555555';
const _work = '22222222-2222-4222-8222-222222222222';
const _name = ValueKey('venue-name');
const _official = ValueKey('institution-visitor-source-link');
const _booking = ValueKey('institution-booking-link');
const _address = ValueKey('institution-address');
const _drawing = ValueKey('venue-cover-drawing');
const _map = ValueKey('institution-open-on-map');
const _website = ValueKey('institution-website-action');
const _credits = ValueKey('institution-image-credits');
const _sources = ValueKey('institution-data-sources');
const _logo = ValueKey('institution-logo-mark');
const _dot = ' \u00b7 ';

Map<String, Object?> _venue({
  Map<String, Object?>? info = const {
    'openingHoursText': 'Tue-Sun 10:00-18:00',
    'admission': 'mixed',
    'accessibilityNote': 'Step-free entrance.',
  },
  bool photo = false,
  String cover = 'cover.jpg',
  bool logo = false,
  bool imported = false,
}) =>
    {
      'id': _id,
      'name': 'City Museum',
      'description': 'A synthetic venue.',
      'type': 'museum',
      'kind': 'museum',
      'address': 'Main Street 1, 1000 Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': 'https://example.test',
      'stats': {
        'totalVisitors': 340,
        'activeEvents': 0,
        'artworkViews': 1204,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': false,
      'createdAt': '2026-07-01T10:00:00.000Z',
      if (imported) 'listingOrigin': 'imported',
      if (imported) 'claimState': 'unclaimed',
      if (logo) 'logoUrl': 'https://example.test/logo.jpg',
      if (photo) 'coverImageUrl': 'https://example.test/$cover',
      if (photo)
        'coverAttribution': {
          'credit': 'Synthetic photographer',
          'sourceUrl': 'https://example.test/cover',
          'licenseUrl': 'https://creativecommons.org/licenses/by-sa/4.0/',
        },
      'dataSources': [
        {
          'id': 'osm',
          'attributionLine': 'Data © OpenStreetMap contributors (ODbL)',
          'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
          'fields': ['name'],
        }
      ],
      if (info != null)
        'visitorAccess': {
          'status': 'approved',
          'sourceUrl': 'https://example.test/visit',
          'verifiedAt': '2026-11-02T12:00:00.000Z',
          'visitorInfo': info,
          'bookingUrl': 'https://example.test/book',
        },
    };

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: const {
      'content-type': 'application/json',
      'cache-control': 'private, no-store',
    });

void _install(
  Map<String, Object?> venue, {
  bool works = false,
  bool allowed = true,
  bool automatic = true,
  Completer<void>? hold,
  bool fail = false,
  bool Function()? galleryDown,
  bool Function()? worksDown,
}) {
  BackendApiService().setHttpClient(MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/institutions/$_id/gallery' &&
        (galleryDown?.call() ?? false)) {
      return _json({'success': false}, 503);
    }
    if (path == '/api/artworks/$_work' && (worksDown?.call() ?? false)) {
      return _json({'success': false}, 503);
    }
    if (path.startsWith('/api/institutions') && hold != null) {
      await hold.future;
    }
    if (fail && path.startsWith('/api/institutions')) {
      return _json({'success': false}, 503);
    }
    if (path == '/api/institutions') {
      return _json({
        'success': true,
        'institutions': [venue],
      });
    }
    if (works && path == '/api/institutions/$_id/gallery') {
      return _json({
        'success': true,
        'data': {
          'source': 'postgresql',
          'automatic': automatic,
          if (!automatic) 'publishedRevision': 2,
          'layout': {
            'schemaVersion': 1,
            'mode': 'wall',
            'artworkOrder': <String>[],
            'artworkSizes': <String, String>{},
            'sectionOrder': ['visit', 'artworks'],
            'hiddenSections': <String>[],
          },
          'items': [
            {'type': 'artwork', 'id': _work}
          ],
        },
      });
    }
    if (path == '/api/artworks/$_work') {
      if (!allowed) return _json({'success': false}, 404);
      return _json({
        'success': true,
        'source': 'postgresql',
        'mode': 'current-media',
        'current': true,
        'publicMediaAllowed': true,
        'data': {
          'id': _work,
          'title': 'A shown work',
          'artist': 'Synthetic artist',
          'latitude': 46.0,
          'longitude': 14.0,
        },
      });
    }
    if (path == '/api/public-map/venues') {
      return _json({
        'success': true,
        'data': {
          'venues': [
            {
              'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
              'institutionId': _id,
              'name': 'City Museum',
              'lat': 46.05,
              'lng': 14.51,
              'items': [
                {
                  'id': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
                  'type': 'exhibition',
                  'title': 'Running room',
                  'status': 'published',
                  'visibility': 'public',
                  'venueInstitutionId': _id,
                  'scheduleStatus': 'scheduled',
                  'startsOn': '2020-01-01',
                  'endsOn': '2099-12-31',
                  'timeZone': 'Europe/Ljubljana',
                }
              ],
            }
          ],
        },
      });
    }
    return _json({
      'success': true,
      'events': [
        {
          'id': 'e1',
          'status': 'published',
          'title': 'Artist talk',
          'startsAt': '2099-12-10T12:00:00Z',
        }
      ],
      'data': {'events': <Object>[]},
      'pagination': {'hasMore': false},
    });
  }));
}

Future<List<String>> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 5000),
  double textScale = 1,
  Widget? child,
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    textScale: textScale,
    locale: locale,
    child: child ?? const InstitutionDetailScreen(institutionId: _id),
  );
  FlutterError.onError = prior;
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return errors;
}

Future<void> _picture(WidgetTester tester) async {
  final pictures = ProfileImageHttpFixture();
  await tester.runAsync(() async {
    final bytes = await pictures.imageBytes(width: 960, height: 720);
    for (final path in ['cover.jpg', 'logo.jpg', 'proxy']) {
      pictures.registerImage(path, bytes);
    }
  });
  debugNetworkImageHttpClientProvider = () => pictures.createHttpClient(null);
}

Future<void> _settlePicture(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 500));
  }
  // Within the test: the binding checks the painting variables at its end.
  debugNetworkImageHttpClientProvider = null;
}

Finder _word(String title) =>
    find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == title);

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  var imageClientBeforeTest = debugNetworkImageHttpClientProvider;

  setUp(() {
    imageClientBeforeTest = debugNetworkImageHttpClientProvider;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
  });
  tearDown(() {
    debugNetworkImageHttpClientProvider = imageClientBeforeTest;
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  // R77: the measured places of the record opening. `x` is the edge the name
  // stands on, `visit` the content edge of what follows the opening.
  for (final (width, x, visit) in [
    (390.0, 21.0, 21.0),
    // Clear of the upright menu on a narrow window.
    (900.0, 573.24, 317.0),
    (1440.0, 920.0, 419.0),
  ]) {
    testWidgets(
        'facts stay in the opening and visit links follow at ${width.toInt()}',
        (tester) async {
      _install(_venue());
      expect(await _pump(tester, size: Size(width, 5000)), isEmpty);
      final hours = tester.getRect(find.text('Tue-Sun 10:00-18:00'));
      final facts = tester.getRect(find.text('Step-free entrance.'));
      final label = tester.getRect(find.text('Opening hours'));
      expect(label.left, closeTo(x, .01));
      expect(hours.left, closeTo(x + 106.21, .01));
      if (width < 760) {
        // R77: without a photograph the name comes right under the square, and
        // the address is said once.
        final name = tester.getRect(find.byKey(_name));
        expect(name.top - tester.getRect(find.byKey(_drawing)).bottom,
            lessThan(60));
        expect(hours.top, greaterThan(name.bottom));
        expect(find.text(tester.widget<Text>(find.byKey(_address)).data!),
            findsOneWidget);
      }
      final official = tester.getRect(find.byKey(_official));
      final booking = tester.getRect(find.byKey(_booking));
      expect(official.left, closeTo(visit, .01));
      expect(booking.left, closeTo(visit, .01));
      expect(official.height, greaterThanOrEqualTo(44));
      expect(booking.height, greaterThanOrEqualTo(44));
      expect(booking.top, closeTo(official.bottom, .01));
      expect(official.top, greaterThan(facts.bottom));
    });
  }

  testWidgets('without facts the links take their place', (tester) async {
    _install(_venue(info: const {}));
    expect(await _pump(tester), isEmpty);
    final official = tester.getRect(find.byKey(_official));
    expect(official.left, closeTo(21, .01));
    expect(official.top, closeTo(tester.getRect(_word('Visit')).bottom, .01));
    expect(tester.getRect(find.byKey(_booking)).top,
        closeTo(official.bottom, .01));
    expect(find.text('Opening hours'), findsNothing);
    expect(find.text('Accessibility'), findsNothing);
  });

  testWidgets('the address, its actions and the figures share the edges',
      (tester) async {
    _install(_venue());
    expect(await _pump(tester), isEmpty);
    final name = tester.getRect(find.byKey(_name));
    final address = tester.getRect(find.byKey(_address));
    final directions = tester
        .getRect(find.byKey(const ValueKey('institution-directions-action')));
    final website = tester.getRect(find.byKey(_website));
    expect(name.left, 21);
    expect(address.left, 21);
    expect(directions.left, 21);
    // The way to the map fits beside the address: one line, 8 under the name.
    final map = tester.getRect(find.byKey(_map));
    expect(map.top, closeTo(name.bottom + 8, .01));
    expect(map.left, closeTo(address.right + 21, 1));
    expect(address.top, greaterThan(map.top));
    expect(address.bottom, lessThanOrEqualTo(map.bottom));
    expect(directions.top, greaterThan(map.bottom));
    expect(website.right, closeTo(390 - 21, .01));
    expect(map.height, greaterThanOrEqualTo(44));
    expect(tester.getTopLeft(find.text('1,204')).dx, closeTo(21, .01));
    expect(tester.getTopLeft(find.text('340')).dx, closeTo(201.5, .01));
  });

  for (final (width, x, right) in [
    (1024.0, 652.87, 0.0),
    (1280.0, 817.26, 1244.57),
    (1440.0, 920.0, 1400.0),
    (1920.0, 1160.0, 1640.0),
    (2400.0, 1400.0, 1880.0),
  ]) {
    testWidgets('one column line at ${width.toInt()}', (tester) async {
      _install(_venue());
      expect(await _pump(tester, size: Size(width, 5000)), isEmpty);
      expect(tester.getRect(find.byKey(_name)).left, closeTo(x, .01));
      expect(tester.getRect(find.byKey(_address)).left, closeTo(x, .01));
      expect(
          tester
              .getRect(
                  find.byKey(const ValueKey('institution-directions-action')))
              .left,
          closeTo(x, .01));
      expect(tester.getRect(find.text('Opening hours')).left, closeTo(x, .01));
      expect(tester.getRect(find.text('Admission')).left, closeTo(x, .01));
      if (right > 0) {
        expect(tester.getRect(find.byKey(_website)).right, closeTo(right, .01));
      }
    });
  }

  testWidgets('a credit that does not fit stands part under part',
      (tester) async {
    await _picture(tester);
    _install(_venue(photo: true));
    expect(await _pump(tester), isEmpty);
    await _settlePicture(tester);
    final credit = find.byKey(_credits);
    expect(credit, findsOneWidget);
    expect(
        find.descendant(of: credit, matching: find.text(_dot)), findsNothing);
    final author =
        tester.getRect(find.text('Cover photo: Synthetic photographer'));
    final licence = tester.getRect(find.text('CC BY-SA 4.0'));
    final source = tester.getRect(find.text('Source'));
    // One wrapping line, not a row for each.
    expect(licence.left, greaterThan(author.right));
    expect(licence.center.dy, closeTo(author.center.dy, .5));
    expect(source.left, closeTo(author.left, .01));
    for (final link in ['CC BY-SA 4.0', 'Source']) {
      expect(
          tester
              .getSize(find.ancestor(
                  of: find.text(link), matching: find.byType(TextButton)))
              .height,
          greaterThanOrEqualTo(44));
    }
  });

  for (final width in <double>[1440, 2400]) {
    testWidgets('under the opening: two left edges at ${width.toInt()}',
        (tester) async {
      await _picture(tester);
      _install(_venue(photo: true, imported: true), works: true);
      expect(await _pump(tester, size: Size(width, 5000)), isEmpty);
      await _settlePicture(tester);
      // The page stops at 1440 and stands in the middle.
      final page = (width - 1440) / 2;
      final square =
          tester.getRect(find.byKey(const ValueKey('record-opening-square')));
      expect(square.left, closeTo(page + 144, .01));
      for (final title in ['Works', 'Visit']) {
        final word = tester.getRect(_word(title));
        expect(word.left, closeTo(square.left, .01), reason: title);
        expect(word.top, greaterThanOrEqualTo(square.bottom), reason: title);
      }
      final content = page + 419;
      expect(tester.getRect(find.text('A shown work')).left,
          closeTo(content, .01));
      for (final finder in [
        find.byKey(_official),
        find.byKey(_sources),
        find.text('1,204'),
      ]) {
        expect(tester.getRect(finder).left, closeTo(content, .01),
            reason: '$finder');
      }
    });
  }

  for (final (width, rows) in [(390.0, 2), (1440.0, 1)]) {
    testWidgets('the parts of a credit run on as lines, ${width.toInt()}',
        (tester) async {
      await _picture(tester);
      _install(_venue(photo: true));
      expect(await _pump(tester, size: Size(width, 5000)), isEmpty);
      await _settlePicture(tester);
      final author =
          tester.getRect(find.text('Cover photo: Synthetic photographer'));
      final source = tester.getRect(find.text('Source'));
      expect(source.center.dy - author.center.dy, closeTo((rows - 1) * 25, .5));
    });
  }

  for (final (locale, figure) in [('en', '1,204'), ('sl', '1.204')]) {
    testWidgets('a figure is grouped as $locale writes it', (tester) async {
      _install(_venue());
      expect(await _pump(tester, locale: Locale(locale)), isEmpty);
      expect(find.text(figure), findsOneWidget);
      expect(find.text('1204'), findsNothing);
    });
  }

  testWidgets('a credit that fits keeps its dots on one line', (tester) async {
    await _picture(tester);
    _install(_venue(photo: true));
    expect(await _pump(tester, size: const Size(900, 3000)), isEmpty);
    await _settlePicture(tester);
    final dots =
        find.descendant(of: find.byKey(_credits), matching: find.text(_dot));
    expect(dots, findsNWidgets(2));
    final author =
        tester.getRect(find.text('Cover photo: Synthetic photographer'));
    final source = tester.getRect(find.text('Source'));
    expect(source.center.dy, closeTo(author.center.dy, 1));
  });

  testWidgets('data sources leave no lone dot at 320 and twice the text',
      (tester) async {
    _install(_venue());
    expect(await _pump(tester, size: const Size(320, 9000), textScale: 2),
        isEmpty);
    expect(find.byKey(_sources), findsOneWidget);
    expect(find.descendant(of: find.byKey(_sources), matching: find.text(_dot)),
        findsNothing);
  });

  testWidgets('no credit while the photograph loads or after it failed',
      (tester) async {
    // A file no earlier test has decoded.
    _install(_venue(photo: true, cover: 'never.jpg'));
    expect(await _pump(tester), isEmpty);
    // R77: a photograph that cannot be read gives way to the drawing.
    expect(find.byKey(const ValueKey('record-opening-picture')), findsNothing);
    expect(find.byKey(_drawing), findsOneWidget);
    expect(find.textContaining('Cover photo'), findsNothing);
  });

  testWidgets('a photograph that failed is named, with Retry and no credit',
      (tester) async {
    await _picture(tester);
    _install(_venue(photo: true, cover: 'failure.png'));
    expect(await _pump(tester), isEmpty);
    await _settlePicture(tester);
    // R77: the one sentence a failed part says.
    // Said in the opening, where the photograph would have been.
    final failure = find.descendant(
        of: find.byKey(const ValueKey('record-opening-lower-details')),
        matching: find.byType(ProgrammeLoadFailure));
    expect(
        find.descendant(of: failure, matching: find.text('This did not load.')),
        findsOneWidget);
    expect(failure, findsOneWidget);
    expect(find.descendant(of: failure, matching: find.text('Retry')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('record-opening-picture')), findsNothing);
    expect(find.byKey(_credits), findsNothing);
    expect(find.textContaining('Cover photo'), findsNothing);
  });

  for (final automatic in [true, false]) {
    final wall = automatic ? 'uncurated' : 'arranged';
    testWidgets('Works stands over a public work ($wall)', (tester) async {
      _install(_venue(), works: true, automatic: automatic);
      expect(await _pump(tester), isEmpty);
      expect(_word('Works'), findsOneWidget);
      expect(find.text('A shown work'), findsOneWidget);
    });
    testWidgets('no Works over works nobody may see ($wall)', (tester) async {
      _install(_venue(), works: true, allowed: false, automatic: automatic);
      expect(await _pump(tester), isEmpty);
      expect(_word('Works'), findsNothing);
    });
  }

  for (final (what, automatic) in [
    ('the gallery', true),
    ('every work', true),
    ('every work', false),
  ]) {
    testWidgets(
        'a failed read of $what says so, with Retry '
        '(${automatic ? 'uncurated' : 'arranged'})', (tester) async {
      var down = true;
      _install(
        _venue(),
        works: true,
        automatic: automatic,
        galleryDown: () => down && what == 'the gallery',
        worksDown: () => down && what == 'every work',
      );
      expect(await _pump(tester), isEmpty);
      expect(_word('Works'), findsOneWidget);
      expect(find.text('This did not load.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Gallery unavailable.'), findsNothing);
      down = false;
      await tester.tap(find.text('Retry'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text('A shown work'), findsOneWidget);
      expect(find.text('This did not load.'), findsNothing);
    });
  }

  for (final (locale, word) in [('en', 'Visit'), ('sl', 'Obisk')]) {
    for (final width in <double>[360, 390, 430]) {
      testWidgets('$word follows the opening at ${width.toInt()}',
          (tester) async {
        _install(_venue());
        expect(
            await _pump(tester,
                size: Size(width, 5000), locale: Locale(locale)),
            isEmpty);
        final title = tester.getRect(_word(word));
        final official = tester.getRect(find.byKey(_official));
        expect(title.left, closeTo(21, .01));
        expect(official.left, closeTo(21, .01));
        expect(official.top, closeTo(title.bottom, .01));
        expect(title.top,
            greaterThan(tester.getRect(find.byKey(_website)).bottom));
      });
    }
  }

  testWidgets('an imported logo is square, unframed and under the name',
      (tester) async {
    await _picture(tester);
    _install(_venue(logo: true, imported: true));
    expect(await _pump(tester), isEmpty);
    await _settlePicture(tester);
    final mark = tester.getRect(find.byKey(_logo));
    final name = tester.getRect(find.byKey(_name));
    expect(mark.left, 21);
    expect(name.left, 21);
    expect(mark.top, greaterThan(name.bottom));
    for (final box in tester.widgetList<DecoratedBox>(find.descendant(
        of: find.byKey(_logo), matching: find.byType(DecoratedBox)))) {
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.border, isNull);
      expect(decoration.borderRadius, isNull);
    }
    expect(
        tester
            .widget<KubusCachedImage>(find.descendant(
                of: find.byKey(_logo), matching: find.byType(KubusCachedImage)))
            .alignment,
        Alignment.centerLeft);
  });

  Widget pushed([String id = _id]) => Navigator(
        onGenerateInitialRoutes: (_, __) => [
          MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
          MaterialPageRoute<void>(
              builder: (_) => InstitutionDetailScreen(institutionId: id)),
        ],
      );

  for (final width in <double>[390, 900, 1440]) {
    testWidgets('a failed read says so on the reading edge, ${width.toInt()}',
        (tester) async {
      _install(_venue());
      expect(await _pump(tester, size: Size(width, 900), child: pushed()),
          isEmpty);
      await tester.pump(const Duration(seconds: 1));
      final back = tester.getRect(find.byType(KubusBackSquare));
      _install(_venue(), fail: true);
      // A venue nothing has read yet, so that no earlier answer serves it.
      expect(
          await _pump(tester, size: Size(width, 900), child: pushed(_unread)),
          isEmpty);
      await tester.pump(const Duration(seconds: 1));
      // A record that did not load has no opening: it says so in the shared
      // words, on the page's reading edge, with Retry and the one Back.
      final l10n = AppLocalizations.of(
          tester.element(find.byType(InstitutionDetailScreen)))!;
      final title = tester.getTopLeft(find.text(l10n.stateReadFailedTitle));
      final sentence =
          tester.getTopLeft(find.text(l10n.stateReadFailedSentence));
      expect(find.byKey(_name), findsNothing);
      expect(find.text(l10n.mapMarkerSubjectTypeInstitution), findsNothing);
      expect(sentence.dx, title.dx);
      expect(sentence.dy, greaterThan(title.dy));
      expect(find.text(l10n.commonRetry).hitTestable(), findsOneWidget);
      final ways = find.byWidgetPredicate(
          (widget) => widget is KubusBackSquare || widget is IconButton);
      expect(ways, findsOneWidget);
      expect(tester.getRect(ways).overlaps(back), isTrue);
    });
  }

  testWidgets('loading keeps Back and is said once', (tester) async {
    final handle = tester.ensureSemantics();
    final hold = Completer<void>();
    _install(_venue(), hold: hold);
    expect(await _pump(tester, size: const Size(390, 844), child: pushed()),
        isEmpty);
    await tester.pump(const Duration(seconds: 1));
    final back = find.byType(KubusBackSquare).evaluate().length;
    final said = find.bySemanticsLabel(RegExp('Loading')).evaluate().length;
    handle.dispose();
    hold.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(back, 1);
    expect(said, 1);
  });

  testWidgets('institution loading says its kind once', (tester) async {
    final hold = Completer<void>();
    _install(_venue(), hold: hold);
    expect(await _pump(tester, size: const Size(390, 844), child: pushed()),
        isEmpty);
    await tester.pump(const Duration(milliseconds: 500));

    final l10n = AppLocalizations.of(
      tester.element(find.byType(InstitutionDetailScreen)),
    )!;
    expect(find.text(l10n.mapMarkerSubjectTypeInstitution), findsOneWidget);

    hold.complete();
    await tester.pump(const Duration(milliseconds: 500));
  });
}
