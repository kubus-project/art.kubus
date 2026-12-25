import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_mask_review_screen.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_source_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as image_lib;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/spatial_page_test_harness.dart';

/// Opt-in screenshot QA of the mask review: the attempt card that opens it, the
/// review grid, one image with its areas and decisions, its original view, and
/// the send summary, at phone and web widths.
///
/// ```
/// KUBUS_RUN_VISUAL_QA=1 flutter test test/qa/mask_review_visual_test.dart
/// ```
///
/// Only the network is faked. The screens and providers are the production
/// code, rendered by the product harness. Output goes to output/qa/mask-review/,
/// or to KUBUS_MASK_REVIEW_QA_DIR when that is set. Each scene also writes
/// errors-SCENE.txt with the layout errors the harness collected.

// Read inside the tests: the singleton opens its HTTP client on first use,
// which must happen in a test zone, not while the file loads.
BackendApiService get api => BackendApiService();

const _attemptBase = '/api/publications/spatial/drafts/artwork-1';
const _base = '/api/spatial/reconstructions/attempt-1/mask-review';
const _decisions = '$_base/decisions';

void _expectLeftEdge(
  WidgetTester tester,
  Finder content,
  String reason,
) {
  // The painted word begins on the phone's 21 px gutter; so does the content.
  expect(tester.getTopLeft(content).dx, moreOrLessEquals(21, epsilon: .5),
      reason: reason);
}

void _expectCheckSquareEdges(WidgetTester tester, String reason) {
  final squares = find.byType(KubusCheckSquare);
  expect(squares, findsWidgets, reason: '$reason has a check square');
  for (var index = 0; index < squares.evaluate().length; index++) {
    _expectLeftEdge(
      tester,
      squares.at(index),
      '$reason, check square ${index + 1}',
    );
  }
}

const _notice = 'mask-review-notice/1';
// The digest of the set the review shows; the screen decides only on a set that
// names one.
final String _digest = 'c' * 64;
const _phone = Size(390, 844);
const _web = Size(1280, 900);
var _visualFailReviewRead = false;

Map<String, dynamic> _region(int index, String kind, List<double> box) => {
      'index': index,
      'kind': kind,
      'box': box,
    };

// The set the Node uploaded: three photos with areas, one without, and a video
// frame. Flagged areas are the ones the artist must decide.
final List<Map<String, dynamic>> _images = [
  {
    'name': 'photo_00000',
    'kind': 'photo',
    'input': 'IMG_1.jpg',
    'width': 640,
    'height': 480,
    'regions': [
      _region(0, 'masked', [0.12, 0.18, 0.34, 0.46]),
    ],
  },
  {
    'name': 'photo_00001',
    'kind': 'photo',
    'input': 'IMG_2.jpg',
    'width': 640,
    'height': 480,
    'regions': <Map<String, dynamic>>[],
  },
  {
    'name': 'photo_00002',
    'kind': 'photo',
    'input': 'IMG_3.jpg',
    'width': 640,
    'height': 480,
    'regions': [
      _region(0, 'flagged', [0.55, 0.2, 0.72, 0.42]),
    ],
  },
  {
    'name': 'photo_00003',
    'kind': 'photo',
    'input': 'IMG_4.jpg',
    'width': 640,
    'height': 480,
    'regions': [
      _region(0, 'masked', [0.3, 0.5, 0.42, 0.66]),
      _region(1, 'masked', [0.6, 0.3, 0.7, 0.42]),
    ],
  },
  {
    'name': 'video_00000',
    'kind': 'frame',
    'input': 'orbit.mp4',
    'seconds': 3.2,
    'width': 640,
    'height': 360,
    'regions': [
      _region(0, 'flagged', [0.4, 0.3, 0.5, 0.5]),
    ],
  },
];

final Map<String, Uint8List> _originals = {};
final Map<String, Uint8List> _thumbs = {};

