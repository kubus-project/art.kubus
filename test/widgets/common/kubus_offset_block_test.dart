import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'under a tight width a short object still fills it, and the block keeps '
      "the object's size", (tester) async {
    const blockKey = ValueKey<String>('block');
    const objectKey = ValueKey<String>('object');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            // The search overlay's constraint: exactly the field's width.
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: 348,
                maxWidth: 348,
                maxHeight: 400,
              ),
              child: const KubusOffsetBlock(
                blockKey: blockKey,
                child: Material(
                  key: objectKey,
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('m'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final object = tester.getRect(find.byKey(objectKey));
    final block = tester.getRect(find.byKey(blockKey));
    expect(object.width, 348, reason: 'the short object fills the width');
    expect(block.size, object.size);
    expect(block.left - object.left, KubusOffsetBlock.phoneExtent);
    expect(block.top - object.top, KubusOffsetBlock.phoneExtent);
    expect(tester.widget<ColoredBox>(find.byKey(blockKey)).color,
        KubusProductPalette.offsetBlockLight);
  });

  testWidgets('under loose constraints the object keeps its own size',
      (tester) async {
    const blockKey = ValueKey<String>('block');
    const objectKey = ValueKey<String>('object');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: KubusOffsetBlock(
              blockKey: blockKey,
              child: SizedBox(key: objectKey, width: 120, height: 48),
            ),
          ),
        ),
      ),
    );
    final object = tester.getRect(find.byKey(objectKey));
    expect(object.size, const Size(120, 48));
    expect(tester.getRect(find.byKey(blockKey)).size, object.size);
    // The layout box is the object alone, so it centres as the object.
    expect(object.center.dx, 400);
  });
}
