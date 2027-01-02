import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/community/community_post_caption.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_panels.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../support/qa_font_loader.dart';

/// Visual repairs V1 (29 December 2026), each measured where it was seen.
Future<void> _pump(WidgetTester tester, Widget child,
    {Size size = const Size(1280, 720)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final themes = ThemeProvider();
  addTearDown(themes.dispose);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: themes.lightTheme,
    home: Scaffold(
        body: SingleChildScrollView(
            child: Align(alignment: Alignment.topLeft, child: child))),
  ));
  await tester.pump();
  await tester.pump();
}

HomeEntry _entry(String title, {String? detail}) =>
    HomeEntry(title, () {}, id: title, detail: detail);

void main() {
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    await initializeDateFormatting();
  });

  for (final (title, falls, highest) in const [
    // The highest square is the small "r", the capital "F" or "D".
    ('Near', false, 'r'),
    ('Follow', false, 'w'),
    ('Events', true, 'E'),
  ]) {
    testWidgets('a chapter\'s words never stand above "$title."',
        (tester) async {
      await _pump(
          tester,
          HomeChapter(title, const Text('the words', key: Key('words')),
              falls: falls));
      final word = tester
          .renderObject<RenderKubusSquareTitle>(find.byType(KubusSquareTitle));
      final top = tester.getTopLeft(find.byType(KubusSquareTitle)).dy +
          word.wordTop +
          word.ramp!.letterTop(highest);
      expect(tester.getTopLeft(find.byKey(const Key('words'))).dy,
          greaterThanOrEqualTo(top - .5));
    });
  }

  testWidgets('a handle in three columns is one line', (tester) async {
    await _pump(
        tester,
        SizedBox(
            width: 318,
            child: HomeGallery('Artists', [
              _entry('One', detail: '@kubus_public_art'),
              _entry('Two', detail: '@b'),
              _entry('Three', detail: '@c'),
            ])),
        size: const Size(360, 669));
    final handle = tester.getSize(find.text('@kubus_public_art')).height;
    expect(handle, tester.getSize(find.text('@b')).height);
  });

  testWidgets('the right-hand words of rows share one edge', (tester) async {
    await _pump(
        tester,
        SizedBox(
            width: 318,
            child: Column(children: [
              HomeRow(_entry('Ko-fi', detail: 'Coffee-sized support'),
                  arrow: true),
              HomeRow(_entry('PayPal', detail: 'Donate via PayPal'),
                  arrow: true),
            ])),
        size: const Size(360, 669));
    final wrapped = tester.widget<Text>(find.text('Coffee-sized support'));
    expect(wrapped.textAlign, TextAlign.end);
    expect(tester.getRect(find.text('Coffee-sized support')).right,
        tester.getRect(find.text('Donate via PayPal')).right);
    // Beside a short title the note has room for one line.
    expect(tester.getSize(find.text('Coffee-sized support')).height,
        tester.getSize(find.text('Donate via PayPal')).height);
  });

  testWidgets('beside a long title the note keeps to its share of the row',
      (tester) async {
    const title = 'An evening of drawing by the river with everybody';
    await _pump(
        tester,
        SizedBox(
            width: 318,
            child: HomeRow(_entry(title, detail: 'Coffee-sized support'),
                arrow: true)),
        size: const Size(360, 669));
    final note = tester.getRect(find.text('Coffee-sized support'));
    expect(note.width, lessThanOrEqualTo(318 * .38));
    expect(tester.getRect(find.text(title)).right,
        lessThanOrEqualTo(note.left - 13));
  });

  testWidgets('lists side by side start on one line, with "All" or without',
      (tester) async {
    await _pump(
        tester,
        SizedBox(
            width: 900,
            child: HomeGrid(count: 2, minimum: 340, [
              HomeGallery('Artists', [_entry('a')], compact: true),
              HomeGallery('Institutions', [_entry('b')],
                  compact: true, more: () {}),
            ])));
    expect(tester.getCenter(find.text('Artists')).dy,
        tester.getCenter(find.text('Institutions')).dy);
    expect(tester.getTopLeft(find.text('a')).dy,
        tester.getTopLeft(find.text('b')).dy);
  });

  testWidgets('the first cube\'s long name keeps to the page edge',
      (tester) async {
    await _pump(
        tester,
        Padding(
            padding: const EdgeInsets.only(left: 21),
            child: KubusCube(
                item: KubusCubeItem.person(
                    label: 'Ana Umetnica',
                    onPressed: () {},
                    keepsStartEdge: true),
                width: 78)),
        size: const Size(390, 844));
    expect(tester.getRect(find.text('Ana Umetnica')).left,
        greaterThanOrEqualTo(21));
  });

  testWidgets('"more" after a cut post is underlined (R64)', (tester) async {
    await _pump(
        tester,
        SizedBox(
            width: 200,
            child: CommunityPostCaption(
                text: 'word ' * 200, style: const TextStyle(fontSize: 15))));
    final l =
        AppLocalizations.of(tester.element(find.byType(CommunityPostCaption)))!;
    expect(
        tester
            .widget<Text>(find.text(l.communityPostShowMore))
            .style!
            .decoration,
        TextDecoration.underline);
  });

  test('after "do" a written-out Slovene month is genitive', () {
    expect(KubusDateFormat.dayMonth(DateTime(2027, 1, 26), locale: 'sl'),
        '26. januarja');
    expect(KubusDateFormat.dayMonth(DateTime(2027, 3, 3), locale: 'sl'),
        '3. marca');
  });

  for (final width in const [1100.0, 1280.0]) {
    testWidgets('$width: the empty page is side by side and on screen',
        (tester) async {
      await _pump(
          tester,
          SizedBox(
              width: width - 449,
              child: KubusEmptyState(
                  message: 'Nothing here yet.',
                  actionLabel: 'Open the map',
                  onAction: () {})),
          size: Size(width, 720));
      final cube =
          tester.getRect(find.byKey(const ValueKey('kubus-empty-open-cube')));
      final words = tester.getRect(find.text('Nothing here yet.'));
      final action = tester.getRect(find.byType(HomeLink));
      expect(words.left, greaterThan(cube.center.dx));
      expect(action.width, moreOrLessEquals(KubusEmptyState.actionWidth));
      expect(action.bottom, lessThanOrEqualTo(720));
    });
  }

  testWidgets('four figures stand in one row or two and two', (tester) async {
    for (final width in [240.0, 318.0, 340.0, 400.0, 900.0]) {
      await _pump(
          tester,
          SizedBox(
              width: width,
              child: const HomeNumbers([
                HomeNumber('1', 'works'),
                HomeNumber('2', 'visits'),
                HomeNumber('3', 'saved'),
                HomeNumber('4', 'badges'),
              ])),
          size: Size(width + 42, 720));
      final rows = <double, int>{};
      for (final value in ['1', '2', '3', '4']) {
        final top = tester.getTopLeft(find.text(value)).dy;
        rows[top] = (rows[top] ?? 0) + 1;
      }
      expect(rows.values.toSet(), hasLength(1), reason: '$width: $rows');
    }
  });

  testWidgets('the two boxes about the network are one height', (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final (width, scale) in [
        (900.0, 1.0),
        (700.0, 1.0),
        (1340.0, 2.0)
      ]) {
        await _pump(
            tester,
            Builder(
              builder: (context) => Localizations.override(
                  context: context,
                  locale: locale,
                  child: MediaQuery(
                    data: MediaQueryData(
                        size: Size(width, 720),
                        textScaler: TextScaler.linear(scale)),
                    child: SizedBox(
                        width: width,
                        child: HomeInfrastructure(
                            node: () {}, editions: () {}, governance: () {})),
                  )),
            ),
            size: Size(width, 720));
        final node = tester.getRect(find
            .ancestor(
                of: find.byWidgetPredicate(
                    (w) => w is KubusIcon && w.glyph == KubusGlyph.node),
                matching: find.byType(Container))
            .first);
        final labs = tester.getRect(find
            .descendant(
                of: find.byType(HomeInfrastructure),
                matching: find.byType(DecoratedBox))
            .last);
        expect(node.top, closeTo(labs.top, .5));
        expect(node.bottom, closeTo(labs.bottom, .5));
        expect(labs.left - node.right, closeTo(21, .5));
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('from a tablet on the open cube starts where the words start',
      (tester) async {
    for (final (width, starts) in [(834.0, true), (390.0, false)]) {
      await _pump(
          tester,
          KubusEmptyState(
              message: 'Nothing here yet.',
              actionLabel: 'Open the map',
              onAction: () {}),
          size: Size(width, 1112));
      await tester.pump();
      final cube =
          tester.getRect(find.byKey(const ValueKey('kubus-empty-open-cube')));
      // The cube's ink is narrower than the square it is drawn in.
      final ink = cube.center.dx - cube.width * 1.7320508 / 2.12 / 2;
      final words = tester.getRect(find.text('Nothing here yet.')).left;
      if (starts) {
        expect(ink, closeTo(words, .5));
      } else {
        expect(cube.center.dx, closeTo(width / 2, .5));
      }
    }
  });

  testWidgets('a tablet keeps the button compact', (tester) async {
    await _pump(
        tester,
        KubusEmptyState(
            message: 'Nothing here yet.',
            actionLabel: 'Open the map',
            onAction: () {}),
        size: const Size(834, 1112));
    expect(tester.getSize(find.byType(HomeLink)).width,
        moreOrLessEquals(KubusEmptyState.actionWidth));
  });

  testWidgets('with no room for the cube the cat is not named', (tester) async {
    await _pump(
        tester,
        Padding(
            padding: const EdgeInsets.only(top: 500),
            child: KubusEmptyState(
                message: 'Nothing saved. Kiwi waits.',
                messageWithoutCube: 'Nothing saved.',
                actionLabel: 'Open the map',
                onAction: () {})),
        size: const Size(360, 669));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.text('Nothing saved.'), findsOneWidget);
    expect(find.text('Nothing saved. Kiwi waits.'), findsNothing);
  });
}