/// A small painted stand-in for an artwork, so the screenshots show real
/// pictures. Flat fills stand in for the masked areas in the thumbnails only,
/// as the worker's masked copies do.
Uint8List _picture(int width, int height, int seed,
    {List<List<double>> fills = const []}) {
  final canvas = image_lib.Image(width: width, height: height);
  image_lib.fill(canvas, color: image_lib.ColorRgb8(236, 226, 208));
  final palette = [
    image_lib.ColorRgb8(35, 74, 110),
    image_lib.ColorRgb8(196, 84, 52),
    image_lib.ColorRgb8(232, 178, 64),
    image_lib.ColorRgb8(90, 128, 92),
  ];
  for (var i = 0; i < 6; i++) {
    image_lib.fillCircle(canvas,
        x: (width * (((seed * 7 + i * 37) % 97) / 97)).round(),
        y: (height * (((seed * 3 + i * 53) % 89) / 89)).round(),
        radius: width ~/ (5 + i),
        color: palette[(seed + i) % palette.length]);
  }
  image_lib.fillRect(canvas,
      x1: 0,
      y1: (height * 0.78).round(),
      x2: width,
      y2: height,
      color: palette[(seed + 1) % palette.length]);
  for (final box in fills) {
    image_lib.fillRect(canvas,
        x1: (box[0] * width).round(),
        y1: (box[1] * height).round(),
        x2: (box[2] * width).round(),
        y2: (box[3] * height).round(),
        color: image_lib.ColorRgb8(150, 150, 150));
  }
  return Uint8List.fromList(image_lib.encodeJpg(canvas, quality: 85));
}

List<List<double>> _maskedBoxes(Map<String, dynamic> image) {
  final boxes = <List<double>>[];
  for (final region in image['regions'] as List) {
    final value = region as Map<String, dynamic>;
    if (value['kind'] != 'masked') continue;
    boxes.add([
      for (final edge in value['box'] as List) (edge as num).toDouble(),
    ]);
  }
  return boxes;
}

Map<String, dynamic> _sourceFile(String id, String name) => {
      'id': id,
      'fileName': name,
      'format': name.endsWith('.mp4') ? 'mp4' : 'jpeg',
      'sizeBytes': 10,
      'receivedBytes': 10,
      'sha256': id.padRight(64, 'a').substring(0, 64),
      'state': 'ready',
    };

