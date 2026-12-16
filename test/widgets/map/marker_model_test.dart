import 'dart:convert';
import 'dart:ui' as ui;
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/features/map/shared/map_screen_shared_helpers.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  ArtMarker work(ArtMarkerType type, String category, {String? choice}) =>
      ArtMarker(
          id: 'marker',
          artworkId: 'abc',
          type: type,
          category: category,
          name: 'Test',
          description: '',
          createdBy: 'fixture',
          createdAt: DateTime.utc(2026),
          position: const LatLng(48, 16),
          metadata: {'markerVariant': choice});
  test('subtypes, authored variants and cover planes stay distinct', () {
    final mural = MarkerModel.forMarker(work(ArtMarkerType.streetArt, 'mural'));
    final statue =
        MarkerModel.forMarker(work(ArtMarkerType.streetArt, 'statue'));
    expect(mural.key, 'streetArt-mural-1');
    expect(mural.hasPhotoPlane, isTrue);
    expect(statue.key, 'streetArt-sculpture-1');
    expect(MarkerModel.forMarker(work(ArtMarkerType.artwork, 'statue')).key,
        'artwork-sculpture-1');
    expect(statue.hasPhotoPlane, isFalse);
    expect(MarkerModel.forMarker(work(ArtMarkerType.streetArt, 'mosaic')).key,
        'streetArt-mosaic-3');
    expect(
        MarkerModel.forMarker(
                work(ArtMarkerType.streetArt, 'mosaic', choice: 'mosaic-2'))
            .key,
        'streetArt-mosaic-2');
    expect(
        MarkerModel.forMarker(
                work(ArtMarkerType.streetArt, 'mosaic', choice: 'painting-2'))
            .key,
        'streetArt-mosaic-3');
    expect(
        MarkerModel.forMarker(work(ArtMarkerType.institution, 'Art Gallery'))
            .key,
        'gallery-1');
    expect(MarkerModel.forMarker(work(ArtMarkerType.institution, 'museum')).key,
        'museum-1');
    expect(
        MarkerModel.forMarker(work(ArtMarkerType.institution, 'arts_centre'))
            .key,
        startsWith('artsCentre-'));
  });

  test('a model-only update invalidates an otherwise unchanged map', () {
    final old = work(ArtMarkerType.streetArt, 'mosaic');
    final changed = old.copyWith(metadata: {'markerVariant': 'mosaic-2'});
    expect(KubusMapMarkerHelpers.markersEquivalent([old], [changed]), isFalse);
    expect(KubusMapMarkerHelpers.markersEquivalent([old], [old.copyWith()]),
        isTrue);
    final unknown =
        old.copyWith(category: 'General', tags: ['sculpture', 'mural']);
    expect(MarkerModel.forMarker(unknown).key, 'streetArt-1');
    final joined = MarkerModel.withWorkFields(unknown, 'Mural', ['painting']);
    expect(MarkerModel.forMarker(joined).key, 'streetArt-mural-1');
    expect(
        MarkerModel.forMarker(MarkerModel.withWorkFields(
            unknown.copyWith(metadata: {'subjectCategory': 'sculpture'}),
            'mural', [])).key,
        'streetArt-sculpture-1');
    expect(MarkerModel.forMarker(unknown.copyWith(tags: ['Inštalacija'])).key,
        'streetArt-installation-1');
  });

  test(
      'both theme sheets contain valid drawable bounds and the same photo planes',
      () async {
    for (final dark in [true, false]) {
      final name = dark ? 'dark' : 'light';
      final records = jsonDecode(
              await rootBundle.loadString('assets/map_models/$name.json'))
          as Map<String, dynamic>;
      final sheet = await MarkerModelSheet.load(dark);
      for (final type in ArtMarkerType.values) {
        expect(records, contains('${type.name}-far'));
        final model = MarkerModel.forMarker(work(type, 'General'));
        expect(records, contains('${model.key}-mid'));
        expect(records, contains('${model.key}-selected'));
      }
      for (final entry in records.entries) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        sheet.paint(canvas, entry.key);
        final picture = recorder.endRecording();
        final image = await picture.toImage(56, 72);
        final data = (await image.toByteData())!.buffer.asUint8List();
        expect(data.any((v) => v != 0), isTrue, reason: entry.key);
        image.dispose();
        picture.dispose();
      }
    }
  });
}
