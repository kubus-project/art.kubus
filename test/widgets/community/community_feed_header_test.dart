import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/community/community_feed_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/semantics_tree.dart';

/// flutter_test measures an unloaded family with a square placeholder font
/// (every glyph one em wide), so the real kubus squares are loaded to measure
/// the title as it is drawn on a device.
Future<void> _loadSquares(WidgetTester tester) async {
  final loader = FontLoader('kubus squares')
    ..addFont(rootBundle.load('assets/fonts/family/kubus-squares.ttf'));
  // The content family too: unloaded, flutter_test lays every glyph out one em
  // wide, and the section labels would measure twice their real width. The
  // variable font loads at its default weight, so bold labels measure a little
  // narrower than on a device.
  final sofia = FontLoader('Sofia Sans')
    ..addFont(rootBundle
        .load('assets/fonts/product-v5/sofia-sans/SofiaSans-Variable.ttf'));
  await tester.runAsync(() async {
    await loader.load();
    await sofia.load();
  });
}

Future<List<int>> _pump(
  WidgetTester tester, {
  required double width,
  Locale locale = const Locale('en'),
  double textScale = 1,
  int selected = 0,
  Widget? composerAvatar,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final taps = <int>[];
  await _loadSquares(tester);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(extensions: [KubusColorRoles.light]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          // The screen's 21 px gutter, less the room the actions reach into.
          padding: const EdgeInsets.only(
            left: 21,
            right: 21 - CommunityFeedHeader.actionReach,
          ),
          child: Builder(builder: (context) {
            final l10n = AppLocalizations.of(context)!;
            return CommunityFeedHeader(
              title: l10n.commonFeed,
              sections: [
                CommunityFeedSection(label: l10n.communityForYouTab, index: 0),
                CommunityFeedSection(
                    label: l10n.communityFollowingTab, index: 1),
                CommunityFeedSection(label: l10n.communityGroupsTab, index: 2),
                CommunityFeedSection(label: l10n.communityArtTab, index: 3),
              ],
              selectedIndex: selected,
              onSelectSection: taps.add,
              composerLabel: l10n.communityFeedComposerEntry,
              composerAvatar: composerAvatar,
              onComposer: () {},
              actions: [
                for (final name in ['a', 'b', 'c', 'd'])
                  CommunityFeedActionButton(
                    tooltip: 'action $name',
                    icon: const Icon(Icons.circle, size: 24),
                    onPressed: () {},
                  ),
              ],
            );
          }),
        ),
      ),
    ),
  );
  await tester.pump();
  return taps;
}

