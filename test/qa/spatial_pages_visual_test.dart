import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_source_screen.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_upload_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_upload_source.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/spatial_page_test_harness.dart';

/// Opt-in screenshots and layout checks for the UP and SRC pages.
///
/// Set `KUBUS_SPATIAL_FRAMES` to `1` for `output/qa/spatial-pages`, or to a
/// directory path to choose the output location. Flutter is intentionally not
/// run by the spatial builder lane; the lead runs this visual matrix.
const _artworkId = 'artwork-1';
const _accountId = 'spatial-pages-visual-owner';
const _draftPath = '/api/publications/spatial/drafts/$_artworkId';
const _sourcePath = '$_draftPath/sources';
const _attemptPath = '$_draftPath/reconstructions';
const _offerPath = '$_attemptPath/processing-offer';
const _hashInput = <int>[1, 2, 3, 4, 5, 6, 7, 8];
final String _sourceHash = crypto.sha256.convert(_hashInput).toString();

http.Response _ok(Object? data) => http.Response(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

Map<String, dynamic> _draft({int received = 8, bool ready = true}) => {
      'id': 'draft-1',
      'artworkId': _artworkId,
      'origin': 'upload',
      'fileName': 'model.ply',
      'format': 'ply',
      'sizeBytes': 8,
      'receivedBytes': received,
      'sha256': _sourceHash,
      'state': ready ? 'ready' : 'uploading',
      'chunkSizeBytes': 4,
    };

Map<String, dynamic> _intake({bool withFile = false}) => {
      'maxSourceBytes': 2000,
      'chunkSizeBytes': 100,
      'maxFiles': 5,
      'workspace': withFile
          ? {
              'id': 'workspace-1',
              'revision': 7,
              'files': [
                {
                  'id': 'file-1',
                  'fileName': 'front.jpg',
                  'format': 'jpeg',
                  'sizeBytes': 10,
                  'receivedBytes': 10,
                  'sha256': List<String>.filled(64, 'a').join(),
                  'state': 'ready',
                },
              ],
            }
          : null,
    };

Map<String, dynamic> _reconstruction(String state, {bool awaiting = false}) => {
      'remoteProcessingEnabled': true,
      'reconstruction': {
        'id': 'attempt-1',
        'attempt': 1,
        'state': state,
        'stage': awaiting ? 'awaiting_mask_review' : null,
        'cancelRequested': false,
        'problemCode': null,
        'candidateDraftId': null,
        'feedback': <String, dynamic>{},
        'maskReview': {
          'required': awaiting,
          if (awaiting) 'state': 'awaiting',
        },
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final frameRoot = Platform.environment['KUBUS_SPATIAL_FRAMES'];
  if (frameRoot == null || frameRoot.isEmpty) {
    test('spatial pages visual frames are opt-in', () {},
        skip: 'Set KUBUS_SPATIAL_FRAMES to write screenshot frames.');
    return;
  }

  final outDir = frameRoot == '1' ? 'output/qa/spatial-pages' : frameRoot;
  late final api = BackendApiService();
  final capturedFrames = <String>{};
  var outputPrepared = false;
  var scene = 'upload';
  var state = 'idle';
  var draftStatus = 200;
  Completer<http.Response>? chunkGate;
  var chunkRequested = false;

  setUp(() {
    capturedFrames.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: _accountId));
    chunkGate = null;
    chunkRequested = false;
  });
  tearDown(() => api.setAuthTokenForTesting(null));

  MockClient server() => MockClient((request) async {
        final path = request.url.path;
        if (path == _draftPath && request.method == 'GET') {
          if (scene != 'upload') return http.Response('{}', 404);
          if (state == 'failed') return http.Response('{}', draftStatus);
          if (state == 'idle') return _ok(null);
          final incomplete = state == 'sending' || state == 'paused';
          return _ok(_draft(
            received: incomplete ? 0 : 8,
            ready: !incomplete,
          ));
        }
        if (path == _draftPath && request.method == 'POST') {
          return _ok(_draft(received: 0, ready: false));
        }
        if (path == '$_draftPath/draft-1/chunks/0' && request.method == 'PUT') {
          chunkRequested = true;
          final gate = chunkGate;
          if (gate != null) {
            chunkGate = null;
            return gate.future;
          }
          return _ok(_draft(received: 4, ready: false));
        }
        if (path == '$_draftPath/draft-1/chunks/4' && request.method == 'PUT') {
          return _ok(_draft());
        }
        if (path == '$_draftPath/draft-1/submission' &&
            request.method == 'GET') {
          return _ok({
            'submission': state == 'submitted'
                ? {
                    'id': 'submission-1',
                    'revision': 1,
                    'state': 'published',
                    'deliveryState': 'published',
                  }
                : null,
          });
        }
        if (path == _sourcePath && request.method == 'GET') {
          if (scene == 'upload') return http.Response('{}', 404);
          if (state == 'failed') return http.Response('{}', 500);
          return _ok(_intake(
              withFile: state == 'waiting' ||
                  state == 'awaiting-check' ||
                  state == 'permission-ticked'));
        }
        if (path == _attemptPath && request.method == 'GET') {
          if (state == 'waiting') return _ok(_reconstruction('processing'));
          if (state == 'awaiting-check') {
            return _ok(_reconstruction('preparing', awaiting: true));
          }
          if (state == 'permission-ticked') {
            return _ok({
              'remoteProcessingEnabled': true,
              'reconstruction': null,
            });
          }
          return _ok(
              {'remoteProcessingEnabled': false, 'reconstruction': null});
        }
        if (path == _offerPath && request.method == 'GET') {
          return _ok({
            'version': 'processing/2',
            'operatorName': 'Mira Processing',
            'restricted': true,
            'sourceRevision': 7,
            'sourceDigest': List<String>.filled(64, 'a').join(),
            'binding': 'binding-7',
          });
        }
        return http.Response('{}', 404);
      });

  Future<void> prepareOutput(WidgetTester tester) async {
    if (outputPrepared) return;
    await tester.runAsync(() async {
      await QaFontLoader.ensureLoaded();
      await Directory(outDir).create(recursive: true);
    });
    outputPrepared = true;
    await tester.pump();
  }

  Future<void> pumpAndCapture(
    WidgetTester tester,
    List<String> errors,
    Future<void> Function() pump,
  ) async {
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString().split('\n').first);
    };
    try {
      await pump();
    } finally {
      FlutterError.onError = previousOnError;
    }
  }

  Future<void> takeDown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 250 && !condition(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(condition(), isTrue, reason: 'the screenshot state becomes visible');
  }

  Future<List<String>> mount(
    WidgetTester tester, {
    required Widget child,
    required Size size,
    required Locale locale,
    required Brightness brightness,
    required double textScale,
  }) async {
    api.setHttpClient(server());
    final previousOnError = FlutterError.onError;
    late final List<String> errors;
    try {
      errors = await pumpProductSurface(
        tester,
        child: spatialPageTestHarness(accountId: _accountId, child: child),
        size: size,
        locale: locale,
        brightness: brightness,
        textScale: textScale,
        settle: const Duration(milliseconds: 100),
      );
    } finally {
      // pumpProductSurface registers a teardown restore, but its collector must
      // not remain installed while another widget test is running.
      FlutterError.onError = previousOnError;
    }
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await pumpAndCapture(tester, errors, tester.pump);
    }
    return errors;
  }

  Future<void> shot(
    WidgetTester tester, {
    required String name,
    required List<String> errors,
    bool atTop = true,
  }) async {
    try {
      expect(errors, isEmpty, reason: '$name has no render or layout errors');
      expect(find.byType(AppBar), findsNothing, reason: '$name has no AppBar');
      expect(find.byType(Card), findsNothing, reason: '$name has no card');
      expect(find.byType(ListTile), findsNothing,
          reason: '$name has no ListTile');
      expect(find.byWidgetPredicate((widget) => widget is Chip), findsNothing,
          reason: '$name has no chip');
      if (atTop) {
        expect(find.byType(KubusSquareTitle), findsOneWidget,
            reason: '$name has one slanted word');
        expect(find.byKey(const Key('page_back')), findsOneWidget,
            reason: '$name has one page Back');
      }
      expect(find.byType(KubusButton).evaluate().length, lessThanOrEqualTo(1),
          reason: '$name has one primary action at most');
      final boundary = tester.binding.rootElement!.renderObject!;
      final layer = boundary.debugLayer! as OffsetLayer;
      await tester.runAsync(() async {
        final image = await layer.toImage(boundary.paintBounds);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$outDir/$name.png')
              .writeAsBytes(data!.buffer.asUint8List(), flush: true);
          capturedFrames.add(name);
        } finally {
          image.dispose();
        }
      });
      await pumpAndCapture(tester, errors, tester.pump);
      expect(errors, isEmpty, reason: '$name has no render or layout errors');
    } finally {
      await takeDown(tester);
    }
  }

  String name(String page, String item, int width, String locale,
          Brightness brightness, double scale) =>
      '$page-$item-${width}w-$locale-${brightness.name}-x${scale.toStringAsFixed(1)}';

  testWidgets('UP and SRC state and responsive frame matrix', (tester) async {
    await prepareOutput(tester);
    final sizes = const [
      Size(320, 900),
      Size(390, 900),
      Size(768, 1000),
      Size(1440, 1000),
    ];
    for (final size in sizes) {
      final scale = size.width == 320 ? 2.0 : 1.0;
      for (final locale in const [Locale('en'), Locale('sl')]) {
        for (final brightness in Brightness.values) {
          final suffix = name('up', 'idle', size.width.toInt(),
              locale.languageCode, brightness, scale);
          scene = 'upload';
          state = 'idle';
          draftStatus = 200;
          final idle = await mount(
            tester,
            child: ArtworkSpatialUploadScreen(
              artworkId: _artworkId,
              accountKey: api.authAccountKey,
              pickFile: () async => null,
            ),
            size: size,
            locale: locale,
            brightness: brightness,
            textScale: scale,
          );
          await shot(tester, name: suffix, errors: idle);

          for (final uploadState in const ['ready', 'submitted', 'failed']) {
            state = uploadState;
            draftStatus = uploadState == 'failed' ? 500 : 200;
            final errors = await mount(
              tester,
              child: ArtworkSpatialUploadScreen(
                artworkId: _artworkId,
                accountKey: api.authAccountKey,
                pickFile: () async => null,
              ),
              size: size,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            await shot(
              tester,
              name: name('up', uploadState, size.width.toInt(),
                  locale.languageCode, brightness, scale),
              errors: errors,
            );
          }

          state = 'account-gone';
          final gone = await mount(
            tester,
            child: ArtworkSpatialUploadScreen(
              artworkId: _artworkId,
              accountKey: 'another-account',
              pickFile: () async => null,
            ),
            size: size,
            locale: locale,
            brightness: brightness,
            textScale: scale,
          );
          await shot(
            tester,
            name: name('up', 'account-gone', size.width.toInt(),
                locale.languageCode, brightness, scale),
            errors: gone,
          );

          for (final sourceState in const [
            'idle',
            'waiting',
            'awaiting-check',
            'permission-ticked',
            'failed',
            'account-gone',
          ]) {
            scene = 'source';
            state = sourceState;
            final errors = await mount(
              tester,
              child: ArtworkSpatialSourceScreen(
                artworkId: _artworkId,
                accountKey: sourceState == 'account-gone'
                    ? 'another-account'
                    : api.authAccountKey,
                pickMedia: () async => const <SpatialUploadSource>[],
              ),
              size: size,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            if (sourceState == 'permission-ticked') {
              final l10n = AppLocalizations.of(
                  tester.element(find.byType(ArtworkSpatialSourceScreen)))!;
              await tapSpatialControl(
                  tester,
                  find.textContaining(
                      l10n.spatialSourcePermission('Mira Processing')));
              await tester.pump();
            }
            await shot(
              tester,
              name: name('src', sourceState, size.width.toInt(),
                  locale.languageCode, brightness, scale),
              errors: errors,
              // The tick stands below the first screen; reaching it scrolls.
              atTop: sourceState != 'permission-ticked',
            );
          }
        }
      }
    }

    // Both transfer scenes are real in-flight states. The first chunk waits so
    // the frame records Sending; pausing then accepting that chunk records the
    // resumable, half-uploaded state.
    for (final size in sizes) {
      final scale = size.width == 320 ? 2.0 : 1.0;
      for (final locale in const [Locale('en'), Locale('sl')]) {
        for (final brightness in Brightness.values) {
          for (final paused in const [false, true]) {
            scene = 'upload';
            state = paused ? 'paused' : 'sending';
            draftStatus = 200;
            final gate = Completer<http.Response>();
            chunkGate = gate;
            chunkRequested = false;
            var fileReads = 0;
            final source = SpatialUploadSource(
              name: 'model.ply',
              size: 8,
              read: (start, end) async {
                fileReads++;
                if (fileReads == 1) return Uint8List.fromList(_hashInput);
                return Uint8List.fromList(List<int>.filled(end - start, 3));
              },
            );
            final errors = await mount(
              tester,
              child: ArtworkSpatialUploadScreen(
                artworkId: _artworkId,
                accountKey: api.authAccountKey,
                pickFile: () async => source,
              ),
              size: size,
              locale: locale,
              brightness: brightness,
              textScale: scale,
            );
            final l10n = AppLocalizations.of(
                tester.element(find.byType(ArtworkSpatialUploadScreen)))!;
            await tapSpatialControl(
                tester, find.text(l10n.spatialDraftUploadResume));
            await waitFor(tester, () => chunkRequested);
            if (paused) {
              await tapSpatialControl(
                  tester, find.text(l10n.spatialDraftUploadPause));
              await tester.pump();
            } else {
              await shot(
                tester,
                name: name('up', 'sending', size.width.toInt(),
                    locale.languageCode, brightness, scale),
                errors: errors,
                atTop: false,
              );
            }
            gate.complete(_ok(_draft(received: 4, ready: false)));
            for (var i = 0; i < 20; i++) {
              await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 10)));
              await tester.pump();
            }
            if (paused) {
              await shot(
                tester,
                name: name('up', 'paused', size.width.toInt(),
                    locale.languageCode, brightness, scale),
                errors: errors,
                atTop: false,
              );
            }
          }
        }
      }
    }
    expect(capturedFrames, hasLength(208),
        reason: 'every UP and SRC state frame was written');
  });
}
