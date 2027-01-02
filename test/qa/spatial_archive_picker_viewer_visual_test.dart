import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/features/spatial/spatial_capture_target_picker.dart';
import 'package:art_kubus/features/spatial/spatial_marker_directory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/services/kubus_node_service.dart';
import 'package:art_kubus/services/map_marker_service.dart';
import 'package:art_kubus/services/spatial_device_class.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/spatial/artwork_spatial_archive_section.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/spatial/spatial_viewer_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

final _artwork = Artwork(
  id: 'spatial-56-artwork',
  title: 'Layered wall',
  artist: 'Studio North',
  description: 'A painted wall.',
  position: const LatLng(46.0569, 14.5058),
  rewards: 0,
  createdAt: DateTime.utc(2026, 1, 1),
  arMarkerId: 'spatial-56-marker',
);

ArtMarker _marker() => ArtMarker(
      id: 'spatial-56-marker',
      name: 'East wall',
      description: '',
      position: const LatLng(46.0569, 14.5058),
      type: ArtMarkerType.artwork,
      artworkId: _artwork.id,
      createdAt: DateTime.utc(2026, 1, 1),
      createdBy: 'qa-owner',
    );

ArtworkSpatialHistory _history() => ArtworkSpatialHistory(
      history: [
        ArtworkSpatialCapture(
          id: 'spatial-56-capture',
          artworkId: _artwork.id,
          capturedAt: DateTime.utc(2026, 8, 11),
          publishedAt: DateTime.utc(2026, 8, 11),
          version: 1,
          variants: const <SpatialVariant>[],
          isCurrent: true,
        ),
      ],
    );

SpatialContent _viewerContent() => SpatialContent(
      id: 'viewer-controls',
      type: 'gaussianSplat',
      artworkId: _artwork.id,
      captureId: 'viewer-controls-capture',
      capturedAt: DateTime.utc(2026, 8, 11),
      variants: const [
        SpatialVariant(
          role: 'spatial_preview',
          cid: 'preview-qa',
          sizeBytes: 1024,
          mimeType: 'application/octet-stream',
          format: 'splat',
          storageClass: 'warm',
        ),
        SpatialVariant(
          role: 'spatial_mobile',
          cid: 'mobile-qa',
          sizeBytes: 1024 * 1024,
          mimeType: 'application/octet-stream',
          format: 'splat',
          storageClass: 'warm',
        ),
        SpatialVariant(
          role: 'spatial_archive',
          cid: 'archive-qa',
          sizeBytes: 80 * 1024 * 1024,
          mimeType: 'application/octet-stream',
          format: 'splat',
          storageClass: 'warm',
        ),
      ],
    );

class _NoNode extends KubusNodeService {
  _NoNode() : super(isWeb: false);

  @override
  Future<List<KubusContentCandidate>> resolveContentCandidates(
    String raw, {
    String? localPath,
    bool allowPublic = true,
  }) async =>
      const <KubusContentCandidate>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final frameRoot = Platform.environment['KUBUS_SPATIAL_FRAMES'];
  if (frameRoot == null || frameRoot.isEmpty) {
    test('ARCH, PICK and viewer visual QA is opt-in', () {},
        skip: 'Set KUBUS_SPATIAL_FRAMES to write the slice frames.');
    return;
  }

