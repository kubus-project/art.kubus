import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_family_word.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/island_harness.dart';
import '../../support/qa_font_loader.dart';

void main() {
  testWidgets('rail height focus', (t) async {
    await pumpWithIsland(
        t,
        Stack(children: [
          Positioned(
              left: 21,
              top: 0,
              bottom: 0,
              width: 56,
              child: KubusUprightIslands(
                  selected: {KubusPlace.home},
                  onPressed: (_) {},
                  onOpen: () {}))
        ]),
        size: const Size(920, 660),
        insets: const EdgeInsets.only(top: 44, bottom: 34));
    for (var i = 0; i < 6; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
    }
    final prior = FocusManager.instance.primaryFocus;
    expect(
        t
            .getRect(find.byKey(const Key("island_profile")))
            .contains(prior!.rect.center),
        isTrue);
    for (final (height, ime) in [
      (660.0, 200.0),
      (660.0, 250.0),
      (660.0, 360.0),
      (660.0, 0.0),
      (430.0, 0.0),
      (660.0, 0.0)
    ]) {
      t.view.viewInsets = FakeViewPadding(bottom: ime);
      t.view.physicalSize = Size(920, height);
      await t.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(prior));
      expect(
          prior.rect.bottom, lessThanOrEqualTo(height - (ime > 34 ? ime : 34)));
      expect(prior.rect.top, greaterThanOrEqualTo(44));
    }
  });
  setUpAll(QaFontLoader.ensureLoaded);
  const page = KubusPage(title: 'Edit', place: KubusPlace.home, slivers: [
    SliverToBoxAdapter(child: TextField()),
  ]);

  testWidgets(
      'a protected editor survives IME, scale, locale and both overlays',
      (t) async {
    const editor = PopScope(canPop: false, child: page);
    await pumpWithIsland(t, editor);
    await t.enterText(find.byType(TextField), 'draft');
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(find.byType(KubusPhoneIsland), findsNothing);
    t.view.viewInsets = FakeViewPadding.zero;
    for (final width in [1025.0, 1023.0, 390.0]) {
      await pumpWithIsland(t, editor,
          size: Size(width, 800),
          brightness: Brightness.dark,
          locale: const Locale('sl'),
          textScale: 1.6);
      await t.pumpAndSettle();
      expect(find.text('draft'), findsOneWidget);
    }
    expect(find.text('Domov'), findsOneWidget);
    await t.tap(find.byKey(const Key('family_handle')));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(KubusFamilyHeader), findsNothing);
    await t.longPress(find.byKey(const Key('island_home')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('island_open_map')));
    await t.pumpAndSettle();
    expect(find.byType(KubusIslandPanel), findsNothing);
    expect(find.text('draft'), findsOneWidget);
  });

  testWidgets('a standalone editor can refuse leaving for a tab', (t) async {
    await pumpWithIsland(t, const PopScope(canPop: false, child: page));
    await t.enterText(find.byType(TextField), 'draft');
    await t.tap(find.byKey(const Key('island_map')));
    await t.pumpAndSettle();
    expect(find.text('draft'), findsOneWidget);
  });

  for (final panel in [false, true]) {
    testWidgets(
        'preserve draft and selection through column changes, panel=$panel',
        (t) async {
      const editor = KubusPage(
          title: 'Edit',
          place: KubusPlace.home,
          side: [TextField(key: Key('side'))],
          slivers: [SliverToBoxAdapter(child: TextField(key: Key('body')))]);
      final side = ValueNotifier<double>(0);
      addTearDown(side.dispose);
      await pumpWithIsland(
          t,
          panel
              ? KubusIslandScope(
                  uprightInset: 125,
                  openPlaces: () {},
                  child: ValueListenableBuilder<double>(
                      valueListenable: side,
                      builder: (_, width, child) => Padding(
                          padding: EdgeInsets.only(right: width), child: child),
                      child: editor))
              : editor,
          size: const Size(1025, 800));
      for (final name in ['body', 'side']) {
        await t.enterText(find.byKey(Key(name)), name);
      }
      for (final width in [1023.0, 850.0, 1025.0]) {
        if (panel) {
          side.value = 1025 - width;
        } else {
          t.view.physicalSize = Size(width, 800);
        }
        await t.pumpAndSettle();
        for (final name in ['body', 'side']) {
          final input = t.widget<EditableText>(find.descendant(
              of: find.byKey(Key(name)), matching: find.byType(EditableText)));
          expect(input.controller.text, name);
          expect(input.controller.selection.baseOffset, name.length);
        }
      }
    });
  }

  testWidgets('title stacks the requested hit target intact', (t) async {
    var taps = 0;
    for (final title in ['Community', 'Nastavitve', 'Skupnost']) {
      await pumpWithIsland(
          t,
          Scaffold(
              body: KubusSquareTitle(
                  title: title,
                  gutter: 21,
                  beside: GestureDetector(
                      onTap: () => taps++,
                      behavior: HitTestBehavior.opaque,
                      child: const SizedBox(
                          width: 90, height: 44, key: Key('data'))))),
          size: const Size(320, 640));
      final data = find.byKey(const Key('data'));
      expect(t.getSize(data), const Size(90, 44));
      await t.tap(data);
    }
    expect(taps, 3);
  });

  testWidgets('only sentinel keeps repainting after a member change',
      (t) async {
    for (final member in [
      KubusFamilyMember.sentinel,
      KubusFamilyMember.art,
      KubusFamilyMember.sentinel
    ]) {
      await pumpWithIsland(t, Center(child: KubusFamilyWord(member, cell: 4)));
      final paint = t.widget<CustomPaint>(find.descendant(
          of: find.byType(KubusFamilyWord),
          matching: find.byType(CustomPaint)));
      var changes = 0;
      void changed() => changes++;
      paint.painter!.addListener(changed);
      await t.pump(const Duration(seconds: 3));
      paint.painter!.removeListener(changed);
      expect(changes,
          member == KubusFamilyMember.art ? equals(0) : greaterThan(0));
    }
  });

  for (final dark in [false, true]) {
    testWidgets('actual unread fill and adjacent ring, dark=$dark', (t) async {
      await pumpWithIsland(t, page,
          messages: 2, brightness: dark ? Brightness.dark : Brightness.light);
      final dot = find.byType(KubusUnreadSquare);
      final box = t.widget<DecoratedBox>(
          find.descendant(of: dot, matching: find.byType(DecoratedBox)));
      final decoration = box.decoration as BoxDecoration;
      final edge = (decoration.border! as Border).left;
      expect(t.getSize(dot), const Size.square(12));
      expect(edge.width, 2);
      expect(decoration.color!.toARGB32(), 0xff1f5fd0);
      final l = [
        decoration.color!.computeLuminance(),
        edge.color.computeLuminance()
      ]..sort();
      expect((l.last + .05) / (l.first + .05), greaterThanOrEqualTo(3));
    });
  }
  testWidgets('rail Tab stays within system padding and counts the IME once',
      (t) async {
    await pumpWithIsland(
        t,
        Stack(children: [
          Positioned(
              left: 21,
              top: 0,
              bottom: 0,
              width: 56,
              child: KubusUprightIslands(
                  selected: {KubusPlace.home},
                  onPressed: (_) {},
                  onOpen: () {}))
        ]),
        size: const Size(920, 340),
        insets: const EdgeInsets.only(top: 44, bottom: 34));
    for (final ime in [0.0, 90.0]) {
      t.view.viewInsets = FakeViewPadding(bottom: ime);
      await t.pumpAndSettle();
      final rail = find.descendant(
          of: find.byType(KubusUprightIslands),
          matching: find.byType(SingleChildScrollView));
      final end = ime == 0 ? 306.0 : 250.0;
      for (var i = 0; i < 6; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
        final rect = FocusManager.instance.primaryFocus!.rect;
        expect(rect.top, greaterThanOrEqualTo(44));
        expect(rect.bottom, lessThanOrEqualTo(end));
      }
      expect(t.getBottomLeft(rail).dy, end);
    }
  });

  testWidgets('Tab and reverse Tab reveal family links after wrap and resize',
      (t) async {
    await pumpWithIsland(t, const KubusFamilyPull(child: Scaffold()),
        size: const Size(320, 250), textScale: 2);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    for (final reverse in [false, true]) {
      if (reverse) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      for (var i = 0; i < 12; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
        final prior = FocusManager.instance.primaryFocus;
        t.view.physicalSize = Size(i == 5 ? 740 : 320, i.isEven ? 280 : 250);
        await t.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, same(prior));
        final focus = FocusManager.instance.primaryFocus!.rect;
        final view = t.getRect(find.byType(SingleChildScrollView));
        expect(focus.top, greaterThanOrEqualTo(view.top - .1));
        if (focus.width != 89) {
          expect(focus.bottom, lessThanOrEqualTo(view.bottom + .1));
        } else {
          expect(focus.bottom, lessThanOrEqualTo(t.view.physicalSize.height));
        }
      }
      if (reverse) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(KubusFamilyHeader), findsNothing);
  });
  testWidgets('focused row and family share a short viewport during IME close',
      (t) async {
    await pumpWithIsland(
        t,
        Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () =>
                        showKubusIslandPanel(c, {KubusPlace.profile}),
                    child: const Text('open')))),
        size: const Size(320, 250),
        textScale: 2);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final link = find.byKey(const Key('family_app'));
    await t.ensureVisible(link);
    await t.pumpAndSettle();
    expect(link.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    for (final width in [320.0, 1025.0, 1023.0, 390.0]) {
      t.view.physicalSize = Size(width, 600);
      t.view.viewInsets = const FakeViewPadding(bottom: 350);
      await t.pumpAndSettle();
      final family = t.getRect(find.byKey(const Key('family_app')));
      final focus = FocusManager.instance.primaryFocus!.rect;
      final viewport = find.descendant(
          of: find.byType(KubusIslandPanel),
          matching: find.byType(SingleChildScrollView));
      expect(
          find.descendant(
              of: viewport, matching: find.byKey(const Key('family_app'))),
          findsOneWidget);
      expect(focus.bottom, lessThanOrEqualTo(t.getBottomLeft(viewport).dy));
      expect(focus.top, greaterThanOrEqualTo(21));
      expect(focus.bottom, lessThanOrEqualTo(family.top));
      expect(
          t
              .getRect(find.byKey(const Key('island_open_profile')))
              .contains(focus.center),
          isTrue);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(KubusIslandPanel), findsNothing);
  });
  testWidgets(
      'open releases input and keeps a whole focused row during IME close',
      (t) async {
    await pumpWithIsland(
        t,
        const Scaffold(
            body: TextField(),
            bottomNavigationBar: KubusPhoneIsland(current: KubusPlace.profile)),
        size: const Size(320, 480),
        textScale: 2,
        insets: const EdgeInsets.only(top: 24, bottom: 24));
    await t.showKeyboard(find.byType(TextField));
    await t.longPress(find.byKey(const Key('island_profile')));
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isFalse);
    for (final b in [330.0, 300.0, 230.0, 0.0]) {
      t.view.viewInsets = FakeViewPadding(bottom: b);
      await t.pumpAndSettle();
      final list = find.descendant(
          of: find.byType(KubusIslandPanel),
          matching: find.byType(SingleChildScrollView));
      final rect = t.getRect(list);
      final focus = FocusManager.instance.primaryFocus!.rect;
      expect(rect.height, greaterThanOrEqualTo(44));
      expect(focus.intersect(rect).height, closeTo(focus.height, .1));
      expect(rect.bottom, lessThanOrEqualTo(480 - b));
      expect(t.takeException(), isNull);
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets(
      'short island shows half a row and keeps family pinned during scroll',
      (t) async {
    await pumpWithIsland(t, page, size: const Size(320, 480), messages: 2);
    await t.longPress(find.byKey(const Key('island_map')));
    await t.pumpAndSettle();
    final list = find.descendant(
        of: find.byType(KubusIslandPanel),
        matching: find.byType(SingleChildScrollView));
    final edge = t.getBottomLeft(list).dy;
    final rows = KubusPlace.values
        .map((p) => find.byKey(Key('island_open_${p.name}')))
        .where((f) => f.evaluate().isNotEmpty);
    expect(rows.any((f) => (t.getCenter(f).dy - edge).abs() < 1), isTrue);
    final app = find.byKey(const Key('family_app'));
    final pos = t.getCenter(app);
    expect(pos.dy, lessThan(459));
    await t.drag(list, const Offset(0, -600));
    await t.pumpAndSettle();
    expect(t.getCenter(app), pos);
    expect(t.getBottomLeft(rows.last).dy, lessThanOrEqualTo(edge + 1));
  });

  testWidgets('open island reflows in place and preserves its selection',
      (t) async {
    await pumpWithIsland(t, page);
    await t.longPress(find.byKey(const Key('island_map')));
    await t.pumpAndSettle();
    for (final width in [1025.0, 1023.0, 320.0]) {
      await pumpWithIsland(t, page,
          size: Size(width, 700),
          locale: const Locale('sl'),
          brightness: Brightness.dark,
          textScale: 1.6);
      await t.pumpAndSettle();
      final route = ModalRoute.of(t.element(find.byType(KubusIslandPanel)))!;
      expect(route.barrierLabel, 'Zapri');
      expect(route.barrierColor, KubusFamilyColors.dark.ground.withAlpha(166));
      expect(find.text('Domov'), findsWidgets);
      final selected = find.byKey(const Key('island_open_home'));
      expect(
          t
              .getRect(selected)
              .contains(FocusManager.instance.primaryFocus!.rect.center),
          isTrue);
      expect(t.getBottomLeft(selected).dy,
          lessThan(t.getTopLeft(find.byKey(const Key('family_app'))).dy));
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(KubusIslandPanel), findsNothing);
  });

  testWidgets(
      'family header updates its language, layout and keyboard clearance',
      (t) async {
    await pumpWithIsland(t, page);
    await t.tap(find.byKey(const Key('family_handle')));
    await t.pumpAndSettle();
    for (final width in [1025.0, 1023.0, 320.0]) {
      await pumpWithIsland(t, page,
          size: Size(width, 700),
          locale: const Locale('sl'),
          brightness: Brightness.dark,
          textScale: 2);
      t.view.viewInsets = const FakeViewPadding(bottom: 350);
      await t.pumpAndSettle();
      final route = ModalRoute.of(t.element(find.byType(KubusFamilyHeader)))!;
      expect(route.barrierLabel, 'Zapri');
      expect(route.barrierColor, KubusFamilyColors.dark.ground.withAlpha(166));
      expect(find.text('zaženi svoje vozlišče'), findsOneWidget);
      expect(t.getBottomLeft(find.byType(KubusFamilyHeader)).dy,
          lessThanOrEqualTo(350));
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(KubusFamilyHeader), findsNothing);
  });
}
