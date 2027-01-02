import 'dart:async';
import 'dart:ui' show CheckedState;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/introduction/hello_after_action_page.dart';
import 'package:art_kubus/screens/introduction/introduction_frame.dart';
import 'package:art_kubus/screens/introduction/introduction_model_drawing.dart';
import 'package:art_kubus/screens/introduction/profile_page.dart';
import 'package:art_kubus/screens/introduction/you_page.dart';
import 'package:art_kubus/screens/introduction/wallet_page.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_badge_palette.dart';
import 'package:art_kubus/widgets/achievement/badge_drawing.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/introduction_page_fixtures.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  Brightness brightness = Brightness.light,
  String locale = 'en',
  double textScale = 1,
  bool reducedMotion = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final themes = ThemeProvider();
  addTearDown(themes.dispose);
  final locales = LocaleProvider();
  addTearDown(locales.dispose);
  await locales.initialize(overrideLanguageCode: locale);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themes),
        ChangeNotifierProvider<LocaleProvider>.value(value: locales),
      ],
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: themes.lightTheme,
        darkTheme: themes.darkTheme,
        themeMode:
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, content) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
          ),
          child: content!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pump();
}

YouPage _unselectedYou() => YouPage(
      title: 'You',
      groupLabel: 'Choose how you take part',
      choices: introductionChoices('en'),
      selectedId: null,
      settingsNote: 'You can change this in Settings.',
      requiredReason: 'Choose one option to continue.',
      continueLabel: 'Continue',
      saveFailureFallback: 'We could not save this choice.',
      onSelectionChanged: (_) {},
      onContinue: () async => null,
    );