  final outDir = frameRoot == '1'
      ? 'output/release-0.8.9/ultracode/opus-20261221/frames/spatial-56'
      : frameRoot;

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(outDir).createSync(recursive: true);
  });

  Future<List<String>> mount(
    WidgetTester tester,
    String name,
    Widget child,
    Size size, {
    String locale = 'en',
    Brightness brightness = Brightness.light,
    double textScale = 1,
    List<SingleChildWidget> extraProviders = const [],
  }) async {
    // A failing check after this must reach the test, not the harness's list.
    final report = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      child: child,
      size: size,
      locale: Locale(locale),
      brightness: brightness,
      textScale: textScale,
      extraProviders: extraProviders,
      settle: const Duration(milliseconds: 100),
    );
    FlutterError.onError = report;
    File('$outDir/errors-$name.txt').writeAsStringSync(
        errors.isEmpty ? 'no layout errors\n' : '${errors.join('\n')}\n');
    return errors;
  }

  Future<void> shot(
    WidgetTester tester,
    String name,
    List<String> errors,
  ) async {
    expect(errors, isEmpty, reason: '$name has no layout errors');
    expect(find.byType(Card), findsNothing, reason: '$name follows R55');
    expect(find.byType(ListTile), findsNothing, reason: '$name follows R55');
    expect(find.byWidgetPredicate((widget) => widget is Chip), findsNothing,
        reason: '$name follows R55');
    expect(
        find
            .byWidgetPredicate((widget) =>
                widget is KubusButton &&
                widget.variant == KubusButtonVariant.primary)
            .evaluate()
            .length,
        lessThanOrEqualTo(1),
        reason: '$name has one ink action at most (R63.1)');
    final boundary = tester.binding.rootElement!.renderObject!;
    final layer = boundary.debugLayer! as OffsetLayer;
    await tester.runAsync(() async {
      final image = await layer.toImage(boundary.paintBounds);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  testWidgets('slice 6 frames: section, both chooser steps and viewer controls',
      (tester) async {
    final oldPaintSize = debugPaintSizeEnabled;
    final oldPaintBaselines = debugPaintBaselinesEnabled;
    final oldPaintPointers = debugPaintPointersEnabled;
    final oldRepaintRainbow = debugRepaintRainbowEnabled;
    final oldDeviceSignals = SpatialDeviceClass.debugSignals;
    final map = MapMarkerService.createForTest();
    final management = MarkerManagementProvider(mapMarkerService: map)
      ..ingestMarker(_marker());
    addTearDown(management.dispose);
    try {
      for (final size in const [
        Size(390, 900),
        Size(900, 1100),
        Size(1440, 1100),
      ]) {
        for (final locale in const ['en', 'sl']) {
          for (final brightness in Brightness.values) {
            final stem =
                'slice6-${size.width.toInt()}w-$locale-${brightness.name}';

            final archiveProvider = ArtworkProvider()
              ..seedSpatialHistoryForTesting(_artwork.id, _history());
            addTearDown(archiveProvider.dispose);
            var errors = await mount(
              tester,
              '$stem-arch',
              Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
                    child: ArtworkSpatialArchiveSection(artwork: _artwork),
                  ),
                ),
              ),
              size,
              locale: locale,
              brightness: brightness,
              extraProviders: [
                ChangeNotifierProvider<ArtworkProvider>.value(
                    value: archiveProvider),
              ],
            );
            final l10n =
                AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
            expect(find.text(l10n.spatialUploadWord), findsOneWidget,
                reason: 'ARCH uses the packet section word');
            expect(find.widgetWithText(KubusButton, l10n.spatialViewIn3d),
                findsOneWidget,
                reason: 'R63.1 keeps View in 3D as the one ink action');
            await shot(tester, '$stem-arch', errors);
            await tester.pumpWidget(const SizedBox.shrink());

            errors = await mount(
              tester,
              '$stem-picker-artwork',
              const Scaffold(body: SizedBox.shrink()),
              size,
              locale: locale,
              brightness: brightness,
            );
            final pickerResult = SpatialCaptureTargetPicker.show(
              tester.element(find.byType(Scaffold)),
              artworks: [_artwork],
              markerDirectory: SpatialMarkerDirectory(
                management: management,
                mapMarkers: map,
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(errors, isEmpty,
                reason: '$stem-picker-artwork has no host layout errors');
            expect(find.text(l10n.spatialTargetSearchHint), findsOneWidget,
                reason: 'PICK keeps the search field in the artwork step');
            expect(find.byType(ArtworkCoverFallback), findsOneWidget,
                reason: 'PICK uses the family artwork picture when coverless');
            expect(find.byIcon(Icons.chevron_right_rounded), findsNothing,
                reason: 'PICK artwork rows end without an arrow');
            await shot(tester, '$stem-picker-artwork', errors);
            await tester.tap(find.text(_artwork.title));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await shot(tester, '$stem-picker-marker', const []);
            expect(find.text(l10n.spatialTargetNoMarker), findsOneWidget,
                reason: 'PICK keeps the explicit no marker row');
            expect(find.text(l10n.spatialTargetChangeArtwork), findsOneWidget,
                reason: 'R64 keeps change artwork a text action');
            await tester.tap(find.text(l10n.spatialTargetNoMarker));
            await tester.pumpAndSettle();
            expect((await pickerResult)?.artworkId, _artwork.id,
                reason: 'PICK keeps the same target when no marker is chosen');
            await tester.pumpWidget(const SizedBox.shrink());

            SpatialDeviceClass.debugSignals =
                const SpatialDeviceSignals(nativeMobile: true);
            errors = await mount(
              tester,
              '$stem-viewer',
              Builder(
                key: const ValueKey('spatial-56-viewer-host'),
                builder: (_) => SizedBox(
                  height: 420,
                  child: debugNativeSpatialViewer(
                    content: _viewerContent(),
                    nodeService: _NoNode(),
                    loaded: true,
                  ),
                ),
              ),
              size,
              locale: locale,
              brightness: brightness,
            );
            final viewerL10n = AppLocalizations.of(tester.element(
                find.byKey(const ValueKey('spatial-56-viewer-host'))))!;
            expect(
                find.byTooltip(viewerL10n.spatialViewerReset), findsOneWidget,
                reason: 'R55 keeps the square reset plate labelled');
            await shot(tester, '$stem-viewer', errors);
            await tester.tap(find.text(viewerL10n.spatialQualityPreview));
            await tester.pumpAndSettle();
            await tester.tap(find.text(viewerL10n.spatialQualityArchive));
            await tester.pumpAndSettle();
            expect(find.byType(KubusAlertDialog), findsOneWidget,
                reason: 'R55 presents the size question as a family dialog');
            expect(tester.takeException(), isNull,
                reason: '$stem-viewer-size-question has no layout exception');
            await shot(tester, '$stem-viewer-size-question', const []);
            await tester.tap(find.text(viewerL10n.commonCancel));
            await tester.pumpAndSettle();
            await tester.pumpWidget(const SizedBox.shrink());
            SpatialDeviceClass.debugSignals = null;
          }
        }
      }

      for (final size in const [Size(320, 900)]) {
        const locale = 'en';
        const brightness = Brightness.light;
        const textScale = 2.0;
        final stem = 'slice6-${size.width.toInt()}w-en-light-text2';
        final archiveProvider = ArtworkProvider()
          ..seedSpatialHistoryForTesting(_artwork.id, _history());
        addTearDown(archiveProvider.dispose);
        var errors = await mount(
          tester,
          '$stem-arch',
          Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
                child: ArtworkSpatialArchiveSection(artwork: _artwork),
              ),
            ),
          ),
          size,
          locale: locale,
          brightness: brightness,
          textScale: textScale,
          extraProviders: [
            ChangeNotifierProvider<ArtworkProvider>.value(
                value: archiveProvider),
          ],
        );
        await shot(tester, '$stem-arch', errors);
        await tester.pumpWidget(const SizedBox.shrink());

        errors = await mount(
          tester,
          '$stem-picker-artwork',
          const Scaffold(body: SizedBox.shrink()),
          size,
          locale: locale,
          brightness: brightness,
          textScale: textScale,
        );
        final pickerResult = SpatialCaptureTargetPicker.show(
          tester.element(find.byType(Scaffold)),
          artworks: [_artwork],
          markerDirectory: SpatialMarkerDirectory(
            mapMarkers: MapMarkerService.createForTest(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await shot(tester, '$stem-picker-artwork', errors);
        await tester.tap(find.text(_artwork.title));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await pickerResult;
        await tester.pumpWidget(const SizedBox.shrink());

        SpatialDeviceClass.debugSignals =
            const SpatialDeviceSignals(nativeMobile: true);
        errors = await mount(
          tester,
          '$stem-viewer',
          Builder(
            key: const ValueKey('spatial-56-viewer-host'),
            builder: (_) => SizedBox(
              height: 420,
              child: debugNativeSpatialViewer(
                content: _viewerContent(),
                nodeService: _NoNode(),
                loaded: true,
              ),
            ),
          ),
          size,
          locale: locale,
          brightness: brightness,
          textScale: textScale,
        );
        await shot(tester, '$stem-viewer', errors);
        final l10n = AppLocalizations.of(tester
            .element(find.byKey(const ValueKey('spatial-56-viewer-host'))))!;
        await tester.tap(find.text(l10n.spatialQualityPreview));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.spatialQualityArchive));
        await tester.pumpAndSettle();
        expect(find.byType(KubusAlertDialog), findsOneWidget,
            reason: 'R55 presents the size question at 320/text-size-2');
        expect(tester.takeException(), isNull,
            reason: '$stem-viewer-size-question has no layout exception');
        await shot(tester, '$stem-viewer-size-question', const []);
        await tester.tap(find.text(l10n.commonCancel));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
        SpatialDeviceClass.debugSignals = null;
      }
    } finally {
      debugPaintSizeEnabled = oldPaintSize;
      debugPaintBaselinesEnabled = oldPaintBaselines;
      debugPaintPointersEnabled = oldPaintPointers;
      debugRepaintRainbowEnabled = oldRepaintRainbow;
      SpatialDeviceClass.debugSignals = oldDeviceSignals;
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
