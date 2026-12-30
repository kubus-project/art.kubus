import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/introduction/hello_after_action_page.dart';
import 'package:art_kubus/screens/introduction/hello_page.dart';
import 'package:art_kubus/screens/introduction/introduction_frame.dart';
import 'package:art_kubus/screens/introduction/you_page.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/introduction_page_fixtures.dart';
import '../../support/qa_font_loader.dart';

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

void main() {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUpAll(QaFontLoader.ensureLoaded);

  // Below 1440 the drawings give way: the words are never covered, cut or
  // met by something else.
  for (final width in <double>[1024, 1100, 1200, 1280, 1366]) {
    testWidgets('every page is whole on a $width wide laptop', (tester) async {
      for (final locale in ['en', 'sl']) {
        for (final page in introductionPageFixtures(locale)) {
          await _pump(tester, page,
              size: Size(width, 900), locale: locale, reducedMotion: true);
          await tester.pump(const Duration(seconds: 1));
          final where = '$locale $width ${page.runtimeType}';
          expect(tester.takeException(), isNull, reason: where);
          final title = tester.getRect(find.byType(KubusSquareTitle));
          final drawn = tester.renderObject<RenderKubusSquareTitle>(
              find.byType(KubusSquareTitle));
          final ramp = drawn.ramp;
          final wordTop = title.top + drawn.wordTop;
          final texts = <(String, Rect)>[
            for (final element in find
                .descendant(
                    of: find.byType(IntroductionFrame),
                    matching: find.byType(Text))
                .evaluate())
              (
                (element.widget as Text).data ?? '',
                tester.getRect(find.byWidget(element.widget).first)
              ),
          ];
          for (final (words, rect) in texts) {
            expect(rect.left, greaterThanOrEqualTo(40),
                reason: '$where $words');
            expect(rect.right, lessThanOrEqualTo(width - 21),
                reason: '$where $words');
            // Over the word's low end there is room above its ramp.
            final over = rect.left < title.right &&
                rect.bottom <=
                    wordTop + (ramp?.topAt(rect.right - title.left) ?? 0);
            expect(over || !rect.overlaps(title), isTrue,
                reason: '$where the word meets "$words"');
          }
          for (final (i, (words, rect)) in texts.indexed) {
            for (final (other, place) in texts.skip(i + 1)) {
              expect(rect.deflate(1).overlaps(place.deflate(1)), isFalse,
                  reason: '$where "$words" meets "$other"');
            }
          }
          for (final drawing in find.byType(IntroductionMapGround).evaluate()) {
            final box = tester.getRect(find.byWidget(drawing.widget).first);
            expect(box.right, lessThanOrEqualTo(width - 21), reason: where);
          }
        }
      }
    });
  }

  // The words the app itself puts there, with a work whose name takes three
  // lines: the button once lay under the drawing and took no tap.
  for (final scale in <double>[1, 1.3, 2]) {
    for (final width in <double>[1024, 1100, 1200, 1280, 1366, 1440]) {
      testWidgets('Continue answers on a $width wide laptop at text $scale',
          (tester) async {
        for (final locale in ['en', 'sl']) {
          final l10n = lookupAppLocalizations(Locale(locale));
          const work = 'The Dragon Bridge and everything that sleeps under it';
          for (final waiting in [false, true]) {
            var pressed = 0;
            final where = '$locale $width x$scale waiting: $waiting';
            await _pump(
              tester,
              HelloAfterActionPage(
                title: l10n.introHelloTitle,
                completedHeadline: work,
                completedDetail: l10n.introHelloSavedDetail,
                waitingHeadline: l10n.introHelloWaitHeadline,
                waitingDetail:
                    l10n.introActionWaitLine(l10n.introActionSaving, work),
                waiting: waiting,
                subjectLabel: work,
                subjectPicture: const ColoredBox(color: Color(0xff888888)),
                continueLabel: l10n.introContinue,
                actionFailureFallback: l10n.introActionFailed,
                onContinue: () async {
                  pressed++;
                  return null;
                },
              ),
              size: Size(width, 1600),
              locale: locale,
              textScale: scale,
              reducedMotion: true,
            );
            await tester.pump(const Duration(seconds: 1));
            expect(tester.takeException(), isNull, reason: where);
            final button = tester.getRect(
                find.byKey(const Key('introduction-hello-action-continue')));
            for (final x in [
              button.left + 8,
              button.center.dx,
              button.right - 8
            ]) {
              await tester.tapAt(Offset(x, button.center.dy));
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(pressed, 3, reason: where);
            // Neither the cube nor the ground's edge reaches the words.
            final cube = tester.getRect(find.byType(IntroductionWorkCube));
            expect(cube.left, greaterThanOrEqualTo(button.right + 20),
                reason: where);
            final ground = tester.getRect(find.byType(IntroductionMapGround));
            final unit = tester
                .widget<IntroductionMapGround>(
                    find.byType(IntroductionMapGround))
                .unit;
            final edgeAtButton = ground.top +
                2 * unit +
                (ground.center.dx - button.right) / math.sqrt(3);
            expect(edgeAtButton, greaterThanOrEqualTo(button.bottom + 20),
                reason: where);
          }
        }
      });

      testWidgets('the three ways are whole words at $width, text $scale',
          (tester) async {
        for (final locale in ['en', 'sl']) {
          final page =
              introductionPageFixtures(locale).whereType<YouPage>().first;
          await _pump(tester, page,
              size: Size(width, 1600),
              locale: locale,
              textScale: scale,
              reducedMotion: true);
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          final sizes = <double>{};
          for (final choice in page.choices) {
            final title = find.text(choice.title);
            final drawn = tester.renderObject<RenderParagraph>(title);
            sizes.add(drawn.text.style!.fontSize!);
            var offset = 0;
            for (final word in choice.title.split(' ')) {
              expect(
                  drawn
                      .getBoxesForSelection(TextSelection(
                          baseOffset: offset,
                          extentOffset: offset + word.length))
                      .map((box) => box.top)
                      .toSet(),
                  hasLength(1),
                  reason: '$locale "$word" at $width x$scale');
              offset += word.length + 1;
            }
          }
          expect(sizes, hasLength(1), reason: 'one size for the three');
          if (scale > 1.3) {
            final choiceRects = [
              for (final choice in page.choices)
                tester.getRect(find.text(choice.title)),
            ];
            expect(
              choiceRects.map((rect) => rect.left).toSet(),
              hasLength(1),
              reason: '$locale choices use one column at $width x$scale',
            );
            for (var index = 0; index < choiceRects.length - 1; index++) {
              expect(
                choiceRects[index + 1].top,
                greaterThan(choiceRects[index].bottom),
                reason: '$locale choices stay in list order at $width x$scale',
              );
            }
          }

          final selected =
              page.choices.firstWhere((choice) => choice.id == page.selectedId);
          final description = tester.getRect(find.text(selected.description));
          final note = tester.getRect(find.text(page.settingsNote));
          final continueButton = tester
              .getRect(find.byKey(const Key('introduction-you-continue')));
          for (final choice in page.choices) {
            final title = tester.getRect(find.text(choice.title));
            expect(title.overlaps(description), isFalse,
                reason: '$locale "${choice.title}" meets its description at '
                    '$width x$scale');
            expect(title.overlaps(note), isFalse,
                reason: '$locale "${choice.title}" meets the settings note at '
                    '$width x$scale');
            expect(title.overlaps(continueButton), isFalse,
                reason: '$locale "${choice.title}" meets Continue at '
                    '$width x$scale');
          }
          expect(description.overlaps(note), isFalse,
              reason: '$locale description meets its settings note at '
                  '$width x$scale');
          expect(note.overlaps(continueButton), isFalse,
              reason: '$locale settings note meets Continue at $width x$scale');
        }
      });
    }
  }

  for (final scale in <double>[1.3, 2]) {
    for (final locale in ['en', 'sl']) {
      testWidgets('welcome rows grow without overlap at text $scale ($locale)',
          (tester) async {
        final page =
            introductionPageFixtures(locale).whereType<HelloPage>().single;
        await _pump(tester, page,
            size: const Size(1024, 1500),
            locale: locale,
            textScale: scale,
            reducedMotion: true);
        final headline =
            tester.renderObject<RenderParagraph>(find.text(page.headline));
        var offset = 0;
        for (final word in page.headline.split(' ')) {
          expect(
              headline
                  .getBoxesForSelection(TextSelection(
                      baseOffset: offset, extentOffset: offset + word.length))
                  .map((box) => box.top)
                  .toSet(),
              hasLength(1),
              reason: '$locale "$word" remains whole at text $scale');
          offset += word.length + 1;
        }

        final benefitRects = [
          for (final benefit in page.benefits)
            tester.getRect(find.text(benefit.label)),
        ];
        for (var index = 0; index < benefitRects.length - 1; index++) {
          expect(benefitRects[index].overlaps(benefitRects[index + 1]), isFalse,
              reason:
                  '$locale benefit ${index + 1} meets the next at text $scale');
        }
        final button = tester.getRect(find.text(page.makeAccountLabel));
        expect(benefitRects.last.overlaps(button), isFalse,
            reason:
                '$locale last benefit meets the account button at text $scale');
      });
    }
  }

  for (final locale in ['en', 'sl']) {
    testWidgets(
        'the saved-work headline keeps each localized word whole ($locale)',
        (tester) async {
      final l10n = lookupAppLocalizations(Locale(locale));
      const work = 'The Dragon Bridge';
      final headline = l10n.introHelloActionSaved(work);
      final page = HelloAfterActionPage(
        title: l10n.introHelloTitle,
        completedHeadline: headline,
        completedDetail: l10n.introHelloSavedDetail,
        waitingHeadline: l10n.introHelloWaitHeadline,
        waitingDetail: l10n.introActionWaitLine(l10n.introActionSaving, work),
        waiting: false,
        subjectLabel: work,
        subjectPicture: const SizedBox.expand(),
        continueLabel: l10n.introContinue,
        actionFailureFallback: l10n.introActionFailed,
        onContinue: () async => null,
      );
      await _pump(tester, page,
          size: const Size(1024, 1600),
          locale: locale,
          textScale: 2,
          reducedMotion: true);
      final paragraph =
          tester.renderObject<RenderParagraph>(find.text(headline));
      var offset = 0;
      for (final word in headline.split(' ')) {
        expect(
            paragraph
                .getBoxesForSelection(TextSelection(
                    baseOffset: offset, extentOffset: offset + word.length))
                .map((box) => box.top)
                .toSet(),
            hasLength(1),
            reason: '$locale "$word" remains whole at text 2');
        offset += word.length + 1;
      }
    });
  }

  testWidgets('phone welcome headlines keep each word whole at text 2',
      (tester) async {
    for (final locale in ['en', 'sl']) {
      for (final width in <double>[320, 390, 761]) {
        final pages = introductionPageFixtures(locale);
        final hello = pages.whereType<HelloPage>().single;
        final saved = pages.whereType<HelloAfterActionPage>().firstWhere(
            (page) => !page.waiting && page.failureSentence == null);
        for (final (name, page, headline) in <(String, Widget, String)>[
          ('welcome', hello, hello.headline),
          ('saved', saved, saved.completedHeadline),
        ]) {
          await _pump(
            tester,
            page,
            size: Size(width, 1200),
            locale: locale,
            textScale: 2,
            reducedMotion: true,
          );
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(headline),
          );
          var offset = 0;
          for (final word in headline.split(RegExp(r'\s+'))) {
            final boxes = paragraph.getBoxesForSelection(TextSelection(
              baseOffset: offset,
              extentOffset: offset + word.length,
            ));
            expect(boxes, hasLength(1), reason: '$locale $width $name $word');
            expect(boxes.single.toRect().width, greaterThan(0),
                reason: '$locale $width $name $word has ink');
            offset += word.length + 1;
          }
        }
      }
    }
  });
}
