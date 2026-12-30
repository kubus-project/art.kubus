import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_empty_state.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/community/community_post_caption.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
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
