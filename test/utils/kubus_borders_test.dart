import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/utils/design_tokens.dart';

Widget _host(Brightness b, void Function(BuildContext) probe) {
  return MaterialApp(
    theme: ThemeData(
      brightness: b,
      colorScheme: b == Brightness.dark
          ? const ColorScheme.dark(outline: KubusProductPalette.ruleDark)
          : const ColorScheme.light(outline: KubusProductPalette.ruleLight),
    ),
    home: Builder(builder: (context) {
      probe(context);
      return const SizedBox.shrink();
    }),
  );
}

void main() {
  testWidgets('hairline uses scheme outline at hairline width', (tester) async {
    late BorderSide side;
    await tester.pumpWidget(_host(Brightness.dark, (c) {
      side = KubusBorders.hairlineSide(c);
    }));
    expect(side.width, KubusSizes.hairline);
    expect(side.color, KubusProductPalette.ruleDark);
  });

  testWidgets('focus takes the primary colour, active the accent',
      (tester) async {
    late BorderSide focus;
    late BorderSide active;
    late Color primary;
    const accent = KubusColors.accentBlue;
    await tester.pumpWidget(_host(Brightness.dark, (c) {
      primary = Theme.of(c).colorScheme.primary;
      focus = KubusBorders.focusSide(c);
      active = KubusBorders.activeSide(c, accent: accent);
    }));
    expect(focus.width, greaterThan(KubusSizes.hairline));
    expect(
      focus.color.toARGB32() & 0x00FFFFFF,
      primary.toARGB32() & 0x00FFFFFF,
    );
    expect(active.color.a, closeTo(0.85, 0.01));
  });
}