void main() {
  testWidgets('the phone composer portrait fills a spoken 44 px target',
      (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await _pump(
        tester,
        width: 390,
        composerAvatar: const ColoredBox(color: Colors.black),
      );

      final portrait = find.byKey(
        const ValueKey<String>('community-feed-composer-portrait'),
      );
      expect(tester.getSize(portrait), const Size(44, 44));
      final header = find.byType(CommunityFeedHeader);
      final label = AppLocalizations.of(tester.element(header))!
          .communityFeedComposerEntry;
      final target = find.bySemanticsLabel(label);
      expect(tester.getSemantics(target).flagsCollection.isButton, isTrue);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('a guest composer is a framed field', (tester) async {
    await _pump(tester, width: 390);
    final field = find.descendant(
      of: find.byType(CommunityFeedComposerEntry),
      matching: find.byType(Container),
    );
    expect(tester.widget<Container>(field).decoration, isNotNull);
  });

  testWidgets('on a tablet the composer spans the column under the head',
      (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      await _pump(tester, width: 834, locale: locale);
      final head = tester.getRect(find.byType(CommunityFeedHeader));
      final composer = tester.getRect(find.byType(CommunityFeedComposerEntry));
      expect(composer.left, closeTo(head.left, .5));
      expect(composer.right,
          closeTo(head.right - CommunityFeedHeader.actionReach, .5));
      expect(
          composer.top,
          greaterThanOrEqualTo(
              tester.getRect(find.byType(CommunityFeedSections)).bottom + 13));
      expect(composer.top - head.top, lessThan(281));
      expect(tester.takeException(), isNull);
      // On a phone it stays beside the sections.
      await _pump(tester, width: 390, locale: locale);
      expect(tester.getRect(find.byType(CommunityFeedComposerEntry)).right,
          lessThan(tester.getRect(find.byType(CommunityFeedSections)).left));
    }
  });

  testWidgets('a guest composer has no empty portrait square', (tester) async {
    await _pump(tester, width: 360);

    expect(
      find.byKey(const ValueKey<String>('community-feed-composer-portrait')),
      findsNothing,
    );
    final header = find.byType(CommunityFeedHeader);
    final l10n = AppLocalizations.of(tester.element(header))!;
    final composer = find.bySemanticsLabel(l10n.communityFeedComposerEntry);
    expect(tester.getSemantics(composer).flagsCollection.isButton, isTrue);
  });

  group('the Feed title fits its approved square or fallback layout', () {
    for (final width in <double>[320, 360, 390]) {
      for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
        for (final scale in <double>[1, 1.8]) {
          testWidgets(
              '${locale.languageCode}, ${width.toInt()} px, ${scale}x text',
              (tester) async {
            await _pump(tester, width: width, locale: locale, textScale: scale);
            expect(tester.takeException(), isNull);
            // The squares shrink to the room there is; only when even the
            // smallest size cannot fit does the plain title take over, and
            // that never happens at these widths and text sizes. The layout's
            // ramp is null while the title is set in Sofia Sans, so a ramp
            // here means the squares are really drawn.
            final titleWidget = find.byType(KubusSquareTitle);
            expect(titleWidget, findsOneWidget);
            final drawn = tester.allRenderObjects
                .whereType<RenderKubusSquareTitle>()
                .toSet()
                .single;
            expect(drawn.ramp, isNotNull,
                reason: 'the squares title is drawn, not the plain fallback');
            final title = tester.getRect(titleWidget);
            // It never runs under the sections or out of the screen.
            expect(title.right, lessThanOrEqualTo(width - 21 + 0.5));
            final l10n = AppLocalizations.of(
                tester.element(find.byType(KubusSquareTitle)))!;
            for (final label in [
              l10n.communityForYouTab,
              l10n.communityFollowingTab,
              l10n.communityGroupsTab,
              l10n.communityArtTab,
            ]) {
              final rect = tester.getRect(find.text(label));
              // Boxes may share a corner of empty space; the glyph slant
              // itself falls below the box, so compare the text's own rect.
              expect(rect.right, lessThanOrEqualTo(width - 21 + 0.5));
            }
          });
        }
      }
    }

    testWidgets(
        'a title that cannot fit even at the smallest size falls back '
        'to the plain Sofia title', (tester) async {
      await _loadSquares(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: KubusSquareTitle(
              title: 'A very long word that cannot fit',
              maxWidth: 120,
              slant: KubusSlant.falling,
            ),
          ),
        ),
      );
      final title = find.byType(KubusSquareTitle);
      expect(
        KubusSquareTitle.rampOf(
          tester.element(title),
          'A very long word that cannot fit',
          slant: KubusSlant.falling,
          room: 120,
        ),
        isNull,
      );
      expect(title, findsOneWidget);
    });

    testWidgets('the squares shrink smoothly to the room and stay inside it',
        (tester) async {
      await _loadSquares(tester);
      Future<double> widthFor(double maxWidth) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Align(
              alignment: Alignment.topLeft,
              child: KubusSquareTitle(
                title: 'Objave',
                maxWidth: maxWidth,
                slant: KubusSlant.falling,
              ),
            ),
          ),
        );
        return KubusSquareTitle.rampOf(
          tester.element(find.byType(KubusSquareTitle)),
          'Objave',
          slant: KubusSlant.falling,
          room: maxWidth,
        )!
            .width;
      }

      final wide = await widthFor(400);
      final narrow = await widthFor(150);
      expect(narrow, lessThanOrEqualTo(150));
      expect(narrow, lessThan(wide));
      // Close to the room: it is not shrunk further than it must be.
      expect(narrow, greaterThan(150 * 0.9));
    });
  });

  group('the head stays inside the contract height (7.6)', () {
    // Contract 7.6: a screen's title area stays under one third of a phone's
    // height (281 of 844). The head here runs from its top to the lowest of
    // the title, the composer and the sections. Measured with the real
    // kubus squares and Sofia Sans fonts.
    for (final width in <double>[320, 390]) {
      for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
        testWidgets(
            '1x text: ${locale.languageCode}, ${width.toInt()} px is under 281',
            (tester) async {
          await _pump(tester, width: width, locale: locale);
          final head = tester.getRect(find.byType(CommunityFeedHeader));
          expect(head.height, lessThan(281));
          // The board's composer line sits under the title, inside the head.
          final composer = tester.getRect(
              find.text('Share what you found').evaluate().isNotEmpty
                  ? find.text('Share what you found')
                  : find.text('Deli svoje odkritje'));
          expect(composer.bottom, lessThanOrEqualTo(head.bottom + 0.5));
        });
      }
    }

    // At 1.8x text the four 48 px section controls alone are taller than the
    // contract allows, so the head is sized by them and by nothing else: the
    // title does not scale with the text, and the composer sits beside them.
    for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
      testWidgets(
          '1.8x text at 390 px: ${locale.languageCode} the head is under 281 or '
          'as tall as its four section controls and no taller', (tester) async {
        await _pump(tester, width: 390, locale: locale, textScale: 1.8);
        final head = tester.getRect(find.byType(CommunityFeedHeader));
        final l10n =
            AppLocalizations.of(tester.element(find.byType(KubusSquareTitle)))!;
        final lastControl = tester.getRect(find
            .ancestor(
                of: find.text(l10n.communityArtTab),
                matching: find.byType(InkWell))
            .first);
        // Under the contract's 281 px, or, when the controls alone are taller,
        // exactly as tall as they are.
        expect(
            head.bottom,
            lessThanOrEqualTo(
                math.max(head.top + 281, lastControl.bottom) + 0.5));
      });
    }

    // At 320 px and 1.8x text there is no room for two columns, so the parts
    // stack in the same order (actions, title, composer, sections). The head
    // is taller than the contract's third; it stays in one phone screen.
    for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
      testWidgets(
          '1.8x text at 320 px: ${locale.languageCode} stacks and fits a '
          'screen', (tester) async {
        await _pump(tester, width: 320, locale: locale, textScale: 1.8);
        final head = tester.getRect(find.byType(CommunityFeedHeader));
        expect(head.height, lessThan(844 * 0.75));
      });
    }
  });

  group('every section label stays on one line', () {
    // With the real fonts a label laid out in exactly its measured width
    // wrapped its last letter ("Followin / g", "Spremlja / m").
    for (final width in <double>[320, 390]) {
      for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
        for (final selected in <int>[0, 1]) {
          testWidgets(
              '${locale.languageCode} at ${width.toInt()} px, section '
              '$selected selected', (tester) async {
            await _pump(tester,
                width: width, locale: locale, selected: selected);
            final l10n = AppLocalizations.of(
                tester.element(find.byType(KubusSquareTitle)))!;
            for (final label in [
              l10n.communityForYouTab,
              l10n.communityFollowingTab,
              l10n.communityGroupsTab,
              l10n.communityArtTab,
            ]) {
              // One line of 17 px text at a 1.2 line height.
              expect(tester.getSize(find.text(label)).height,
                  lessThan(17 * 1.2 * 1.5),
                  reason: label);
            }
          });
        }
      }
    }
  });

  group('the actions and sections', () {
    for (final width in <double>[320, 390]) {
      testWidgets('are at least 48 px tall and wide at ${width.toInt()} px',
          (tester) async {
        await _pump(tester, width: width);
        for (final name in ['a', 'b', 'c', 'd']) {
          final size = tester.getSize(find.byTooltip('action $name'));
          expect(size.width, greaterThanOrEqualTo(48), reason: name);
          expect(size.height, greaterThanOrEqualTo(48), reason: name);
        }
        for (final label in ['For you', 'Following', 'Groups', 'Art']) {
          final control = find.ancestor(
              of: find.text(label), matching: find.byType(InkWell));
          expect(tester.getSize(control.first).height, greaterThanOrEqualTo(48),
              reason: label);
        }
        // Four actions still fit the row at the narrowest width.
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        'weights are on the scale: 600 for a section at rest, 800 for the '
        'selected one, 400 for the composer line', (tester) async {
      await _pump(tester, width: 390);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(CommunityFeedHeader)))!;
      FontWeight? weightOf(String text) =>
          tester.widget<Text>(find.text(text)).style!.fontWeight;
      expect(weightOf(l10n.communityForYouTab), FontWeight.w800);
      for (final atRest in <String>[
        l10n.communityFollowingTab,
        l10n.communityGroupsTab,
        l10n.communityArtTab,
      ]) {
        expect(weightOf(atRest), FontWeight.w600, reason: atRest);
      }
      expect(weightOf(l10n.communityFeedComposerEntry), FontWeight.w400);
    });

    testWidgets('a section tap reports its index', (tester) async {
      final taps = await _pump(tester, width: 390);
      await tester.tap(find.text('Groups'));
      await tester.tap(find.text('Art'));
      await tester.tap(find.text('For you'));
      expect(taps, [2, 3, 0]);
    });
  });

  group('reading and focus order is the same in both layouts', () {
    // Two columns at 390 px and, in Slovene, at 320 px; stacked at 320 px with
    // 1.8x text.
    for (final layout
        in <({String name, double width, double scale, Locale locale})>[
      (
        name: 'two columns, en at 390 px',
        width: 390,
        scale: 1,
        locale: const Locale('en'),
      ),
      (
        name: 'two columns, sl at 320 px',
        width: 320,
        scale: 1,
        locale: const Locale('sl'),
      ),
      (
        name: 'stacked, en at 320 px',
        width: 320,
        scale: 1.8,
        locale: const Locale('en'),
      ),
    ]) {
      testWidgets(layout.name, (tester) async {
        final semantics = tester.ensureSemantics();
        await _pump(
          tester,
          width: layout.width,
          textScale: layout.scale,
          locale: layout.locale,
        );
        final l10n = AppLocalizations.of(
            tester.element(find.byType(CommunityFeedHeader)))!;
        const actions = ['action a', 'action b', 'action c', 'action d'];
        final rest = [
          l10n.communityFeedComposerEntry,
          l10n.communityForYouTab,
          l10n.communityFollowingTab,
          l10n.communityGroupsTab,
          l10n.communityArtTab,
        ];
        // What is said, in order: the actions, the title, the composer line,
        // then the four sections with nothing between them.
        final said = readingOrder(tester);
        expect(said, hasLength(10));
        expect(said[4], startsWith(l10n.commonFeed));
        expect([...said]..removeAt(4), <String>[...actions, ...rest]);
        // Tab stops at the same controls in the same order.
        expect(await tabOrder(tester, 9), <String>[...actions, ...rest]);
        // The two layouts really differ: beside the composer, or below it.
        final composerRect =
            tester.getRect(find.text(l10n.communityFeedComposerEntry));
        final sectionRect = tester.getRect(find.text(l10n.communityForYouTab));
        if (layout.name.startsWith('two columns')) {
          expect(sectionRect.left, greaterThanOrEqualTo(composerRect.right));
        } else {
          expect(sectionRect.top, greaterThanOrEqualTo(composerRect.bottom));
        }
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  });
}
