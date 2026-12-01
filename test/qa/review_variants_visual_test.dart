import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/spatial_upload_draft.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_review_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_device_class.dart';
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

Map<String, dynamic> _details() => {
      'submission': {
        'id': 'submission-qa',
        'revision': 1,
        'state': 'information_required',
        'markerId': 'marker-1',
        'capturedAt': '2026-05-01T00:00:00.000Z',
        'capturedBy': 'The artist',
        'transform': null,
      },
      'markers': [
        {'id': 'marker-1', 'name': 'Wall'}
      ],
      'attributions': <Object>[],
      'artworkTitle': 'Mural',
      'ownerAccountId': 'review-owner',
      'requiredScopes': <String, Object>{'capture': true},
      'grant': {
        'validFrom': '2026-01-01T00:00:00.000Z',
        'validUntil': '2027-01-01T00:00:00.000Z',
        'status': 'active',
      },
    };

http.Response _ok(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

MockClient _server() => MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '$_base/submission') {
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
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primaryContainer, scheme.tertiaryContainer],
        ),
      ),
      child: const Center(child: Icon(Icons.view_in_ar_rounded, size: 64)),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('two-variant review visual QA is opt-in', () {},
        skip: 'Set KUBUS_RUN_VISUAL_QA=1 to generate screenshots.');
    return;
  }

  final outDir = Platform.environment['KUBUS_REVIEW_VARIANTS_QA_DIR'] ??
      'output/qa/review-variants';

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

  Future<void> mount(
    WidgetTester tester,
    String name,
    Size size, {
    required bool constrained,
    String locale = 'en',
    double textScale = 1.0,
  }) async {
    SpatialDeviceClass.debugSignals = constrained
        ? const SpatialDeviceSignals(nativeMobile: true)
        : const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    api.setHttpClient(_server());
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
      textScale: textScale,
    );
    await settle(tester);
    File('$outDir/errors-$name.txt').writeAsStringSync(
        errors.isEmpty ? 'no layout errors\n' : '${errors.join('\n')}\n');
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await settle(tester);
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
    await tester.ensureVisible(find.byType(ChoiceChip).first);
    await settle(tester);
    await shot(tester, 'variants-phone-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('submit line and confirmation on a phone', (tester) async {
    await mount(tester, 'variants-phone-form-en', _phone, constrained: true);
    await openPreview(tester, 'Open private preview');
    await tester.ensureVisible(find.text(
        'Open both previews, full quality and lightweight, before you submit.'));
    await shot(tester, 'variants-phone-form-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('variant control and submit line on the web width',
      (tester) async {
    await mount(tester, 'variants-web-en', _web, constrained: false);
    await openPreview(tester, 'Open private preview');
    await shot(tester, 'variants-web-en');

    // The form under the control: the confirmation lists both sizes, and the
    // submit stays closed with the line that says why.
    await tester.ensureVisible(find.text(
        'Open both previews, full quality and lightweight, before you submit.'));
    await shot(tester, 'variants-web-form-en');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('variant control in Slovenian at 130 percent on a phone',
      (tester) async {
    await mount(tester, 'variants-phone-sl-x13', _phone,
        constrained: true, locale: 'sl', textScale: 1.3);
    await openPreview(tester, 'Odpri zasebni predogled');
    await tester.ensureVisible(find.byType(ChoiceChip).first);
    await settle(tester);
    await shot(tester, 'variants-phone-sl-x13');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