void main() {
  SharedPreferences.setMockInitialValues(<String, Object>{});

  testWidgets('a very wide window shows the 1440 page, centred',
      (tester) async {
    for (final page in introductionPageFixtures('en')) {
      Future<List<Rect>> words(double width) async {
        await _pump(tester, page, size: Size(width, 1000), reducedMotion: true);
        await tester.pump(const Duration(seconds: 1));
        return [
          for (final element in find.byType(Text).evaluate())
            tester.getRect(find.byWidget(element.widget).first),
          tester.getRect(find.byType(KubusSquareTitle).last),
        ];
      }

      final drawn = await words(1440);
      for (final width in <double>[1920, 2560]) {
        final wide = await words(width);
        expect(wide.length, drawn.length, reason: '${page.runtimeType} $width');
        for (final (i, rect) in drawn.indexed) {
          final moved = rect.translate((width - 1440) / 2, 0);
          expect(wide[i].left, closeTo(moved.left, .6),
              reason: '${page.runtimeType} $width $i');
          expect(wide[i].width, closeTo(moved.width, .6),
              reason: '${page.runtimeType} $width $i');
        }
      }
    }
  });

  testWidgets('every page and state fits each requested locale and layout',
      (tester) async {
    const sizes = <(Size, double)>[
      (Size(320, 844), 2),
      (Size(390, 844), 1),
      (Size(1440, 1000), 1),
    ];
    for (final locale in ['en', 'sl']) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final (size, scale) in sizes) {
          for (final page in introductionPageFixtures(locale)) {
            await _pump(
              tester,
              page,
              size: size,
              brightness: brightness,
              locale: locale,
              textScale: scale,
            );
            expect(tester.takeException(), isNull,
                reason: '$locale $brightness $size ${page.runtimeType}');
          }
        }
      }
    }
  });

  testWidgets('no selection disables Continue and speaks its reason',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _unselectedYou());
    final button = find.byKey(const Key('introduction-you-continue'));
    expect(tester.widget<IntroductionAsyncButton>(button).onPressed, isNull);
    expect(
        tester
            .getSemantics(
                find.byKey(const Key('introduction-async-button-semantics')))
            .hint,
        'Choose one option to continue.');
    semantics.dispose();
  });

  testWidgets('persona choices have radio semantics', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = introductionPageFixtures('en')[4] as YouPage;
    await _pump(tester, page);
    final node = tester.getSemantics(find.bySemanticsLabel('I make'));
    expect(node.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(node.flagsCollection.isChecked, CheckedState.isTrue);
    semantics.dispose();
  });

  testWidgets('a slow Continue ignores a second press', (tester) async {
    final gate = Completer<String?>();
    var calls = 0;
    final page = HelloAfterActionPage(
      title: 'Hello',
      completedHeadline: 'The Dragon Bridge is saved.',
      completedDetail: 'It waits under Saved.',
      waitingHeadline: 'Confirm your e-mail.',
      waitingDetail: 'Then we save The Dragon Bridge.',
      waiting: false,
      subjectLabel: 'The Dragon Bridge',
      subjectPicture: const SizedBox.expand(),
      continueLabel: 'Continue',
      actionFailureFallback: 'This did not work.',
      onContinue: () {
        calls++;
        return gate.future;
      },
    );
    await _pump(tester, page);
    final button = find.byKey(const Key('introduction-hello-action-continue'));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    expect(calls, 1);
    gate.complete(null);
    await tester.pump();
  });

  testWidgets('failed profile save stays and shows its supplied sentence',
      (tester) async {
    var saveCalls = 0;
    final page = introductionProfile(
      'en',
      kind: IntroductionProfileKind.artist,
      onSave: (_) async {
        saveCalls++;
        return 'The profile could not be saved.';
      },
    );
    await _pump(
      tester,
      page,
      size: const Size(320, 844),
      textScale: 2,
    );
    final save = find.byKey(const Key('introduction-profile-save'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsOneWidget);
    expect(saveCalls, 1, reason: 'Save must receive the visible tap.');
    expect(find.text('The profile could not be saved.'), findsOneWidget);
    final error = find.text('The profile could not be saved.');
    final button = find.descendant(
      of: save,
      matching: find.byType(KubusButton),
    );
    expect(
      tester.getRect(error).bottom,
      lessThanOrEqualTo(tester.getRect(button).top),
    );
    expect(tester.getRect(button).bottom, lessThanOrEqualTo(844));
  });

  testWidgets('a profile that loads late fills what nobody has touched',
      (tester) async {
    IntroductionProfileDraft? draft;
    late StateSetter load;
    var name = '';
    var about = '';
    IntroductionProfileDraft? sent;
    await _pump(
      tester,
      StatefulBuilder(builder: (_, setState) {
        load = setState;
        return introductionProfile(
          'en',
          kind: IntroductionProfileKind.artist,
          name: name,
          about: about,
          draft: draft,
          onChanged: (value) => draft = value,
          onSave: (value) async {
            sent = value;
            return null;
          },
        );
      }),
      size: const Size(390, 1200),
    );
    await tester.enterText(find.byType(TextFormField).at(0), 'Ana typed');
    load(() {
      name = 'Ana stored';
      about = 'Stored bio';
    });
    await tester.pump();

    final save = find.byKey(const Key('introduction-profile-save'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sent!.name, 'Ana typed', reason: 'typed words stay');
    expect(sent!.about, 'Stored bio',
        reason: 'the stored text is not saved over with an empty field');
  });

  testWidgets('profile save is reachable at 320 wide and 200 percent text',
      (tester) async {
    await _pump(
      tester,
      introductionProfile('en', kind: IntroductionProfileKind.artist),
      size: const Size(320, 844),
      textScale: 2,
    );
    final save = find.byKey(const Key('introduction-profile-save'));
    expect(save, findsOneWidget);
    await tester.ensureVisible(save);
    await tester.pump();
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(844));
    expect(tester.takeException(), isNull);
  });

  testWidgets('artist approval explains review before sending', (tester) async {
    final page = introductionPageFixtures('en')[7];
    await _pump(tester, page);
    expect(
      find.text(
        'Tell the editors about your work. A person reads it. Once it is approved, your profile says you are an artist here.',
      ),
      findsOneWidget,
    );
    expect(find.text('Your request is with the editors.'), findsNothing);
    expect(
      tester
          .widget<TextField>(find.descendant(
            of: find.byType(TextFormField).first,
            matching: find.byType(TextField),
          ))
          .decoration
          ?.hintText,
      'https://',
    );
  });

  testWidgets('artist approval names a web address it cannot send',
      (tester) async {
    await _pump(tester, introductionPageFixtures('en')[7]);
    final sentence = find.text(lookupAppLocalizations(const Locale('en'))
        .artistStudioAccountPortfolioInvalid);
    Future<void> send(String address) async {
      await tester.enterText(find.byType(TextFormField).first, address);
      await tester.ensureVisible(find.text('Send'));
      await tester.tap(find.text('Send'));
      await tester.pump();
    }

    await send('mysite.com/my works');
    expect(sentence, findsOneWidget);
    await send('mysite.com/works');
    expect(sentence, findsNothing);
  });

  testWidgets('invalid username form blocks profile save', (tester) async {
    var saved = false;
    await _pump(
      tester,
      introductionProfile(
        'en',
        kind: IntroductionProfileKind.artist,
        onSave: (_) async {
          saved = true;
          return null;
        },
      ),
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'ab');
    await tester.tap(find.byKey(const Key('introduction-profile-save')));
    await tester.pump();
    expect(saved, isFalse);
  });

  testWidgets('Slovenian action sentence leaves the work name unchanged',
      (tester) async {
    final page = introductionPageFixtures('sl')[1];
    await _pump(tester, page, locale: 'sl');
    expect(find.text('Shranjeno: Zmajski most.'), findsOneWidget);
  });

  testWidgets('progress squares have one spoken sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = introductionPageFixtures('en')[4] as YouPage;
    await _pump(tester, page);
    final node = tester.getSemantics(
      find.byKey(const Key('introduction_progress_semantics')),
    );
    expect(node.label, 'Step 2 of 4');
    for (var index = 0; index < 4; index++) {
      expect(
        find.byKey(Key('introduction_progress_square_$index')),
        findsOneWidget,
      );
    }
    expect(find.text('2 of 4'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('2 of 4'),
        matching: find.byType(Material),
      ),
      findsWidgets,
    );
    await _pump(tester, page, size: const Size(1440, 900));
    expect(find.text('EN'), findsOneWidget);
    expect(
      find.ancestor(of: find.text('EN'), matching: find.byType(Material)),
      findsWidgets,
    );
    semantics.dispose();
  });

  testWidgets('progress squares stand on the title ramp with clear air',
      (tester) async {
    for (final (locale, title, size) in [
      for (final size in const [
        Size(390, 844),
        Size(360, 780),
        Size(834, 1112)
      ])
        for (final (locale, title) in [
          ('en', 'You'),
          ('sl', 'Ti'),
          ('en', 'Profile'),
          ('sl', 'Profil'),
          ('en', 'Approval'),
          ('sl', 'Odobritev'),
          ('en', 'Allow'),
          ('sl', 'Dovoli'),
          ('en', 'New account'),
          ('sl', 'Nov račun'),
        ])
          (locale, title, size),
    ]) {
      final page = YouPage(
        title: title,
        groupLabel: 'Choose how you take part',
        choices: introductionChoices(locale),
        selectedId: 'make',
        settingsNote: 'You can change this in Settings.',
        requiredReason: 'Choose one option to continue.',
        continueLabel: 'Continue',
        saveFailureFallback: 'This did not save.',
        stepIndex: 2,
        stepCount: 4,
        stepAnnouncement: 'Step 2 of 4',
        onSelectionChanged: (_) {},
        onContinue: () async => null,
      );
      await _pump(tester, page, locale: locale, size: size);
      final titleFinder = find.byType(KubusSquareTitle);
      final titleLayout =
          tester.renderObject<RenderKubusSquareTitle>(titleFinder);
      final titleTop = tester.getTopLeft(titleFinder).dy;
      final titleInkTop =
          titleTop + titleLayout.wordTop + (titleLayout.ramp?.topAt(0) ?? 0);
      final firstSquare = tester.getRect(
        find.byKey(const Key('introduction_progress_square_0')),
      );
      expect(
        titleInkTop - firstSquare.bottom,
        inInclusiveRange(8, 26),
        reason: 'The steps stand on the first letter of $locale $title at '
            '${size.width}.',
      );
      final ramp = titleLayout.ramp;
      if (ramp != null) {
        final wordTop = titleTop + titleLayout.wordTop;
        final controls = tester.getRect(
          find.ancestor(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is HomeSquare && widget.icon == KubusGlyph.globe,
            ),
            matching: find.byType(Row),
          ),
        );
        if (21 + ramp.end > controls.left) {
          expect(wordTop + ramp.topAt(ramp.end),
              greaterThanOrEqualTo(controls.bottom),
              reason: '$locale $title stays under the corner controls.');
        } else {
          expect(wordTop + ramp.topAt(ramp.end), greaterThanOrEqualTo(21));
        }
      }
      final secondSquare = tester.getRect(
        find.byKey(const Key('introduction_progress_square_1')),
      );
      expect(
        secondSquare.top,
        closeTo(firstSquare.top - 0.5774 * 26, 0.5),
      );
    }
  });

  testWidgets('under a status bar the word keeps clear of steps and controls',
      (tester) async {
    tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    for (final (locale, title) in [('en', 'New account'), ('en', 'You')]) {
      final page = YouPage(
        title: title,
        groupLabel: 'Choose how you take part',
        choices: introductionChoices(locale),
        selectedId: 'make',
        settingsNote: 'You can change this in Settings.',
        requiredReason: 'Choose one option to continue.',
        continueLabel: 'Continue',
        saveFailureFallback: 'This did not save.',
        stepIndex: 2,
        stepCount: 4,
        stepAnnouncement: 'Step 2 of 4',
        onSelectionChanged: (_) {},
        onContinue: () async => null,
      );
      await _pump(tester, page, locale: locale, size: const Size(834, 1112));
      final finder = find.byType(KubusSquareTitle);
      final word = tester.renderObject<RenderKubusSquareTitle>(finder);
      final top = tester.getTopLeft(finder).dy + word.wordTop;
      final ramp = word.ramp!;
      expect(top + ramp.topAt(ramp.end), greaterThanOrEqualTo(59 + 21 - .1));
      expect(
        top +
            ramp.topAt(0) -
            tester
                .getRect(
                    find.byKey(const Key('introduction_progress_square_0')))
                .bottom,
        inInclusiveRange(8, 26),
        reason: title,
      );
    }
  });

  testWidgets('approval and Allow report their five-step journey positions',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final fixtures = introductionPageFixtures('en');
    await _pump(tester, fixtures[7]);
    expect(find.text('4 of 5'), findsOneWidget);
    expect(
      tester
          .getSemantics(
              find.byKey(const Key('introduction_progress_semantics')))
          .label,
      'Step 4 of 5',
    );
    await _pump(tester, fixtures[11]);
    expect(find.text('5 of 5'), findsOneWidget);
    expect(
      tester
          .getSemantics(
              find.byKey(const Key('introduction_progress_semantics')))
          .label,
      'Step 5 of 5',
    );
    semantics.dispose();
  });

  testWidgets('primary introduction actions use the shared offset block',
      (tester) async {
    await _pump(tester, introductionPageFixtures('en')[4]);
    final button = find.descendant(
      of: find.byKey(const Key('introduction-you-continue')),
      matching: find.byType(KubusButton),
    );
    expect(
      find.ancestor(of: button, matching: find.byType(KubusOffsetBlock)),
      findsOneWidget,
    );
  });

  testWidgets('I show uses the exhibition violet in every introduction model',
      (tester) async {
    final fixtures = introductionPageFixtures('en');
    final pages = <(Widget, Size)>[
      (fixtures[0], const Size(1440, 900)),
      (fixtures[4], const Size(390, 844)),
      (fixtures[11], const Size(390, 844)),
    ];
    for (final (page, size) in pages) {
      await _pump(tester, page, size: size);
      final show = tester
          .widgetList<BadgeDrawing>(
            find.byType(BadgeDrawing, skipOffstage: false),
          )
          .singleWhere((drawing) => drawing.code == 'art_museum');
      expect(show.category, 'exhibition');
      expect(
        KubusBadgePalette.series(show.category, dark: false),
        KubusColors.exhibitionLight,
      );
      expect(
        KubusBadgePalette.series(show.category, dark: true),
        KubusColors.exhibitionDark,
      );
    }
  });

  testWidgets('I look and I make use the introduction front figures',
      (tester) async {
    final page = introductionPageFixtures('en')[4] as YouPage;
    await _pump(tester, page);
    final models = tester.widgetList<IntroductionModelDrawing>(
      find.byType(IntroductionModelDrawing),
    );
    expect(models.map((model) => model.id), containsAll(['look', 'make']));
    expect(
      models
          .where((model) => model.id == 'look' || model.id == 'make')
          .every((model) => model.steps == 1),
      isTrue,
      reason: 'Both role drawings keep the approved single-step plinth.',
    );
    for (final id in ['look', 'make']) {
      expect(
        find.descendant(
          of: find.byKey(Key('introduction-persona-model:$id')),
          matching: find.byType(BadgeDrawing),
        ),
        findsNothing,
        reason: 'The $id scene is drawn by its introduction-local geometry.',
      );
    }
  });

  testWidgets('Slovenian permission answer moves below text when room is short',
      (tester) async {
    await _pump(
      tester,
      introductionAllow('sl'),
      size: const Size(320, 844),
      locale: 'sl',
      textScale: 2,
    );
    final description = find.text('Da vidiš umetnost v svoji bližini.');
    final answer = find.text('Dovoljeno');
    expect(
      tester.getRect(answer).top,
      greaterThanOrEqualTo(tester.getRect(description).bottom + 8),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop forms start below the head and keep their width caps',
      (tester) async {
    final fixtures = introductionPageFixtures('en');
    for (final width in [900.0, 1024.0, 1440.0]) {
      await _pump(
        tester,
        introductionProfile('en', kind: IntroductionProfileKind.artist),
        size: Size(width, 900),
      );
      final firstField = find.byType(TextFormField).first;
      expect(tester.getTopLeft(firstField).dx, closeTo(500, 1));
      expect(tester.getTopLeft(find.text('Name')).dy, closeTo(160, 1));
      expect(tester.getRect(firstField).width, lessThanOrEqualTo(610));
      final save = find.descendant(
        of: find.byKey(const Key('introduction-profile-save')),
        matching: find.byType(KubusButton),
      );
      expect(tester.getRect(save).width, lessThanOrEqualTo(400));

      await _pump(tester, fixtures[7], size: Size(width, 900));
      final explanation = find.text(
        'Tell the editors about your work. A person reads it. Once it is approved, your profile says you are an artist here.',
      );
      expect(tester.getTopLeft(explanation).dx, closeTo(500, 1));
      expect(tester.getTopLeft(explanation).dy, closeTo(160, 1));
      expect(tester.getRect(explanation).width, lessThanOrEqualTo(610));
      final send = find.descendant(
        of: find.byKey(const Key('introduction-approval-send')),
        matching: find.byType(KubusButton),
      );
      expect(tester.getRect(send).width, lessThanOrEqualTo(400));

      await _pump(tester, fixtures[11], size: Size(width, 900));
      final permissionRow = find.byKey(
        const ValueKey<String>('introduction-permission-row:location'),
      );
      expect(tester.getTopLeft(permissionRow).dx, closeTo(500, 1));
      expect(tester.getTopLeft(permissionRow).dy, closeTo(160, 1));
      expect(tester.getRect(permissionRow).width, lessThanOrEqualTo(610));
      expect(
        tester.getRect(find.text('Allowed')).right,
        closeTo(tester.getRect(permissionRow).right, 1),
      );
      final openMap = find.descendant(
        of: find.byKey(const Key('introduction-allow-finish')),
        matching: find.byType(KubusButton),
      );
      expect(tester.getRect(openMap).width, lessThanOrEqualTo(400));
      expect(tester.takeException(), isNull);

      await _pump(tester, fixtures[13], size: Size(width, 900));
      final backupColumn = find.byType(IntroductionOptionList);
      final backupColumnRect = tester.getRect(backupColumn);
      final recoveryPhrase = find.text('Recovery phrase');
      expect(tester.getTopLeft(recoveryPhrase).dx, closeTo(500, 1));
      expect(tester.getTopLeft(recoveryPhrase).dy, closeTo(160, 1));
      expect(backupColumnRect.width, lessThanOrEqualTo(610));
      expect(
        tester.getRect(find.text('Show')).right,
        closeTo(backupColumnRect.right, 1),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('journeys of two steps do not draw progress squares',
      (tester) async {
    final page = YouPage(
      title: 'You',
      groupLabel: 'Choose how you take part',
      choices: introductionChoices('en'),
      selectedId: 'make',
      settingsNote: 'You can change this in Settings.',
      requiredReason: 'Choose one option to continue.',
      continueLabel: 'Continue',
      saveFailureFallback: 'This did not save.',
      stepIndex: 2,
      stepCount: 2,
      stepAnnouncement: 'Step 2 of 2',
      onSelectionChanged: (_) {},
      onContinue: () async => null,
    );
    await _pump(tester, page);
    expect(
        find.byKey(const Key('introduction_progress_semantics')), findsNothing);
  });

  testWidgets('reduced motion paints every model before opening the map',
      (tester) async {
    var finished = false;
    var allModelsWereEarnedBeforeFinish = false;
    final page = introductionAllow('en', onFinish: () async {
      final drawings = tester.widgetList<IntroductionModelDrawing>(
        find.byType(IntroductionModelDrawing, skipOffstage: false),
      );
      allModelsWereEarnedBeforeFinish =
          drawings.length == 3 && drawings.every((drawing) => drawing.earned);
      finished = true;
      return null;
    });
    await _pump(tester, page, reducedMotion: true);
    expect(
      find.byType(IntroductionModelDrawing, skipOffstage: false),
      findsNWidgets(3),
    );
    expect(
      tester
          .widgetList<IntroductionModelDrawing>(
              find.byType(IntroductionModelDrawing, skipOffstage: false))
          .where(
            (drawing) => drawing.earned,
          ),
      hasLength(3),
    );
    final finish = find.byKey(const Key('introduction-allow-finish'));
    await tester.ensureVisible(finish);
    await tester.pump();
    await tester.tap(finish);
    await tester.pump();
    await tester.pump();
    final drawings = tester.widgetList<IntroductionModelDrawing>(
      find.byType(IntroductionModelDrawing, skipOffstage: false),
    );
    expect(drawings.where((drawing) => drawing.earned), hasLength(3));
    expect(allModelsWereEarnedBeforeFinish, isTrue);
    expect(finished, isTrue);
  });

  testWidgets('the work cube fills when waiting ends on the open page',
      (tester) async {
    final fixtures = introductionPageFixtures('en');
    await _pump(tester, fixtures[2]);
    expect(
      tester
          .widget<IntroductionWorkCube>(find.byType(IntroductionWorkCube))
          .waiting,
      isTrue,
    );
    await _pump(tester, fixtures[1]);
    expect(
      tester
          .widget<IntroductionWorkCube>(find.byType(IntroductionWorkCube))
          .waiting,
      isFalse,
    );
  });
}
