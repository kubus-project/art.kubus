import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/qa/family_parts_gallery.dart';
import '../support/qa_font_loader.dart';

/// Builds every page of the family parts gallery in both themes. With
/// `KUBUS_FAMILY_PARTS_OUTPUT` set to a folder it also writes the pictures.
void main() {
  final folder = Platform.environment['KUBUS_FAMILY_PARTS_OUTPUT'];

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  Future<void> capture(
    WidgetTester tester,
    Widget part,
    Brightness brightness,
    String name,
  ) async {
    tester.view.physicalSize = const Size(1440, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(key: key, child: part),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    if (folder == null) return;
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('$folder/$name-${brightness.name}.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  for (final brightness in Brightness.values) {
    for (final page in FamilyGalleryPage.values) {
      testWidgets('gallery ${page.name}, ${brightness.name}', (tester) async {
        await capture(
          tester,
          FamilyPartsGallery(page: page),
          brightness,
          'gallery-${page.name}',
        );
      });
    }
    for (final (index, specimen) in familySpecimens.indexed) {
      testWidgets('${specimen.word}, ${specimen.board}, ${brightness.name}',
          (tester) async {
        await capture(
          tester,
          FamilySpecimenView(specimen),
          brightness,
          'part-${index.toString().padLeft(2, '0')}-${specimen.id}',
        );
      });
    }
  }
}
