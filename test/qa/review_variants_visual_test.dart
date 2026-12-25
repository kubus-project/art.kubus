import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/spatial_upload_draft.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_review_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_device_class.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/spatial_page_test_harness.dart';

/// Opt-in screenshot QA of the two-variant review (contract 4.2): the variant
/// control and its explanation at phone and web widths, the constrained
/// default, and the submit line in Slovenian at 130 percent text.
///
/// ```
/// KUBUS_RUN_VISUAL_QA=1 flutter test test/qa/review_variants_visual_test.dart
/// ```
///
/// Only the network and the viewer are stand-ins. The screen and its providers
/// are the production code, rendered by the product harness. Output goes to
/// KUBUS_REVIEW_VARIANTS_QA_DIR, or output/qa/review-variants/ when that is not
/// set, with errors-SCENE.txt beside each shot.

BackendApiService get api => BackendApiService();

const _base = '/api/publications/spatial/drafts/artwork-1/draft-qa';
const _phone = Size(390, 844);
const _web = Size(1280, 900);
const _fullBytes = 18874368; // 18 MiB
const _lightBytes = 3355443; // about 3.2 MiB
var _visualFailReviewRead = false;

Map<String, dynamic> _draftJson(String id, int size, String digest) => {
      'id': id,
      'artworkId': 'artwork-1',
      'origin': 'reconstruction',
      'fileName': 'reconstruction.ply',
      'format': 'ply',
      'sizeBytes': size,
      'receivedBytes': size,
      'sha256': digest,
      'state': 'ready',
      'chunkSizeBytes': 4194304,
    };

SpatialUploadDraft _candidate() => SpatialUploadDraft.fromJson({
      ..._draftJson('draft-qa', _fullBytes, 'a' * 64),
      'lightweight': _draftJson('draft-qa-light', _lightBytes, 'b' * 64),
    });

Map<String, dynamic> _details() {
  final now = DateTime.now().toUtc();
  return {
    'submission': {
      'id': 'submission-qa',
      'revision': 1,
      'state': 'information_required',
      'markerId': 'marker-1',
      'capturedAt': now.toIso8601String(),
      'capturedBy': 'The artist',
      'transform': null,
    },
    'markers': [
      {'id': 'marker-1', 'name': 'Wall'}
    ],
    'attributions': <Object>[],
    'artworkTitle': 'Mural',
    'ownerAccountId': 'review-owner',
    'requiredScopes': <String, Object>{
      for (final scope in const [
        'capture',
        'reproduction',
        'third_party_processing',
        'create_3d',
        'public_display',
        'public_distribution',
        'decentralized_replication',
        'download_export',
      ])
        scope: true,
      'commercial_reuse': false,
    },
    'grant': {
      'validFrom': now.subtract(const Duration(days: 365)).toIso8601String(),
      'validUntil': now.add(const Duration(days: 365)).toIso8601String(),
      'status': 'active',
    },
    'missingGrantPermissions': <String>[],
  };
}

http.Response _ok(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

MockClient _server() => MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '$_base/submission') {
        if (_visualFailReviewRead) return http.Response('{}', 500);
        return _ok(_details());
      }
      return http.Response('{}', 404);
    });

/// The viewer's place, painted, so the screenshots show a frame of the layout
/// rather than a loading state. It never asks for bytes.
class _PosterStandIn extends StatelessWidget {
  const _PosterStandIn();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.view_in_ar_rounded, size: 64)),
    );
  }
}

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

void _expectLeftEdge(
  WidgetTester tester,
  Finder content,
  String reason,
) {
  // The painted word begins on the phone's 21 px gutter; so does the content.
  expect(tester.getTopLeft(content).dx, moreOrLessEquals(21, epsilon: .5),
      reason: reason);
}

void _expectFrameEdge(WidgetTester tester, String scene) {
  final frame = find
      .ancestor(
        of: find.byType(_PosterStandIn),
        matching: find.byType(AspectRatio),
      )
      .first;
  _expectLeftEdge(tester, frame, '$scene preview frame starts on the gutter');
}

