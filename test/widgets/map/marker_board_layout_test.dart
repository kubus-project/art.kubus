import 'dart:io';
import 'dart:convert';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/map/panels/marker_composer.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../../tool/qa/map_board_preview.dart' as fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final manifest = await rootBundle.loadString('FontManifest.json');
    final face = (jsonDecode(manifest) as List).singleWhere((entry) =>
        entry['fonts'].first['asset'] ==
        'assets/fonts/family/kubus-squares.ttf')['family'] as String;
    for (final (family, path) in [
      (
        KubusTypography.contentFamily,
        'assets/fonts/product-v5/sofia-sans/SofiaSans-Variable.ttf'
      ),
      (face, 'assets/fonts/family/kubus-squares.ttf')
    ]) {
      final loader = FontLoader(family)
        ..addFont(
            Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
      await loader.load();
    }
  });
  for (final wide in [false, true]) {
    for (final locale in ['en', 'sl']) {
      testWidgets('marker board composition $locale wide=$wide',
          (tester) async {
        tester.view.physicalSize =
            wide ? const Size(1440, 1048) : const Size(390, 2022);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
                body: Padding(
                    padding: EdgeInsets.only(
                        left: wide ? 134 : 0, bottom: wide ? 0 : 111),
                    child: const fixture.SampleMarker()))));
        await tester.pumpAndSettle();
        final l =
            AppLocalizations.of(tester.element(find.byType(MarkerComposer)))!;
        final title = tester.getRect(find.byType(KubusSquareTitle));
        final heading = tester.getRect(find.text(l.mapMarkerHere));
        final link = tester.getRect(find.byType(MarkerDisclosure).first);
        final cover = tester.getRect(find.byType(MarkerCover));
        final layer = tester.getRect(find.text(l.mapMarkerLayer));
        final place = tester.getRect(find.text(l.mapMarkerPlace));
        final add = tester.getRect(find.text(l.mapMarkerAdd));
        // The painted outline can be shorter than the field's gesture box.
        final inputs = tester.elementList(find.byType(EditableText)).toList();
        expect(InputDecorator.containerOf(inputs.first)!.size.height,
            closeTo(48, 1));
        expect(
            InputDecorator.containerOf(inputs[1])!.size.height, closeTo(96, 1));
        expect(title.top, wide ? 26 : (locale == 'sl' ? 56 : 8));
        if (locale == 'sl' && !wide) {
          expect(title.height, greaterThan(100));
          expect(tester.getRect(find.text(l.mapMarkerPinned)).top,
              greaterThanOrEqualTo(title.bottom));
        }
        if (locale == 'en') {
          expect(link.top, closeTo(wide ? 317 : 506, 1));
          expect(cover.top, closeTo(wide ? 650 : 839, 1));
          expect(place.top, closeTo(wide ? 147 : 1143, 1));
          expect(add.center.dy, closeTo(wide ? 876.5 : 1787.5, 1));
        }
        // Layout arithmetic in doubles: 54.99999999999994 is 55.
        expect(link.height, greaterThanOrEqualTo(55 - 0.001));
        expect(heading.left, closeTo(wide ? 500 : 21, 1));
        expect(layer.left, closeTo(wide ? 961 : 21, 1));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
