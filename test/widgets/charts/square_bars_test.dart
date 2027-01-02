import 'package:art_kubus/widgets/charts/square_bars.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all five periods preserve the input total in the expected bins', () {
    const cases = <(String, int, int)>[
      ('24h', 24, 6),
      ('7d', 7, 7),
      ('30d', 30, 5),
      ('90d', 90, 13),
      ('1y', 52, 12),
    ];

    for (final (timeframe, pointCount, groupCount) in cases) {
      final values = <double>[
        for (var index = 1; index <= pointCount; index += 1) index.toDouble(),
      ];
      final groups = SquareBars.group(values, timeframe);

      expect(groups, hasLength(groupCount), reason: timeframe);
      expect(
        groups.fold<double>(0, (sum, group) => sum + group.value),
        values.fold<double>(0, (sum, value) => sum + value),
        reason: timeframe,
      );
      expect(groups.first.startIndex, 0, reason: timeframe);
      expect(groups.last.endIndex, pointCount - 1, reason: timeframe);
    }

    final ninetyDays = SquareBars.group(
      List<double>.filled(90, 1),
      '90d',
    );
    expect(ninetyDays.last.value, 6);
  });

  testWidgets('columns expose period semantics and honor reduced motion',
      (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(21),
              child: SquareBars(
                timeframe: '24h',
                values: <double>[
                  1,
                  2,
                  3,
                  4,
                  5,
                  6,
                  7,
                  8,
                  9,
                  10,
                  11,
                  12,
                  13,
                  14,
                  15,
                  16,
                  17,
                  18,
                  19,
                  20,
                  21,
                  22,
                  23,
                  24
                ],
                labels: <String>['00h', '04h', '08h', '12h', '16h', '20h'],
                columnSemantics: <String>[
                  '00h to 03h: 10',
                  '04h to 07h: 26',
                  '08h to 11h: 42',
                  '12h to 15h: 58',
                  '16h to 19h: 74',
                  '20h to 23h: 90',
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('00h to 03h: 10'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('reach_bar_5_square_13')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('words under the columns never overlap and name the newest one',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final labels = <String>[for (var day = 0; day < 90; day++) 'day $day'];
    final newest = labels[SquareBars.group(
      List<double>.filled(90, 1),
      '90d',
    ).last.startIndex];

    for (final width in const <double>[320, 390, 1024]) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(21),
              child: SquareBars(
                timeframe: '90d',
                values: List<double>.filled(90, 1),
                labels: labels,
                columnSemantics: const <String>[],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(newest), findsOneWidget, reason: '$width');
      final words = <Rect>[
        for (final label in labels)
          if (find.text(label).evaluate().isNotEmpty)
            tester.getRect(find.text(label)),
      ];
      expect(words, isNotEmpty);
      for (var i = 1; i < words.length; i++) {
        expect(words[i - 1].right, lessThanOrEqualTo(words[i].left),
            reason: '$width');
      }
      expect(tester.takeException(), isNull);
    }
  });
}
