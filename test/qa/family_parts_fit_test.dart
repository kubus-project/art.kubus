import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/qa/family_parts_gallery.dart';
import '../support/frames.dart';
import '../support/qa_font_loader.dart';

/// Every page of the family parts gallery builds in both themes.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  Future<void> pump(
    WidgetTester tester,
    Widget part,
    Brightness brightness,
    String name,
  ) async {
    tester.view.physicalSize = const Size(1440, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Align(alignment: Alignment.topLeft, child: part),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await saveFrame(tester, '$name-${brightness.name}');
  }

  for (final brightness in Brightness.values) {
    for (final page in FamilyGalleryPage.values) {
      testWidgets('gallery ${page.name}, ${brightness.name}', (tester) async {
        await pump(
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
        await pump(
          tester,
          FamilySpecimenView(specimen),
          brightness,
          'part-${index.toString().padLeft(2, '0')}-${specimen.id}',
        );
      });
    }
  }
}
