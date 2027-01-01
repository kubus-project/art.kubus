import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/activation_copy.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/qa_font_loader.dart';
import '../support/venue_photo.dart';

/// Visual QA for the institution detail screen.
///
/// Two tests:
/// - a synthetic profile that always runs (CI), and
/// - a real researched profile read at runtime from the institution research
///   workspace. It is skipped when that workspace is absent, so CI never needs
///   it. Its text and images are read at runtime and never copied into the
///   repository.
///
/// Environment:
/// - KUBUS_INSTITUTION_VISUAL_QA: directory for PNG captures (no capture if unset).
/// - KUBUS_DBOPS_ROOT: root of the research workspace. Without it the real
///   profile tests are skipped; there is no default.
const _testToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const _avatarKey = ValueKey('institution-profile-image');
const _mapKey = ValueKey('institution-open-on-map');
const _visitKey = ValueKey('institution-visit-section');

const _scenes = <({String name, Size size})>[
  (name: 'phone-390x844', size: Size(390, 844)),
  (name: 'tablet-834x1194', size: Size(834, 1194)),
  (name: 'desktop-1440x900', size: Size(1440, 900)),
];

/// Controlled discipline vocabulary (migration 117), keyed by English label.
const _disciplineLabelsSl = <String, String>{
  'contemporary art': 'Sodobna umetnost',
  'modern art': 'Moderna umetnost',
  'painting': 'Slikarstvo',
  'sculpture': 'Kiparstvo',
  'photography': 'Fotografija',
  'media art': 'Medijska umetnost',
  'digital art': 'Digitalna umetnost',
  'installation': 'Instalacija',
  'performance art': 'Performans',
  'design': 'Oblikovanje',
  'architecture': 'Arhitektura',
  'applied arts': 'Uporabna umetnost',
  'historical art': 'Zgodovinska umetnost',
  'archaeology': 'Arheologija',
  'cultural heritage': 'Kulturna dediščina',
  'natural history': 'Naravoslovje',
  'science and technology': 'Znanost in tehnologija',
};

final RegExp _notAName = RegExp(
    r"\b(not identified|unknown|unidentified|anonym\w*|neznan\w*)\b",
    caseSensitive: false);
final RegExp _lifeDates =
    RegExp(r"\s*\(\s*(?:c\.\s*)?\d{3,4}\s*[-–]\s*\d{0,4}\s*\)\s*$");

final String _dbopsRoot = Platform.environment['KUBUS_DBOPS_ROOT'] ?? '';

File _dbopsFile(String relative) => File('$_dbopsRoot/$relative');

/// A real researched profile and the two images it references.
class _RealFixture {
  _RealFixture(this.profile, this.coverBytes, this.logoBytes);

  final Map<String, Object?> profile;
  final Uint8List coverBytes;
  final Uint8List logoBytes;

  Map<String, Object?> get _media => profile['media']! as Map<String, Object?>;
  Map<String, Object?> get coverMedia =>
      _media['cover']! as Map<String, Object?>;
  Map<String, Object?> get logoMedia =>
      _media['profile']! as Map<String, Object?>;

  String get name => profile['name']! as String;
  String get address => profile['address']! as String;
  String get website => profile['website']! as String;
  String get kind => profile['kind']! as String;

  String get description => (profile['descriptionClaims']! as List<Object?>)
      .map((claim) => (claim! as Map<String, Object?>)['text']! as String)
      .join(' ');

  List<String> get disciplines =>
      (profile['disciplines']! as List<Object?>).cast<String>();
}

_RealFixture? _loadRealFixture() {
  if (_dbopsRoot.isEmpty) return null;
  final file = _dbopsFile(
    // The assembled research profile (research + media records), not editorially approved.
    'data/institutions/orchestration-20261104/e2e/final/profiles/narodna-galerija.profile.json',
  );
  if (!file.existsSync()) return null;
  final profile = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final media = profile['media'] as Map<String, Object?>?;
  final coverPath = (media?['cover'] as Map<String, Object?>?)?['localFile'];
  final logoPath = (media?['profile'] as Map<String, Object?>?)?['localFile'];
  if (coverPath is! String || logoPath is! String) return null;
  final cover = _dbopsFile(coverPath);
  final logo = _dbopsFile(logoPath);
  if (!cover.existsSync() || !logo.existsSync()) return null;
  return _RealFixture(profile, cover.readAsBytesSync(), logo.readAsBytesSync());
}

final _RealFixture? _real = _loadRealFixture();

