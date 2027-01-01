import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/map/map_family_chrome.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/search/kubus_search_config.dart';
import 'package:art_kubus/widgets/search/kubus_search_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  for (final locale in ['en', 'sl']) {
    // Three phones held upright, the smallest also held sideways.
    for (final phone in const [
      Size(320, 568),
      Size(360, 740),
      Size(390, 844),
      Size(568, 320)
    ]) {
      final width = phone.width;
      for (final count in [0, 177, 1024]) {
        testWidgets('Nearby and $count stay on one line, $locale $width',
            (tester) async {
          tester.view.physicalSize = phone;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                  body: Align(
                      alignment: Alignment.bottomCenter,
                      child: MapNearbyPeek(count: count, expand: () {})))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final word = find.text(locale == 'sl' ? 'V bližini' : 'Nearby');
          final paragraph = tester.renderObject<RenderParagraph>(word);
          expect(paragraph.size.width,
              greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(1000)),
              reason: 'the word is whole');
          expect(tester.getCenter(find.text('$count')).dy,
              moreOrLessEquals(tester.getCenter(word).dy, epsilon: 1));
        });
      }
    }
  }
  for (final desktop in [false, true]) {
    testWidgets('map search has no inner outline, desktop=$desktop',
        (tester) async {
      final focus = FocusNode();
      final search = KubusSearchController(
          config: const KubusSearchConfig(scope: KubusSearchScope.map));
      addTearDown(search.dispose);
      addTearDown(focus.dispose);
      const outline =
          OutlineInputBorder(borderSide: BorderSide(color: Colors.white));
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
          brightness: desktop ? Brightness.light : Brightness.dark,
          inputDecorationTheme: const InputDecorationTheme(
              border: outline,
              enabledBorder: outline,
              focusedBorder: outline,
              filled: true),
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
            body: SizedBox(
          width: desktop ? 348 : 318,
          child: MapSearchRow(
              controller: search,
              focus: focus,
              desktop: desktop,
              filters: 0,
              toggle: () {}),
        )),
      ));
      await tester.pumpAndSettle();
      void checkField() {
        final decoration = tester
            .widget<InputDecorator>(find.byType(InputDecorator))
            .decoration;
        expect(decoration.enabledBorder, InputBorder.none);
        expect(decoration.focusedBorder, InputBorder.none);
        expect(decoration.filled, isFalse);
      }

      // One edge around the whole row while it is written in.
      Iterable<BoxBorder> edges() => tester
          .widgetList<Container>(find.ancestor(
              of: find.byType(TextField), matching: find.byType(Container)))
          .map((box) => box.foregroundDecoration)
          .whereType<BoxDecoration>()
          .map((box) => box.border)
          .nonNulls;

      checkField();
      expect(edges(), isEmpty);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      expect(edges().single.top.width, 2);
      expect(edges().single.top.color,
          KubusFamilyColors.of(tester.element(find.byType(TextField))).active);
      checkField();
      final editable =
          tester.state<EditableTextState>(find.byType(EditableText));
      tester.testTextInput.enterText('H');
      await tester.pump();
      expect(tester.state<EditableTextState>(find.byType(EditableText)),
          same(editable));
      expect(focus.hasFocus, isTrue);
      tester.testTextInput.enterText('Hermes');
      await tester.pump();
      expect(find.text('Hermes'), findsOneWidget);
      checkField();
      search.dismissOverlay();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('the search field keeps its place in the spoken order',
      (tester) async {
    final handle = tester.ensureSemantics();
    final focus = FocusNode();
    final search = KubusSearchController(
        config: const KubusSearchConfig(scope: KubusSearchScope.map));
    addTearDown(search.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
          body: SizedBox(
              width: 318,
              child: MapSearchRow(
                  controller: search,
                  focus: focus,
                  filters: 0,
                  toggle: () {}))),
    ));
    await tester.pumpAndSettle();
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    // The order is stated, not guessed from what is drawn around the row: in
    // the app the guess changed when Clear appeared (seen in Chrome).
    List<String> order() {
      final stated = <(OrdinalSortKey, String)>[];
      void visit(SemanticsNode node) {
        if (node.sortKey case final OrdinalSortKey key
            when key.name == 'map_search') {
          final spoken = StringBuffer();
          void read(SemanticsNode part) {
            spoken.write('${part.label} ${part.tooltip} ');
            part.visitChildren((child) {
              read(child);
              return true;
            });
          }

          read(node);
          stated.add((key, '$spoken'));
        }
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(tester.getSemantics(find.byType(Scaffold)));
      stated.sort((a, b) => a.$1.compareTo(b.$1));
      return [
        for (final (_, spoken) in stated)
          [
            l.mapClearSearchTooltip,
            l.mapShowFiltersTooltip,
            l.mapSearchFieldLabel,
          ].firstWhere(spoken.contains, orElse: () => spoken),
      ];
    }

    expect(order(), [l.mapSearchFieldLabel, l.mapShowFiltersTooltip]);
    await tester.tap(find.byType(TextField));
    tester.testTextInput.enterText('H');
    await tester.pump();
    expect(order(), [
      l.mapSearchFieldLabel,
      l.mapClearSearchTooltip,
      l.mapShowFiltersTooltip,
    ]);
    search.dismissOverlay();
    await tester.pumpWidget(const SizedBox.shrink());
    handle.dispose();
  });
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final locale in ['en', 'sl']) {
        testWidgets('Map 001 controls at $width x$scale $locale with keyboard',
            (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          final focus = FocusNode();
          final search = KubusSearchController(
              config: const KubusSearchConfig(scope: KubusSearchScope.map));
          addTearDown(search.dispose);
          addTearDown(focus.dispose);
          var filters = 0, expanded = 0, viewed = 0;
          const filterKey = Key('filters');
          await tester.pumpWidget(MaterialApp(
              locale: Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: MediaQuery(
                  data: MediaQueryData(
                      size: Size(width, 844),
                      disableAnimations: true,
                      textScaler: TextScaler.linear(scale),
                      viewInsets: const EdgeInsets.only(bottom: 300)),
                  child: Scaffold(
                      body: Builder(
                          builder: (context) => Stack(children: [
                                Positioned(
                                    top: 24,
                                    left: 21,
                                    right: 21,
                                    child: MapSearchRow(
                                        controller: search,
                                        focus: focus,
                                        filters: 2,
                                        toggle: () => filters++,
                                        filterKey: filterKey)),
                                Positioned(
                                    top: 104,
                                    left: 21,
                                    right: 82,
                                    bottom: 256,
                                    child: SingleChildScrollView(
                                        child: MapProximityNotice(
                                            name: 'Prometej',
                                            meters: 40,
                                            cover: const SizedBox(),
                                            view: () => viewed++))),
                                Positioned(
                                    bottom: KubusIslandMetrics.contentClearance(
                                        context),
                                    left: 0,
                                    right: 0,
                                    child: MapNearbyPeek(
                                        count: 12, expand: () => expanded++)),
                              ]))))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(tester.getRect(find.byKey(const Key('family_square'))),
              const Rect.fromLTWH(21, 24, 48, 48));
          expect(tester.getRect(find.byKey(filterKey)),
              Rect.fromLTWH(width - 69, 24, 48, 48));
          expect(tester.getBottomLeft(find.byType(MapNearbyPeek)).dy, 433);
          final field = tester.widget<TextField>(find.byType(TextField));
          final l =
              AppLocalizations.of(tester.element(find.byType(TextField)))!;
          if (width == 390 && scale == 1) {
            expect(
                field.decoration?.hintText,
                locale == 'sl'
                    ? 'Išči umetnine in umetnike'
                    : 'Search art and artists');
            final hint = tester.renderObject<RenderParagraph>(
                find.text(field.decoration!.hintText!));
            expect(hint.didExceedMaxLines, isFalse);
          }
          expect(
              find.bySemanticsLabel(
                  RegExp(RegExp.escape(l.mapSearchFieldLabel))),
              findsOneWidget);
          await tester.tap(find.byType(TextField));
          await tester.pump();
          expect(search.hasFocusedField, isTrue);
          await tester.tap(find.byKey(filterKey));
          await tester.tap(find.text(locale == 'sl' ? 'V bližini' : 'Nearby'));
          await tester.ensureVisible(find.text(AppLocalizations.of(
                  tester.element(find.byType(MapProximityNotice)))!
              .commonView));
          await tester.pumpAndSettle();
          await tester.tap(find.text(AppLocalizations.of(
                  tester.element(find.byType(MapProximityNotice)))!
              .commonView));
          expect([filters, expanded, viewed], [1, 1, 1]);
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
