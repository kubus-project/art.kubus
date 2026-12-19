import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

void main() {
  test('colours are the contract values in both themes', () {
    const light = KubusFamilyColors.light, dark = KubusFamilyColors.dark;
    final expected = <(Color, Color), (int, int)>{
      (light.ground, dark.ground): (0xFFF4F5F2, 0xFF11181B),
      (light.ink, dark.ink): (0xFF11181B, 0xFFEAECE7),
      (light.secondary, dark.secondary): (0xFF465357, 0xFFA3AFB3),
      (light.active, dark.active): (0xFF1F5FD0, 0xFF3F83FF),
      (light.offset, dark.offset): (0xFFC9CEC7, 0xFF3A4447),
      (light.shellRule, dark.shellRule): (0xFFB9C2C1, 0xFF344147),
      (light.stop, dark.stop): (0xFF92278F, 0xFFC77DD0),
      (light.kubusMember, dark.kubusMember): (0xFF12897B, 0xFF4ECDC4),
      (light.artMember, dark.artMember): (0xFFED1C24, 0xFFFF6B6B),
      (light.nodeMember, dark.nodeMember): (0xFF0A579A, 0xFF3F83FF),
      (light.sentinelMember, dark.sentinelMember): (0xFFB07800, 0xFFFFC233),
      // From the boards.
      (light.photo, dark.photo): (0xFF9AA69E, 0xFF4F5A55),
      (light.photoAlt, dark.photoAlt): (0xFFB9C2BB, 0xFF66726C),
      (light.panel, dark.panel): (0xFFECEEE9, 0xFF1A2225),
      (light.islandRest, dark.islandRest): (0xFF9AA3A6, 0xFF5C676B),
    };
    expected.forEach((actual, wanted) {
      expect(actual.$1, Color(wanted.$1));
      expect(actual.$2, Color(wanted.$2));
    });
  });

  test('text reads at 4.5:1 and icons at 3:1 in both themes', () {
    for (final c in [KubusFamilyColors.light, KubusFamilyColors.dark]) {
      expect(_contrast(c.ink, c.ground), greaterThan(4.5));
      expect(_contrast(c.secondary, c.ground), greaterThan(4.5));
      expect(_contrast(c.secondary, c.panel), greaterThan(4.5));
      expect(_contrast(c.active, c.ground), greaterThan(4.5));
      expect(_contrast(c.islandRest, c.ink), greaterThan(3));
      expect(_contrast(c.ground, c.ink), greaterThan(4.5));
    }
  });

  test('the phone grid is four columns of 77.25', () {
    final grid = KubusGrid.forWidth(390);
    expect(grid.isPhone, isTrue);
    expect(grid.column, 77.25);
    expect(grid.x(1), 111.25);
    expect(grid.span(2), 167.5);
    expect(grid.readingX, 21);
    expect(grid.titleWidth, 348);
  });

  test('the desktop grid carries the one-third line', () {
    final grid = KubusGrid.forWidth(1440);
    expect(grid.isDesktop, isTrue);
    expect(grid.column, closeTo(94.08, 0.01));
    expect(grid.titleX, closeTo(155.08, 0.01));
    expect(grid.readingX, closeTo(500.33, 0.01));
    expect(grid.titleWidth, closeTo(345.25, 0.01));
  });

  test('the tablet grid is six columns and reads from the third', () {
    final grid = KubusGrid.forWidth(800);
    expect(grid.columns, 6);
    expect(grid.gutter, 40);
    expect(grid.readingX, grid.x(2));
    expect(KubusGrid.forWidth(760).isPhone, isTrue);
    expect(KubusGrid.forWidth(1023).isDesktop, isFalse);
    expect(KubusGrid.forWidth(1024).isDesktop, isTrue);
  });

  testWidgets('type follows the page width and the theme, never under 15 px',
      (tester) async {
    late KubusFamilyType type;
    Future<void> pump(double width, Brightness brightness) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Builder(builder: (context) {
            type = KubusFamilyType.of(context);
            return const SizedBox();
          }),
        ),
      );
      await tester.pumpAndSettle();
      for (final style in <TextStyle>[
        type.objectTitle,
        type.heading,
        type.subheading,
        type.lede,
        type.body,
        type.rowTitle,
        type.small,
        type.smallStrong,
        type.control,
        type.link,
        type.numeral,
        type.numeralLarge,
        type.machine,
      ]) {
        expect(style.fontSize, greaterThanOrEqualTo(15));
      }
    }

    addTearDown(tester.view.reset);
    await pump(390, Brightness.light);
    expect(type.heading.fontSize, 24);
    expect(type.objectTitle.fontSize, 44);
    expect(type.small.color, const Color(0xFF465357));
    await pump(1440, Brightness.dark);
    expect(type.heading.fontSize, 34);
    expect(type.objectTitle.fontSize, 63);
    expect(type.body.color, const Color(0xFFEAECE7));
  });
}
