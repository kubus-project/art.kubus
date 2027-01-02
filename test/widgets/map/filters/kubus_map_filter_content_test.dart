import 'dart:io';
import 'dart:ui' as ui;
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_filter_content.dart';
import 'package:art_kubus/widgets/map/glass/kubus_map_platform_backdrop_mount.dart';
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_header.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The word beside the choices is measured in its own squares.
  setUpAll(QaFontLoader.ensureLoaded);

  // Exhibitions are violet (owner, 11 December); the drawing had kept gold.
  test('the exhibition drawing carries the exhibition colour', () {
    for (final (theme, color) in [
      ('light', KubusColors.exhibitionLight),
      ('dark', KubusColors.exhibitionDark),
    ]) {
      final hex = color.toARGB32().toRadixString(16).substring(2);
      final drawing =
          File('assets/map_filters/exhibition_$theme.svg').readAsStringSync();
      expect(drawing.toLowerCase(), contains('#$hex'), reason: theme);
    }
  });

  testWidgets(
      'bundled layer drawings and stored radius stay visible in map area',
      (tester) async {
    await tester.pumpWidget(_FilterHarness(
        initialState:
            KubusMapFilterState.defaults().copyWith(nearMeRadiusKm: 1)));
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsNWidgets(ArtMarkerType.values.length));
    final layer = find.byKey(const ValueKey('map_filter_artwork'));
    expect(
        tester.getTopLeft(find.text('Artwork')).dx -
            tester.getTopLeft(layer).dx,
        67);
    bool selected(String label) =>
        tester
            .widget<KubusPressable>(find.ancestor(
                of: find.text(label), matching: find.byType(KubusPressable)))
            .selected ==
        true;
    expect(selected('1 km'), isTrue);
    expect(selected('5 km'), isFalse);
    await tester.ensureVisible(find.text('5 km'));
    await tester.tap(find.text('5 km'));
    await tester.pump();
    expect(selected('5 km'), isTrue);
    expect(selected('1 km'), isFalse);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('renders map area and near-me geographic scopes', (tester) async {
    await tester.pumpWidget(const _FilterHarness(initialState: null));
    await tester.pumpAndSettle();

    for (final title in ['Where', 'Found by you', 'Also', 'What to show']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('Map area'), findsOneWidget);
    expect(find.text('Near me'), findsOneWidget);
    // Ruling (coordinator item 4): no count of nothing.
    expect(find.text('Active filters: 0'), findsNothing);
    // As drawn: 34 px under the word, and the names above a choice are quiet.
    final word = tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle));
    expect(word.contentGap, 34);
    expect(
      tester.getTopLeft(find.text('Where')).dy,
      greaterThanOrEqualTo(
          tester.getRect(find.byType(KubusSquareTitle)).bottom),
    );
    final secondary =
        KubusFamilyColors.of(tester.element(find.text('Where'))).secondary;
    for (final title in ['Where', 'Found by you']) {
      expect(tester.widget<Text>(find.text(title)).style?.color, secondary,
          reason: title);
    }
  });

  for (final size in <Size>[const Size(844, 390), const Size(667, 375)]) {
    for (final locale in <String>['en', 'sl']) {
      for (final hasCount in <bool>[false, true]) {
        for (final hasReset in <bool>[false, true]) {
          testWidgets(
              'low wide filters show Where beside the word '
              '(${size.width.toInt()}x${size.height.toInt()}, $locale, '
              'count $hasCount, reset $hasReset)', (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final state = hasReset
                ? KubusMapFilterState.defaults().withScope(KubusMapScope.nearMe)
                : KubusMapFilterState.defaults();
            await tester.pumpWidget(MaterialApp(
              locale: Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: KubusMapFilterContent(
                    state: state,
                    onChanged: (_) {},
                    resultCount: hasCount ? 12 : null,
                    onShow: () {},
                  ),
                ),
              ),
            ));
            await tester.pumpAndSettle();

            final l10n = AppLocalizations.of(
              tester.element(find.byType(KubusMapFilterContent)),
            )!;
            final title = tester.getRect(find.byType(KubusSquareTitle));
            final where = tester.getRect(find.text(l10n.mapFilterWhere));
            final firstChoice = tester.getRect(
              find.text(l10n.mapFilterAreaChoice).hitTestable(),
            );
            final found = tester.getRect(find.text(l10n.mapFilterFoundByYou));
            expect(where.left, greaterThan(title.left + 144));
            expect(where.top, lessThan(title.top + 21));
            // Both first questions stand beside the word.
            expect(found.left, where.left);
            if (hasCount) {
              final count = tester.getRect(
                find.byKey(const ValueKey('map_filter_active_count')),
              );
              expect(count.right, closeTo(size.width - 21, 1));
              expect(count.center.dy, closeTo(where.center.dy, 1));
            }
            if (hasReset) {
              final reset = tester.getRect(find.text(l10n.commonReset));
              expect(reset.right, closeTo(size.width - 21, 1));
              expect(reset.center.dy, closeTo(firstChoice.center.dy, 2));
            } else {
              expect(find.text(l10n.commonReset), findsNothing);
            }
          });
        }
      }
    }
  }

  testWidgets('large text stacks the filter heading and choices in one scroll',
      (tester) async {
    tester.view.physicalSize = const Size(667, 375);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var showed = false;
    await tester.pumpWidget(MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: KubusMapFilterContent(
              state: KubusMapFilterState.defaults(),
              onChanged: (_) {},
              onShow: () => showed = true,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final title = tester.getRect(find.byType(KubusSquareTitle));
    final where = tester.getRect(find.text('Where'));
    expect(where.top, greaterThanOrEqualTo(title.bottom));
    final show = find.text(
      AppLocalizations.of(tester.element(find.byType(KubusMapFilterContent)))!
          .artDetailShowOnMap,
    );
    await tester.ensureVisible(show);
    expect(show.hitTestable(), findsOneWidget);
    await tester.tap(show);
    expect(showed, isTrue);
  });

  testWidgets('desktop sort slot uses a filled choice above Show places',
      (tester) async {
    const sortKey = ValueKey<String>('desktop-sort-slot');
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: KubusMapFilterContent(
            state: KubusMapFilterState.defaults(),
            onChanged: (_) {},
            resultCount: 3,
            onShow: () {},
            aboveShow: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sort by', key: sortKey),
                KubusMapFilterChoice(
                  label: 'Nearest first',
                  selected: true,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byKey(sortKey)))!;
    final show = find.text(l10n.mapFilterShowPlaces(3));
    await tester.ensureVisible(show);
    await tester.pump();
    expect(
      tester.getTopLeft(find.byKey(sortKey)).dy,
      lessThan(tester.getTopLeft(show).dy),
    );
    final choice = find.widgetWithText(KubusMapFilterChoice, 'Nearest first');
    expect(choice, findsOneWidget);
    final colors = KubusFamilyColors.of(tester.element(choice));
    final fill = find.ancestor(
        of: find.text('Nearest first'), matching: find.byType(Container));
    expect(tester.widget<Container>(fill.first).color, colors.ink);
    expect(tester.widget<Text>(find.text('Nearest first')).style?.color,
        colors.ground);
  });

  testWidgets('wide map panel close ink reaches its edge inside the target',
      (tester) async {
    void expectCloseAtEdge(Finder close) {
      final target = tester.getRect(close);
      final ink = tester.getRect(
        find.descendant(
          of: close,
          matching: find.byType(KubusIcon),
        ),
      );
      expect(tester.widget<MapSquare>(close).alignInkToEnd, isTrue);
      expect(target.width, closeTo(48, 0.1));
      expect(ink.right, closeTo(target.right, 0.1));
    }

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: 600,
            child: KubusMapFilterContent(
              state: KubusMapFilterState.defaults(),
              onChanged: (_) {},
              resultCount: 3,
              onShow: () {},
              onClose: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expectCloseAtEdge(find.byType(MapSquare));

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: 600,
          child: KubusNearbyArtPanelHeader(
            layout: KubusNearbyArtPanelLayout.desktopSidePanel,
            titleKey: null,
            measurementKey: null,
            artworkCount: 3,
            discoveryProgress: null,
            viewportScope: false,
            radiusKm: 5,
            useGrid: false,
            sort: KubusNearbyArtSort.nearest,
            onClose: () {},
            onRadiusTap: () {},
            onExpand: null,
            onToggleGrid: () {},
            onSortChanged: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expectCloseAtEdge(find.byType(MapSquare).first);
  });

  testWidgets(
    'scope and discovery choices update exclusively and immediately',
    (tester) async {
      KubusMapFilterState? latest;
      await tester.pumpWidget(
        _FilterHarness(
          initialState: KubusMapFilterState.defaults(),
          onStateChanged: (value) => latest = value,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Near me'));
      await tester.pump();

      expect(latest?.scope, KubusMapScope.nearMe);
      expect(
        find.byKey(const ValueKey<String>('map_filter_radius_slider')),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Found'));
      await tester.tap(find.text('Found'));
      await tester.pump();

      expect(latest?.scope, KubusMapScope.nearMe);
      expect(latest?.discoveryStatus, KubusMapDiscoveryStatus.discovered);

      final allSemantics = tester.getSemantics(
        find.text('All'),
      );
      final discoveredSemantics = tester.getSemantics(
        find.text('Found'),
      );
      expect(
        allSemantics.flagsCollection.isSelected,
        isNot(ui.Tristate.isTrue),
      );
      expect(
        discoveredSemantics.flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
    },
  );

  testWidgets('attributes are independent live toggles', (tester) async {
    KubusMapFilterState? latest;
    await tester.pumpWidget(
      _FilterHarness(
        initialState: KubusMapFilterState.defaults(),
        onStateChanged: (value) => latest = value,
      ),
    );
    await tester.pumpAndSettle();

    await tester
        .ensureVisible(find.byKey(const ValueKey('map_filter_favorites')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('map_filter_ar')));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('map_filter_favorites')),
    );
    await tester.pump();

    expect(latest?.arOnly, isTrue);
    expect(latest?.favoritesOnly, isTrue);
    expect(latest?.activeFilterCount, 2);
    expect(find.text('Active filters: 2'), findsOneWidget);

    final arSemantics = tester.getSemantics(
      find.byKey(const ValueKey<String>('map_filter_ar')),
    );
    expect(arSemantics.flagsCollection.isChecked, ui.CheckedState.isTrue);
  });

  testWidgets('near-me radius is contextual, constrained, and live', (
    tester,
  ) async {
    KubusMapFilterState? latest;
    await tester.pumpWidget(
      _FilterHarness(
        initialState: KubusMapFilterState(
          scope: KubusMapScope.nearMe,
          nearMeRadiusKm: 5,
        ),
        minNearMeRadiusKm: 2,
        maxNearMeRadiusKm: 20,
        onStateChanged: (value) => latest = value,
      ),
    );
    await tester.pumpAndSettle();

    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey<String>('map_filter_radius_slider')),
    );
    expect(slider.min, 2);
    expect(slider.max, 20);
    slider.onChanged!(12.5);
    await tester.pump();

    expect(latest?.nearMeRadiusKm, 12.5);
    expect(find.text('Radius: 12.5 km'), findsOneWidget);

    await tester.tap(find.text('Map area'));
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('map_filter_radius_slider')),
      findsNothing,
    );
  });

  testWidgets('disabled radius preserves context but cannot update', (
    tester,
  ) async {
    await tester.pumpWidget(
      _FilterHarness(
        initialState: KubusMapFilterState(scope: KubusMapScope.nearMe),
        nearMeRadiusEnabled: false,
      ),
    );
    await tester.pumpAndSettle();

    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey<String>('map_filter_radius_slider')),
    );
    expect(slider.onChanged, isNull);
  });

  testWidgets('content layers report count and preserve one visible layer', (
    tester,
  ) async {
    var callbackCount = 0;
    KubusMapFilterState? latest;
    await tester.pumpWidget(
      _FilterHarness(
        initialState: KubusMapFilterState(
          visibleContentLayers: const <ArtMarkerType>{ArtMarkerType.artwork},
        ),
        onStateChanged: (value) {
          callbackCount += 1;
          latest = value;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp('1 of 9 visible')), findsOneWidget);
    final artworkLayer = find.byKey(const ValueKey('map_filter_artwork'));
    await tester.ensureVisible(artworkLayer);
    await tester.pump();
    await tester.tap(artworkLayer);
    await tester.pump();

    expect(callbackCount, 0);
    expect(latest, isNull);
    expect(find.bySemanticsLabel(RegExp('1 of 9 visible')), findsOneWidget);
  });

  testWidgets('layer changes and reset update count without an Apply action', (
    tester,
  ) async {
    KubusMapFilterState? latest;
    await tester.pumpWidget(
      _FilterHarness(
        initialState: KubusMapFilterState.defaults(),
        onStateChanged: (value) => latest = value,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp('9 of 9 visible')), findsOneWidget);
    expect(find.text('Apply'), findsNothing);

    final eventLayer = find.byKey(const ValueKey('map_filter_event'));
    await tester.ensureVisible(eventLayer);
    await tester.pump();
    await tester.tap(eventLayer);
    await tester.pump();
    expect(latest?.visibleContentLayers.length, 8);
    expect(find.bySemanticsLabel(RegExp('8 of 9 visible')), findsOneWidget);
    expect(find.text('Active filters: 1'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('map_filter_reset')),
      findsOneWidget,
    );

    final reset = find.byKey(const ValueKey<String>('map_filter_reset'));
    await tester.ensureVisible(reset);
    await tester.pump();
    await tester.tap(reset);
    await tester.pump();
    expect(latest?.isDefault, isTrue);
    expect(find.bySemanticsLabel(RegExp('9 of 9 visible')), findsOneWidget);
    // R59/9: Reset shows only when something is set.
    expect(
      find.byKey(const ValueKey<String>('map_filter_reset')),
      findsNothing,
    );
  });

  testWidgets('the filter panel lays no blur or backdrop region over the map',
      (tester) async {
    final controller = KubusMapBackdropHostController();
    addTearDown(controller.dispose);

    // The map screens' own composition: a flat plate holding the choices.
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: KubusMapBackdropScope(
          controller: controller,
          child: KubusOffsetBlock(
            child: SingleChildScrollView(
              child: KubusMapFilterContent(
                state: KubusMapFilterState.defaults(),
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(KubusMapFilterContent), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(KubusMapBackdropRegionTracker), findsNothing);
    expect(controller.regionCount, 0);
  });

  testWidgets('360px layout scrolls without horizontal overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const _FilterHarness(initialState: null, width: 360),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('What to show'), findsOneWidget);
    final lastLayer = find.byKey(const ValueKey('map_filter_other'));
    await tester.ensureVisible(lastLayer);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(lastLayer, findsOneWidget);
  });
}

class _FilterHarness extends StatefulWidget {
  const _FilterHarness({
    required this.initialState,
    this.onStateChanged,
    this.nearMeRadiusEnabled = true,
    this.minNearMeRadiusKm = KubusMapFilterState.minNearMeRadiusKm,
    this.maxNearMeRadiusKm = KubusMapFilterState.maxNearMeRadiusKm,
    this.width,
  });

  final KubusMapFilterState? initialState;
  final ValueChanged<KubusMapFilterState>? onStateChanged;
  final bool nearMeRadiusEnabled;
  final double minNearMeRadiusKm;
  final double maxNearMeRadiusKm;
  final double? width;

  @override
  State<_FilterHarness> createState() => _FilterHarnessState();
}

class _FilterHarnessState extends State<_FilterHarness> {
  late KubusMapFilterState state;

  @override
  void initState() {
    super.initState();
    state = widget.initialState ?? KubusMapFilterState.defaults();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SizedBox(
          width: widget.width,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: KubusMapFilterContent(
                state: state,
                nearMeRadiusEnabled: widget.nearMeRadiusEnabled,
                minNearMeRadiusKm: widget.minNearMeRadiusKm,
                maxNearMeRadiusKm: widget.maxNearMeRadiusKm,
                onChanged: (value) {
                  setState(() => state = value);
                  widget.onStateChanged?.call(value);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