/// A candidate preview: the payload shape the backend serves for an approved
/// institution, filled from a real research profile that is NOT approved. It
/// previews layout with real text and images; it is not API output.
Map<String, Object?> _apiPayloadFromRealProfile(_RealFixture real) {
  Map<String, Object?> attribution(Map<String, Object?> media) => {
        'credit': media['credit'],
        'author': media['author'],
        'depictedWorks': [
          for (final w in ((((media['rights'] as Map?)?['underlyingWork']
                      as Map?)?['works'] as List?) ??
                  const [])
              .whereType<Map>()
              // Mirrors the backend: placeholders for unidentified creators
              // are not names, and life dates are not part of the name.
              .where((w) =>
                  w['author'] is String &&
                  !_notAName.hasMatch(w['author'] as String)))
            {
              'type': w['type'],
              'author':
                  (w['author'] as String).replaceAll(_lifeDates, '').trim()
            },
        ],
        'sourceUrl': media['sourceUrl'],
        'licenseUrl': media['licenseUrl'],
      };
  final visitor = real.profile['visitorAccess'] as Map<String, Object?>?;
  return {
    'id': 'inst-visual',
    'name': real.name,
    'description': real.description,
    'kind': real.kind,
    // The backend's legacy type guess: museum stays museum.
    'type': real.kind == 'museum' ? 'museum' : 'institution',
    'address': real.address,
    'latitude': (real.profile['latitude']! as num).toDouble(),
    'longitude': (real.profile['longitude']! as num).toDouble(),
    'contactEmail': '',
    'website': real.website,
    'disciplines': [
      for (final label in real.disciplines)
        {
          'code': label.replaceAll(' ', '_'),
          'labelEn': label[0].toUpperCase() + label.substring(1),
          'labelSl': _disciplineLabelsSl[label] ?? '',
        },
    ],
    'coverImageUrl': 'https://profile-fixture.invalid/real-cover.jpg',
    'logoUrl': 'https://profile-fixture.invalid/real-profile.jpg',
    'coverAttribution': attribution(real.coverMedia),
    'logoAttribution': attribution(real.logoMedia),
    if (visitor != null)
      'visitorAccess': {
        'status': 'approved',
        'sourceUrl': (real.profile['evidence']!
                as Map<String, Object?>)['visitorAccess'] is Map
            ? ((real.profile['evidence']!
                    as Map<String, Object?>)['visitorAccess']!
                as Map<String, Object?>)['url']
            : null,
        'verifiedAt': '2026-11-04T00:00:00.000Z',
        'visitorInfo': {
          for (final key in const [
            'classification',
            'openingHoursText',
            'admission',
            'accessibilityNote'
          ])
            if (visitor[key] is String) key: visitor[key],
        },
        'bookingUrl': visitor['bookingUrl'],
      },
    'stats': {
      'totalVisitors': 0,
      'activeEvents': 0,
      'artworkViews': 0,
      'revenue': 0,
      'visitorGrowth': 0,
      'revenueGrowth': 0,
    },
    'isVerified': false,
    'createdAt': '2026-11-03T15:00:00.000Z',
  };
}

/// Serves exact image bytes for fixed paths. Unknown paths answer 404.
class _BytesHttpClient implements HttpClient {
  _BytesHttpClient(this._images);

