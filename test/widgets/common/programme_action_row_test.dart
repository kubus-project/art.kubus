import 'package:art_kubus/widgets/common/programme_action_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'keeps 48 px targets and starts the first 24 px glyph at ink edge',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: ProgrammeActionRow(
            label: 'Actions',
            children: [
              IconButton(
                key: const ValueKey<String>('first-action'),
                style: IconButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  padding: EdgeInsets.zero,
                ),
                onPressed: () {},
                icon: const Icon(Icons.bookmark, size: 24),
              ),
              IconButton(
                key: const ValueKey<String>('second-action'),
                onPressed: () {},
                icon: const Icon(Icons.share, size: 24),
              ),
            ],
          ),
        ),
      ),
    ));

    final firstTarget = find.byKey(const ValueKey<String>('first-action'));
    final firstGlyph = find.byIcon(Icons.bookmark);
    expect(tester.getSize(firstTarget), const Size.square(48));
    expect(tester.getSize(firstGlyph), const Size.square(24));
    expect(tester.getTopLeft(firstGlyph).dx, 0);
    expect(
      tester.getSize(find.byKey(const ValueKey<String>('second-action'))),
      const Size.square(48),
    );
  });
}
