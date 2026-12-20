import 'dart:ui' as ui;
import 'package:art_kubus/config/config.dart';

import 'package:art_kubus/core/app_route_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_family_word.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/account_session_fixture.dart';
import '../../support/island_harness.dart';
import '../../support/qa_font_loader.dart';
import '../../support/signed_in_profile.dart';

Finder cell(KubusPlace place) => find.byKey(Key('island_${place.name}'));
Finder row(KubusPlace place) => find.byKey(Key('island_open_${place.name}'));

Widget phone({
  KubusPlace current = KubusPlace.map,
  ValueChanged<KubusPlace>? onMainPlace,
}) =>
    Scaffold(
      extendBody: true,
      body: const SizedBox.expand(),
      bottomNavigationBar: KubusPhoneIsland(
          current: current, onMainPlace: onMainPlace ?? (_) {}),
    );

Widget desktop({
  Set<KubusPlace> selected = const {KubusPlace.home},
  ValueChanged<KubusPlace>? onPressed,
  VoidCallback? onOpen,
  Widget? extraControl,
}) =>
    Scaffold(
      body: Stack(
        children: [
          Positioned(
            left: 40,
            top: 0,
            bottom: 0,
            width: KubusIslandMetrics.thickness,
            child: KubusUprightIslands(
              selected: selected,
              onPressed: onPressed ?? (_) {},
              onOpen: onOpen ?? () {},
            ),
          ),
          if (extraControl != null)
            Positioned(top: 24, right: 40, child: extraControl),
        ],
      ),
    );

Rect tooltipBounds(WidgetTester tester, String label) => tester.getRect(
      find
          .ancestor(of: find.text(label), matching: find.byType(DecoratedBox))
          .first,
    );

/// A shell that opens the island the way the desktop shell does.
Widget opener(Set<KubusPlace> selected, ValueChanged<KubusPlace?> chosen) =>
    Scaffold(
      body: Center(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                chosen(await showKubusIslandPanel(context, selected)),
            child: const Text('open'),
          ),
        ),
      ),
    );

