import 'package:art_kubus/features/map/filters/map_filter_state.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/map/map_desktop_chrome.dart';
import 'package:art_kubus/widgets/map/map_result_rows.dart';
import 'package:art_kubus/widgets/map/filters/kubus_map_filter_content.dart';
import 'package:art_kubus/widgets/map/navigation/map_route_sheet.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_header.dart';
import 'package:art_kubus/widgets/map/nearby/kubus_nearby_art_panel_types.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  test('desktop 075, 076 and 120 leave the upright island clear', () {
    final frame = MapDesktopFrame(1440, 125);
    expect(frame.left, 155);
    expect(frame.panelWidth, 324);
    expect(frame.fitsSelection(1440), isTrue);
    expect(MapDesktopFrame(920, 135).fitsSelection(920), isFalse);
    expect(MapDesktopFrame(920, 135).left, 135);
  });
  testWidgets('desktop 075 keeps the nearby title clear of the radius',
      (tester) async {
    for (final locale in ['sl', 'en']) {
      await tester.pumpWidget(MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
            body: SizedBox(
                width: 324,
                child: KubusNearbyArtPanelHeader(
                  layout: KubusNearbyArtPanelLayout.desktopSidePanel,
                  titleKey: null,
                  measurementKey: null,
                  artworkCount: 8,
                  discoveryProgress: .42,
                  viewportScope: false,
                  radiusKm: 1,
                  useGrid: false,
                  sort: KubusNearbyArtSort.nearest,
                  accentColor: ThemeData.light().colorScheme.primary,
                  onClose: () {},
                  onRadiusTap: () {},
                  onExpand: () {},
                  onToggleGrid: () {},
                  onSortChanged: (_) {},
                ))),
      ));
      await tester.pumpAndSettle();
      final title = tester.getRect(find.byType(KubusSquareTitle));
      final button =
          tester.getRect(find.byKey(const ValueKey('nearby.radius')));
      expect(title.bottom, lessThanOrEqualTo(button.top), reason: locale);
    }
  });
  testWidgets(
      'desktop 120 keeps the result summary on one line in both locales',
      (tester) async {
    for (final locale in ['sl', 'en']) {
      await tester.pumpWidget(MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
              body: SizedBox(
                  width: 324,
                  child: MapSearchSheet(
                      results: List.generate(
                          5,
                          (i) => KubusSearchResult(
                              label: 'Synthetic $i',
                              kind: KubusSearchResultKind.artwork)),
                      select: (_) {},
                      onDismiss: () {},
                      loading: false,
                      desktop: true)))));
      await tester.pumpAndSettle();
      final l =
          AppLocalizations.of(tester.element(find.byType(MapSearchSheet)))!;
      final summary = find.text(l.mapSearchResultSummary(5));
      expect(summary, findsOneWidget);
      expect(tester.getSize(summary).height, lessThan(24), reason: locale);
    }
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final sl in [true, false]) {
        testWidgets('phone sheets $width at $scale with keyboard, sl=$sl',
            (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          Future<void> mount(Widget sheet) async {
            await tester.pumpWidget(MaterialApp(
                locale: Locale(sl ? 'sl' : 'en'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: MediaQuery(
                    data: MediaQueryData(
                        size: Size(width, 844),
                        viewInsets: const EdgeInsets.only(bottom: 300),
                        disableAnimations: true,
                        textScaler: TextScaler.linear(scale)),
                    child: Scaffold(
                        body: Padding(
                            padding:
                                const EdgeInsets.only(top: 96, bottom: 111),
                            child: sheet)))));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }

          Future<void> tap(Finder f) async {
            await tester.ensureVisible(f);
            await tester.pumpAndSettle();
            await tester.tap(f);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }

          const art = KubusSearchResult(
              label: 'Cyanometer',
              detail: 'Maja Novak',
              kind: KubusSearchResultKind.artwork);
          const place = KubusSearchResult(
              label: 'Cukrarna',
              detail: 'Poljanski nasip 40',
              id: 'institution-cukrarna',
              kind: KubusSearchResultKind.institution);
          KubusSearchResult? selected;
          await mount(MapSearchSheet(
              results: const [art, place],
              select: (r) => selected = r,
              loading: false,
              onDismiss: () {}));
          expect(tester.getTopLeft(find.text(place.label)).dy,
              lessThan(tester.getTopLeft(find.text(art.label)).dy));
          expect(find.text('0 m'), findsNothing);
          expect(
              tester
                  .widget<DefaultPortrait>(find.byType(DefaultPortrait))
                  .subjectId,
              'institution-cukrarna');
          await tap(find.text(art.label));
          expect(selected, same(art));
          var retries = 0;
          await mount(MapSearchSheet(
              results: const [],
              select: (_) {},
              loading: false,
              onDismiss: () {},
              onRetry: () => retries++));
          final l =
              AppLocalizations.of(tester.element(find.byType(MapSearchSheet)))!;
          expect(find.text(l.mapNoSuggestions), findsNothing);
          await tap(find.text(l.commonRetry));
          expect(retries, 1);
          await mount(SingleChildScrollView(
              child: KubusMapFilterContent(
                  state: KubusMapFilterState.defaults(),
                  onChanged: (_) {},
                  resultCount: 0,
                  onShow: () => fail('failed query'),
                  onRetry: () => retries++)));
          expect(find.text('0 on the map'), findsNothing);
          expect(find.text('Na zemljevidu: 0'), findsNothing);
          await tap(find.text(l.commonRetry));
          expect(retries, 2);
          var shown = false;
          await mount(SingleChildScrollView(
              child: KubusMapFilterContent(
                  state: KubusMapFilterState.defaults(),
                  onChanged: (_) {},
                  onShow: () => shown = true,
                  resultCount: 14)));
          await tap(find.text(sl ? 'Prikaži 14 krajev' : 'Show 14 places'));
          expect(shown, isTrue);
          var toggled = false;
          await mount(SingleChildScrollView(
              child: KubusNearbyArtPanelHeader(
                  layout: KubusNearbyArtPanelLayout.mobileBottomSheet,
                  titleKey: null,
                  measurementKey: null,
                  artworkCount: 8,
                  discoveryProgress: .42,
                  viewportScope: false,
                  radiusKm: 1,
                  useGrid: false,
                  sort: KubusNearbyArtSort.nearest,
                  accentColor: Colors.black,
                  onClose: null,
                  onRadiusTap: () => toggled = true,
                  onExpand: () {},
                  onToggleGrid: () {},
                  onSortChanged: (_) {})));
          await tap(find.byKey(const ValueKey('nearby.radius')));
          expect(toggled, isTrue);
          String? mode;
          await mount(MapRouteSheet(
              duration: '8 min',
              distance: '600 m',
              arrival: '18:52',
              walkAction: 'Resume',
              onWalk: () => mode = 'walking',
              onExternal: (m) => mode = m));
          final handoff =
              sl ? 'Odpri v Google Zemljevidih' : 'Open in Google Maps';
          expect(
              find.text(sl
                  ? 'Kolo in avto · Google Zemljevidi'
                  : 'Bike and car · Google Maps'),
              findsOneWidget);
          await tap(find.text(sl ? 'Kolo' : 'Bike'));
          expect(find.text('8 min'), findsNothing);
          await tap(find.text(handoff));
          expect(mode, 'bicycling');
          await tap(find.text(sl ? 'Avto' : 'Car'));
          expect(find.text('8 min'), findsNothing);
          expect(find.textContaining('18:52'), findsNothing);
          await tap(find.text(handoff));
          expect(mode, 'driving');
          await tap(find.text(sl ? 'Peš' : 'Walk'));
          await tap(find.text(sl ? 'Začni' : 'Start'));
          expect(find.text('Resume'), findsOneWidget);
          expect(mode, 'walking');
        });
      }
    }
  }
}