http.Response _ok(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

http.Response _imageResponse(Uint8List bytes) => http.Response.bytes(
      bytes,
      200,
      headers: {
        'content-type': 'image/jpeg',
        'cache-control': 'private, no-store',
      },
    );

Map<String, dynamic> _reviewSet() => {
      'state': 'awaiting',
      'noticeVersion': _notice,
      'manifestSha256': _digest,
      'counts': {'images': _images.length, 'regions': 4, 'flagged': 2},
      'decision': null,
      'images': [
        for (final image in _images)
          {
            ...image,
            'thumbUrl': '$_base/images/thumb/${image['name']}?set=$_digest',
          },
      ],
    };

/// Scrolls the lazy page until [finder] is built, then brings it into view.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
    await tester.dragFrom(Offset(6, size.height * .6), const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.ensureVisible(finder);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final frameRoot = Platform.environment['KUBUS_SPATIAL_FRAMES'];
  final legacyVisualQa = Platform.environment['KUBUS_RUN_VISUAL_QA'] == '1';
  if (!legacyVisualQa && (frameRoot == null || frameRoot.isEmpty)) {
    test('mask review visual QA is opt-in', () {},
        skip: 'Set KUBUS_SPATIAL_FRAMES to write the slice frames.');
    return;
  }

  final outDir = frameRoot == null
      ? Platform.environment['KUBUS_MASK_REVIEW_QA_DIR'] ??
          'output/qa/mask-review'
      : frameRoot == '1'
          ? 'output/release-0.8.9/ultracode/opus-20261221/frames/spatial-56/mask'
          : '$frameRoot/mask';

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(outDir).createSync(recursive: true);
    for (var i = 0; i < _images.length; i++) {
      final image = _images[i];
      final name = image['name'] as String;
      final width = image['width'] as int;
      final height = image['height'] as int;
      // The original is served as the worker writes it (ruling 26): at most
      // 320 px on its long side. The covered picture keeps the manifest size.
      final scale = 320 / (width > height ? width : height);
      _originals[name] = _picture(
        (width * scale).round(),
        (height * scale).round(),
        i + 1,
      );
      _thumbs[name] =
          _picture(width, height, i + 1, fills: _maskedBoxes(image));
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'mask-review-qa-owner'));
  });
  tearDown(() => api.setAuthTokenForTesting(null));

  // Serves the source screen's attempt and the review, and nothing else: an
  // unknown path is a 404, so no other provider reads a stand-in body.
  MockClient server() => MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'GET' && path == '$_attemptBase/sources') {
          return _ok({
            'maxSourceBytes': 2147483648,
            'chunkSizeBytes': 4194304,
            'maxFiles': 256,
            'workspace': {
              'id': 'workspace-1',
              'revision': 4,
              'files': [
                _sourceFile('file-photo', 'front.jpg'),
                _sourceFile('file-clip', 'orbit.mp4'),
              ],
            },
          });
        }
        if (request.method == 'GET' &&
            path == '$_attemptBase/reconstructions') {
          return _ok({
            'remoteProcessingEnabled': true,
            'reconstruction': {
              'id': 'attempt-1',
              'attempt': 1,
              'state': 'preparing',
              'stage': 'awaiting_mask_review',
              'cancelRequested': false,
              'problemCode': null,
              'candidateDraftId': null,
              'feedback': <String, dynamic>{},
              'maskReview': {
                'required': true,
                'state': 'awaiting',
                'counts': {'images': 5, 'regions': 4, 'flagged': 2},
                'decidedAt': null,
              },
            },
          });
        }
        if (request.method == 'GET' && path == _base) {
          if (_visualFailReviewRead) return http.Response('{}', 500);
          return _ok(_reviewSet());
        }
        if (request.method == 'GET' && path.startsWith('$_base/images/')) {
          final parts = path.split('/');
          final kind = parts[parts.length - 2];
          final name = parts.last;
          final bytes = kind == 'original' ? _originals[name] : _thumbs[name];
          return bytes == null
              ? http.Response('{}', 404)
              : _imageResponse(bytes);
        }
        if (request.method == 'POST' && path == _decisions) {
          return _ok({
            'state': 'decided',
            'noticeVersion': _notice,
            'counts': <String, dynamic>{},
          });
        }
        return http.Response('{}', 404);
      });

  // Real time for the image codecs and the requests; fake time for animations.
  Future<void> settle(WidgetTester tester, {int frames = 25}) async {
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<List<String>> mount(
    WidgetTester tester,
    String name,
    Widget child,
    Size size, {
    String locale = 'en',
    Brightness brightness = Brightness.light,
    double textScale = 1.0,
  }) async {
    api.setHttpClient(server());
    // A failing check after this must reach the test, not the harness's list.
    final report = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: child,
      size: size,
      locale: Locale(locale),
      brightness: brightness,
      textScale: textScale,
      signedInProfile: spatialPageTestProfile(api.authAccountKey),
    );
    FlutterError.onError = report;
    await settle(tester);
    File('$outDir/errors-$name.txt').writeAsStringSync(
        errors.isEmpty ? 'no layout errors\n' : '${errors.join('\n')}\n');
    return errors;
  }

  Future<void> shot(WidgetTester tester, String name,
      {List<String> errors = const [], bool pageHeadInTree = true}) async {
    await settle(tester);
    expect(errors, isEmpty, reason: '$name has no layout errors');
    expect(find.byType(AppBar), findsNothing,
        reason: '$name follows R11 with one family page head');
    if (pageHeadInTree) {
      expect(
        find.byWidgetPredicate(
          (w) => w is KubusSquareTitle && w.title.trim().isNotEmpty,
        ),
        findsOneWidget,
        reason: '$name has one painted slanted title (R11/R65)',
      );
      expect(find.byKey(const Key('page_back')), findsOneWidget,
          reason: '$name has one Back (R65)');
    }
    expect(find.byType(Card), findsNothing, reason: '$name follows R55');
    expect(find.byType(ListTile), findsNothing, reason: '$name follows R55');
    expect(find.byWidgetPredicate((widget) => widget is Chip), findsNothing,
        reason: '$name follows R55/R62.2');
    final inkActions = find
        .byWidgetPredicate((widget) =>
            widget is KubusButton &&
            widget.variant == KubusButtonVariant.primary)
        .evaluate()
        .length;
    final dialogOpen = find.byType(KubusAlertDialog).evaluate().isNotEmpty;
    expect(inkActions, lessThanOrEqualTo(dialogOpen ? 2 : 1),
        reason: '$name has one page action and one dialog action (R55/R63.1)');
    final boundary = tester.binding.rootElement!.renderObject!;
    final layer = boundary.debugLayer! as OffsetLayer;
    await tester.runAsync(() async {
      final image = await layer.toImage(boundary.paintBounds);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> openTile(WidgetTester tester, String name) async {
    final tile = find.byKey(ValueKey('mask-tile-$name'));
    await _reveal(tester, tile);
    await tester.pump();
    await tester.tap(tile);
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('attempt card at phone width', (tester) async {
    await mount(
      tester,
      'attempt-card-phone-en',
      ArtworkSpatialSourceScreen(
          artworkId: 'artwork-1', accountKey: api.authAccountKey),
      _phone,
    );
    if (find.text('Check covered areas').evaluate().isNotEmpty) {
      await _reveal(tester, find.text('Check covered areas'));
    }
    await shot(tester, 'attempt-card-phone-en', pageHeadInTree: false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('attempt card at web width', (tester) async {
    await mount(
      tester,
      'attempt-card-web-en',
      ArtworkSpatialSourceScreen(
          artworkId: 'artwork-1', accountKey: api.authAccountKey),
      _web,
    );
    await shot(tester, 'attempt-card-web-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('review grid at phone width', (tester) async {
    await mount(
      tester,
      'review-grid-phone-en',
      const ArtworkSpatialMaskReviewScreen(
          reconstructionId: 'attempt-1', accountKey: 'mask-review-qa-owner'),
      _phone,
    );
    await shot(tester, 'review-grid-phone-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('review grid at web width', (tester) async {
    await mount(
      tester,
      'review-grid-web-en',
      const ArtworkSpatialMaskReviewScreen(
          reconstructionId: 'attempt-1', accountKey: 'mask-review-qa-owner'),
      _web,
    );
    await shot(tester, 'review-grid-web-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('review grid in Slovenian at 130 percent text', (tester) async {
    await mount(
      tester,
      'review-grid-phone-sl-x13',
      const ArtworkSpatialMaskReviewScreen(
          reconstructionId: 'attempt-1', accountKey: 'mask-review-qa-owner'),
      _phone,
      locale: 'sl',
      textScale: 1.3,
    );
    await shot(tester, 'review-grid-phone-sl-x13');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('one image with its areas at phone width', (tester) async {
    await mount(
      tester,
      'review-image-phone-en',
      const ArtworkSpatialMaskReviewScreen(
          reconstructionId: 'attempt-1', accountKey: 'mask-review-qa-owner'),
      _phone,
    );
    await openTile(tester, 'photo_00002');
    await settle(tester);
    await shot(tester, 'review-image-phone-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('one image with its areas at web width', (tester) async {
    await mount(
      tester,
      'review-image-web-en',
      const ArtworkSpatialMaskReviewScreen(
          reconstructionId: 'attempt-1', accountKey: 'mask-review-qa-owner'),
      _web,
    );
    await openTile(tester, 'photo_00000');
    await shot(tester, 'review-image-web-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the send summary after the decisions at phone width',
      (tester) async {
    await mount(
      tester,
      'review-summary-phone-en',
      const ArtworkSpatialMaskReviewScreen(
          reconstructionId: 'attempt-1', accountKey: 'mask-review-qa-owner'),
      _phone,
    );
    await openTile(tester, 'photo_00002');
    await settle(tester);
    await tester.tap(find.text('Cover this area'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('page_back')));
    await settle(tester);
    // The video frame's flagged area needs a decision too, or sending stays off.
    await openTile(tester, 'video_00000');
    await settle(tester);
    await tester.tap(find.text('Cover this area'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('page_back')));
    await settle(tester);
    final read =
        find.text('I have read the notice, and my decisions follow it.');
    await _reveal(tester, read);
    await tester.tap(read);
    await settle(tester);
    final send = find.widgetWithText(KubusButton, 'Send decisions').first;
    await _reveal(tester, send);
    await tester.pump();
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 600));
    await shot(tester, 'review-summary-phone-en', pageHeadInTree: false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  if (frameRoot != null && frameRoot.isNotEmpty) {
    testWidgets('MASK slice frame matrix: grid, image, send and summary',
        (tester) async {
      final oldPaintSize = debugPaintSizeEnabled;
      final oldPaintBaselines = debugPaintBaselinesEnabled;
      final oldPaintPointers = debugPaintPointersEnabled;
      final oldRepaintRainbow = debugRepaintRainbowEnabled;
      try {
        for (final size in const [
          Size(390, 900),
          Size(900, 1100),
          Size(1440, 1100),
        ]) {
          for (final locale in const ['en', 'sl']) {
            for (final brightness in Brightness.values) {
              final stem =
                  'mask-${size.width.toInt()}w-$locale-${brightness.name}';
              final errors = await mount(
                tester,
                '$stem-grid',
                const ArtworkSpatialMaskReviewScreen(
                  reconstructionId: 'attempt-1',
                  accountKey: 'mask-review-qa-owner',
                ),
                size,
                locale: locale,
                brightness: brightness,
              );
              await shot(tester, '$stem-grid', errors: errors);
              if (size.width == 390) {
                _expectLeftEdge(
                  tester,
                  find.byKey(const ValueKey('mask-tile-photo_00002')),
                  '$stem first tile starts on the title edge',
                );
                _expectLeftEdge(
                  tester,
                  find.byKey(const ValueKey('mask-notice-square')),
                  '$stem notice square starts on the title edge',
                );
              }
              final l10n = AppLocalizations.of(
                  tester.element(find.byType(ArtworkSpatialMaskReviewScreen)))!;

              final firstTile =
                  find.byKey(const ValueKey('mask-tile-photo_00002'));
              await _reveal(tester, firstTile);
              await tester.pump();
              await tester.tap(firstTile);
              await settle(tester);
              await shot(tester, '$stem-one-picture');
              if (size.width == 390) {
                _expectCheckSquareEdges(tester,
                    '$stem one-picture check squares start on title edge');
              }
              await tester.tap(find.byKey(const Key('page_back')));
              await settle(tester);

              await tester.tap(find.text(l10n.spatialMaskReviewNoticeAccept));
              await settle(tester);
              for (final image in const ['photo_00002', 'video_00000']) {
                final tile = find.byKey(ValueKey('mask-tile-$image'));
                await _reveal(tester, tile);
                await tester.pump();
                await tester.tap(tile);
                await settle(tester);
                final cover =
                    find.text(l10n.spatialMaskReviewChoiceBlurFlagged);
                await _reveal(tester, cover);
                await tester.pump();
                await tester.tap(cover);
                await settle(tester);
                await tester.tap(find.byKey(const Key('page_back')));
                await settle(tester);
              }
              final send = find
                  .widgetWithText(KubusButton, l10n.spatialMaskReviewSubmit)
                  .first;
              await _reveal(tester, send);
              await tester.pump();
              await shot(tester, '$stem-send-ready', pageHeadInTree: false);
              if (size.width == 390) {
                _expectCheckSquareEdges(
                    tester, '$stem notice check square starts on title edge');
              }
              await tester.tap(send);
              await settle(tester);
              await shot(tester, '$stem-summary', pageHeadInTree: false);
              await tester.pumpWidget(const SizedBox.shrink());
            }
          }
        }

        final narrowErrors = await mount(
          tester,
          'mask-320w-en-light-text2',
          const ArtworkSpatialMaskReviewScreen(
            reconstructionId: 'attempt-1',
            accountKey: 'mask-review-qa-owner',
          ),
          const Size(320, 900),
          locale: 'en',
          textScale: 2,
        );
        await shot(tester, 'mask-320w-en-light-text2', errors: narrowErrors);
        await tester.pumpWidget(const SizedBox.shrink());

        _visualFailReviewRead = true;
        final failedErrors = await mount(
          tester,
          'mask-failed-read',
          const ArtworkSpatialMaskReviewScreen(
            reconstructionId: 'attempt-1',
            accountKey: 'mask-review-qa-owner',
          ),
          const Size(390, 900),
        );
        await shot(tester, 'mask-failed-read', errors: failedErrors);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        _visualFailReviewRead = false;
        debugPaintSizeEnabled = oldPaintSize;
        debugPaintBaselinesEnabled = oldPaintBaselines;
        debugPaintPointersEnabled = oldPaintPointers;
        debugRepaintRainbowEnabled = oldRepaintRainbow;
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
}
