import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/features/map/shared/gang_presence.dart';
import 'package:art_kubus/features/map/shared/gang_tip_dismissal_store.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/widgets/map/gang_tip_overlay.dart';
import 'package:art_kubus/widgets/map/marker_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';

final String? _frameRoot = Platform.environment['KUBUS_GANG_FRAMES'];

class _GangFrameScenario {
  const _GangFrameScenario({
    required this.name,
    required this.modelKey,
    required this.animals,
    this.showGang = true,
    this.locale = 'en',
    this.tip = false,
    this.dismissed = false,
  });

  final String name;
  final String modelKey;
  final List<GangAnimal> animals;
  final bool showGang;
  final String locale;
  final bool tip;
  final bool dismissed;
}

void main() {
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    final folder = _frameRoot;
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  testWidgets(
    'gang still frames for the museum and open gallery',
    (tester) async {
      final folder = _frameRoot!;
      final themeProvider = ThemeProvider();
      addTearDown(themeProvider.dispose);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const sizes = <Size>[Size(390, 844), Size(1440, 900)];
      final day = DateTime(2026, 12, 25);
      final scenarios = <_GangFrameScenario>[
        const _GangFrameScenario(
          name: 'billy',
          modelKey: 'museum-1',
          animals: <GangAnimal>[GangAnimal.billy],
        ),
        const _GangFrameScenario(
          name: 'rolli',
          modelKey: 'museum-1',
          animals: <GangAnimal>[GangAnimal.rolli],
        ),
        const _GangFrameScenario(
          name: 'both',
          modelKey: 'museum-1',
          animals: <GangAnimal>[GangAnimal.billy, GangAnimal.rolli],
        ),
        const _GangFrameScenario(
          name: 'tip-open',
          modelKey: 'museum-1',
          animals: <GangAnimal>[GangAnimal.billy],
          tip: true,
        ),
        const _GangFrameScenario(
          name: 'tip-closed',
          modelKey: 'museum-1',
          animals: <GangAnimal>[GangAnimal.billy],
          tip: true,
          dismissed: true,
        ),
        const _GangFrameScenario(
          name: 'slovene',
          modelKey: 'museum-1',
          animals: <GangAnimal>[GangAnimal.rolli],
          locale: 'sl',
          tip: true,
        ),
        const _GangFrameScenario(
          name: 'switch-off',
          modelKey: 'museum-1',
          animals: <GangAnimal>[GangAnimal.billy],
          showGang: false,
        ),
        const _GangFrameScenario(
          name: 'gallery-billy',
          modelKey: 'gallery-1',
          animals: <GangAnimal>[GangAnimal.billy],
        ),
        const _GangFrameScenario(
          name: 'gallery-rolli',
          modelKey: 'gallery-1',
          animals: <GangAnimal>[GangAnimal.rolli],
        ),
        const _GangFrameScenario(
          name: 'gallery-both',
          modelKey: 'gallery-1',
          animals: <GangAnimal>[GangAnimal.billy, GangAnimal.rolli],
        ),
        const _GangFrameScenario(
          name: 'gallery-tip-open',
          modelKey: 'gallery-1',
          animals: <GangAnimal>[GangAnimal.billy],
          tip: true,
        ),
        const _GangFrameScenario(
          name: 'gallery-tip-closed',
          modelKey: 'gallery-1',
          animals: <GangAnimal>[GangAnimal.rolli],
          tip: true,
          dismissed: true,
        ),
        const _GangFrameScenario(
          name: 'gallery-slovene',
          modelKey: 'gallery-1',
          animals: <GangAnimal>[GangAnimal.rolli],
          locale: 'sl',
          tip: true,
        ),
        const _GangFrameScenario(
          name: 'gallery-switch-off',
          modelKey: 'gallery-1',
          animals: <GangAnimal>[GangAnimal.billy],
          showGang: false,
        ),
      ];

      for (final brightness in <Brightness>[
        Brightness.light,
        Brightness.dark
      ]) {
        final dark = brightness == Brightness.dark;
        final sheet =
            (await tester.runAsync(() => MarkerModelSheet.load(dark)))!;
        for (final size in sizes) {
          tester.view.physicalSize = size;
          for (final scenario in scenarios) {
            final locale = Locale(scenario.locale);
            SharedPreferences.setMockInitialValues(<String, Object>{});
            final venueId = 'gang-visual-${scenario.modelKey}';
            if (scenario.dismissed) {
              await GangTipDismissalStore().dismiss(venueId, day);
            }
            final animals = scenario.showGang &&
                    gangStepOffsetsForModel(scenario.modelKey) != null &&
                    scenario.animals.length <=
                        gangStepOffsetsForModel(scenario.modelKey)!.length
                ? scenario.animals
                : const <GangAnimal>[];
            final anchor = ValueNotifier<Offset?>(
              Offset(size.width / 2, size.height * 0.66),
            );
            final cardWidth = size.width < 700 ? size.width - 32 : 420.0;
            final cardHeight = size.width < 700 ? 116.0 : 124.0;
            final cardTop = size.height - cardHeight - 24;
            final cardLayout = ValueNotifier<GangTipOverlayCardLayout?>(
              GangTipOverlayCardLayout(
                selectionToken: 1,
                rect: Rect.fromLTWH(
                  (size.width - cardWidth) / 2,
                  cardTop,
                  cardWidth,
                  cardHeight,
                ),
              ),
            );
            final showGang = ValueNotifier<bool>(scenario.showGang);
            final repaintKey = GlobalKey();

            await tester.pumpWidget(
              MaterialApp(
                locale: locale,
                theme:
                    dark ? themeProvider.darkTheme : themeProvider.lightTheme,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: size,
                    devicePixelRatio: 1,
                    disableAnimations: true,
                    accessibleNavigation: true,
                  ),
                  child: child!,
                ),
                home: Builder(
                  builder: (context) {
                    final l10n = AppLocalizations.of(context)!;
                    final plainFact = gangPlainFactForVisitorAccess(
                      admission: scenario.name == 'switch-off' ? 'free' : null,
                      openingHoursText: null,
                      admissionLabel: l10n.institutionDetailAdmission,
                      freeLabel: l10n.institutionDetailAdmissionFree,
                      paidLabel: l10n.institutionDetailAdmissionPaid,
                      mixedLabel: l10n.institutionDetailAdmissionMixed,
                      openingHoursLabel: l10n.institutionDetailOpeningHours,
                    );
                    final tip = scenario.tip
                        ? gangTipContentFor(
                            animals: animals,
                            fact: GangVenueFact.noHours,
                            plainFact: plainFact,
                            l10n: l10n,
                          )
                        : null;
                    const buildingWidth = 176.0;
                    const cell = buildingWidth * 0.24 / 95;
                    const spriteWidth = cell * gangSpriteWidthCells;
                    const spriteHeight = cell * gangSpriteHeightCells;
                    final steps = gangStepOffsetsForModel(scenario.modelKey) ??
                        const <(double, double)>[];

                    return RepaintBoundary(
                      key: repaintKey,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(
                            painter: _StreetFramePainter(
                              Theme.of(context).colorScheme,
                            ),
                          ),
                          Positioned(
                            left: (size.width - buildingWidth) / 2,
                            top: size.height * 0.66 - buildingWidth,
                            width: buildingWidth,
                            height: buildingWidth,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: FittedBox(
                                      child: sheet
                                          .drawing('${scenario.modelKey}-mid')),
                                ),
                                for (var index = 0;
                                    index < animals.length;
                                    index += 1)
                                  Positioned(
                                    left: buildingWidth / 2 +
                                        steps[index].$1 * buildingWidth -
                                        gangSpriteFootCell(animals[index]).$1 *
                                            cell,
                                    top: buildingWidth +
                                        steps[index].$2 * buildingWidth -
                                        gangSpriteFootCell(animals[index]).$2 *
                                            cell,
                                    width: spriteWidth,
                                    height: spriteHeight,
                                    child: Image.asset(
                                      gangSpriteAssetPath(animals[index]),
                                      filterQuality: FilterQuality.none,
                                      fit: BoxFit.fill,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Positioned(
                            left: (size.width - cardWidth) / 2,
                            top: cardTop,
                            width: cardWidth,
                            height: cardHeight,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surface,
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.commonInstitution,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(plainFact),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (tip != null)
                            GangTipOverlay(
                              key: ValueKey<String>(
                                'gang_visual_tip:${scenario.name}',
                              ),
                              venueId: venueId,
                              selectionToken: 1,
                              text: tip.text,
                              localDay: day,
                              buildingHeightPx:
                                  buildingWidth * gangBuildingDrawnHeight,
                              anchor: anchor,
                              cardLayout: cardLayout,
                              showGang: showGang,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.runAsync(() async {
              for (final element in find.byType(Image).evaluate()) {
                await precacheImage((element.widget as Image).image, element);
              }
            });
            await tester.pumpAndSettle();

            final boundary = tester
                .renderObject<RenderRepaintBoundary>(find.byKey(repaintKey));
            final mode = size.width < 700 ? 'phone' : 'desktop';
            final file = File(
              '$folder${Platform.pathSeparator}${scenario.modelKey}-'
              '${scenario.name}-$mode-${brightness.name}-${scenario.locale}.png',
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 1);
              final png =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              file.writeAsBytesSync(png!.buffer.asUint8List());
              image.dispose();
            });
            anchor.dispose();
            cardLayout.dispose();
            showGang.dispose();
          }
        }
      }
    },
    // Set KUBUS_GANG_FRAMES to write the responsive gang frames.
    skip: _frameRoot == null,
  );
}

class _StreetFramePainter extends CustomPainter {
  const _StreetFramePainter(this.colors);

  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = colors.surfaceContainerLow);
    final street = Paint()
      ..color = colors.surface
      ..strokeWidth = 26;
    final edge = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    for (var row = 1; row < 6; row += 1) {
      final y = size.height * row / 6;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), street);
      canvas.drawLine(Offset(0, y - 13), Offset(size.width, y - 13), edge);
      canvas.drawLine(Offset(0, y + 13), Offset(size.width, y + 13), edge);
    }
    canvas.drawLine(
      Offset(size.width * 0.18, 0),
      Offset(size.width * 0.78, size.height),
      street,
    );
    canvas.drawLine(
      Offset(size.width * 0.18, 0),
      Offset(size.width * 0.78, size.height),
      edge,
    );
  }

  @override
  bool shouldRepaint(covariant _StreetFramePainter oldDelegate) =>
      oldDelegate.colors != colors;
}
