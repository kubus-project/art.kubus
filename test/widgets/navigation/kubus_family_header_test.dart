import 'package:art_kubus/widgets/common/kubus_family_word.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/island_harness.dart';
import '../../support/qa_font_loader.dart';

Widget screen({VoidCallback? onTop}) => Scaffold(
      body: KubusFamilyPull(
        child: Align(
          alignment: Alignment.topLeft,
          child: GestureDetector(
            onTap: onTop,
            behavior: HitTestBehavior.opaque,
            child: const SizedBox(width: 100, height: 60),
          ),
        ),
      ),
    );

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  final header = find.byType(KubusFamilyHeader);
  final handle = find.byKey(const Key('family_handle'));

  testWidgets('a profile name clears the handle and the system inset',
      (tester) async {
    for (final top in [0.0, 47.0]) {
      await pumpWithIsland(
        tester,
        const KubusFamilyPull(
          child: Scaffold(
            body: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Text('Profile name'),
              ),
            ),
          ),
        ),
        insets: EdgeInsets.only(top: top),
      );
      final name = tester.getRect(find.text('Profile name'));
      expect(name.top, top + 13);
      expect(
          name.overlaps(tester.getRect(find.byType(KubusPullHandle))), isFalse);
      expect(tester.getRect(handle), Rect.fromLTWH(150.5, top, 89, 44));
      await tester.tapAt(Offset(151, top + 43));
      await tester.pumpAndSettle();
      expect(header, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a pull from the top edge brings it down, a push up closes it',
      (tester) async {
    await pumpWithIsland(tester, screen(),
        insets: const EdgeInsets.only(top: 47));
    expect(header, findsNothing);

    await tester.flingFrom(const Offset(60, 20), const Offset(0, 200), 900);
    await tester.pumpAndSettle();
    expect(header, findsOneWidget);
    expect(tester.getTopLeft(header), Offset.zero);

    await tester.fling(header, const Offset(0, -200), 900);
    await tester.pumpAndSettle();
    expect(header, findsNothing);
  });

  testWidgets('a slow pull still works after pausing before release',
      (tester) async {
    await pumpWithIsland(tester, screen());
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(header, findsOneWidget);
  });

  testWidgets('the handle is visible, pressable and named', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpWithIsland(tester, screen());

    expect(tester.getSize(find.byType(KubusPullHandle)), const Size(34, 4));
    expect(tester.getSemantics(handle).label, 'The kubus family');
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(header, findsOneWidget);
    final caption = tester.element(find.text('the whole family'));
    expect(DefaultTextStyle.of(caption).style.decoration,
        isNot(TextDecoration.underline));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(header, findsNothing);
    semantics.dispose();
  });

  testWidgets('a press at the top edge still reaches the screen under it',
      (tester) async {
    var pressed = 0;
    await pumpWithIsland(tester, screen(onTop: () => pressed++));
    await tester.tapAt(const Offset(20, 5));
    expect(pressed, 1);
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    for (final size in const [
      Size(320, 568),
      Size(390, 844),
      Size(1440, 900),
    ]) {
      testWidgets('the five members, $size, ${locale.languageCode}',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpWithIsland(
          tester,
          const Scaffold(body: Center(child: KubusFamilySquare())),
          size: size,
          locale: locale,
        );
        await tester.tap(find.byType(KubusFamilySquare));
        await tester.pumpAndSettle();

        expect(find.byType(KubusFamilyWord), findsNWidgets(5));
        for (final member in KubusFamilyMember.values) {
          final link = find.byKey(Key('family_${member.name}'));
          await tester.ensureVisible(link);
          final linkSize = tester.getSize(link);
          expect(linkSize.width, greaterThanOrEqualTo(44));
          expect(linkSize.height, greaterThanOrEqualTo(44));
          expect(
            tester.getSemantics(link).label,
            startsWith('${member.label}, '),
          );
        }
        expect(tester.takeException(), isNull);

        // This is the app: pressing it leaves the person where they are.
        final app = find.byKey(const Key('family_app'));
        await tester.ensureVisible(app);
        await tester.tap(app);
        await tester.pumpAndSettle();
        expect(header, findsNothing);
        semantics.dispose();
      });
    }
  }
}
