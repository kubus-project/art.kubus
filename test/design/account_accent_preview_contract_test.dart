import 'dart:ui' show Tristate;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color first, Color second) {
  final values = [first.computeLuminance(), second.computeLuminance()]..sort();
  return (values.last + 0.05) / (values.first + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stored accent stays exact while decorative shades meet contrast',
      () async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await pumpEventQueue();

    final choices = ThemeProvider.availableAccentColors;
    for (final (index, choice) in choices.indexed) {
      // Move away first so even the provider's default is actually persisted.
      await provider.setAccentColor(choices[(index + 1) % choices.length]);
      await provider.setAccentColor(choice);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getInt('accent_color'), choice.toARGB32());
      expect(provider.selectedAccentChoice, choice);

      for (final brightness in Brightness.values) {
        await provider.setThemeMode(
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        );
        final theme = brightness == Brightness.dark
            ? provider.darkTheme
            : provider.lightTheme;
        final roles = theme.extension<KubusColorRoles>()!;

        // userAccent continues to expose the provider's established value;
        // the decorative surface is a separate, contrast-resolved token.
        expect(roles.userAccent, provider.accentColor);
        expect(
          roles.active,
          brightness == Brightness.dark
              ? KubusColorRoles.dark.active
              : KubusColorRoles.light.active,
        );
        expect(
          roles.focus,
          brightness == Brightness.dark
              ? KubusColorRoles.dark.focus
              : KubusColorRoles.light.focus,
        );
        expect(_contrast(roles.userAccentSurface, roles.ground),
            greaterThanOrEqualTo(3));
        expect(_contrast(roles.userAccentSurface, roles.foreground),
            greaterThanOrEqualTo(4.5));

        final outgoing = conversationMessageBubbleColor(roles, isMine: true);
        final incoming = conversationMessageBubbleColor(roles, isMine: false);
        expect(incoming, roles.surfaceRaised);
        expect(outgoing, isNot(roles.surfaceRaised));
        expect(
            _contrast(outgoing, roles.foreground), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('any stored value resolves to an opaque, readable shade', () {
    for (final base in [KubusColorRoles.light, KubusColorRoles.dark]) {
      for (final stored in <Color>[
        const Color(0x00FFFFFF),
        const Color(0x00000000),
        const Color(0x40FF0000),
        const Color(0x80FFFFFF),
        const Color(0xFFFFFFFF),
        const Color(0xFF000000),
        base.ground,
        base.foreground,
      ]) {
        final roles = base.copyWith(userAccent: stored);
        final shade = roles.userAccentSurface;
        expect(shade.a, 1, reason: '$stored');
        expect(_contrast(shade, roles.ground), greaterThanOrEqualTo(3),
            reason: '$stored');
        expect(_contrast(shade, roles.foreground), greaterThanOrEqualTo(4.5),
            reason: '$stored');
        expect(roles.userAccent, stored);
      }
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('without a choice nothing is tinted, ${brightness.name}',
        (tester) async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final provider = ThemeProvider();
      addTearDown(provider.dispose);
      await tester.pump();
      await provider.setThemeMode(
        brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      );
      final theme = brightness == Brightness.dark
          ? provider.darkTheme
          : provider.lightTheme;
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Column(children: [
            KubusCube(
              item: KubusCubeItem.person(
                label: 'Person',
                photo: const ColoredBox(color: Color(0xFFB7C8D0)),
                onPressed: () {},
              ),
              width: 88,
            ),
            KubusIsland(
              entries: [
                for (final place in KubusPlace.main)
                  KubusIslandEntry(
                    place: place,
                    label: place.name,
                    selected: place == KubusPlace.home,
                  ),
              ],
              axis: Axis.horizontal,
              onPressed: (_) {},
              onOpen: () {},
              semanticLabel: 'Main navigation',
            ),
          ]),
        ),
      ));
      await tester.pump();
      final offset =
          KubusFamilyColors.of(tester.element(find.byType(KubusIsland))).offset;
      final painters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((paint) => paint.painter)
          .toList();
      expect(
        painters.whereType<KubusOffsetBlockPainter>().map((p) => p.block),
        everyElement(offset),
      );
      expect(painters.whereType<KubusOffsetBlockPainter>(), isNotEmpty);
      expect(painters.whereType<KubusCubePainter>().single.top, offset);
      expect(theme.extension<KubusColorRoles>()!.chosenAccentSurface, isNull);
    });
  }

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    for (final brightness in Brightness.values) {
      for (final accent in [
        ThemeProvider.availableAccentColors[3],
        ThemeProvider.availableAccentColors[6],
      ]) {
        testWidgets(
            'accent reaches intended surfaces at ${size.width.toInt()} ${brightness.name} '
            '${accent.toARGB32().toRadixString(16)}', (tester) async {
          SharedPreferences.setMockInitialValues(const <String, Object>{});
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final provider = ThemeProvider();
          addTearDown(provider.dispose);
          await tester.pump();
          await provider.setThemeMode(
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          );
          await provider.setAccentColor(accent);
          final theme = brightness == Brightness.dark
              ? provider.darkTheme
              : provider.lightTheme;

          final selectedEntries = [
            for (final place in KubusPlace.main)
              KubusIslandEntry(
                place: place,
                label: place.name,
                selected: place == KubusPlace.home,
                unread: place == KubusPlace.community ? 3 : 0,
                unreadLabel: place == KubusPlace.community ? '3 unread' : null,
              ),
          ];
          final islandAxis =
              size.width >= 900 ? Axis.vertical : Axis.horizontal;
          final neutralOffsetKey = const Key('neutral_offset');

          final semantics = tester.ensureSemantics();
          try {
            await tester.pumpWidget(
              MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: theme,
                locale: const Locale('en'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  body: Stack(
                    children: [
                      Positioned(
                        left: 16,
                        top: 16,
                        child: KubusOffsetBlock(
                          key: neutralOffsetKey,
                          child: const SizedBox.square(dimension: 32),
                        ),
                      ),
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            KubusCube(
                              item: KubusCubeItem.person(
                                label: 'Person',
                                photo: const ColoredBox(
                                  color: Color(0xFFB7C8D0),
                                ),
                                onPressed: () {},
                              ),
                              width: 88,
                            ),
                            const SizedBox(width: 34),
                            KubusCube(
                              item: KubusCubeItem.place(
                                label: 'Place',
                                glyph: KubusPlace.home.glyph,
                                onPressed: () {},
                              ),
                              width: 88,
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: islandAxis == Axis.vertical ? 24 : null,
                        bottom: islandAxis == Axis.horizontal ? 24 : null,
                        top: islandAxis == Axis.vertical ? 24 : null,
                        right: islandAxis == Axis.horizontal ? 0 : null,
                        child: KubusIsland(
                          entries: selectedEntries,
                          axis: islandAxis,
                          onPressed: (_) {},
                          onOpen: () {},
                          semanticLabel: 'Main navigation',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pump();

            final roles = theme.extension<KubusColorRoles>()!;
            final paints =
                tester.widgetList<CustomPaint>(find.byType(CustomPaint));
            final blockPainters = paints
                .map((paint) => paint.painter)
                .whereType<KubusOffsetBlockPainter>()
                .toList();
            expect(
              blockPainters.any((painter) =>
                  painter.plate == roles.ground &&
                  painter.block ==
                      KubusFamilyColors.of(
                        tester.element(find.byKey(neutralOffsetKey)),
                      ).offset),
              isTrue,
              reason: 'unrelated floating offsets stay neutral',
            );
            expect(
              blockPainters.any((painter) =>
                  painter.plate ==
                      KubusFamilyColors.of(
                        tester.element(find.byType(KubusIsland)),
                      ).ink &&
                  painter.block == roles.userAccentSurface),
              isTrue,
              reason: 'only the persistent island offset follows the choice',
            );

            final cubePainters = paints
                .map((paint) => paint.painter)
                .whereType<KubusCubePainter>()
                .toList();
            expect(cubePainters.map((painter) => painter.top),
                contains(roles.userAccentSurface));
            expect(
              cubePainters.map((painter) => painter.top),
              contains(
                KubusFamilyColors.of(
                  tester.element(find.byType(KubusIsland)),
                ).offset,
              ),
            );

            final island = tester.widget<KubusIsland>(find.byType(KubusIsland));
            expect(
              island.entries.singleWhere((entry) => entry.selected).place,
              KubusPlace.home,
            );
            final selectedSemantics = tester
                .getSemantics(find.byKey(const Key('island_home')))
                .getSemanticsData();
            expect(selectedSemantics.label, 'home');
            expect(
              selectedSemantics.flagsCollection.isSelected,
              Tristate.isTrue,
            );

            final unread = tester.widget<KubusUnreadSquare>(
              find.byType(KubusUnreadSquare),
            );
            expect(
              unread.ring,
              KubusFamilyColors.of(tester.element(find.byType(KubusIsland)))
                  .ink,
            );
            final unreadSemantics = tester
                .getSemantics(find.byKey(const Key('island_community')))
                .getSemanticsData();
            expect(unreadSemantics.label, 'community, 3 unread');
            final unreadDecoration = tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: find.byType(KubusUnreadSquare),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration as BoxDecoration;
            expect(unreadDecoration.color, KubusFamilyColors.light.active);
            expect(
              unreadDecoration.border!.top.color,
              KubusFamilyColors.of(tester.element(find.byType(KubusIsland)))
                  .ink,
            );
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }
}
