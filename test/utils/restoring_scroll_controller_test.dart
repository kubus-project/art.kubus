import 'package:art_kubus/utils/restoring_scroll_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The wanted offset survives lists that arrive after the first frame.
void main() {
  final bucket = PageStorageBucket();

  Widget page(RestoringScrollController controller, double height) =>
      MaterialApp(
        home: PageStorage(
          bucket: bucket,
          child: SingleChildScrollView(
            key: const PageStorageKey<String>('page'),
            controller: controller,
            child: SizedBox(height: height, width: double.infinity),
          ),
        ),
      );

  Future<RestoringScrollController> leaveAt(
      WidgetTester tester, double offset) async {
    final first = RestoringScrollController();
    await tester.pumpWidget(page(first, 6000));
    first.jumpTo(offset);
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    final next = RestoringScrollController();
    addTearDown(next.dispose);
    return next;
  }

  testWidgets('applies a deep offset once late content is tall enough',
      (tester) async {
    final controller = await leaveAt(tester, 3000);
    await tester.pumpWidget(page(controller, 900));
    expect(controller.offset, lessThan(3000));
    await tester.pumpWidget(page(controller, 1600));
    await tester.pumpWidget(page(controller, 6000));
    await tester.pump();
    expect(controller.offset, 3000);
    // Applied once: later growth moves nothing.
    controller.jumpTo(100);
    await tester.pumpWidget(page(controller, 7000));
    await tester.pump();
    expect(controller.offset, 100);
  });

  testWidgets('is dropped as soon as the person scrolls', (tester) async {
    final controller = await leaveAt(tester, 3000);
    await tester.pumpWidget(page(controller, 1600));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 200));
    await tester.pumpAndSettle();
    final chosen = controller.offset;
    await tester.pumpWidget(page(controller, 6000));
    await tester.pump();
    expect(controller.offset, chosen);
  });

  testWidgets('is kept when the page leaves before the content arrives',
      (tester) async {
    final controller = await leaveAt(tester, 3000);
    await tester.pumpWidget(page(controller, 900));
    await tester.pumpWidget(const SizedBox.shrink());
    final later = RestoringScrollController();
    addTearDown(later.dispose);
    await tester.pumpWidget(page(later, 6000));
    await tester.pump();
    expect(later.offset, 3000);
  });
}
