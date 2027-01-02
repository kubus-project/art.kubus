import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/programme_cover.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('programme picture column follows the family grid', () {
    final cases = <(Size, double)>[
      (const Size(320, 800), 320),
      (const Size(390, 844), 390),
      (const Size(844, 390), 844),
      (const Size(1024, 768), 340.67),
      (const Size(1440, 900), 479.33),
      // The desktop columns stop at 1440.
      (const Size(2400, 1400), 479.33),
    ];

    for (final (viewport, expectedPictureWidth) in cases) {
      expect(
        ProgrammeCoverGeometry.pictureColumnWidth(
            KubusGrid.forWidth(viewport.width)),
        closeTo(expectedPictureWidth, .02),
        reason: 'viewport $viewport',
      );
    }
  });

  test('desktop drawing begins beyond the rail with its top offset', () {
    final grid = KubusGrid.forWidth(1440);

    expect(ProgrammeCoverGeometry.drawingLeft(grid), closeTo(grid.titleX, .1));
    expect(ProgrammeCoverGeometry.drawingTop(grid), 34);
    expect(ProgrammeCoverGeometry.drawingMaxWidth, 240);
  });

  test('a tablet drawing stands in the left third, clear of rail or Back', () {
    for (final (width, rail, left, top) in [
      (900.0, 98.0, 98.0, 34.0),
      (1023.0, 98.0, 98.0, 34.0),
      (761.0, 0.0, 40.0, 109.0),
      (834.0, 0.0, 40.0, 109.0),
    ]) {
      final grid = KubusGrid.forWidth(width);
      final x = ProgrammeCoverGeometry.drawingLeft(grid, railInset: rail);
      expect(x, left, reason: '$width');
      expect(ProgrammeCoverGeometry.drawingTop(grid, railInset: rail), top,
          reason: '$width');
      expect(x + ProgrammeCoverGeometry.drawingWidth(grid, railInset: rail),
          closeTo(grid.readingX - grid.gap, .01),
          reason: '$width ends one gap before the reading edge');
    }
  });
}
