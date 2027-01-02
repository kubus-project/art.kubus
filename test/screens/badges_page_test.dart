import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/achievements.dart' as backend;
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/task_provider.dart';
import 'package:art_kubus/screens/web3/achievements/achievements_page.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/achievement/badge_board.dart';
import 'package:art_kubus/widgets/achievement/badge_cell.dart';
import 'package:art_kubus/widgets/achievement/badge_copy.dart';
import 'package:art_kubus/widgets/achievement/badge_detail.dart';
import 'package:art_kubus/widgets/achievement/badge_drawing.dart';
import 'package:art_kubus/widgets/profile/profile_achievements_preview_section.dart';
import 'package:art_kubus/widgets/achievement/badge_unlock.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/badge_fixtures.dart';
import '../support/qa_font_loader.dart';

class _SignedIn extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

Future<void> _pump(
  WidgetTester tester,
  BadgeTasks tasks, {
  ProfileProvider? profile,
  Locale locale = const Locale('en'),
  bool reduced = false,
  Size size = const Size(390, 844),
  double scale = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>(create: (_) => tasks),
        // The phone island reads both.
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => profile ?? _SignedIn(),
        ),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => CollabProvider()),
      ],
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: const AchievementsPage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

BadgeTasks _drawn({List<String> also = const [], bool coming = true}) =>
    BadgeTasks(
      definitions: [...badgeDefinitions, if (coming) ...comingDefinitions],
      progress: drawnProgress(also: also),
    );

Finder _cell(String code) => find.byKey(Key('badge_$code'));

/// The cell wherever it stands, to scroll to.
Element _cellAnywhere(WidgetTester tester, String code) =>
    tester.element(find.byKey(Key('badge_$code'), skipOffstage: false));

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

String _newest(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const Key('badges_newest')))
    .textSpan!
    .toPlainText();

/// No line of any text ends inside a word, and none is cut.
void _noBrokenWord(WidgetTester tester) {
  for (final paragraph
      in tester.allRenderObjects.whereType<RenderParagraph>()) {
    final words = paragraph.text.toPlainText(includeSemanticsLabels: false);
    expect(paragraph.didExceedMaxLines, isFalse, reason: words);
    for (final match in RegExp(r'[^\s]+').allMatches(words)) {
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: match.start, extentOffset: match.end),
      );
      expect(
        boxes.map((b) => b.top.round()).toSet().length,
        lessThanOrEqualTo(1),
        reason: '"${match[0]}" breaks in "$words"',
      );
    }
  }
}