void main() {
  const labs = AppConfig.enableWeb3;
  const beside = [
    KubusPlace.notifications,
    KubusPlace.invites,
    KubusPlace.saved,
    KubusPlace.settings,
    if (labs) KubusPlace.wallet
  ];
  setUpAll(QaFontLoader.ensureLoaded);
  tearDown(AccountSessionFixture.end);

  group('on a phone', () {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      for (final width in const <double>[320, 360, 390, 430]) {
        testWidgets('five places at $width in ${locale.languageCode}',
            (tester) async {
          KubusPlace? pressed;
          for (final current in KubusPlace.main) {
            await pumpWithIsland(
              tester,
              phone(current: current, onMainPlace: (place) => pressed = place),
              size: Size(width, 700),
              locale: locale,
            );
            final l10n =
                AppLocalizations.of(tester.element(find.byType(KubusIsland)))!;
            final island = tester.getRect(find.byType(KubusIsland));
            expect(island.height, 56);
            expect(island.bottom, 700 - 21);
            expect(island.center.dx, width / 2 - (width < 360 ? 3 : 0));
            expect(island.right + 6, lessThanOrEqualTo(width - 8));
            expect(island.left, greaterThanOrEqualTo(8));

            // The current place by name, the others by icon.
            for (final place in KubusPlace.main) {
              final size = tester.getSize(cell(place));
              expect(size.height, 48);
              if (place != current) expect(size.width, width < 360 ? 44 : 48);
              final name = find.descendant(
                of: cell(place),
                matching: find.byType(Text),
              );
              expect(name, place == current ? findsOneWidget : findsNothing);
              final glyph = find.descendant(
                  of: cell(place), matching: find.byType(KubusIcon));
              if (place != current || width >= 360) {
                expect(glyph, findsOneWidget);
              }
            }
            final name = find.descendant(
              of: cell(current),
              matching: find.byType(Text),
            );
            expect(
              tester.getSize(name).width,
              lessThanOrEqualTo(tester.getSize(cell(current)).width),
            );
            final other =
                KubusPlace.main.firstWhere((place) => place != current);
            final label = tester.widget<Text>(name);
            expect(label.style!.fontSize, 15);
            expect(label.style!.fontWeight, FontWeight.w800);
            if (current == KubusPlace.home && width == 390) {
              expect(tester.getTopLeft(name).dx % 1, closeTo(0, .001));
            }
            expect(
                tester
                    .renderObject<RenderParagraph>(name)
                    .getTransformTo(null)
                    .getMaxScaleOnAxis(),
                closeTo(1, .001));
            await tester.tap(cell(other));
            expect(pressed, other);
            expect(l10n.mobileNavMap, isNotEmpty);
            expect(tester.takeException(), isNull);
          }
        });
      }
    }

    testWidgets('it is the board: 328 wide, the current cell 128',
        (tester) async {
      await pumpWithIsland(tester, phone());

      final island = tester.getRect(find.byType(KubusIsland));
      expect(island, const Rect.fromLTWH(31, 767, 328, 56));
      expect(tester.getSize(cell(KubusPlace.map)), const Size(128, 48));
      expect(tester.getSize(cell(KubusPlace.home)), const Size(48, 48));
    });

    testWidgets('it stands 8 over the gesture bar and tells the shell its room',
        (tester) async {
      await pumpWithIsland(
        tester,
        phone(),
        insets: const EdgeInsets.only(top: 47, bottom: 34),
      );

      expect(tester.getRect(find.byType(KubusIsland)).bottom, 844 - 42);
      final body = tester.element(
        find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byType(SizedBox),
            )
            .first,
      );
      expect(MediaQuery.paddingOf(body).bottom, 42 + 56 + 13);
      expect(KubusIslandMetrics.contentClearance(body), 42 + 56 + 34);
    });

    testWidgets('lists that keep the constant free clear the island',
        (tester) async {
      await pumpWithIsland(tester, phone());
      final island = tester.getRect(find.byType(KubusIsland));
      expect(
        844 - KubusLayout.mainBottomNavBarHeight,
        lessThanOrEqualTo(island.top - 13),
      );
    });

    testWidgets('a button with a name and a selected state for a screen reader',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithIsland(tester, phone());

      final current = tester.getSemantics(cell(KubusPlace.map));
      expect(current.label, 'Map');
      expect(current.flagsCollection.isButton, isTrue);
      expect(current.flagsCollection.isSelected, ui.Tristate.isTrue);
      expect(
        current.getSemanticsData().hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(
        current.getSemanticsData().hasAction(SemanticsAction.longPress),
        isTrue,
      );
      final other = tester.getSemantics(cell(KubusPlace.home));
      expect(other.label, 'Home');
      expect(other.flagsCollection.isSelected, ui.Tristate.isFalse);
      expect(find.bySemanticsLabel('Main navigation'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('unread is a square on Community and a spoken number',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithIsland(tester, phone(), messages: 2, activity: 1);

      expect(
        find.descendant(
          of: cell(KubusPlace.community),
          matching: find.byType(KubusUnreadSquare),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(cell(KubusPlace.community)).label,
        'Community, 3 unread messages and notifications',
      );

      // The board shows no square on the place the person is in.
      await pumpWithIsland(
        tester,
        phone(current: KubusPlace.community),
        messages: 2,
        activity: 1,
      );
      expect(find.byType(KubusUnreadSquare), findsNothing);
      expect(
        tester.getSemantics(cell(KubusPlace.community)).label,
        'Community, 3 unread messages and notifications',
      );
      handle.dispose();
    });

    testWidgets('holding the four-pixel rim opens the panel once',
        (tester) async {
      await pumpWithIsland(tester, phone());
      await tester.longPressAt(
          tester.getTopLeft(find.byType(KubusIsland)) + const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsOneWidget);
    });

    testWidgets('the open panel only pairs names that fit on one line',
        (tester) async {
      for (final width in [320.0, 390.0]) {
        await pumpWithIsland(tester, phone(), size: Size(width, 700));
        await tester.tap(cell(KubusPlace.map));
        await tester.pumpAndSettle();
        final label = find.descendant(
          of: row(KubusPlace.community),
          matching: find.text('Community'),
        );
        final paragraph = tester.renderObject<RenderParagraph>(label);
        expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
                paragraph.getMaxIntrinsicWidth(double.infinity)));
        final paired = tester.getTopLeft(row(KubusPlace.map)).dy ==
            tester.getTopLeft(row(KubusPlace.ar)).dy;
        expect(paired, width == 390);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Community stays readable beside the unread count at 320',
        (tester) async {
      await pumpWithIsland(tester, phone(),
          size: const Size(320, 700), messages: 99);
      await tester.tap(cell(KubusPlace.map));
      await tester.pumpAndSettle();
      final label = find.descendant(
        of: row(KubusPlace.community),
        matching: find.text('Community'),
      );
      expect(tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse);
      expect(tester.getSize(label).width, greaterThan(40));
    });

    testWidgets('a visitor has an account place instead of a profile',
        (tester) async {
      await pumpWithIsland(tester, phone(current: KubusPlace.profile));
      expect(find.text('Account'), findsOneWidget);

      await pumpWithIsland(
        tester,
        phone(current: KubusPlace.profile),
        profile: signedInProfile(accountId: 'user-a'),
      );
      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('large text stays inside a 320 px screen', (tester) async {
      for (final current in KubusPlace.main) {
        await pumpWithIsland(
          tester,
          phone(current: current),
          size: const Size(320, 700),
          locale: const Locale('sl'),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(KubusIsland)).width,
          lessThanOrEqualTo(304),
        );
      }
    });

    testWidgets('the keyboard walks the places in order and presses them',
        (tester) async {
      KubusPlace? pressed;
      await pumpWithIsland(tester, phone(onMainPlace: (p) => pressed = p));
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(pressed, KubusPlace.ar);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(pressed, KubusPlace.community);
    });

    testWidgets('holding any place and pressing the current one open it all',
        (tester) async {
      KubusPlace? pressed;
      await pumpWithIsland(tester, phone(onMainPlace: (p) => pressed = p));

      await tester.longPress(cell(KubusPlace.home));
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsOneWidget);
      final heading = tester.element(find.text('Places'));
      expect(DefaultTextStyle.of(heading).style.decoration,
          isNot(TextDecoration.underline));
      expect(pressed, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsNothing);

      await tester.tap(cell(KubusPlace.map));
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsOneWidget);

      await tester.tap(row(KubusPlace.community));
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsNothing);
      expect(pressed, KubusPlace.community);
    });

    for (final size in const [Size(320, 568), Size(390, 844), Size(844, 390)]) {
      testWidgets('open, it fits $size and can reach its last row',
          (tester) async {
        await pumpWithIsland(
          tester,
          phone(),
          size: size,
          locale: const Locale('sl'),
          profile: signedInProfile(accountId: 'user-a'),
        );
        await tester.longPress(cell(KubusPlace.map));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final panel = tester.getRect(find.byType(KubusIslandPanel));
        expect(panel.top, greaterThanOrEqualTo(21));
        expect(panel.bottom, size.height - 21);
        final eyes = find.byKey(const Key('family_sentinel'));
        await tester.ensureVisible(eyes);
        await tester.pump();
        expect(panel.contains(tester.getCenter(eyes)), isTrue);
      });
    }
  });

  group('on desktop', () {
    const size = Size(1440, 900);

    for (final locale in const [Locale('en'), Locale('sl')]) {
      testWidgets('upright places stay icon-only at scale in $locale',
          (tester) async {
        final profile = signedInProfile(accountId: 'user-a');
        final pressed = <KubusPlace>[];
        for (final place in KubusPlace.main) {
          await pumpWithIsland(
              tester, desktop(selected: {place}, onPressed: pressed.add),
              size: size, profile: profile, locale: locale, textScale: 2);
          expect(tester.getSize(cell(place)), const Size.square(48));
          final plate = find.byType(KubusIsland).first;
          expect(
              find.descendant(
                  of: find.byType(KubusIsland), matching: find.byType(Text)),
              findsNothing);
          expect(tester.getSize(plate), const Size(56, 248));
          await tester.tap(cell(place));
        }
        expect(pressed, KubusPlace.main);
      });
    }

    testWidgets('long handle wraps below Profile and stays in the spoken name',
        (tester) async {
      const handle = '@sample_long_artist_handle_2026';
      await pumpWithIsland(
        tester,
        const Scaffold(
          body: SizedBox(
            width: 280,
            child: KubusIslandPanel(upright: true, entries: [
              KubusIslandEntry(
                  place: KubusPlace.profile,
                  label: 'Profile',
                  detail: handle,
                  spokenDetail: 'Sample Artist $handle'),
            ]),
          ),
        ),
        size: size,
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text(handle)).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.text('Profile')).dy));
      expect(tester.getSemantics(row(KubusPlace.profile)).label,
          'Profile, Sample Artist $handle');
      expect(tester.getBottomLeft(find.text(handle)).dy,
          lessThanOrEqualTo(tester.getBottomLeft(row(KubusPlace.profile)).dy));
    });

    testWidgets('it is the board: two upright islands under the family square',
        (tester) async {
      await pumpWithIsland(
        tester,
        desktop(),
        size: size,
        profile: signedInProfile(accountId: 'user-a'),
      );

      expect(
        tester.getRect(find.byKey(const Key('family_square'))),
        const Rect.fromLTWH(40, 40, 56, 48),
      );
      final islands = find.byType(KubusIsland);
      expect(islands, findsNWidgets(2));
      final first = tester.getRect(islands.first);
      final second = tester.getRect(islands.last);
      expect((first.left, first.width), (40, 56));
      expect(second.top - first.bottom, 21);
      expect(second.height, 8 + beside.length * 48);
      expect((first.top + second.bottom) / 2, closeTo(450, 0.5));
      expect(first.height, 248);
      expect(find.descendant(of: islands, matching: find.byType(Text)),
          findsNothing);
    });

    testWidgets('every place is a named button, the bell and the gear too',
        (tester) async {
      final handle = tester.ensureSemantics();
      final pressed = <KubusPlace>[];
      await pumpWithIsland(
        tester,
        desktop(
          selected: {KubusPlace.home, KubusPlace.notifications},
          onPressed: pressed.add,
        ),
        size: size,
        activity: 4,
        messages: 2,
        profile: signedInProfile(accountId: 'user-a'),
      );

      for (final place in [...KubusPlace.main, ...beside]) {
        final node = tester.getSemantics(cell(place));
        expect(node.flagsCollection.isButton, isTrue, reason: place.name);
        expect(node.label, isNotEmpty);
        await tester.tap(cell(place));
      }
      expect(pressed, [...KubusPlace.main, ...beside]);
      if (!labs) expect(cell(KubusPlace.wallet), findsNothing);
      expect(
        tester.getSemantics(cell(KubusPlace.notifications)).label,
        'Notifications, 4 unread',
      );
      expect(
        tester
            .getSemantics(cell(KubusPlace.notifications))
            .flagsCollection
            .isSelected,
        ui.Tristate.isTrue,
      );
      // The bell has its own number here, so Community counts messages only.
      expect(
        tester.getSemantics(cell(KubusPlace.community)).label,
        'Community, 2 unread messages',
      );
      handle.dispose();
    });

    for (final locale in const [Locale('en'), Locale('sl')]) {
      for (final signedIn in [false, true]) {
        for (final keyboard in [true, false]) {
          final input = keyboard ? 'focus' : 'hover';
          testWidgets(
              'rail $input tooltip in $locale ${signedIn ? 'signed in' : 'guest'}',
              (tester) async {
            const delay = Duration(milliseconds: 400);
            await pumpWithIsland(tester, Builder(builder: (context) {
              return TooltipTheme(
                data: TooltipTheme.of(context).copyWith(waitDuration: delay),
                child: desktop(),
              );
            }),
                size: size,
                locale: locale,
                brightness: signedIn ? Brightness.dark : Brightness.light,
                profile:
                    signedIn ? signedInProfile(accountId: 'user-a') : null);
            final entries = tester
                .widgetList<KubusIsland>(find.byType(KubusIsland))
                .expand((island) => island.entries)
                .toList();
            expect(entries.map((entry) => entry.place), [
              ...KubusPlace.main,
              ...beside.where((p) => signedIn || p != KubusPlace.invites)
            ]);
            final l10n = AppLocalizations.of(
                tester.element(find.byType(KubusIsland).first))!;
            TestGesture? mouse;
            if (keyboard) {
              await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Family
              await tester.pump();
            } else {
              mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
              await mouse.addPointer(location: Offset.zero);
              addTearDown(mouse.removePointer);
            }
            for (final entry in entries) {
              final target = cell(entry.place);
              final rect = tester.getRect(target);
              final label = !signedIn && entry.place == KubusPlace.profile
                  ? l10n.commonSignIn
                  : entry.place.label(l10n);
              final tip = find.text(label);
              if (keyboard) {
                await tester.sendKeyEvent(LogicalKeyboardKey.tab);
                await tester.pump();
                expect(FocusManager.instance.primaryFocus!.rect, rect);
                expect(tip, findsOneWidget,
                    reason: 'immediate focus on $label');
              } else {
                await mouse!.moveTo(rect.center);
                const tick = Duration(milliseconds: 1);
                await tester.pump(delay - tick);
                expect(tip, findsNothing);
                await tester.pump(tick);
                expect(tip, findsOneWidget);
              }
              await tester.pumpAndSettle();
              expect(tip, findsOneWidget);
              final node = tester.getSemantics(target);
              expect(node.label, entry.semanticLabel);
              expect(node.tooltip, isEmpty);
              expect(
                find.semantics.byPredicate(
                    (n) => n.label == label || n.label == entry.semanticLabel),
                findsOne,
                reason: 'One spoken name even with the tooltip open',
              );
              expect(
                  node.flagsCollection.isSelected,
                  entry.place == KubusPlace.home
                      ? ui.Tristate.isTrue
                      : ui.Tristate.isFalse);
              final box = tester.getRect(find
                  .ancestor(of: tip, matching: find.byType(DecoratedBox))
                  .first);
              expect(box.left, rect.right + 21);
              expect(box.center.dy, closeTo(rect.center.dy, 0.01));
              expect(find.byWidgetPredicate((w) => w is Text && w.data != null),
                  findsOneWidget,
                  reason: 'Only the current tooltip is visible');
              if (!keyboard) {
                await mouse!.moveTo(Offset.zero);
                await tester.pump(const Duration(milliseconds: 200));
                await tester.pumpAndSettle();
                expect(tip, findsNothing);
              }
            }
            if (keyboard) {
              await tester.sendKeyEvent(LogicalKeyboardKey.tab);
              await tester.pumpAndSettle();
              expect(find.text(entries.last.label), findsNothing);
            }
          }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
        }
      }
    }

    testWidgets(
      'rail focus closes only the previous rail tooltip and closes on exit',
      (tester) async {
        const outsideLabel = 'Page control';
        final outsideControl = Focus(
          canRequestFocus: false,
          descendantsAreFocusable: false,
          child: KubusPressable(
            key: const ValueKey('outside-tooltip-control'),
            label: outsideLabel,
            tooltip: outsideLabel,
            onPressed: () {},
            child: const SizedBox.square(
              dimension: 48,
              child: Icon(Icons.zoom_in),
            ),
          ),
        );
        await pumpWithIsland(
          tester,
          Builder(
            builder: (context) => TooltipTheme(
              data: TooltipTheme.of(context)
                  .copyWith(waitDuration: Duration.zero),
              child: desktop(extraControl: outsideControl),
            ),
          ),
          size: const Size(900, 600),
        );

        final l10n = AppLocalizations.of(
          tester.element(find.byType(KubusIsland).first),
        )!;
        final mapLabel = KubusPlace.map.label(l10n);
        final arLabel = KubusPlace.ar.label(l10n);
        final railLabels =
            KubusPlace.values.map((place) => place.label(l10n)).toSet();
        final railTooltips = find.byWidgetPredicate(
          (widget) => widget is Text && railLabels.contains(widget.data),
        );
        final outsideRect = tester
            .getRect(find.byKey(const ValueKey('outside-tooltip-control')));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: outsideRect.center);
        await mouse.moveTo(outsideRect.center);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text(outsideLabel), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Family square.
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Map.
        await tester.pump();
        expect(FocusManager.instance.primaryFocus!.rect,
            tester.getRect(cell(KubusPlace.map)));
        expect(find.text(outsideLabel), findsOneWidget);
        expect(find.text(mapLabel), findsOneWidget);
        expect(railTooltips, findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab); // AR.
        await tester.pump();
        expect(FocusManager.instance.primaryFocus!.rect,
            tester.getRect(cell(KubusPlace.ar)));
        expect(find.text(outsideLabel), findsOneWidget);
        expect(find.text(mapLabel), findsNothing);
        expect(find.text(arLabel), findsOneWidget);
        expect(railTooltips, findsOneWidget);

        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pump();
        expect(railTooltips, findsNothing);
        expect(find.text(outsideLabel), findsOneWidget);

        await mouse.removePointer();
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'a focused rail control survives a touch tap that closes its tooltip',
      (tester) async {
        KubusPlace? pressed;
        await pumpWithIsland(
          tester,
          desktop(onPressed: (place) => pressed = place),
          size: const Size(1440, 900),
          locale: const Locale('en'),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Family.
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Map.
        await tester.pump();
        final target = cell(KubusPlace.map);
        final recognizer = find.descendant(
          of: target,
          matching: find.byType(GestureDetector),
        );
        final before = tester.element(recognizer);
        expect(find.text('Map'), findsOneWidget);

        final touch = await tester.startGesture(
          tester.getCenter(target),
          kind: PointerDeviceKind.touch,
        );
        await tester.pump();
        final duringPress = tester.element(recognizer);
        await touch.up();
        await tester.pumpAndSettle();

        expect(pressed, KubusPlace.map);
        expect(find.text('Map'), findsNothing);
        expect(identical(before, duringPress), isTrue);
        expect(identical(before, tester.element(recognizer)), isTrue);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'a focused rail control survives a touch hold that opens the places panel',
      (tester) async {
        var opened = 0;
        await pumpWithIsland(
          tester,
          desktop(onOpen: () => opened++),
          size: const Size(1440, 900),
          locale: const Locale('en'),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Family.
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Map.
        await tester.pump();
        final target = cell(KubusPlace.map);
        final recognizer = find.descendant(
          of: target,
          matching: find.byType(GestureDetector),
        );
        final before = tester.element(recognizer);

        final touch = await tester.startGesture(
          tester.getCenter(target),
          kind: PointerDeviceKind.touch,
        );
        await tester.pump(const Duration(milliseconds: 600));
        final afterHold = tester.element(recognizer);
        await touch.up();
        await tester.pumpAndSettle();

        expect(opened, 1);
        expect(find.text('Map'), findsNothing);
        expect(identical(before, afterHold), isTrue);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'the latest hover or focus owns the only visible rail tooltip',
      (tester) async {
        const delay = Duration(milliseconds: 400);
        await pumpWithIsland(
          tester,
          Builder(
            builder: (context) => TooltipTheme(
              data: TooltipTheme.of(context).copyWith(waitDuration: delay),
              child: desktop(),
            ),
          ),
          size: const Size(1440, 900),
          locale: const Locale('en'),
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(cell(KubusPlace.community)));
        await tester.pump(delay);
        expect(find.text('Community'), findsOneWidget);

        // Family, Map, AR. The pointer remains over Community throughout.
        for (var i = 0; i < 3; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(FocusManager.instance.primaryFocus!.rect,
            tester.getRect(cell(KubusPlace.ar)));
        expect(find.text('Community'), findsNothing);
        expect(find.text('AR'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
              (widget) => widget is Text && widget.data != null),
          findsOneWidget,
        );

        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('AR'), findsOneWidget);
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
        expect(find.text('AR'), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets('disposing an open rail tooltip removes its overlay and timer',
        (tester) async {
      await pumpWithIsland(
        tester,
        desktop(),
        size: const Size(1440, 900),
        locale: const Locale('en'),
      );
      expect(
        find.descendant(
          of: cell(KubusPlace.community),
          matching: find.byType(OverlayPortal),
        ),
        findsOneWidget,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(cell(KubusPlace.community)));
      await tester.pump();
      expect(find.text('Community'), findsOneWidget);
      await mouse.moveTo(Offset.zero);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Community'), findsNothing);
      expect(tester.takeException(), isNull);
      await mouse.removePointer();
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets(
      'escape, context menu and route changes dismiss side tooltips',
      (tester) async {
        await pumpWithIsland(
          tester,
          desktop(),
          size: const Size(1440, 900),
          locale: const Locale('en'),
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: Offset.zero);

        Future<void> hoverCommunity() async {
          await mouse.moveTo(tester.getCenter(cell(KubusPlace.community)));
          await tester.pump();
          expect(find.text('Community'), findsOneWidget);
        }

        await hoverCommunity();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Community'), findsNothing);

        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 150));
        await hoverCommunity();
        await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
        await tester.pumpAndSettle();
        expect(find.text('Community'), findsNothing);

        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 150));
        await hoverCommunity();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(find.text('Community'), findsNothing);

        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 150));
        await hoverCommunity();
        final route = ModalRoute.of(tester.element(cell(KubusPlace.home)))!;
        appRouteObserver.didPush(
          MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
          route,
        );
        await tester.pumpAndSettle();
        expect(find.text('Community'), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets('right click hides the side tooltip as it opens the panel',
        (tester) async {
      var opened = 0;
      await pumpWithIsland(
        tester,
        desktop(onOpen: () => opened++),
        size: const Size(1440, 900),
        locale: const Locale('en'),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(cell(KubusPlace.map)));
      await tester.pump();
      expect(find.text('Map'), findsOneWidget);

      await tester.tap(
        cell(KubusPlace.map),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(find.text('Map'), findsNothing);
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 150));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('side tooltip geometry and style match the committed baseline',
        (tester) async {
      await pumpWithIsland(
        tester,
        desktop(),
        size: const Size(1440, 900),
        locale: const Locale('en'),
      );
      for (final place in [KubusPlace.community, KubusPlace.ar]) {
        expect(
          find.descendant(
            of: cell(place),
            matching: find.byType(OverlayPortal),
          ),
          findsOneWidget,
          reason: '${place.name} owns an OverlayPortal',
        );
      }
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(cell(KubusPlace.community)));
      await tester.pump();
      final communityBox = tooltipBounds(tester, 'Community');
      final communityStyle = tester
          .renderObject<RenderParagraph>(find.text('Community'))
          .text
          .style;
      const expectedStyle = TextStyle(
        color: Color.fromARGB(255, 244, 245, 242),
        fontFamily: 'Sofia Sans',
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.4,
      );
      expect(communityBox.left, 113);
      expect(communityBox.top, 324);
      expect(communityBox.right, closeTo(205.9, 0.02));
      expect(communityBox.bottom, 354);
      expect(communityStyle, expectedStyle);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Family.
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Map.
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab); // AR.
      await tester.pump();
      final arBox = tooltipBounds(tester, 'AR');
      final arStyle =
          tester.renderObject<RenderParagraph>(find.text('AR')).text.style;
      expect(arBox.left, 113);
      expect(arBox.top, 276);
      expect(arBox.right, closeTo(147, 0.001));
      expect(arBox.bottom, closeTo(306, 0.001));
      expect(arStyle, expectedStyle);
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 200));
      await mouse.removePointer();
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    test('an oversized side tooltip stays at the top of a short overlay', () {
      final offset = KubusPressable.sideTooltipOffset(
        const TooltipPositionContext(
          target: Offset(45, 24),
          targetSize: Size(48, 48),
          tooltipSize: Size(120, 120),
          overlaySize: Size(900, 48),
          verticalOffset: 0,
        ),
      );

      expect(offset, const Offset(90, 0));
    });

    testWidgets(
      'a 200 percent side tooltip fits the 900 px overlay when it can',
      (tester) async {
        const label = 'Notifications at 200 percent text';

        await pumpWithIsland(
          tester,
          Scaffold(
            body: Stack(
              children: [
                Positioned(
                  top: 80,
                  right: 40,
                  child: KubusPressable(
                    key: const ValueKey('wide-tooltip-control'),
                    label: label,
                    tooltip: label,
                    sideTooltip: true,
                    onPressed: () {},
                    child: const SizedBox.square(
                      dimension: 48,
                      child: Icon(Icons.more_horiz),
                    ),
                  ),
                ),
              ],
            ),
          ),
          size: const Size(900, 280),
          textScale: 2,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(tester.takeException(), isNull);
        final box = tooltipBounds(tester, label);
        final overlay = const Rect.fromLTWH(0, 0, 900, 280);
        final cellRect = tester.getRect(
          find.byKey(const ValueKey('wide-tooltip-control')),
        );
        expect(box.left, greaterThanOrEqualTo(overlay.left));
        expect(box.right, lessThanOrEqualTo(overlay.right));
        expect(box.overlaps(cellRect), isFalse);

        const target = Rect.fromLTWH(21, 116, 48, 48);
        final fallback = KubusPressable.sideTooltipOffset(
          const TooltipPositionContext(
            target: Offset(45, 140),
            targetSize: Size(48, 48),
            tooltipSize: Size(1000, 240),
            overlaySize: Size(900, 280),
            verticalOffset: 0,
          ),
        );
        expect(
          Rect.fromLTWH(fallback.dx, fallback.dy, 1000, 240).overlaps(target),
          isFalse,
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets('a right click opens everything', (tester) async {
      var opened = 0;
      await pumpWithIsland(tester, desktop(onOpen: () => opened++), size: size);
      await tester.tap(cell(KubusPlace.map), buttons: kSecondaryButton);
      expect(opened, 1);
    });

    testWidgets('a short window can scroll to the fifth target',
        (tester) async {
      KubusPlace? pressed;
      await pumpWithIsland(
        tester,
        desktop(onPressed: (place) => pressed = place),
        size: const Size(1024, 280),
      );
      final target = cell(KubusPlace.profile);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(target).dy, lessThanOrEqualTo(280));
      await tester.tap(target);
      expect(pressed, KubusPlace.profile);
    });

    testWidgets('a low window drops the second island', (tester) async {
      for (final (height, islands) in const [
        (900.0, 2),
        (700.0, 2),
        (560.0, 1),
        (420.0, 1),
      ]) {
        await pumpWithIsland(
          tester,
          desktop(selected: {KubusPlace.community}),
          size: Size(1200, height),
          profile: signedInProfile(accountId: 'user-a'),
        );
        expect(find.byType(KubusIsland), findsNWidgets(islands),
            reason: '$height');
        expect(find.text('Community'), findsNothing, reason: '$height');
        final last = tester.getRect(find.byType(KubusIsland).last);
        expect(last.bottom, lessThanOrEqualTo(height - 21));
        expect(
          tester.getRect(find.byType(KubusIsland).first).top,
          greaterThanOrEqualTo(
            tester.getRect(find.byKey(const Key('family_square'))).bottom + 8,
          ),
        );
      }
    });
  });

  group('held open on desktop', () {
    const size = Size(1440, 900);

    Future<void> open(
      WidgetTester tester, {
      Set<KubusPlace> selected = const {KubusPlace.home},
      ValueChanged<KubusPlace?>? chosen,
      bool signedIn = true,
      int messages = 0,
      Locale locale = const Locale('en'),
    }) async {
      await pumpWithIsland(
        tester,
        opener(selected, chosen ?? (_) {}),
        size: size,
        locale: locale,
        messages: messages,
        profile: signedIn ? signedInProfile(accountId: 'user-a') : null,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    for (final locale in const [Locale('en'), Locale('sl')]) {
      testWidgets('every place by name in ${locale.languageCode}',
          (tester) async {
        await open(tester, locale: locale, messages: 2);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(KubusIslandPanel)),
        )!;
        final panel = tester.getRect(find.byType(KubusIslandPanel));
        expect((panel.left, panel.width), (40, 280));
        expect(panel.center.dy, closeTo(450, 0.5));
        expect(panel.height, lessThanOrEqualTo(858));

        final labels = locale.languageCode == 'sl'
            ? [
                'Zemljevid',
                'AR',
                'Skupnost',
                'Domov',
                'Profil',
                'Umetniški studio',
                'Institucijsko središče',
                'Node',
                'Shranjeno',
                'Vabila',
                'Obvestila',
                'Nastavitve',
                'Denarnica',
                'Digitalne izdaje',
                'Upravljanje'
              ]
            : [
                'Map',
                'AR',
                'Community',
                'Home',
                'Profile',
                'Artist studio',
                'Institution hub',
                'Node',
                'Saved',
                'Invites',
                'Notifications',
                'Settings',
                'Wallet',
                'Digital editions',
                'Governance'
              ];
        for (final (i, place) in KubusPlace.values.indexed) {
          if (!labs && i >= 12) {
            expect(row(place), findsNothing);
            expect(find.text(labels[i]), findsNothing);
            expect(find.bySemanticsLabel(labels[i]), findsNothing);
            continue;
          }
          expect(row(place), findsOneWidget, reason: place.name);
          expect(
            find.descendant(
              of: row(place),
              matching: find.text(labels[i]),
            ),
            findsOneWidget,
          );
        }
        for (final group in KubusPlaceGroup.values) {
          expect(
              find.text(group.label(l10n)),
              !labs && group == KubusPlaceGroup.labs
                  ? findsNothing
                  : findsOneWidget);
        }
        expect(
          find.descendant(
            of: row(KubusPlace.community),
            matching: find.text('2'),
          ),
          findsOneWidget,
        );
        final identity = find.text('@fixture');
        expect(tester.getSemantics(row(KubusPlace.profile)).label,
            contains('Fixture @fixture'));
        expect(
            tester.getRect(row(KubusPlace.profile)).right -
                tester.getRect(identity).right,
            13);
        expect(identity, findsOneWidget);
        expect(tester.widget<Text>(identity).maxLines, isNull);
        expect(tester.renderObject<RenderParagraph>(identity).didExceedMaxLines,
            isFalse);
        expect(find.byType(KubusFamilyWord), findsNWidgets(5));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a visitor sees what needs an account, with a lock',
        (tester) async {
      final handle = tester.ensureSemantics();
      KubusPlace? picked;
      await open(tester, signedIn: false, chosen: (place) => picked = place);

      for (final place in KubusPlace.values
          .where((p) => p != KubusPlace.invites && (labs || p.index < 12))) {
        expect(
          find.descendant(
            of: row(place),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is KubusIcon && widget.glyph == KubusGlyph.lock,
            ),
          ),
          const {
            KubusPlace.studio,
            KubusPlace.institution,
            KubusPlace.node,
            KubusPlace.saved,
            KubusPlace.editions,
            KubusPlace.governance
          }.contains(place)
              ? findsOneWidget
              : findsNothing,
          reason: place.name,
        );
      }
      expect(row(KubusPlace.invites), findsNothing);
      expect(
        tester.getSemantics(row(KubusPlace.studio)).label,
        'Artist studio, Sign in',
      );
      await tester.tap(row(KubusPlace.studio));
      await tester.pumpAndSettle();
      expect(picked, KubusPlace.studio);
      handle.dispose();
    });

    testWidgets(
        'the current place has the focus and the keyboard goes on from it',
        (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      KubusPlace? picked;
      await open(tester, chosen: (place) => picked = place);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, KubusPlace.profile);
    });

    testWidgets('Escape and a press beside it close it with nothing chosen',
        (tester) async {
      var answers = 0;
      await open(tester, chosen: (place) {
        expect(place, isNull);
        answers++;
      });
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(1000, 400));
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsNothing);
      expect(answers, 2);
    });
  });

  testWidgets('island barrier uses family ground and ink at the board alphas',
      (tester) async {
    for (final brightness in Brightness.values) {
      await pumpWithIsland(tester, phone(), brightness: brightness);
      final context = tester.element(cell(KubusPlace.map));
      final colors = KubusFamilyColors.of(context);
      expect(
        kubusIslandBarrier(context),
        brightness == Brightness.dark
            ? colors.ground.withAlpha(166)
            : colors.ink.withAlpha(89),
      );
    }
  });

  testWidgets('the island is ink in both themes, on the solid offset block',
      (tester) async {
    for (final brightness in Brightness.values) {
      final colors = brightness == Brightness.dark
          ? KubusFamilyColors.dark
          : KubusFamilyColors.light;
      await pumpWithIsland(tester, phone(), brightness: brightness);
      final icon = tester.widget<KubusIcon>(
        find.descendant(
          of: cell(KubusPlace.home),
          matching: find.byType(KubusIcon),
        ),
      );
      expect(icon.color, colors.islandRest);
      final current = tester.widget<KubusIcon>(
        find.descendant(
          of: cell(KubusPlace.map),
          matching: find.byType(KubusIcon),
        ),
      );
      expect(current.color, colors.ink);
      expect(
        find.descendant(
          of: find.byType(KubusIsland),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
    }
  });
}
