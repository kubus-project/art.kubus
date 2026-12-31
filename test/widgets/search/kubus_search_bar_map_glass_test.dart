import 'package:art_kubus/widgets/search/kubus_search_result_row.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/search_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_glass_chip.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_focus_ring.dart';
import 'package:art_kubus/widgets/map/kubus_map_glass_surface.dart';
import 'package:art_kubus/widgets/search/kubus_general_search.dart';
import 'package:art_kubus/widgets/search/kubus_search_bar.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(body: Center(child: child)),
  );
}

class _FakeSearchService extends SearchService {
  _FakeSearchService(this.results);

  final List<KubusSearchResult> results;

  @override
  Future<List<KubusSearchResult>> fetchResults({
    required SearchContextSnapshot snapshot,
    required String query,
    required KubusSearchConfig config,
  }) async {
    return results;
  }
}

/// Mirrors the on-map composition: a [KubusGeneralSearch] field plus the
/// floating [KubusSearchResultsOverlay] dropdown. There is no glass variant
/// (owner: no glass anywhere), so the map gets the same flat field.
class _MapSearchHarness extends StatelessWidget {
  const _MapSearchHarness({
    required this.controller,
    required this.themeProvider,
    required this.onResultTap,
  });

  final KubusSearchController controller;
  final ThemeProvider themeProvider;
  final ValueChanged<KubusSearchResult> onResultTap;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ThemeProvider>.value(
      value: themeProvider,
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: KubusGeneralSearch(
                  controller: controller,
                  hintText: 'Search the map',
                  semanticsLabel: 'map_search_input',
                ),
              ),
              KubusSearchResultsOverlay(
                controller: controller,
                minCharsHint: 'Type at least 2 characters',
                onResultTap: onResultTap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('KubusSearchBar over the map', () {
    testWidgets('map field is one flat surface: no BackdropFilter and no sheen',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const KubusSearchBar(
            hintText: 'Search',
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(KubusMapGlassMaterialSheen), findsNothing);
    });

    testWidgets('map field fill shares the hairline box (one boundary)',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 360,
            height: KubusHeaderMetrics.searchBarHeight,
            child: KubusSearchBar(
              hintText: 'Search',
            ),
          ),
        ),
      );

