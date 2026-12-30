import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/profile/profile_desktop_board.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:art_kubus/widgets/profile/profile_opening_geometry.dart';
import 'package:art_kubus/widgets/profile/profile_posts_preview_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

const _postsProbe = ValueKey<String>('posts-probe');
const _worksProbe = ValueKey<String>('works-probe');
const _listsProbe = ValueKey<String>('lists-probe');
const _badgesProbe = ValueKey<String>('badges-probe');
const _accountProbe = ValueKey<String>('account-probe');

Widget _probe(Key key) => SizedBox(key: key, height: 40);

Future<void> _pumpBoard(
  WidgetTester tester, {
  required double width,
  required bool hasWorks,
  Widget? works,
  Widget? posts,
  Widget? lists,
  Widget? badges,
  Widget? account,
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: width,
            child: ProfileDesktopBoard(
              overhang: 0,
              hasWorks: hasWorks,
              works: works,
              posts: posts,
              lists: lists,
              badges: badges,
              account: account,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void _expectSlot(
  WidgetTester tester,
  Key key, {
  required double left,
  required double width,
}) {
  final rect = tester.getRect(find.byKey(key));
  expect(rect.left, closeTo(left, 0.1));
  expect(rect.width, closeTo(width, 0.1));
}

void _expectPostsSlot(
  WidgetTester tester, {
  required double left,
  required double width,
}) {
  final posts = find.byType(ProfilePostsReach);
  expect(posts, findsOneWidget);
  final slot = find.descendant(
    of: posts,
    matching: find.byType(OverflowBox),
  );
  expect(slot, findsOneWidget);
  final rect = tester.getRect(slot);
  expect(rect.left, closeTo(left, 0.1));
  expect(rect.width, closeTo(width, 0.1));
}

void _expectPostsWordLeft(WidgetTester tester, double left) {
  final word = find.byType(ProfileSlantedWord);
  expect(word, findsOneWidget);
  final wordBox = find.descendant(
    of: word,
    matching: find.byType(SizedBox),
  );
  expect(tester.getRect(wordBox.first).left, closeTo(left, 0.1));
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  const widths = <double>[1024, 1280, 1440];

  for (final width in widths) {
    testWidgets(
      'works layout keeps the reading and right columns at ${width.toInt()}',
      (tester) async {
        final geometry = ProfileOpeningGeometry.desktop(width: width);
        final postWidth = geometry.coverWidth - geometry.contentLeft;
        final sideWidth = width - 40 - geometry.personLeft;
        await _pumpBoard(
          tester,
          width: width,
          hasWorks: true,
          works: _probe(_worksProbe),
          posts: _probe(_postsProbe),
          lists: _probe(_listsProbe),
        );

        expect(find.byKey(_worksProbe), findsOneWidget);
        _expectPostsSlot(tester, left: geometry.contentLeft, width: postWidth);
        _expectSlot(tester, _listsProbe,
            left: geometry.personLeft, width: sideWidth);
      },
    );

    testWidgets(
      'posts and public lists use the two lower columns at ${width.toInt()}',
      (tester) async {
        final geometry = ProfileOpeningGeometry.desktop(width: width);
        final postWidth = geometry.coverWidth - geometry.contentLeft;
        final sideWidth = width - 40 - geometry.personLeft;
        await _pumpBoard(
          tester,
          width: width,
          hasWorks: false,
          posts: _probe(_postsProbe),
          lists: _probe(_listsProbe),
          badges: _probe(_badgesProbe),
          account: _probe(_accountProbe),
        );

        _expectPostsWordLeft(tester, geometry.plateLeft);
        _expectPostsSlot(tester, left: geometry.contentLeft, width: postWidth);
        _expectSlot(tester, _listsProbe,
            left: geometry.personLeft, width: sideWidth);
        _expectSlot(tester, _badgesProbe,
            left: geometry.contentLeft, width: postWidth);
        _expectSlot(tester, _accountProbe,
            left: geometry.personLeft, width: sideWidth);
      },
    );

    testWidgets(
      'without lists badges sit beside posts and account rows below at ${width.toInt()}',
      (tester) async {
        final geometry = ProfileOpeningGeometry.desktop(width: width);
        final postWidth = geometry.coverWidth - geometry.contentLeft;
        final sideWidth = width - 40 - geometry.personLeft;
        await _pumpBoard(
          tester,
          width: width,
          hasWorks: false,
          posts: _probe(_postsProbe),
          badges: _probe(_badgesProbe),
          account: _probe(_accountProbe),
        );

        expect(find.byType(ProfileSlantedWord), findsOneWidget);
        _expectPostsSlot(tester, left: geometry.contentLeft, width: postWidth);
        _expectSlot(tester, _badgesProbe,
            left: geometry.personLeft, width: sideWidth);
        _expectSlot(tester, _accountProbe,
            left: geometry.contentLeft, width: postWidth);
        expect(
          tester.getTopLeft(find.byKey(_accountProbe)).dy,
          greaterThan(tester.getBottomLeft(find.byKey(_postsProbe)).dy),
        );
      },
    );

    testWidgets(
      'without posts lists start in the reading column and have no Posts word at ${width.toInt()}',
      (tester) async {
        final geometry = ProfileOpeningGeometry.desktop(width: width);
        final sideWidth = width - 40 - geometry.personLeft;
        await _pumpBoard(
          tester,
          width: width,
          hasWorks: false,
          lists: _probe(_listsProbe),
        );

        expect(find.byType(ProfileSlantedWord), findsNothing);
        _expectSlot(tester, _listsProbe,
            left: geometry.contentLeft, width: sideWidth);
      },
    );

    testWidgets(
      'without posts or lists owner sections begin in the reading column at ${width.toInt()}',
      (tester) async {
        final geometry = ProfileOpeningGeometry.desktop(width: width);
        final postWidth = geometry.coverWidth - geometry.contentLeft;
        await _pumpBoard(
          tester,
          width: width,
          hasWorks: false,
          badges: _probe(_badgesProbe),
          account: _probe(_accountProbe),
        );

        expect(find.byType(ProfileSlantedWord), findsNothing);
        _expectSlot(tester, _badgesProbe,
            left: geometry.contentLeft, width: postWidth);
        _expectSlot(tester, _accountProbe,
            left: geometry.contentLeft, width: postWidth);
        expect(
          tester.getTopLeft(find.byKey(_accountProbe)).dy,
          greaterThan(tester.getBottomLeft(find.byKey(_badgesProbe)).dy),
        );
      },
    );
  }

  testWidgets('the two headings of the last row stand on one line',
      (tester) async {
    await _pumpBoard(
      tester,
      width: 1440,
      hasWorks: true,
      works: _probe(_worksProbe),
      posts: _probe(_postsProbe),
      lists: _probe(_listsProbe),
      // "View all" makes this heading's line as tall as a button.
      badges: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Text('Badges'), SizedBox(height: 48)]),
          SizedBox(height: 120),
        ],
      ),
      account: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text('Account'), SizedBox(height: 40)],
      ),
    );
    expect(tester.getTopLeft(find.text('Account')).dy,
        closeTo(tester.getTopLeft(find.text('Badges')).dy, .1));
    expect(tester.getTopLeft(find.text('Account')).dx,
        greaterThan(tester.getTopRight(find.text('Badges')).dx));
  });
}