void _expectCheckEdges(WidgetTester tester, String scene) {
  final squares = find.byType(KubusCheckSquare);
  expect(squares, findsWidgets, reason: '$scene shows the review check square');
  for (var index = 0; index < squares.evaluate().length; index++) {
    _expectLeftEdge(tester, squares.at(index),
        '$scene check square ${index + 1} starts on the gutter');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final frameRoot = Platform.environment['KUBUS_SPATIAL_FRAMES'];
  final legacyVisualQa = Platform.environment['KUBUS_RUN_VISUAL_QA'] == '1';
  if (!legacyVisualQa && (frameRoot == null || frameRoot.isEmpty)) {
    test('two-variant review visual QA is opt-in', () {},
        skip: 'Set KUBUS_SPATIAL_FRAMES to write the slice frames.');
    return;
  }

  final outDir = frameRoot == null
      ? Platform.environment['KUBUS_REVIEW_VARIANTS_QA_DIR'] ??
          'output/qa/review-variants'
      : frameRoot == '1'
          ? 'output/release-0.8.9/ultracode/opus-20261221/frames/spatial-56/review'
          : '$frameRoot/review';

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(outDir).createSync(recursive: true);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'review-owner'));
  });
  tearDown(() {
    api.setAuthTokenForTesting(null);
    SpatialDeviceClass.debugSignals = null;
  });

  // Real time for the requests; fake time for animations.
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
    Size size, {
    required bool constrained,
    String locale = 'en',
    Brightness brightness = Brightness.light,
    double textScale = 1.0,
  }) async {
    SpatialDeviceClass.debugSignals = constrained
        ? const SpatialDeviceSignals(nativeMobile: true)
        : SpatialDeviceSignals(viewportWidth: size.width, deviceMemoryGb: 8);
    api.setHttpClient(_server());
    // A failing check after this must reach the test, not the harness's list.
    final report = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: ChangeNotifierProvider<KubusNodeProvider?>.value(
        value: KubusNodeProvider(),
        child: ArtworkSpatialReviewScreen(
          draft: _candidate(),
          accountKey: api.authAccountKey,
          viewerBuilder: (content, node, privateBytes, poster, onResult) =>
              const _PosterStandIn(),
        ),
      ),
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
    expect(
        find
            .byWidgetPredicate((widget) =>
                widget is KubusButton &&
                widget.variant == KubusButtonVariant.primary)
            .evaluate()
            .length,
        lessThanOrEqualTo(1),
        reason: '$name has at most one ink action (R63.1)');
    final boundary = tester.binding.rootElement!.renderObject!;
    final layer = boundary.debugLayer! as OffsetLayer;
    await tester.runAsync(() async {
      final image = await layer.toImage(boundary.paintBounds);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> openPreview(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await settle(tester);
  }

  testWidgets('variant control on a constrained phone, lightweight shown',
      (tester) async {
    await mount(tester, 'variants-phone-en', _phone, constrained: true);
    await openPreview(tester, 'Open private preview');
    _expectFrameEdge(tester, '390 px REV');
    // R62.2: one-of-several variants use a flat choice row, not a chip.
    await _reveal(tester,
        find.byKey(const ValueKey('spatial-review-variant-lightweight')));
    await settle(tester);
    await shot(tester, 'variants-phone-en', pageHeadInTree: false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('submit line and confirmation on a phone', (tester) async {
    await mount(tester, 'variants-phone-form-en', _phone, constrained: true);
    await openPreview(tester, 'Open private preview');
    await _reveal(
        tester,
        find.text(
            'Open both previews, full quality and lightweight, before you submit.'));
    _expectCheckEdges(tester, '390 px REV form');
    await shot(tester, 'variants-phone-form-en', pageHeadInTree: false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('variant control and submit line on the web width',
      (tester) async {
    await mount(tester, 'variants-web-en', _web, constrained: false);
    await openPreview(tester, 'Open private preview');
    await shot(tester, 'variants-web-en');

    // The form under the control: the confirmation lists both sizes, and the
    // submit stays closed with the line that says why.
    await _reveal(
        tester,
        find.text(
            'Open both previews, full quality and lightweight, before you submit.'));
    await shot(tester, 'variants-web-form-en', pageHeadInTree: false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('variant control in Slovenian at 130 percent on a phone',
      (tester) async {
    await mount(tester, 'variants-phone-sl-x13', _phone,
        constrained: true, locale: 'sl', textScale: 1.3);
    await openPreview(tester, 'Odpri zasebni predogled');
    // R62.2: one-of-several variants use a flat choice row, not a chip.
    await _reveal(tester,
        find.byKey(const ValueKey('spatial-review-variant-lightweight')));
    await settle(tester);
    await shot(tester, 'variants-phone-sl-x13', pageHeadInTree: false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  if (frameRoot != null && frameRoot.isNotEmpty) {
    testWidgets('REV slice frame matrix: status, variants, submit and failure',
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
                  'review-${size.width.toInt()}w-$locale-${brightness.name}';
              final errors = await mount(
                tester,
                '$stem-status',
                size,
                constrained: size.width < 600,
                locale: locale,
                brightness: brightness,
              );
              await shot(tester, '$stem-status', errors: errors);
              final l10n = AppLocalizations.of(
                  tester.element(find.byType(ArtworkSpatialReviewScreen)))!;
              await tester.tap(find.text(l10n.spatialReviewPreview));
              await settle(tester);
              await shot(tester, '$stem-preview');
              await _reveal(tester, find.text(l10n.spatialReviewSubmit));
              await shot(tester, '$stem-submit', pageHeadInTree: false);
              await tester.pumpWidget(const SizedBox.shrink());
            }
          }
        }

        // The large-text narrow-phone frame is the 320/text-size-2 checkpoint.
        final narrowErrors = await mount(
          tester,
          'review-320w-en-light-text2',
          const Size(320, 900),
          constrained: true,
          locale: 'en',
          textScale: 2,
        );
        await shot(tester, 'review-320w-en-light-text2', errors: narrowErrors);
        await tester.pumpWidget(const SizedBox.shrink());

        _visualFailReviewRead = true;
        final failedErrors = await mount(
          tester,
          'review-failed-read',
          const Size(390, 900),
          constrained: true,
        );
        await shot(tester, 'review-failed-read', errors: failedErrors);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        _visualFailReviewRead = false;
        debugPaintSizeEnabled = oldPaintSize;
        debugPaintBaselinesEnabled = oldPaintBaselines;
        debugPaintPointersEnabled = oldPaintPointers;
        debugRepaintRainbowEnabled = oldRepaintRainbow;
        SpatialDeviceClass.debugSignals = null;
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
}