void main() {
  installEmptySecureStorage();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() {
    AccountIdentity.setAccountKey('');
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('the head and the series say what the account holds',
      (tester) async {
    final tasks = _drawn();
    await _pump(tester, tasks, size: const Size(390, 3200));

    expect(_text(tester, 'badges_earned'), '10');
    expect(_text(tester, 'badges_total'), 'of 20');
    expect(_newest(tester), 'Newest: Scout 18\u00a0Dec');
    expect(find.text('Found'), findsOneWidget);
    expect(find.text('4 of 6'), findsOneWidget);
    expect(find.text('Put on the map'), findsOneWidget);
    expect(find.text('2 of 4'), findsOneWidget);
    expect(find.text('Seen in AR'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('Together'), findsOneWidget);
    expect(find.text('3 of 7'), findsOneWidget);
    expect(find.text('Been there'), findsNothing);
    expect(tasks.refreshes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the badges the server does not send yet are not shown',
      (tester) async {
    await _pump(tester, _drawn(coming: false), size: const Size(390, 3200));
    expect(_cell('good_eye'), findsNothing);
    expect(_cell('art_museum'), findsNothing);
    expect(_text(tester, 'badges_total'), 'of 18');
  });

  testWidgets('one spoken node for each badge: name, state and rarity',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _drawn(), size: const Size(390, 3200));
    for (final label in [
      'First find. Earned 3 November 2026. Common.',
      'A room of finds. Not earned yet, 62 of 100. Exceptional.',
      'Your own museum. Not earned yet, 62 of 1,000. Legendary.',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    final node = tester.getSemantics(_cell('first_discovery'));
    expect(node.label, 'First find. Earned 3 November 2026. Common.');
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.childrenCount, 0);
    semantics.dispose();
  });

  testWidgets('the drawings of a row stand on one baseline', (tester) async {
    await _pump(tester, _drawn(), size: const Size(390, 3200));
    Rect drawing(String code) => tester.getRect(
        find.descendant(of: _cell(code), matching: find.byType(BadgeDrawing)));
    final row = ['art_master', 'art_legend', 'art_museum'];
    expect(row.map((c) => drawing(c).bottom.round()).toSet(), hasLength(1));
    expect(
      row.map((c) => tester.getTopLeft(_cell(c)).dy.round()).toSet(),
      hasLength(1),
    );
    // Three in a row on the phone.
    expect(tester.getTopLeft(_cell('first_discovery')).dy,
        tester.getTopLeft(_cell('art_explorer')).dy);
    expect(tester.getTopLeft(_cell('art_master')).dy,
        greaterThan(tester.getTopLeft(_cell('art_explorer')).dy));
  });

  for (final width in const [768.0, 834.0]) {
    testWidgets('a tablet ($width): four in one row on the head\'s edges',
        (tester) async {
      await _pump(tester, _drawn(), size: Size(width, 3200));
      final series =
          tester.getRect(find.byKey(const Key('badge_series_discovery')));
      final earned = tester.getRect(find.byKey(const Key('badges_earned')));
      expect(series.left, closeTo(40, .5));
      expect(series.right, closeTo(width - 40, .5));
      expect(earned.right, lessThan(width));
      final cells = find.descendant(
        of: find.byKey(const Key('badge_series_discovery')),
        matching: find.byWidgetPredicate((w) => w is BadgeCell),
      );
      final tops = [
        for (var i = 0; i < cells.evaluate().length; i++)
          tester.getTopLeft(cells.at(i)).dy,
      ];
      expect(tops.length, greaterThanOrEqualTo(4));
      expect(tops.where((top) => top == tops.first), hasLength(4));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('nothing earned: the first badge of Found and what to do',
      (tester) async {
    await _pump(
      tester,
      BadgeTasks(definitions: badgeDefinitions, progress: const []),
    );
    expect(_text(tester, 'badges_earned'), '0');
    expect(find.text('Find your first work of art.'), findsOneWidget);
    final lead = tester.widget<BadgeDrawing>(find.descendant(
        of: find.byKey(const Key('badges_lead')),
        matching: find.byType(BadgeDrawing)));
    expect(lead.code, 'first_discovery');
    expect(lead.earned, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('everything earned', (tester) async {
    final all = [
      ...badgeDefinitions,
      ...comingDefinitions,
      ...eventDefinitions,
    ];
    await _pump(
      tester,
      BadgeTasks(definitions: all, progress: allEarned(all)),
      size: const Size(390, 4200),
    );
    expect(_text(tester, 'badges_earned'), '23');
    expect(_text(tester, 'badges_total'), 'of 23');
    expect(find.text('Been there'), findsOneWidget);
    for (final drawing
        in tester.widgetList<BadgeDrawing>(find.byType(BadgeDrawing))) {
      expect(drawing.earned, isTrue, reason: drawing.code);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a badge and a series the app does not know', (tester) async {
    await _pump(
      tester,
      BadgeTasks(definitions: [
        ...badgeDefinitions,
        badgeDefinition('night_owl', 'night_walks', 'rare', 3,
            title: 'Night owl'),
      ], progress: const []),
      size: const Size(390, 4200),
    );
    expect(find.text('Night walks'), findsOneWidget);
    expect(find.text('Night owl'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Night walks')).dy,
      greaterThan(tester.getTopLeft(find.text('Together')).dy),
    );
  });

  testWidgets('a failed read says so and offers Retry, never a zero',
      (tester) async {
    final tasks = BadgeTasks(status: AchievementHydrationStatus.failed);
    await _pump(tester, tasks);

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.byKey(const Key('badges_earned')), findsNothing);
    expect(find.textContaining('of 0'), findsNothing);
    expect(find.byType(BadgeDrawing), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(tasks.refreshes, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading draws no badge and no number', (tester) async {
    await _pump(tester, BadgeTasks(status: AchievementHydrationStatus.loading));
    expect(find.byType(BadgeDrawing), findsNothing);
    expect(find.byKey(const Key('badges_earned')), findsNothing);
    expect(find.text('This did not load.'), findsNothing);
  });

  testWidgets('signed out: what badges are, and Sign in', (tester) async {
    await _pump(
      tester,
      BadgeTasks(status: AchievementHydrationStatus.failed),
      profile: ProfileProvider(),
    );
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
    expect(find.byKey(const Key('badges_earned')), findsNothing);
  });

  testWidgets('a tap on the phone opens the badge, then the next one',
      (tester) async {
    await _pump(tester, _drawn(), size: const Size(390, 3200));
    await tester.tap(_cell('art_master'));
    await tester.pumpAndSettle();

    expect(find.byType(BadgeDetailPage), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(BadgeDetailPage),
            matching: find.byType(KubusPhoneIsland)),
        findsOneWidget);
    expect(find.text('You have found 50 works of art.'), findsOneWidget);
    expect(find.text('5 November 2026'), findsOneWidget);
    expect(
        find.textContaining('stands on three steps of five'), findsOneWidget);
    expect(find.text('Next in Found'), findsOneWidget);
    expect(find.text('A room of finds'), findsOneWidget);

    await tester.tap(find.byKey(const Key('badge_next')));
    await tester.pumpAndSettle();
    expect(find.text('Discover 100 artworks'), findsOneWidget);
    expect(find.text('62 of 100'), findsOneWidget);
    expect(find.textContaining('stands on four steps of five'), findsOneWidget);

    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    expect(find.byType(BadgeDetailPage), findsNothing);
  });

  testWidgets('on a tablet a badge stands on the reading edge of every page',
      (tester) async {
    await _pump(tester, _drawn(), size: const Size(800, 3200));
    await tester.tap(_cell('art_master'));
    await tester.pumpAndSettle();
    final badge = tester.getRect(find.byType(BadgeDetail));
    expect(badge.left, KubusGrid.forWidth(800).readingX);
    expect(
        badge.right, lessThanOrEqualTo(800 - KubusGrid.forWidth(800).gutter));
  });

  testWidgets('on the desktop the badge opens in the left column',
      (tester) async {
    await _pump(tester, _drawn(), size: const Size(1440, 900));
    // Seven places in a row, from x 500.
    expect(tester.getTopLeft(_cell('first_discovery')).dx,
        moreOrLessEquals(500, epsilon: 1));
    expect(tester.getTopLeft(_cell('art_museum')).dy,
        tester.getTopLeft(_cell('first_discovery')).dy);
    expect(find.byKey(const Key('badges_lead')), findsOneWidget);

    await tester.tap(_cell('art_explorer'));
    await tester.pumpAndSettle();
    expect(find.byType(BadgeDetail), findsOneWidget);
    expect(find.byKey(const Key('badges_lead')), findsNothing);
    expect(tester.getRect(find.byType(BadgeDetail)).right, lessThan(500));

    await tester.tap(find.byKey(const Key('badge_close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('badges_lead')), findsOneWidget);
  });

  testWidgets('no word is cut or broken at 320 with text at twice the size',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        _drawn(),
        locale: locale,
        size: const Size(320, 9000),
        scale: 2,
      );
      _noBrokenWord(tester);
      expect(tester.takeException(), isNull, reason: locale.languageCode);
      for (final code in const ['art_explorer', 'art_legend']) {
        await tester.tap(_cell(code));
        await tester.pumpAndSettle();
        _noBrokenWord(tester);
        expect(tester.takeException(), isNull, reason: '$locale $code');
        await tester.tap(find.byKey(const Key('page_back')));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('the word is set in squares at 390 in both languages',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(tester, _drawn(), locale: locale);
      final title = tester.allRenderObjects
          .whereType<RenderKubusSquareTitle>()
          .toSet()
          .single;
      expect(title.ramp, isNotNull, reason: locale.languageCode);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'a badge earned while the page is open is built once; with reduced '
      'motion it stands', (tester) async {
    for (final reduced in [false, true]) {
      AccountIdentity.setAccountKey('account-$reduced');
      await tester.pumpWidget(const SizedBox.shrink());
      final tasks = _drawn();
      await _pump(tester, tasks, reduced: reduced, size: const Size(390, 3200));
      expect(tester.hasRunningAnimations, isFalse);

      tasks.progress = drawnProgress(also: ['art_legend']);
      tasks.change();
      await tester.pump();
      expect(tester.hasRunningAnimations, !reduced, reason: '$reduced');
      // The arrival starts once the frame has put the badge in view; its clock
      // starts with the frame after.
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);

      tasks.change();
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse, reason: 'once');
      final store = await SharedPreferences.getInstance();
      expect(
        store.getStringList('${AchievementsPage.seenKey}.account-$reduced'),
        contains('art_legend'),
      );
    }
  });

  testWidgets('on a phone the number stays 13 px clear of the word',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      for (final brightness in Brightness.values) {
        for (final width in const [360.0, 390.0, 600.0]) {
          // A tall newest badge, and the small first cube of a new account.
          for (final tasks in [
            _drawn(),
            BadgeTasks(definitions: badgeDefinitions, progress: const []),
          ]) {
            await tester.pumpWidget(const SizedBox.shrink());
            await _pump(tester, tasks,
                locale: locale, brightness: brightness, size: Size(width, 844));
            final title = tester.allRenderObjects
                .whereType<RenderKubusSquareTitle>()
                .toSet()
                .single;
            final number =
                tester.getRect(find.byKey(const Key('badges_earned')));
            final ink = title.localToGlobal(Offset.zero).dy +
                title.wordTop +
                title.ramp!.bottomAt(0);
            expect(number.top - ink, greaterThanOrEqualTo(13 - 0.01),
                reason: '$locale ${brightness.name} $width '
                    '${tasks.progress.length}');
            expect(tester.takeException(), isNull);
          }
        }
      }
    }
  });

  testWidgets('only the badge pressed hops', (tester) async {
    await _pump(tester, _drawn(), size: const Size(1440, 900));
    double hop(String code) => (tester
            .widget<CustomPaint>(find.descendant(
                of: _cell(code),
                matching: find.byWidgetPredicate(
                    (w) => w is CustomPaint && w.painter is BadgePainter)))
            .painter! as BadgePainter)
        .hop;
    await tester.tap(_cell('art_explorer'));
    await tester.pumpAndSettle();
    await tester.tap(_cell('art_master'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(hop('art_master'), greaterThan(0));
    expect(hop('art_explorer'), 0);
    await tester.pumpAndSettle();
  });

  testWidgets('a badge below the fold arrives when it is scrolled to',
      (tester) async {
    for (final reduced in [false, true]) {
      AccountIdentity.setAccountKey('fold-$reduced');
      await tester.pumpWidget(const SizedBox.shrink());
      final tasks = _drawn();
      await _pump(tester, tasks, reduced: reduced);
      Future<List<String>> seen() async =>
          (await SharedPreferences.getInstance())
              .getStringList('${AchievementsPage.seenKey}.fold-$reduced')!;

      tasks.progress = drawnProgress(also: ['community_builder']);
      tasks.change();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse, reason: 'off screen');
      expect(await seen(), isNot(contains('community_builder')));

      await Scrollable.ensureVisible(_cellAnywhere(tester, 'community_builder'),
          alignment: 0.3);
      await tester.pump();
      await tester.pump();
      expect(tester.hasRunningAnimations, !reduced, reason: '$reduced');
      await tester.pumpAndSettle();
      expect(await seen(), contains('community_builder'));
      tasks.change();
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse, reason: 'once');
    }
  });

  testWidgets('a badge not yet scrolled to is still new on the next visit',
      (tester) async {
    AccountIdentity.setAccountKey('later');
    final tasks = _drawn();
    await _pump(tester, tasks);
    tasks.progress = drawnProgress(also: ['community_builder']);
    tasks.change();
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());

    await _pump(tester,
        _drawn()..progress = drawnProgress(also: ['community_builder']));
    await Scrollable.ensureVisible(_cellAnywhere(tester, 'community_builder'),
        alignment: 0.3);
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('Next in series starts the next badge from its top on a phone',
      (tester) async {
    await _pump(tester, _drawn(), size: const Size(390, 560), scale: 1.6);
    await Scrollable.ensureVisible(_cellAnywhere(tester, 'art_master'),
        alignment: 0.3);
    await tester.pumpAndSettle();
    await tester.tap(_cell('art_master'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('badge_next')), 200,
        scrollable: find.byType(Scrollable).last);
    await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('badge_next'))),
        alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('badge_next')));
    await tester.pumpAndSettle();
    final drawing =
        find.byKey(const ValueKey('badge_detail_drawing_art_legend'));
    expect(drawing, findsOneWidget);
    expect(tester.getTopLeft(drawing).dy, greaterThanOrEqualTo(0));
  });

  testWidgets('Next in series is brought into view in the left column',
      (tester) async {
    await _pump(tester, _drawn(), size: const Size(1440, 560), scale: 1.6);
    await tester.tap(_cell('art_master'));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('badge_next'))),
        alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('badge_next')));
    await tester.pumpAndSettle();
    final drawing =
        find.byKey(const ValueKey('badge_detail_drawing_art_legend'));
    expect(tester.getTopLeft(drawing).dy, greaterThanOrEqualTo(0));
  });

  testWidgets('a badge opened on the desktop is announced', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _drawn(), size: const Size(1440, 900));
    tester.takeAnnouncements();
    await tester.tap(_cell('art_explorer'));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message),
        ['Art explorer. Earned 4 November 2026. Uncommon.']);
    await tester.tap(find.byKey(const Key('badge_next')));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message),
        ['Art master. Earned 5 November 2026. Rare.']);
    semantics.dispose();
  });

  testWidgets('the desktop has no Refresh link; Retry stays after a failure',
      (tester) async {
    await _pump(tester, _drawn(), size: const Size(1440, 900));
    expect(find.text('Refresh'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, BadgeTasks(status: AchievementHydrationStatus.failed),
        size: const Size(1440, 900));
    expect(find.text('Retry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, _drawn());
    expect(find.byType(RefreshIndicator), findsOneWidget);
  });

  testWidgets(
      'a step reached earlier (7 of 5, not completed) is earned with no date',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final tasks = _drawn()
      ..progress = [
        for (final p in drawnProgress())
          if (p.achievementId == 'good_eye')
            const AchievementProgress(
                achievementId: 'good_eye',
                currentProgress: 7,
                isCompleted: false)
          else
            p,
      ];
    void never7of5() {
      expect(find.textContaining('7 of 5'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('7 of 5')), findsNothing);
    }

    await _pump(tester, tasks, size: const Size(390, 3200));
    expect(tester.getSemantics(_cell('good_eye')).label,
        'Good eye. Earned. Common.');
    expect(find.text('4 of 6'), findsOneWidget);
    never7of5();

    await tester.tap(_cell('good_eye'));
    await tester.pumpAndSettle();
    expect(find.text('Earned'), findsOneWidget);
    expect(find.text('You have found 5 works of art.'), findsOneWidget);
    never7of5();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MultiProvider(
      providers: [
        // The page's provider went with the page.
        ChangeNotifierProvider<TaskProvider>(
          // The preview shows six badges, so only this one is on offer.
          create: (_) => BadgeTasks(
            definitions: [
              tasks.definitions.singleWhere((d) => d.code == 'good_eye'),
            ],
            progress: tasks.progress,
          ),
        ),
        ChangeNotifierProvider<ProfileProvider>(create: (_) => _SignedIn()),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileAchievementsPreviewSection(
              mode: ProfileAchievementsPreviewMode.ownProfile,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.getSemantics(_cell('good_eye')).label,
        startsWith('Good eye. Earned. Common.'));
    never7of5();
    semantics.dispose();
  });

  test('an amount is named only once the server has recorded the badge', () {
    final board = BadgeBoard.from([
      badgeDefinition('good_eye', 'discovery', 'common', 5, kub8: 25),
      badgeDefinition('first_discovery', 'discovery', 'common', 1, kub8: 5),
    ], [
      const AchievementProgress(
          achievementId: 'good_eye', currentProgress: 7, isCompleted: false),
      AchievementProgress(
          achievementId: 'first_discovery',
          currentProgress: 1,
          isCompleted: true,
          completedDate: DateTime.utc(2026, 11, 3)),
    ]);
    expect(board.byCode('good_eye')!.earned, isTrue);
    expect(badgeReward(board.byCode('good_eye')!), isNull);
    expect(badgeReward(board.byCode('first_discovery')!), '+5 KUB8');
  });

  test('a number that can fall again is told as reached', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final sl = await AppLocalizations.delegate.load(const Locale('sl'));
    expect(en.badgeEarnedFollowers(50), 'You reached 50 followers.');
    expect(en.badgeEarnedLikes(100), 'Your posts reached 100 likes.');
    expect(en.badgeEarnedPostLikes(50), 'One of your posts reached 50 likes.');
    expect(sl.badgeEarnedFollowers(50), 'Nabralo se je 50 sledilcev.');
    expect(sl.badgeEarnedLikes(100), 'Tvoje objave so zbrale 100 všečkov.');
    expect(sl.badgeEarnedPostLikes(50),
        'Ena od tvojih objav je zbrala 50 všečkov.');
  });

  test('the Slovene sentences agree with 1, 2, 3 to 4 and 5 or more', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('sl'));
    expect([
      for (final n in [1, 2, 3, 4, 5]) l10n.badgeEarnedMapped(n)
    ], [
      'Dodano imaš 1 ulično umetnino.',
      'Dodani imaš 2 ulični umetnini.',
      'Dodane imaš 3 ulične umetnine.',
      'Dodane imaš 4 ulične umetnine.',
      'Dodanih imaš 5 uličnih umetnin.',
    ]);
    expect([
      for (final n in [1, 2, 3, 4, 5]) l10n.badgeEarnedSeenInAr(n)
    ], [
      'V AR imaš ogledano 1 umetnino.',
      'V AR imaš ogledani 2 umetnini.',
      'V AR imaš ogledane 3 umetnine.',
      'V AR imaš ogledane 4 umetnine.',
      'V AR imaš ogledanih 5 umetnin.',
    ]);
    expect(l10n.badgeSeriesAttended, 'Obiskano');
  });

  group('the unlock message', () {
    Future<void> show(WidgetTester tester, double reward) => tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: BadgeUnlockedMessage(
                badge: backend.UserAchievement(
                  code: 'first_post',
                  title: 'First Post',
                  description: '',
                  category: 'community',
                  rarity: 'common',
                  kub8Reward: reward,
                ),
              ),
            ),
          ),
        );

    testWidgets('draws the badge and says no KUB8 without an amount',
        (tester) async {
      await show(tester, 0);
      expect(find.byType(BadgeDrawing), findsOneWidget);
      expect(find.text('Badge unlocked\nFirst post'), findsOneWidget);
      expect(find.textContaining('KUB8'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('writes the amount only with web3', (tester) async {
      await show(tester, 5);
      expect(find.textContaining('+5 KUB8'),
          AppConfig.web3Enabled ? findsOneWidget : findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('the provider', () {
    test('a read that fails is not a summary with nothing earned', () async {
      BackendApiService().setAuthTokenForTesting('token');
      BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('{}', 500)),
      );
      final provider = TaskProvider();
      addTearDown(provider.dispose);
      await provider.refreshAchievementsForCurrentUser();
      expect(provider.achievementHydrationStatus,
          AchievementHydrationStatus.failed);
      expect(provider.hasBackendAchievementDefinitions, isFalse);
    });

    test('a date is the recorded one, or none', () async {
      BackendApiService().setAuthTokenForTesting('token');
      BackendApiService().setHttpClient(
        MockClient((_) async => http.Response(
              jsonEncode({
                'success': true,
                'definitions': [
                  {'code': 'first_post', 'title': 'First Post'},
                  {'code': 'first_like', 'title': 'First Like'},
                ],
                'progress': [
                  {
                    'achievementCode': 'first_like',
                    'currentProgress': 1,
                    'isCompleted': true,
                  },
                ],
                'unlocked': [
                  {
                    'code': 'first_post',
                    'title': 'First Post',
                    'unlockedAt': '2026-11-04T10:00:00Z',
                  },
                ],
              }),
              200,
            )),
      );
      final provider = TaskProvider();
      addTearDown(provider.dispose);
      await provider.refreshAchievementsForCurrentUser();
      final byId = <String, AchievementProgress>{
        for (final p in provider.achievementProgress) p.achievementId: p,
      };
      expect(byId['first_post']!.completedDate, DateTime.utc(2026, 11, 4, 10));
      expect(byId['first_like']!.completedDate, isNull);
    });
  });
}
