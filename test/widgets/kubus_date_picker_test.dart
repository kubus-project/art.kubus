import 'package:art_kubus/utils/day_first_material.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_date_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

/// The app's own calendar and clock (N286).
void main() {
  // The app's own letters: the test's are square and twice as wide.
  setUpAll(QaFontLoader.ensureLoaded);
  Object? answer;

  Future<void> open(
    WidgetTester tester, {
    required Future<Object?> Function(BuildContext context) ask,
    Size size = const Size(390, 844),
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) async {
    answer = 'not asked';
    final onError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: size,
      locale: locale,
      textScale: textScale,
      // The app's own calendar words: day first, weeks from Monday.
      builder: (context, child) => Localizations.override(
        context: context,
        delegates: kubusLocalizationsDelegates.toList(),
        child: child,
      ),
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () async => answer = await ask(context),
          child: const Text('ask'),
        ),
      ),
    );
    FlutterError.onError = onError;
    expect(errors, isEmpty);
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
  }

  Future<Object?> askDay(BuildContext context) => showKubusDatePicker(
        context: context,
        title: 'Starts',
        initialDate: DateTime(2027, 1, 31),
        firstDate: DateTime(2026, 11, 10),
        lastDate: DateTime(2031, 3, 5),
      );

  Finder day(int year, int month, int number) =>
      find.byKey(ValueKey<DateTime>(DateTime(year, month, number)));

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Color? ground(WidgetTester tester, Finder cell) => (tester
          .widget<DecoratedBox>(
              find.descendant(of: cell, matching: find.byType(DecoratedBox)))
          .decoration as BoxDecoration)
      .color;

  for (final size in const [Size(360, 780), Size(1440, 900)]) {
    testWidgets('a day is chosen in the month shown, at ${size.width}',
        (tester) async {
      await open(tester, ask: askDay, size: size);
      expect(find.text('Starts'), findsOneWidget);
      expect(find.text('January 2027'), findsOneWidget);
      // Weeks begin on Monday: 1 January 2027 is a Friday, fifth in its row.
      expect(tester.getRect(day(2027, 1, 4)).left,
          lessThan(tester.getRect(day(2027, 1, 5)).left));
      expect(tester.getRect(day(2027, 1, 3)).left,
          greaterThan(tester.getRect(day(2027, 1, 2)).left));
      expect(tester.getRect(day(2027, 1, 4)).top,
          greaterThan(tester.getRect(day(2027, 1, 3)).top));
      final colors = KubusFamilyColors.of(tester.element(day(2027, 1, 31)));
      expect(ground(tester, day(2027, 1, 31)), colors.ink);

      // The arrows stand over the last two columns.
      expect(tester.getCenter(find.byTooltip('Previous month')).dx,
          closeTo(tester.getCenter(day(2027, 1, 2)).dx, 0.5));
      expect(tester.getCenter(find.byTooltip('Next month')).dx,
          closeTo(tester.getCenter(day(2027, 1, 3)).dx, 0.5));

      final pressArea = tester.getRect(day(2027, 1, 12));
      final drawing = tester.getRect(find.descendant(
        of: day(2027, 1, 12),
        matching: find.byType(DecoratedBox),
      ));
      expect(pressArea.height, closeTo(44, 0.1));
      expect(drawing.height, closeTo(44, 0.1));
      expect(drawing.width, closeTo(44, 0.1));
      expect(drawing.center.dx, closeTo(pressArea.center.dx, 0.1));
      expect(
        pressArea.width,
        greaterThanOrEqualTo(size.width < 761 ? 39 : 44),
      );

      await tester.tap(day(2027, 1, 12));
      await tester.pump();
      expect(ground(tester, day(2027, 1, 12)), colors.ink);
      expect(ground(tester, day(2027, 1, 31)), isNull);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(answer, DateTime(2027, 1, 12));
      expect(tester.takeException(), isNull);
    });
  }

  for (final (locale, january) in const [
    (Locale('en'), 'January 2027'),
    (Locale('sl'), 'januar 2027'),
  ]) {
    testWidgets('doubled text stands whole in its cells, $locale',
        (tester) async {
      await open(tester,
          ask: askDay,
          size: const Size(360, 780),
          locale: locale,
          textScale: 2);
      expect(tester.takeException(), isNull);

      // The chosen day's square does not lie over the day before it.
      final square = tester.getRect(find.descendant(
          of: day(2027, 1, 31), matching: find.byType(DecoratedBox)));
      final before = tester.getRect(day(2027, 1, 30));
      expect(ground(tester, day(2027, 1, 31)), isNotNull);
      expect(square.left, greaterThanOrEqualTo(before.right - 0.1));
      expect(square.height, closeTo(54, 0.1));

      // Every word keeps to one line inside its cell.
      void fits(Finder cell) {
        final words = tester.renderObject<RenderParagraph>(
            find.descendant(of: cell, matching: find.byType(RichText)).first);
        final box = tester.getRect(cell);
        final text = words.getBoxesForSelection(TextSelection(
            baseOffset: 0, extentOffset: words.text.toPlainText().length));
        expect(text.map((line) => line.top.round()).toSet(), hasLength(1));
        expect(words.size.height, lessThanOrEqualTo(box.height));
        expect(text.last.right - text.first.left, lessThanOrEqualTo(box.width));
      }

      for (final number in const [1, 12, 28, 31]) {
        await tester.ensureVisible(day(2027, 1, number));
        await tester.pumpAndSettle();
        fits(day(2027, 1, number));
      }
      await tester.ensureVisible(find.text(january));
      await tester.pumpAndSettle();
      await tester.tap(find.text(january));
      await tester.pumpAndSettle();
      final year = find.byKey(const ValueKey<int>(2030));
      await tester.ensureVisible(year);
      await tester.pumpAndSettle();
      fits(year);
      await tester.tap(year);
      await tester.pumpAndSettle();
      await tester.ensureVisible(day(2030, 1, 28));
      await tester.pumpAndSettle();
      await tester.tap(day(2030, 1, 28));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(answer, DateTime(2030, 1, 28));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('months turn within what may be chosen, in one window height',
      (tester) async {
    await open(tester, ask: askDay);
    final height = tester.getSize(find.byType(Dialog)).height;
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(tester.getSize(find.byType(Dialog)).height, height);
    // Nothing before the first day can be reached or pressed.
    await tester.tap(find.byTooltip('Previous month'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    await tester.tap(day(2026, 11, 9), warnIfMissed: false);
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(answer, DateTime(2027, 1, 31), reason: 'the choice did not move');
  });

  testWidgets('the year stands behind the month\'s name', (tester) async {
    await open(tester, ask: askDay);
    await tester.tap(find.byKey(const Key('calendar_year')));
    await tester.pumpAndSettle();
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2032'), findsNothing);
    await tester.tap(find.text('2031'));
    await tester.pumpAndSettle();
    expect(find.text('January 2031'), findsOneWidget);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('March 2031'), findsOneWidget);
    await tester.tap(day(2031, 3, 5));
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(answer, DateTime(2031, 3, 5));
  });

  testWidgets('a long list of years opens at the year shown', (tester) async {
    await open(
      tester,
      ask: (context) => showKubusDatePicker(
        context: context,
        title: 'Recorded on',
        initialDate: DateTime(2026, 5, 4),
        firstDate: DateTime(1900),
        lastDate: DateTime(2026, 12, 30),
      ),
    );
    await tester.tap(find.byKey(const Key('calendar_year')));
    await tester.pumpAndSettle();
    expect(find.text('2026').hitTestable(), findsOneWidget);
  });

  testWidgets('the arrow keys walk over days and months', (tester) async {
    await open(tester, ask: askDay);
    while (FocusManager.instance.primaryFocus?.debugLabel != 'calendar days') {
      await key(tester, LogicalKeyboardKey.tab);
    }
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('February 2027'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.enter);
    await key(tester, LogicalKeyboardKey.pageDown);
    expect(find.text('March 2027'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(answer, DateTime(2027, 2, 8));
  });

  testWidgets('leaving the window chooses nothing', (tester) async {
    await open(tester, ask: askDay);
    await tester.tap(day(2027, 1, 12));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answer, isNull);
  });

  testWidgets('the calendar speaks Slovene and reads each day out',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, ask: askDay, locale: const Locale('sl'));
    expect(find.text('januar 2027'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('12. januar 2027')), findsOneWidget);
    expect(
      tester.getSemantics(day(2027, 1, 31)),
      isSemantics(isButton: true, isSelected: true, isEnabled: true),
    );
    semantics.dispose();
  });

  Future<Object?> askTime(BuildContext context) => showKubusTimePicker(
        context: context,
        title: 'Starts',
        initialTime: const TimeOfDay(hour: 9, minute: 5),
      );

  Finder number(String box) => find.descendant(
      of: find.byKey(Key(box)), matching: find.byType(EditableText));

  testWidgets('a time is two numbers; one that does not exist is said',
      (tester) async {
    await open(tester, ask: askTime);
    expect(find.text('09'), findsOneWidget);
    expect(find.text('05'), findsOneWidget);
    await tester.enterText(number('time_hour'), '24');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(answer, 'not asked');
    expect(find.text('Enter a valid time'), findsOneWidget);
    // Typing goes on over a full box.
    await tester.enterText(number('time_hour'), '241');
    await tester.pump();
    expect(find.text('Enter a valid time'), findsNothing);
    expect(find.text('41'), findsOneWidget);
    await tester.enterText(number('time_hour'), '18');
    await tester.enterText(number('time_minute'), '');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid time'), findsOneWidget);
    await tester.enterText(number('time_minute'), '45');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(answer, const TimeOfDay(hour: 18, minute: 45));
  });
}
