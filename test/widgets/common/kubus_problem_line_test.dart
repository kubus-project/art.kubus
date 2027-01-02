import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_kind_square.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the square, the sentence and Retry stand on one line',
      (tester) async {
    // A desktop browser packs buttons tighter unless told not to.
    for (final density in <VisualDensity>[
      VisualDensity.standard,
      VisualDensity.compact,
    ]) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
            splashFactory: InkSplash.splashFactory, visualDensity: density),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 700,
              child: KubusProblemLine('This did not load.',
                  retryLabel: 'Retry', onRetry: () {}),
            ),
          ),
        ),
      ));

      // MaterialApp fades from one theme to the next.
      await tester.pump(const Duration(seconds: 1));
      final sentence = tester.getCenter(find.text('This did not load.')).dy;
      final square = find.byWidgetPredicate((w) =>
          w is SizedBox && w.width == KubusSpace.s13 && w.height == w.width);
      expect(tester.getCenter(find.text('Retry')).dy, closeTo(sentence, .5));
      expect(tester.getCenter(square).dy, closeTo(sentence, .5));
    }
  });

  testWidgets('the square stays beside the first line of wrapped words',
      (tester) async {
    const style = TextStyle(fontSize: 20, height: 1.5);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 120,
            child: KubusSquareLine(
              color: Colors.red,
              style: style,
              child: Text('Several words that need more than one line',
                  style: style),
            ),
          ),
        ),
      ),
    ));

    final words = tester.getRect(find.byType(Text));
    expect(words.height, greaterThan(60));
    final square = find.byWidgetPredicate((w) =>
        w is SizedBox && w.width == KubusSpace.s13 && w.height == w.width);
    expect(tester.getCenter(square).dy, closeTo(words.top + 15, .5));
  });
}
