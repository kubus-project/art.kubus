import 'package:art_kubus/widgets/common/programme_place_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in [const Locale('en'), const Locale('sl')]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('long place wraps at 320 in ${locale.languageCode} $scale',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const place = 'Kunst- und Ausstellungshalle für moderne Druckgrafik';
        await tester.pumpWidget(MaterialApp(
          locale: locale,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
              ),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 320,
                  child: ProgrammePlaceRow(
                    key: const ValueKey<String>('place-row'),
                    name: place,
                    opensVenue: true,
                    onOpenVenue: () {},
                    mapActionWidth: ProgrammePlaceRow.recommendedMapActionWidth(
                            context, 'Open on map') *
                        scale,
                    mapAction: TextButton.icon(
                      key: const ValueKey<String>('place-map'),
                      onPressed: () {},
                      icon: const Icon(Icons.map_outlined, size: 20),
                      label: const Text('Open on map'),
                      style: TextButton.styleFrom(
                        textStyle: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ));
        await tester.pump();

        expect(find.text(place), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('place-map')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
