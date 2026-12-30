import 'dart:ui' as ui;

import 'package:art_kubus/widgets/common/kubus_ink_numeral.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  /// The first column with ink between two lines of the painted picture.
  int inkLeft(List<int> rgba, int width, int from, int to) {
    for (var x = 0; x < width; x++) {
      for (var y = from; y < to; y++) {
        if (rgba[(y * width + x) * 4] < 140) return x;
      }
    }
    return -1;
  }

  for (final size in const [144.0, 89.0]) {
    testWidgets('the ink of a $size px figure stands under its label',
        (tester) async {
      const paper = Key('paper');
      for (final value in const [
        '0.00',
        '128',
        '25',
        '31',
        '4',
        '57',
        '6',
        '7',
        '84',
        '9',
        '–',
      ]) {
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: paper,
              child: ColoredBox(
                color: const Color(0xffffffff),
                child: SizedBox(
                  width: 500,
                  height: 240,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(
                          height: 40,
                          child: Text(
                            'KUB8',
                            style: TextStyle(
                                fontFamily: 'Sofia Sans',
                                fontSize: 21,
                                color: Color(0xff000000)),
                          ),
                        ),
                        KubusInkNumeral(
                          value,
                          style: TextStyle(
                            fontFamily: 'Sofia Sans',
                            fontSize: size,
                            height: 1,
                            fontWeight: FontWeight.w200,
                            fontVariations: const [
                              ui.FontVariation('wght', 200)
                            ],
                            letterSpacing: -.03 * size,
                            color: const Color(0xff000000),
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
        final boundary =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(paper));
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData();
          image.dispose();
          return data!.buffer.asUint8List();
        });
        final label = inkLeft(bytes!, 500, 0, 40);
        final figure = inkLeft(bytes, 500, 40, 240);
        expect(label, greaterThanOrEqualTo(40));
        expect((figure - label).abs(), lessThanOrEqualTo(.5),
            reason: '$value: label at $label, figure at $figure');
      }
    });
  }

  test('an empty value stays where it is', () {
    expect(KubusInkNumeral.lead('', 144), 0);
  });
}