  final Map<String, Uint8List> _images;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    final bytes = _images[url.path];
    return _BytesRequest(bytes ?? Uint8List(0), bytes == null ? 404 : 200);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BytesRequest implements HttpClientRequest {
  _BytesRequest(this._bytes, this._status);

  final Uint8List _bytes;
  final int _status;

  @override
  HttpHeaders get headers => _NoHeaders();

  @override
  Future<HttpClientResponse> close() async => _BytesResponse(_bytes, _status);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoHeaders implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BytesResponse extends Stream<List<int>> implements HttpClientResponse {
  _BytesResponse(this._bytes, this._status);

  final Uint8List _bytes;
  final int _status;

  @override
  int get statusCode => _status;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.value(_bytes).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _serveInstitution(Map<String, Object?> payload) {
  BackendApiService().setHttpClient(MockClient((request) async {
    final data = request.url.path == '/api/institutions'
        ? {
            'success': true,
            'institutions': [payload],
          }
        : {
            'success': true,
            'data': {'events': <Object>[]},
          };
    return http.Response(jsonEncode(data), 200,
        headers: const {'content-type': 'application/json'});
  }));
}

/// Renders one scene. Render errors are returned, not swallowed, so the test
/// can assert on them after the global error handler is restored.
Future<List<String>> _renderScene(
  WidgetTester tester, {
  required Size size,
  required Brightness brightness,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  final originalOnError = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    brightness: brightness,
    child: const InstitutionDetailScreen(institutionId: 'inst-visual'),
  );
  FlutterError.onError = originalOnError;
  await tester.pump();
  for (final element in find.byType(Image).evaluate()) {
    final widget = element.widget as Image;
    await tester.runAsync(() => precacheImage(widget.image, element));
  }
  // The photograph's credit is there once the photograph is.
  await showVenuePhoto(tester);
  return errors;
}

Future<void> _capture(WidgetTester tester, String path) async {
  final bytes = await tester.runAsync(() async {
    final root = tester.binding.rootElement!.renderObject!;
    final layer = root.debugLayer! as OffsetLayer;
    final image = await layer.toImage(root.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  File(path).writeAsBytesSync(bytes!);
}

Map<String, Object?> _syntheticPayload() => {
      'id': 'inst-visual',
      'name': 'Synthetic Museum of Cultural Heritage',
      'description':
          'This synthetic institution profile is used to inspect the layout of a long description. It presents a collection of cultural heritage and visual art through exhibitions, research and public programmes. Visitors can explore the permanent collection and changing displays, and the profile contains separate cover and institutional imagery for this layout check.',
      'kind': 'museum',
      'type': 'museum',
      'address': 'Prešernova cesta 24, 1000 Ljubljana',
      'latitude': 46.05,
      'longitude': 14.5,
      'contactEmail': '',
      'website': 'https://example.test',
      'coverImageUrl': 'https://profile-fixture.invalid/wide.png',
      'logoUrl': 'https://profile-fixture.invalid/tall.png',
      'coverAttribution': {
        'credit': 'Synthetic cover photographer',
        'sourceUrl': 'https://example.test/cover',
        'licenseUrl': 'https://creativecommons.org/licenses/by-sa/4.0/',
      },
      'logoAttribution': {
        'credit': 'Synthetic institution archive',
        'sourceUrl': 'https://example.test/logo',
        'licenseUrl': 'https://creativecommons.org/licenses/by/2.0/',
      },
      'disciplines': [
        {'code': 'painting', 'labelEn': 'Painting', 'labelSl': 'Slikarstvo'},
        {
          'code': 'cultural_heritage',
          'labelEn': 'Cultural heritage',
          'labelSl': 'Kulturna dediščina'
        }
      ],
      'visitorAccess': {
        'status': 'approved',
        'sourceUrl': 'https://example.test/visit',
        'verifiedAt': '2026-11-02T12:00:00.000Z',
        'visitorInfo': {
          'openingHoursText': 'Tue-Sun 10:00-18:00',
          'admission': 'mixed',
          'accessibilityNote': 'Step-free access to the main floor.',
        },
        'bookingUrl': 'https://example.test/book',
      },
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0
      },
      'isVerified': false,
      'createdAt': '2026-07-01T10:00:00.000Z',
    };

const _accountButtonKey = ValueKey('institution-verified-handle');
const _qaProfileId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _qaUserId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _longVenueName = 'Moderna galerija in Muzej sodobne umetnosti Metelkova';
const _longHandle = 'moderna-galerija-muzej-sodobne-umetnosti-metelkova';

/// Phone, tablet and desktop for the account-link captures.
const _linkScenes = <({String name, Size size})>[
  (name: 'phone-390x844', size: Size(390, 844)),
  (name: 'tablet-820x1180', size: Size(820, 1180)),
  (name: 'desktop-1440x900', size: Size(1440, 900)),
];

/// The payload the backend serves for a venue whose public account an admin
/// verified: the explicit link only, never inferred from the venue itself.
Map<String, Object?> _withVerifiedAccount(
  Map<String, Object?> payload, {
  required String? username,
  String? walletAddress,
}) =>
    {
      ...payload,
      'verifiedAccountProfile': {
        'profileId': _qaProfileId,
        'userId': _qaUserId,
        if (username != null) 'username': username,
        'displayName': payload['name'],
        if (walletAddress != null) 'walletAddress': walletAddress,
        'allowMessages': true,
      },
    };

/// A synthetic base58 wallet for the linked profile in the visual fixtures. It
/// is not a real account: it only lets the Message action render.
const _qaAccountWallet = 'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar';

/// Renders the venue at every capture size in light and dark. Linked captures
/// show the handle and Follow (and Message when [message] is set); unlinked
/// captures show none of them.
Future<void> _renderLinkScenes(
  WidgetTester tester, {
  required String prefix,
  required Map<String, Object?> payload,
  required HttpClient Function() imageClient,
  required String? handle,
  required String? captureDir,
  bool message = false,
}) async {
  _serveInstitution(payload);
  final previous = debugNetworkImageHttpClientProvider;
  debugNetworkImageHttpClientProvider = imageClient;
  try {
    if (captureDir != null) {
      Directory(captureDir).createSync(recursive: true);
    }
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final scene in _linkScenes) {
        final label = '$prefix-${scene.name}-${brightness.name}';
        final errors = await _renderScene(
          tester,
          size: scene.size,
          brightness: brightness,
        );
        expect(errors, isEmpty, reason: label);
        expect(find.text(payload['name']! as String), findsWidgets,
            reason: label);
        if (handle != null) {
          expect(find.text('@$handle'), findsOneWidget, reason: label);
          // R77: the account stands under the opening, below a phone's fold.
          expect(
              find.text('Follow account', skipOffstage: false), findsOneWidget,
              reason: label);
          expect(find.text('Message', skipOffstage: false),
              message ? findsOneWidget : findsNothing,
              reason: label);
          expect(find.byKey(_accountButtonKey), findsOneWidget, reason: label);
        } else {
          expect(find.textContaining('@'), findsNothing, reason: label);
          expect(find.text('Follow account', skipOffstage: false), findsNothing,
              reason: label);
          expect(find.byKey(_accountButtonKey), findsNothing, reason: label);
        }
        if (captureDir != null) {
          await _capture(tester, '$captureDir/$label.png');
        }
      }
    }
  } finally {
    debugNetworkImageHttpClientProvider = previous;
  }
}

String _uuid(String digit) =>
    '${digit * 8}-${digit * 4}-4${digit * 3}-8${digit * 3}-${digit * 12}';

Map<String, Object?> _frameVenue(String id,
        {bool photo = false,
        bool account = true,
        bool imported = false,
        bool visit = true,
        String name = 'City Museum'}) =>
    {
      'id': id,
      'name': name,
      'description':
          'A museum of modern and contemporary art in the old sugar works, with rooms for loans, talks and the city collection.',
      'type': 'museum',
      'kind': 'museum',
      'address': 'Poljanski nasip 40, 1000 Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': 'https://www.example.si',
      'disciplines': [
        {'code': 'painting', 'labelEn': 'Painting', 'labelSl': 'Slikarstvo'},
        {
          'code': 'photography',
          'labelEn': 'Photography',
          'labelSl': 'Fotografija'
        },
      ],
      'stats': {
        'totalVisitors': 340,
        'activeEvents': 0,
        'artworkViews': 1204,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': !imported,
      'createdAt': '2026-07-01T10:00:00.000Z',
      if (imported) 'listingOrigin': 'imported',
      if (imported) 'claimState': 'unclaimed',
      if (imported) 'logoUrl': 'https://example.test/logo.jpg',
      if (photo) 'coverImageUrl': 'https://example.test/cover.jpg',
      if (photo)
        'coverAttribution': {
          'credit': 'Synthetic photographer',
          'sourceUrl': 'https://example.test/cover',
          'licenseUrl': 'https://creativecommons.org/licenses/by-sa/4.0/',
        },
      if (account)
        'verifiedAccountProfile': {
          'profileId': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
          'userId': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
          'username': 'citymuseum',
          'displayName': name,
          'walletAddress': 'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar',
          'allowMessages': true,
        },
      if (imported)
        'dataSources': [
          {
            'id': 'osm',
            'attributionLine': 'Data © OpenStreetMap contributors (ODbL)',
            'licenseUrl': 'https://opendatacommons.org/licenses/odbl/1-0/',
            'fields': ['name'],
          }
        ],
      if (visit)
        'visitorAccess': {
          'status': 'approved',
          'sourceUrl': 'https://example.test/visit',
          'verifiedAt': '2026-11-02T12:00:00.000Z',
          'visitorInfo': {
            'openingHoursText': 'Tue to Sun 10:00 to 18:00',
            'admission': 'mixed',
            'accessibilityNote': 'Step-free entrance and lift.',
          },
          'bookingUrl': 'https://example.test/book',
        },
    };

http.Response _frameJson(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: const {
      'content-type': 'application/json',
      'cache-control': 'private, no-store',
    });

const _frameWorks = {
  '1': 'Harbour at night',
  '2': 'Study for a long mural on the river wall',
  '3': 'Salt',
};

Map<String, Object?> _frameShow(
        String venue, String d, String title, String from, String to) =>
    {
      'id': _uuid(d),
      'type': 'exhibition',
      'title': title,
      'status': 'published',
      'visibility': 'public',
      'venueInstitutionId': venue,
      'scheduleStatus': 'scheduled',
      'startsOn': from,
      'endsOn': to,
      'timeZone': 'Europe/Ljubljana',
    };

void _installFrame(
    Map<String, Object?> venue, String mode, Completer<void> hold) {
  final id = venue['id']! as String;
  BackendApiService().setHttpClient(MockClient((request) async {
    final path = request.url.path;
    if (path.startsWith('/api/institutions')) {
      if (mode == 'loading') await hold.future;
      if (mode == 'failed') return _frameJson({'success': false}, 503);
      if (mode == 'offline') throw const SocketException('Network unreachable');
      if (mode == 'gone') {
        return path == '/api/institutions'
            ? _frameJson({'success': true, 'institutions': <Object>[]})
            : _frameJson({'success': false}, 404);
      }
    }
    if (path == '/api/institutions') {
      return _frameJson({
        'success': true,
        'institutions': [venue],
      });
    }
    if (path == '/api/institutions/$id/gallery') {
      return _frameJson({
        'success': true,
        'data': {
          'source': 'postgresql',
          'automatic': true,
          'layout': {
            'schemaVersion': 1,
            'mode': 'wall',
            'artworkOrder': <String>[],
            'artworkSizes': <String, String>{},
            'sectionOrder': ['visit', 'artworks'],
            'hiddenSections': <String>[],
          },
          'items': [
            for (final d in _frameWorks.keys)
              {'type': 'artwork', 'id': _uuid(d)}
          ],
        },
      });
    }
    for (final work in _frameWorks.entries) {
      if (path == '/api/artworks/${_uuid(work.key)}') {
        if (mode == 'works-failed') {
          return _frameJson({'success': false}, 503);
        }
        return _frameJson({
          'success': true,
          'source': 'postgresql',
          'mode': 'current-media',
          'current': true,
          'publicMediaAllowed': true,
          'data': {
            'id': _uuid(work.key),
            'title': work.value,
            'artist': 'Synthetic artist',
            'latitude': 46.0,
            'longitude': 14.0,
          },
        });
      }
    }
    if (path.startsWith('/api/community/follow/account/')) {
      return _frameJson({'success': true, 'isFollowing': false});
    }
    if (path == '/api/public-map/venues') {
      return _frameJson({
        'success': true,
        'data': {
          'venues': [
            {
              'markerId': 'a8de5833-288e-4d5a-8d0a-328b54aa218d',
              'institutionId': id,
              'name': 'City Museum',
              'lat': 46.05,
              'lng': 14.51,
              'items': [
                _frameShow(id, 'a', 'Light over the river', '2020-01-01',
                    '2099-12-31'),
                _frameShow(id, 'b', 'Prints from the collection', '2098-01-01',
                    '2099-01-01'),
              ],
            }
          ],
        },
      });
    }
    return _frameJson({
      'success': true,
      'events': [
        {
          'id': 'e1',
          'status': 'published',
          'title': 'Artist talk in the loading hall',
          'startsAt': '2099-12-10T12:00:00Z',
          'locationName': 'Main hall',
        }
      ],
      'data': {'events': <Object>[]},
      'pagination': {'hasMore': false},
    });
  }));
}

/// Every state and size of the venue page renders without an error; with a
/// capture folder each is written as `<width>-<state>.png`.
void _venueFrames(String? captureDir) {
  installEmptySecureStorage();
  var imageClientBeforeTest = debugNetworkImageHttpClientProvider;
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    imageClientBeforeTest = debugNetworkImageHttpClientProvider;
    BackendApiService().setAuthTokenForTesting(null);
    if (captureDir != null) {
      Directory(captureDir).createSync(recursive: true);
    }
  });
  tearDown(() => debugNetworkImageHttpClientProvider = imageClientBeforeTest);

  var next = 0;
  void frame(String name, Size size,
      {String mode = 'loaded',
      bool dark = false,
      String locale = 'en',
      double scale = 1,
      bool photo = false,
      bool account = true,
      bool imported = false,
      bool visit = true,
      String venueName = 'City Museum'}) {
    final number = (++next).toString().padLeft(2, '0');
    testWidgets(name, (tester) async {
      final id = '75af266c-2605-41e9-a508-49529c4191$number';
      final hold = Completer<void>();
      _installFrame(
          _frameVenue(id,
              photo: photo,
              account: account,
              imported: imported,
              visit: visit,
              name: venueName),
          mode,
          hold);
      final pictures = ProfileImageHttpFixture();
      await tester.runAsync(() async {
        final bytes = await pictures.imageBytes(width: 960, height: 720);
        for (final path in ['cover.jpg', 'logo.jpg', 'proxy']) {
          pictures.registerImage(path, bytes);
        }
      });
      debugNetworkImageHttpClientProvider =
          () => pictures.createHttpClient(null);
      final prior = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: size,
        textScale: scale,
        locale: Locale(locale),
        brightness: dark ? Brightness.dark : Brightness.light,
        // Over another page, as a visitor arrives: there is a way back.
        child: Navigator(
          onGenerateInitialRoutes: (_, __) => [
            MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
            MaterialPageRoute<void>(
                builder: (_) => InstitutionDetailScreen(institutionId: id)),
          ],
        ),
      );
      FlutterError.onError = prior;
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 500));
      }
      if (mode == 'loaded') {
        expect(find.byKey(const ValueKey('venue-name')), findsOneWidget);
      }
      if (captureDir != null) {
        await _capture(tester, '$captureDir/$name.png');
      }
      hold.complete();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      debugNetworkImageHttpClientProvider = imageClientBeforeTest;
      expect(errors, isEmpty);
    });
  }

  const phone = Size(390, 2500);
  const desk = Size(1440, 2000);
  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    frame('390-drawing-$mode', phone, dark: dark);
    frame('390-photo-linked-$mode', phone, dark: dark, photo: true);
    frame('900-photo-linked-$mode', const Size(900, 2600),
        dark: dark, photo: true);
    frame('1440-drawing-$mode', desk, dark: dark);
    frame('1440-photo-linked-$mode', desk, dark: dark, photo: true);
    frame('2400-drawing-$mode', const Size(2400, 1800), dark: dark);
  }
  frame('2400-photo-linked-light', const Size(2400, 1800), photo: true);
  frame('390-imported', phone, imported: true, account: false);
  frame('1440-imported', desk, imported: true, account: false);
  frame('390-nothing-to-visit', phone, visit: false);
  frame('390-long-name-sl', phone, locale: 'sl', venueName: _longVenueName);
  frame('1440-long-name-sl', desk, locale: 'sl', venueName: _longVenueName);
  frame('320-scale2', const Size(320, 7600), scale: 2, photo: true);
  for (final state in ['loading', 'failed', 'gone']) {
    frame('390-$state', const Size(390, 844), mode: state);
    frame('1440-$state', const Size(1440, 900), mode: state);
  }
  frame('390-works-failed', phone, mode: 'works-failed');
  frame('1440-works-failed', desk, mode: 'works-failed');
  frame('360-photo-linked-sl', const Size(360, 2600),
      locale: 'sl', photo: true);
  frame('390-photo-linked-sl', phone, locale: 'sl', photo: true);
  frame('430-photo-linked-sl', const Size(430, 2500),
      locale: 'sl', photo: true);
  frame('390-offline-sl', const Size(390, 844), mode: 'offline', locale: 'sl');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final output = Platform.environment['KUBUS_INSTITUTION_VISUAL_QA'];
  final captureDir = output == null || output.isEmpty ? null : output;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(_testToken);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('institution identity remains visible without approved images',
      (tester) async {
    final payload = _syntheticPayload()
      ..remove('coverImageUrl')
      ..remove('logoUrl')
      ..remove('coverAttribution')
      ..remove('logoAttribution');
    _serveInstitution(payload);
    expect(
        await _renderScene(tester,
            size: const Size(390, 844), brightness: Brightness.light),
        isEmpty);
    expect(find.text('Synthetic Museum of Cultural Heritage'), findsOneWidget);
    // Packet 3.1: no generated portrait; the page opens on its drawing.
    expect(find.byKey(_avatarKey), findsNothing);
    expect(find.byType(RecordOpening), findsOneWidget);
    expect(find.byKey(const ValueKey('venue-cover-drawing')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('institution-image-credits')), findsNothing);
  });

  testWidgets('synthetic institution profile renders approved sections (CI)',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    _serveInstitution(_syntheticPayload());
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(fixture.prepare);
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    try {
      final errors = await _renderScene(
        tester,
        size: const Size(390, 844),
        brightness: Brightness.light,
      );
      expect(errors, isEmpty);
      expect(find.text('Museum'), findsOneWidget);
      expect(find.text('Painting'), findsOneWidget);
      expect(find.text('Cover photo: Synthetic cover photographer'),
          findsOneWidget);
      expect(find.text('CC BY-SA 4.0'), findsOneWidget);
      // The logo's credit is in the footer, under the fold (R77).
      expect(find.text('CC BY 2.0', skipOffstage: false), findsOneWidget);
      // Packet 3.1: without a manager picture the logo is the portrait.
      expect(
          find.byKey(const ValueKey('institution-logo-mark')), findsOneWidget);
      expect(find.byKey(_mapKey), findsOneWidget);
      expect(find.byIcon(Icons.image_outlined), findsNothing);
      // The visit section follows the header card in a lazy list: scroll it into view first.
      await tester.scrollUntilVisible(find.byKey(_visitKey), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.byKey(_visitKey), findsOneWidget);
      expect(find.text('Free and paid'), findsOneWidget);

      if (captureDir != null) {
        Directory(captureDir).createSync(recursive: true);
        await _capture(tester, '$captureDir/synthetic-phone-light.png');
      }
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('guest follow on a linked museum account stays neutral $locale',
        (tester) async {
      BackendApiService().setAuthTokenForTesting(null);
      final pending = PendingActionProvider();
      addTearDown(pending.dispose);
      final payload = _withVerifiedAccount(
        _syntheticPayload()
          ..remove('coverImageUrl')
          ..remove('logoUrl')
          ..remove('coverAttribution')
          ..remove('logoAttribution'),
        username: null,
      );
      _serveInstitution(payload);
      final onError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        locale: locale,
        size: const Size(390, 844),
        extraProviders: [ChangeNotifierProvider.value(value: pending)],
        child: const InstitutionDetailScreen(institutionId: 'inst-visual'),
      );
      FlutterError.onError = onError;
      expect(errors, isEmpty);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(InstitutionDetailScreen)))!;
      final follow = find.text(l10n.venueFollowAccount, skipOffstage: false);
      await tester.ensureVisible(follow);
      await tester.pumpAndSettle();
      await tester.tap(follow);
      await tester.pumpAndSettle();

      expect(find.text(l10n.activationGateFollowTitle), findsOneWidget);
      expect(find.text(l10n.introActionBeforeMethod), findsOneWidget);
      final intent = pending.pending;
      expect(intent?.targetType, PendingActionTargetType.user);
      expect(intent?.targetId, _qaUserId);
      expect(
        ActivationCopy.confirmationQuestion(l10n, intent!),
        l10n.activationConfirmFollow,
      );
      await tester.tap(find.text(l10n.activationGateNotNow));
      await tester.pumpAndSettle();
    });
  }

  testWidgets(
      'the cover credit stands once under the picture, and is absent without a credit',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(fixture.prepare);
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => fixture.createHttpClient(null);
    const button = ValueKey('institution-cover-credit-button');
    const credits = ValueKey('institution-image-credits');
    // R77: the square may hold the logo beside the photograph; the credit
    // belongs under the photograph.
    final picture =
        find.byKey(const ValueKey<String>('record-opening-picture'));
    try {
      _serveInstitution(_syntheticPayload());
      expect(
          await _renderScene(tester,
              size: const Size(390, 560), brightness: Brightness.light),
          isEmpty);
      // R48.3: one credit under the picture and no button over it.
      expect(find.byKey(button), findsNothing);
      expect(find.byKey(credits), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(credits)).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(picture).dy));

      final noCredit = _syntheticPayload()..remove('coverAttribution');
      _serveInstitution(noCredit);
      expect(
          await _renderScene(tester,
              size: const Size(390, 560), brightness: Brightness.light),
          isEmpty);
      expect(find.textContaining('Cover photo'), findsNothing);
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  });

  testWidgets(
      'real researched profile renders at phone, tablet and desktop, light and dark',
      (tester) async {
    final real = _real!;
    await tester.runAsync(QaFontLoader.ensureLoaded);
    _serveInstitution(_apiPayloadFromRealProfile(real));
    final previous = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => _BytesHttpClient({
          '/real-cover.jpg': real.coverBytes,
          '/real-profile.jpg': real.logoBytes,
        });
    try {
      if (captureDir != null) {
        Directory(captureDir).createSync(recursive: true);
      }
      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final scene in _scenes) {
          final label = '${scene.name}-${brightness.name}';
          final errors = await _renderScene(
            tester,
            size: scene.size,
            brightness: brightness,
          );
          expect(errors, isEmpty, reason: label);

          expect(find.text(real.name), findsOneWidget, reason: label);
          expect(find.text('Museum'), findsOneWidget, reason: label);
          for (final discipline in const [
            'Historical art',
            'Painting',
            'Sculpture',
            'Modern art',
          ]) {
            expect(find.text(discipline), findsOneWidget, reason: label);
          }
          expect(find.text(real.address), findsOneWidget, reason: label);
          expect(find.text(real.description), findsOneWidget, reason: label);
          expect(
            find.text('Cover photo: ${real.coverMedia['author']}'),
            findsOneWidget,
            reason: label,
          );
          expect(
            find.text('Logo: ${real.logoMedia['author']}'),
            findsOneWidget,
            reason: label,
          );
          // Licence labels come from the profile's own media records.
          for (final media in [real.coverMedia, real.logoMedia]) {
            expect(find.text(media['license']! as String), findsWidgets,
                reason: label);
          }
          expect(find.byKey(const ValueKey('institution-logo-mark')),
              findsOneWidget,
              reason: label);
          if (scene.size.width < 760) {
            expect(find.byKey(_mapKey), findsOneWidget, reason: label);
          } else {
            expect(
              find.byKey(
                  const ValueKey<String>('institution-directions-action')),
              findsOneWidget,
              reason: label,
            );
          }
          if (scene.size.width == 1440) {
            expect(
              tester
                  .getRect(find.byKey(const ValueKey<String>('venue-name')))
                  .right,
              lessThanOrEqualTo(1400),
              reason: label,
            );
            expect(
              tester
                  .getRect(
                      find.byKey(const ValueKey<String>('institution-more')))
                  .right,
              lessThanOrEqualTo(1400),
              reason: label,
            );
          }
          expect(find.byIcon(Icons.image_outlined), findsNothing,
              reason: label);

          if (captureDir != null) {
            await _capture(tester, '$captureDir/real-$label.png');
          }
        }
      }
    } finally {
      debugNetworkImageHttpClientProvider = previous;
    }
  }, skip: _real == null);

  testWidgets(
      'verified account: Narodna galerija shows its handle, Follow and account button at every size',
      (tester) async {
    final real = _real!;
    await tester.runAsync(QaFontLoader.ensureLoaded);
    await _renderLinkScenes(
      tester,
      prefix: 'verified-narodna',
      payload: _withVerifiedAccount(
        _apiPayloadFromRealProfile(real),
        username: 'narodnagalerija',
      ),
      imageClient: () => _BytesHttpClient({
        '/real-cover.jpg': real.coverBytes,
        '/real-profile.jpg': real.logoBytes,
      }),
      handle: 'narodnagalerija',
      captureDir: captureDir,
    );
  }, skip: _real == null);

  testWidgets(
      'verified account with a wallet and messages allowed shows Message beside Follow at every size',
      (tester) async {
    final real = _real!;
    await tester.runAsync(QaFontLoader.ensureLoaded);
    await _renderLinkScenes(
      tester,
      prefix: 'verified-message-narodna',
      payload: _withVerifiedAccount(
        _apiPayloadFromRealProfile(real),
        username: 'narodnagalerija',
        walletAddress: _qaAccountWallet,
      ),
      imageClient: () => _BytesHttpClient({
        '/real-cover.jpg': real.coverBytes,
        '/real-profile.jpg': real.logoBytes,
      }),
      handle: 'narodnagalerija',
      captureDir: captureDir,
      message: true,
    );
  }, skip: _real == null);

  testWidgets(
      'unlinked: Narodna galerija shows no handle, follow, message or account button at every size',
      (tester) async {
    final real = _real!;
    await tester.runAsync(QaFontLoader.ensureLoaded);
    await _renderLinkScenes(
      tester,
      prefix: 'unlinked-narodna',
      payload: _apiPayloadFromRealProfile(real),
      imageClient: () => _BytesHttpClient({
        '/real-cover.jpg': real.coverBytes,
        '/real-profile.jpg': real.logoBytes,
      }),
      handle: null,
      captureDir: captureDir,
    );
  }, skip: _real == null);

  testWidgets(
      'long name with a verified handle fits at every size, and the unlinked twin has no handle',
      (tester) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    final fixture = ProfileImageHttpFixture();
    await tester.runAsync(fixture.prepare);
    HttpClient imageClient() => fixture.createHttpClient(null);
    final longName = _syntheticPayload()..['name'] = _longVenueName;
    await _renderLinkScenes(
      tester,
      prefix: 'verified-long',
      payload: _withVerifiedAccount(longName, username: _longHandle),
      imageClient: imageClient,
      handle: _longHandle,
      captureDir: captureDir,
    );
    await _renderLinkScenes(
      tester,
      prefix: 'unlinked-long',
      payload: _syntheticPayload()..['name'] = _longVenueName,
      imageClient: imageClient,
      handle: null,
      captureDir: captureDir,
    );
  });

  group('frames', () => _venueFrames(captureDir));
}
