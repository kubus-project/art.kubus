import 'package:art_kubus/features/map/shared/marker_overlay_card_metrics.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../support/qa_font_loader.dart';

/// The name on the map's card, in the letters it is shown in.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  test('a one-line title does not reserve two title lines', () {
    expect(
      MarkerOverlayCardMetrics.titleLinesFor('Short', isCompactWidth: false),
      1,
    );
    expect(
      MarkerOverlayCardMetrics.titleLinesFor(
        'A marker title that wraps',
        isCompactWidth: false,
      ),
      2,
    );
    expect(
      MarkerOverlayCardMetrics.titleLinesFor(
        'A considerably longer marker title that needs a third line',
        isCompactWidth: false,
      ),
      MarkerOverlayCardMetrics.headerTitleLines,
    );
  });

  // A 360 px phone has a card of 318, a 390 px phone one of 348; the board
  // holds to a text scale of 1.05.
  for (final (width, scale) in const [
    (318.0, 1.0),
    (348.0, 1.0),
    (318.0, 1.05),
    (348.0, 1.05),
  ]) {
    for (final name in const [
      'Lala',
      'Light over water',
      'Light over waters',
      'Vodnikov spomenik',
      'Hercules Fountain',
      'Spomenik Primožu Trubarju',
      'Fountain of the Three Carniolan Rivers',
    ]) {
      // Three lines are the most a name gets.
      if (width < 348 && name.length > 34) continue;
      testWidgets('"$name" is whole on a card of $width at $scale',
          (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final marker = ArtMarker(
          id: 'marker-1',
          name: name,
          description: 'A quiet piece by the river.',
          position: const LatLng(46.0569, 14.5058),
          type: ArtMarkerType.artwork,
          createdAt: DateTime.utc(2026, 7, 1),
          createdBy: 'tester',
        );
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: 600,
              child: KubusMarkerOverlayCard(
                marker: marker,
                baseColor: Colors.teal,
                displayTitle: name,
                canPresentExhibition: false,
                description: marker.description,
                onClose: () {},
                onPrimaryAction: () {},
                primaryActionLabel: 'View details',
                actions: const <MarkerOverlayActionSpec>[],
                stackCount: 1,
                stackIndex: 0,
                maxWidth: width,
                maxHeight: 600,
              ),
            ),
          ),
        ));
        await tester.pump();
        final title = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(name), matching: find.byType(RichText)));
        expect(title.didExceedMaxLines, isFalse);
        final lines =
            (title.size.height / scale / MarkerOverlayCardMetrics.titleHeight)
                .round();
        expect(
            MarkerOverlayCardMetrics.titleLinesFor(name,
                isCompactWidth: false, cardWidth: width, textScale: scale),
            lines,
            reason: 'no line is kept free either');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
