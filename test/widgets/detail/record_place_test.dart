import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:art_kubus/widgets/detail/place_square.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

const _venue = ValueKey<String>('venue');
const _map = ValueKey<String>('map');

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  final opened = <Key>[];

  /// [width] is the room the place has on its page.
  Future<void> pump(
    WidgetTester tester,
    double width,
    String label, {
    bool asFact = false,
    bool opensVenue = true,
    double letters = 1,
    Widget Function(BuildContext context, bool beside)? link,
    bool hasLink = true,
  }) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(letters)),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: Builder(
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RecordPlace(
                      label: label,
                      asFact: asFact,
                      onOpenPlace: opensVenue ? () => opened.add(_venue) : null,
                      onOpenPlaceKey: _venue,
                      mapLink: !hasLink
                          ? null
                          : (beside) =>
                              link?.call(context, beside) ??
                              TextButton(
                                key: _map,
                                onPressed: () => opened.add(_map),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(44, 48),
                                  textStyle: placeLinkStyle(context),
                                ),
                                child: Text(AppLocalizations.of(context)!
                                    .commonOpenOnMap),
                              ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  void expectBeside(WidgetTester tester, String label, double gap) {
    final place = tester.getRect(find.text(label));
    final map = tester.getRect(find.text('Open on map'));
    expect(map.left, closeTo(place.right + gap, 1));
    expect(map.top, lessThan(place.bottom));
  }

  void expectUnder(WidgetTester tester, String label) {
    final place = tester.getRect(find.text(label));
    final map = tester.getRect(find.text('Open on map'));
    expect(map.left, closeTo(place.left, .5));
    expect(map.top, greaterThanOrEqualTo(place.bottom));
  }

  testWidgets('in the table of facts the words decide, not the window',
      (tester) async {
    // The value's room at 800 and at 1440.
    await pump(tester, 214, 'Test Museum', asFact: true);
    expectBeside(tester, 'Test Museum', 21);
    const long = 'Muzej sodobne umetnosti Metelkova, Ljubljana';
    await pump(tester, 425, long, asFact: true);
    expectUnder(tester, long);
    // Whole, on one line.
    expect(tester.getSize(find.text(long)).height, lessThan(30));
  });

  testWidgets('beside a photograph a short place has its link on one line',
      (tester) async {
    // The room beside the square at 390 and at 320.
    await pump(tester, 167.5, 'Park 123', opensVenue: false);
    expectBeside(tester, 'Park 123', 13);
    await pump(tester, 132.5, 'Park 123', opensVenue: false);
    expectUnder(tester, 'Park 123');
  });

  testWidgets('a link keeps the focus when the two change places',
      (tester) async {
    const label = 'Museum of Modern Art, Ljubljana';
    for (final link in [_venue, _map]) {
      FocusNode focus() => Focus.of(tester.element(
          find.descendant(of: find.byKey(link), matching: find.byType(Text))));
      await pump(tester, 425, label, asFact: true);
      expectBeside(tester, label, 21);
      focus().requestFocus();
      await tester.pump();
      for (final width in [327.0, 425.0, 327.0]) {
        await pump(tester, width, label, asFact: true);
        expect(focus().hasPrimaryFocus, isTrue, reason: '$link $width');
      }
      expectUnder(tester, label);
      opened.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, [link]);
    }
  });

  testWidgets('without words the link stands alone on the text edge',
      (tester) async {
    await pump(tester, 348, ' ', opensVenue: false);
    expect(tester.getRect(find.byKey(_map)).left, 0);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets('a link that draws nothing adds no room', (tester) async {
    double height() => tester.getSize(find.byType(RecordPlace)).height;
    await pump(tester, 120, 'Old mill', opensVenue: false, hasLink: false);
    final alone = height();
    await pump(tester, 120, 'Old mill',
        opensVenue: false, link: (_, __) => const SizedBox.shrink());
    expect(height(), alone);
    await pump(tester, 120, 'Old mill', opensVenue: false);
    expect(height(), alone + 48);
  });

  testWidgets('the link to the venue is as wide as its words', (tester) async {
    for (final hasLink in [true, false]) {
      await pump(tester, 348, 'Old mill at the river', hasLink: hasLink);
      final button = tester.getRect(find.byKey(_venue));
      final text = tester.getRect(find.text('Old mill at the river'));
      expect(button.left, text.left);
      expect(button.width, closeTo(text.width, .01));
      expect(button.height, greaterThanOrEqualTo(44));
    }
  });

  for (final letters in [1.0, 2.0]) {
    testWidgets('a long place wraps whole at 320 and $letters', (tester) async {
      const long = 'Kunst- und Ausstellungshalle für moderne Druckgrafik';
      await pump(tester, 278, long, letters: letters);
      expectUnder(tester, long);
      expect(tester.getRect(find.text(long)).right, lessThanOrEqualTo(278));
    });
  }
}
