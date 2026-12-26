import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/art_marker_cube.dart';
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

  test('street image tier follows zoom and preserves selected and photo tiers',
      () {
    final mosaic =
        MarkerModel.forMarker(work(ArtMarkerType.streetArt, 'mosaic'));
    expect(
      mosaic.image(selected: false, zoom: 16),
      'streetArt-mosaic-3-mid',
    );
    expect(
      mosaic.image(selected: false, zoom: 17),
      'streetArt-mosaic-3-street',
    );
    expect(
      mosaic.image(selected: true, zoom: 17),
      'streetArt-mosaic-3-street-selected',
    );

    final mural = MarkerModel.forMarker(work(ArtMarkerType.streetArt, 'mural'));
    expect(mural.image(selected: false, cover: true, zoom: 16),
        'streetArt-mural-1-close');
    expect(mural.image(selected: false, cover: true, zoom: 17),
        'streetArt-mural-1-close');
    expect(mural.image(selected: false, cover: false, zoom: 16),
        'streetArt-mural-1-mid');
  });

  test('import defaults do not make a public artwork a mural', () {
    expect(ArtMarker.parseMarkerType('public_art'), ArtMarkerType.artwork);
    expect(
        ArtMarker.parseMarkerType('geolocation', {'subjectType': 'public art'}),
        ArtMarkerType.artwork);
    final old = work(ArtMarkerType.streetArt, 'Street Art')
        .copyWith(tags: ['public art', 'public_art', 'street art']);
    expect(MarkerModel.forMarker(old).key, 'artwork-1');
    expect(
        MarkerModel.forMarker(
            old.copyWith(metadata: {'sourceCategory': 'street_art'})).key,
        'streetArt-1');
    expect(
        MarkerModel.forMarker(
            old.copyWith(metadata: {'sourceCategory': 'statue'})).key,
        'streetArt-sculpture-1');
    expect(
        MarkerModel.forMarker(
            old.copyWith(metadata: {'subjectCategory': 'mural'})).key,
        'streetArt-mural-1');
    expect(
        MarkerModel.forMarker(MarkerModel.withWorkFields(
            work(ArtMarkerType.streetArt, 'Street Art'), 'public_art', [])).key,
        'artwork-1');
  });

  test('rendered diamonds and models reach the ground with no clipped pixels',
      () async {
    for (final dark in [true, false]) {
      for (final key in [
        'artwork-far',
        'artwork-1-mid',
        'streetArt-sculpture-1-mid'
      ]) {
        final bytes = await ArtMarkerCubeIconRenderer.renderModelPng(
          modelKey: key,
          isDark: dark,
          pixelRatio: 3,
        );
        final image =
            (await (await ui.instantiateImageCodec(bytes)).getNextFrame())
                .image;
        final rgba =
            (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        var bottom = -1;
        for (var i = 3; i < rgba.lengthInBytes; i += 4) {
          if (rgba.getUint8(i) > 0) bottom = i ~/ (image.width * 4);
        }
        expect(bottom, inInclusiveRange(158, 164), reason: key);
        expect(image.height, 168);
        image.dispose();
      }
    }
  });

  test('the shown kind is always the family of the drawing', () {
    for (final type in [ArtMarkerType.artwork, ArtMarkerType.streetArt]) {
      for (final category in [
        'Street Art',
        'public_art',
        'mural',
        'sculpture',
        'installation',
        'mosaic',
        '',
      ]) {
        for (final source in [null, 'public_art', 'mural', 'street_art']) {
          for (final tags in [
            <String>[],
            ['public art'],
            ['mural'],
          ]) {
            final marker = work(type, category).copyWith(
              tags: tags,
              metadata: {if (source != null) 'sourceCategory': source},
            );
            expect(
              MarkerModel.forMarker(marker).key,
              anyOf(startsWith(marker.displayType.name),
                  startsWith(marker.workKind)),
              reason: '$type $category $source $tags',
            );
            if (marker.workKind == 'artwork') {
              expect(marker.displayType, ArtMarkerType.artwork);
            }
          }
        }
      }
    }
  });

  test('verified bust replaces the old mural model only on generic imports',
      () {
    final meta = <String, dynamic>{
      'source': 'Wikidata',
      'sourceId': 'Q88548320',
      'wikidataId': 'Q88548320',
      'sourceUrl': 'https://www.wikidata.org/wiki/Q88548320',
      'ingestionRunId': 'test-import',
      'sourceCategory': 'public_art',
      'subjectCategory': 'Street Art',
      'subjectType': 'streetArt',
    };
    final marker =
        work(ArtMarkerType.streetArt, 'Street Art').copyWith(metadata: meta);
    expect(MarkerModel.forMarker(marker).key, 'artwork-sculpture-1');
    expect(marker.metadata!['subjectCategory'], 'Street Art');
    for (final held in [
      {'sourceId': 'Q1'},
      {'source': 'other'},
      {'ingestionRunId': ''},
      {
        'mediumClassification': {'status': 'review'}
      },
      {
        'curatorialRelevance': {'decision': 'review'}
      },
    ]) {
      expect(
          MarkerModel.forMarker(marker.copyWith(metadata: {...meta, ...held}))
              .key,
          'artwork-1');
      // The card, the filter and the group take the colour of the drawing.
      expect(marker.copyWith(metadata: {...meta, ...held}).displayType,
          ArtMarkerType.artwork);
    }
    expect(
        MarkerModel.forMarker(marker
            .copyWith(metadata: {...meta, 'subjectCategory': 'mural'})).key,
        'streetArt-mural-1');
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

  test('every model variant has a large close drawing in both themes',
      () async {
    for (final dark in [true, false]) {
      final name = dark ? 'dark' : 'light';
      final records = jsonDecode(await rootBundle
              .loadString('assets/map_models/large/$name/manifest.json'))
          as Map<String, dynamic>;
      final smallRecords = jsonDecode(
              await rootBundle.loadString('assets/map_models/$name.json'))
          as Map<String, dynamic>;
      expect(records, isNotEmpty);
      expect(records, contains('museum-1-street'));
      expect(records, contains('streetArt-mosaic-3-street'));
      for (final selectedKey in smallRecords.keys.where(
        (key) => key.endsWith('-selected'),
      )) {
        final streetKey = selectedKey.replaceFirst(
          RegExp(r'-selected$'),
          '-street-selected',
        );
        expect(records, contains(streetKey), reason: selectedKey);
        expect(
          records,
          contains(selectedKey.replaceFirst(RegExp(r'-selected$'), '-street')),
          reason: selectedKey,
        );
      }
      for (final key in records.keys) {
        final bytes =
            await rootBundle.load('assets/map_models/large/$name/$key.png');
        expect(bytes.getUint32(0, Endian.big), 0x89504e47, reason: key);
        expect(bytes.getUint32(16, Endian.big), 420, reason: key);
        expect(bytes.getUint32(20, Endian.big), 420, reason: key);
      }
    }
  });
}
