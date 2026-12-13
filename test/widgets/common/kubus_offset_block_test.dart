import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (width, brightness, depth) in const [
    (390.0, Brightness.light, 6.0),
    (1440.0, Brightness.dark, 8.0),
  ]) {
    testWidgets('a solid block $depth px right and down at $width px',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const Center(
            child: KubusOffsetBlock(child: SizedBox(width: 100, height: 48)),
          ),
        ),
      );
      final colors = brightness == Brightness.light
          ? KubusFamilyColors.light
          : KubusFamilyColors.dark;
      expect(
        find.byType(KubusOffsetBlock),
        paints
          ..rect(
            rect: Rect.fromLTWH(depth, depth, 100, 48),
            color: colors.offset,
          )
          ..rect(
            rect: const Rect.fromLTWH(0, 0, 100, 48),
            color: colors.ground,
          ),
      );
      // The block is not layout: it does not push its neighbours.
      expect(
        tester.getSize(find.byType(KubusOffsetBlock)),
        const Size(100, 48),
      );
    });
  }
}