      // The fill is painted by the same box that draws the hairline, so the
      // two can never disagree on size. A separate filled child inside the
      // bordered box sized to the field's own height drew a second outline.
      final box = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byType(KubusSearchBar),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, isNotNull);
      expect(
        tester.getSize(find.byType(AnimatedContainer).first).height,
        KubusHeaderMetrics.searchBarHeight,
      );
      // The app theme's state-specific outlines must not paint inside the
      // field: the TextField draws no border of its own in any state.
      final input = tester.widget<TextField>(find.byType(TextField));
      expect(input.decoration?.enabledBorder, InputBorder.none);
      expect(input.decoration?.focusedBorder, InputBorder.none);
      expect(input.decoration?.disabledBorder, InputBorder.none);
    });

    testWidgets('focused map field paints its own single edge', (tester) async {
      await tester.pumpWidget(_wrap(
        const SizedBox(
          width: 360,
          height: KubusHeaderMetrics.searchBarHeight,
          child: KubusSearchBar(hintText: 'Search'),
        ),
      ));
      final bar = find.byType(KubusSearchBar);
      await tester
          .tap(find.descendant(of: bar, matching: find.byType(TextField)));
      await tester.pump();

      expect(
        find.descendant(of: bar, matching: find.byType(KubusFocusRing)),
        findsNothing,
      );
      final box = tester.widget<AnimatedContainer>(
        find.descendant(of: bar, matching: find.byType(AnimatedContainer)),
      );
      final edge =
          (box.foregroundDecoration! as BoxDecoration).border! as Border;
      expect(edge.top.width, greaterThan(1));
      expect(
        edge.top.color,
        KubusSearchBarStyle.flat(
          KubusColorRoles.of(tester.element(bar)),
        ).focusedBorderColor,
      );
    });

    testWidgets('text and hint share the icon center in a 48px field',
        (tester) async {
      final controller = TextEditingController(text: 'Mural search');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 360,
            height: KubusHeaderMetrics.searchBarHeight,
            child: KubusSearchBar(
              hintText: 'Search',
              controller: controller,
              trailing: const Icon(Icons.close),
            ),
          ),
        ),
      );
      await tester.pump();

      final iconCenter = tester.getCenter(find.byType(KubusIcon));
      final trailingCenter = tester.getCenter(find.byIcon(Icons.close));
      final editable = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      final caret = editable.getLocalRectForCaret(
        TextPosition(offset: controller.selection.baseOffset),
      );
      final renderedTextCenter = editable.localToGlobal(caret.center).dy;
      expect((renderedTextCenter - iconCenter.dy).abs(), lessThan(4));
      expect((renderedTextCenter - trailingCenter.dy).abs(), lessThan(4));

      controller.clear();
      await tester.pump();
      final hintCenter = tester.getCenter(find.text('Search'));
      expect((hintCenter.dy - iconCenter.dy).abs(), lessThan(4));
      expect((hintCenter.dy - trailingCenter.dy).abs(), lessThan(4));
    });

    testWidgets(
        'the flat field preserves hint, input, focus and change/submit '
        'callbacks', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      String? changed;
      String? submitted;

      await tester.pumpWidget(
        _wrap(
          KubusSearchBar(
            hintText: 'Find art',
            controller: controller,
            focusNode: focusNode,
            onChanged: (value) => changed = value,
            onSubmitted: (value) => submitted = value,
          ),
        ),
      );

      // The flat map surface still carries a fully working text field.
      expect(find.byType(KubusMapGlassMaterialSheen), findsNothing);
      expect(find.text('Find art'), findsOneWidget); // hint visible

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      await tester.enterText(find.byType(TextField), 'mural');
      await tester.pump();
      expect(controller.text, 'mural');
      expect(changed, 'mural');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(submitted, 'mural');
    });
  });

  group('KubusSearchResultsOverlay over the map', () {
    testWidgets('dropdown is solid, not glass, and results remain tappable',
        (tester) async {
      final themeProvider = ThemeProvider();
      addTearDown(themeProvider.dispose);
      final controller = KubusSearchController(
        config: const KubusSearchConfig(
          scope: KubusSearchScope.map,
          debounceDuration: Duration.zero,
        ),
        searchService: _FakeSearchService(
          const <KubusSearchResult>[
            KubusSearchResult(
              label: 'Ocean Light',
              kind: KubusSearchResultKind.artwork,
              id: 'art-1',
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      KubusSearchResult? tapped;

      await tester.pumpWidget(
        _MapSearchHarness(
          controller: controller,
          themeProvider: themeProvider,
          onResultTap: (result) => tapped = result,
        ),
      );

      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Ocean');
      await tester.pump();
      await tester.pump();

      // Dropdown is open over the map: result text must sit on a solid
      // surface, so there is neither a backdrop blur nor a translucent sheen
      // inside the overlay for map chips and labels to show through.
      final resultTile =
          find.widgetWithText(KubusSearchResultRow, 'Ocean Light');
      expect(resultTile, findsOneWidget);
      final overlay = find.byType(KubusSearchResultsOverlay);
      expect(
        find.descendant(
          of: overlay,
          matching: find.byType(KubusMapGlassMaterialSheen),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: overlay, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      // Flat map chrome: one hairline rule, no drop shadow lifting the panel.
      expect(
        find.descendant(
          of: overlay,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).boxShadow != null,
          ),
        ),
        findsNothing,
      );

      // Still tappable.
      tester.widget<KubusSearchResultRow>(resultTile).onTap();
      await tester.pumpAndSettle();
      expect(tapped?.id, 'art-1');
    });
  });

  group('KubusGlassChip map glass fallback', () {
    testWidgets('quick filter chip gets the sheen when real blur is off',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          KubusGlassChip(
            label: 'Nearby',
            icon: Icons.near_me,
            active: false,
            enableBlur: false,
            onPressed: () {},
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(KubusMapGlassMaterialSheen), findsOneWidget);
    });

    testWidgets('quick filter chip keeps real blur when available',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          KubusGlassChip(
            label: 'Nearby',
            icon: Icons.near_me,
            active: false,
            enableBlur: true,
            onPressed: () {},
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(KubusMapGlassMaterialSheen), findsNothing);
    });

    // Analytics and spatial chips keep the glass fallback; only the map-aware
    // chips (filter strip, layer chips, discovery card) are flat.
    testWidgets('map-aware chip is one flat surface with blur off',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          KubusGlassChip(
            label: 'Nearby',
            icon: Icons.near_me,
            active: false,
            enableBlur: false,
            useMapAwareGlass: true,
            onPressed: () {},
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(KubusMapGlassMaterialSheen), findsNothing);
      expect(find.text('Nearby'), findsOneWidget);
    });

    testWidgets('map-aware chip is flat even when blur is available',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          KubusGlassChip(
            label: 'Street Art',
            icon: Icons.brush,
            active: true,
            enableBlur: true,
            useMapAwareGlass: true,
            onPressed: () {},
          ),
        ),
      );

      // Map chrome never blurs or sheens, even when the device could blur.
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(KubusMapGlassMaterialSheen), findsNothing);
    });
  });
}
