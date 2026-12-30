import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The facts of a record stand evenly under each other, whether a value is
/// plain words or a link with a larger target.
void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('fact rows stand evenly at text scale $scale', (tester) async {
      var pressed = 0;
      Widget link(String text) => TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 48),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => pressed++,
            child: Builder(
              builder: (context) =>
                  Text(text, style: KubusFamilyType.of(context).body),
            ),
          );
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 480,
                child: RecordFactTable(facts: [
                  const RecordFact(label: 'Starts', value: Text('10:00')),
                  const RecordFact(label: 'Ends', value: Text('18:00')),
                  RecordFact(label: 'Hosted', value: link('A studio')),
                  const RecordFact(label: 'Works', value: Text('12')),
                ]),
              ),
            ),
          ),
        ),
      ));
      final tops = [
        for (final value in ['10:00', '18:00', 'A studio', '12'])
          tester.getTopLeft(find.text(value)).dy,
      ];
      final pitch = tops[1] - tops[0];
      expect(pitch, greaterThan(25 * scale));
      expect(tops[2] - tops[1], moreOrLessEquals(pitch, epsilon: 1));
      expect(tops[3] - tops[2], moreOrLessEquals(pitch, epsilon: 1));

      await tester.tap(find.text('A studio'));
      expect(pressed, 1);
      // The link's room lies over the row above; the words there are not it.
      final above = tester.getRect(find.text('18:00'));
      await tester.tapAt(Offset(above.left + 4, above.bottom - 1));
      await tester.tapAt(above.center);
      expect(pressed, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a label of one word stays whole with large text on a phone',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
            size: Size(390, 844), textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: 21),
            child: RecordFactTable(facts: [
              RecordFact(label: 'Works', value: Text('One')),
              RecordFact(label: 'Address', value: Text('Two')),
            ]),
          ),
        ),
      ),
    ));
    expect(tester.getSize(find.text('Address')).height,
        tester.getSize(find.text('Works')).height);
    expect(tester.takeException(), isNull);
  });
}
