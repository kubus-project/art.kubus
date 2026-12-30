import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/island_harness.dart';
import '../../support/qa_font_loader.dart';

const _last = Key('last_row');

List<Widget> _rows(int count) => [
      SliverList.builder(
        itemCount: count,
        itemBuilder: (context, index) => SizedBox(
          key: index == count - 1 ? _last : Key('row_$index'),
          height: 48,
          child: const Placeholder(),
        ),
      ),
    ];

Widget _page({bool isTab = false, int rows = 40, Widget? top}) => Builder(
      builder: (context) => KubusPage(
        title: AppLocalizations.of(context)!.settingsTitle,
        place: KubusPlace.home,
        isTab: isTab,
        slivers: [
          if (top != null) SliverToBoxAdapter(child: top),
          ..._rows(rows),
        ],
      ),
    );

Widget _inShell(Widget page, {double inset = 125}) => KubusIslandScope(
      uprightInset: inset,
      openPlaces: () {},
      child: page,
    );

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  final title = find.byType(KubusSquareTitle);
  final back = find.byKey(const Key('page_back'));
  Finder first() => find.byKey(const Key('row_0'));

  for (final locale in const [Locale('en'), Locale('sl')]) {
    for (final width in const <double>[320, 360, 390, 430]) {
      for (final isTab in const [true, false]) {
        testWidgets(
            'phone $width ${locale.languageCode} '
            '${isTab ? 'falling' : 'rising'}: title, content, clearance',
            (tester) async {
          await pumpWithIsland(
            tester,
            _page(isTab: isTab),
            size: Size(width, 844),
            locale: locale,
          );
          expect(tester.takeException(), isNull);

          final slant = tester.widget<KubusSquareTitle>(title).slant;
          expect(slant, isTab ? KubusSlant.falling : KubusSlant.rising);
          expect(back, isTab ? findsNothing : findsOneWidget);
          if (!isTab) {
            // The arrow stands on the margin, its 48 px target around it.
            final arrow = tester.getRect(
                find.descendant(of: back, matching: find.byType(KubusIcon)));
            expect(arrow.left, 21);
            expect(arrow.center.dy, 45);
            expect(tester.getSize(back), const Size.square(48));
          }
          final content = tester.getRect(first());
          expect(content.left, 21);
          expect(content.right, width - 21);
          expect(content.top, closeTo(tester.getRect(title).bottom, 0.5));

          // The last row can be scrolled clear of the island.
          await tester.fling(
            find.byType(CustomScrollView),
            const Offset(0, -4000),
            6000,
          );
          await tester.pumpAndSettle();
          final last = tester.getRect(find.byKey(_last));
          expect(844 - last.bottom, greaterThanOrEqualTo(89));
          expect(844 - last.bottom, closeTo(21 + 56 + 34, 0.01));
          if (!isTab) {
            final island = tester.getRect(find.byType(KubusIsland));
            expect(island.top - last.bottom, closeTo(34, 0.01));
          }
        });
      }
    }
  }

  for (final (width, at) in const [
    (390.0, Offset(21, 34)),
    (700.0, Offset(21, 34)),
    (834.0, Offset(40, 40)),
  ]) {
    testWidgets('over a record picture Back has one place at $width',
        (tester) async {
      await pumpWithIsland(
        tester,
        KubusPage(
          title: 'A record',
          place: KubusPlace.map,
          onBack: () {},
          coverFullWidth: true,
          coverHasPhoto: true,
          cover: const SizedBox(height: 300),
          slivers: _rows(3),
        ),
        size: Size(width, 900),
      );
      expect(tester.getTopLeft(back), at);
    });
  }

  testWidgets('Back on a page that stands alone leads into the app',
      (tester) async {
    // The page's own navigator holds nothing but the page.
    await pumpWithIsland(
      tester,
      Navigator(
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) =>
              settings.name == ShellRoutes.main ? const Text('app') : _page(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('app'), findsOneWidget);
    expect(back, findsNothing);
  });

  testWidgets('the gesture bar and the notch are kept free', (tester) async {
    await pumpWithIsland(
      tester,
      _page(),
      insets: const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(tester.getRect(back).top, greaterThanOrEqualTo(59));
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -4000),
      6000,
    );
    await tester.pumpAndSettle();
    final island = tester.getRect(find.byType(KubusIsland));
    expect(island.bottom, 844 - 42);
    expect(island.top - tester.getRect(find.byKey(_last)).bottom, 34);
  });

  testWidgets('with the keyboard open the island goes and the field is seen',
      (tester) async {
    await pumpWithIsland(
      tester,
      _page(top: const TextField(key: Key('field'))),
    );
    await tester.tap(find.byKey(const Key('field')));
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();

    expect(find.byType(KubusIsland), findsNothing);
    expect(
      tester.getRect(find.byKey(const Key('field'))).bottom,
      lessThanOrEqualTo(844 - 336),
    );
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -4000),
      6000,
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(_last)).bottom, 844 - 336 - 21);
  });

  for (final width in const <double>[360, 390, 834]) {
    testWidgets('$width: Back stands as high without the island',
        (tester) async {
      double height() => tester
          .getCenter(
              find.descendant(of: back, matching: find.byType(KubusIcon)))
          .dy;
      final size = Size(width, 1112);
      await pumpWithIsland(tester, _page(), size: size);
      final withIsland = height();
      await pumpWithIsland(
        tester,
        KubusPage(
          title: 'Sign in',
          place: KubusPlace.home,
          island: false,
          slivers: _rows(3),
        ),
        size: size,
      );
      expect(withIsland, 45);
      expect(height(), withIsland);
    });
  }

  testWidgets('large text does not break the frame', (tester) async {
    await pumpWithIsland(
      tester,
      _page(),
      size: const Size(320, 700),
      locale: const Locale('sl'),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(tester.getRect(back).left, greaterThanOrEqualTo(0));
  });

  testWidgets('Back leaves; a page may take it over', (tester) async {
    await pumpWithIsland(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => _page()),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(KubusPage), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.byType(KubusPage), findsNothing);
  });

  testWidgets('tablet: the title on the gutter, content one third across',
      (tester) async {
    await pumpWithIsland(tester, _page(), size: const Size(820, 1180));
    final grid = KubusGrid.forWidth(820);
    expect(tester.getRect(first()).left, closeTo(grid.x(2), 0.01));
    expect(tester.getRect(first()).right, closeTo(820 - 40, 0.01));
    expect(find.byType(KubusIsland), findsOneWidget);
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    for (final isTab in const [true, false]) {
      testWidgets(
          'desktop ${locale.languageCode} ${isTab ? 'falling' : 'rising'}: '
          'title from column 2, content from column 5', (tester) async {
        await pumpWithIsland(
          tester,
          _inShell(_page(isTab: isTab)),
          size: const Size(1440, 900),
          locale: locale,
        );
        expect(tester.takeException(), isNull);
        final grid = KubusGrid.forWidth(1440);
        // R42.2: a 48 px target over the word starts 12 px before the word's
        // edge, so the title's box does too. The word keeps its column.
        final box = tester.getRect(title);
        final word = tester.getRect(find.descendant(
          of: title,
          matching: find.byWidgetPredicate((widget) =>
              widget is Semantics && widget.properties.header == true),
        ));
        expect(box.left, closeTo(155.08 - 12, 0.1));
        expect(box.top, 40);
        expect(box.right - 12, lessThanOrEqualTo(grid.readingX));
        expect(word.left, closeTo(155.08, 0.1));
        expect(word.right, lessThanOrEqualTo(grid.readingX));
        final content = tester.getRect(first());
        expect(content.left, closeTo(500, 1));
        expect(content.right, 1400);
        expect(content.top, 40);
        // The shell has the island and Back.
        expect(find.byType(KubusIsland), findsNothing);
        expect(back, findsNothing);
      });
    }
  }

  for (final brightness in Brightness.values) {
    testWidgets('a wider window centres the 1440 page, ${brightness.name}',
        (tester) async {
      await pumpWithIsland(tester, _page(),
          size: const Size(1440, 900), brightness: brightness);
      await tester.pumpAndSettle();
      final word = tester.getRect(title);
      final row = tester.getRect(first());
      final square = tester.getRect(find.byType(KubusBackSquare));
      final ground = KubusFamilyColors.of(tester.element(title)).ground;

      for (final width in const <double>[1441, 2000, 2560]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final shift = Offset((width - 1440) / 2, 0);
        expect(tester.getRect(title), rectMoreOrLessEquals(word.shift(shift)));
        expect(tester.getRect(first()), rectMoreOrLessEquals(row.shift(shift)));
        expect(tester.getRect(find.byType(KubusBackSquare)),
            rectMoreOrLessEquals(square.shift(shift)));
        // The margins beside it are the page's own ground.
        final sides = find.ancestor(
            of: find.byType(Scaffold), matching: find.byType(ColoredBox));
        expect(
            sides.evaluate().any((e) =>
                (e.widget as ColoredBox).color == ground &&
                (e.renderObject! as RenderBox).size == Size(width, 900)),
            isTrue);
      }
      // Dragging a window wider and back keeps the reader's place.
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
      list.position.jumpTo(300);
      for (final width in const <double>[1440, 2000]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        expect(
            tester
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position
                .pixels,
            300);
      }
    });
  }

  testWidgets('a page over the whole desktop window has its own Back square',
      (tester) async {
    await pumpWithIsland(tester, _page(), size: const Size(1440, 900));
    expect(find.byType(KubusBackSquare), findsOneWidget);
    expect(tester.getRect(back), const Rect.fromLTWH(40, 40, 56, 48));
  });

  testWidgets('a window too narrow for twelve columns starts after the island',
      (tester) async {
    await pumpWithIsland(
      tester,
      _inShell(_page(), inset: 96),
      size: const Size(940, 800),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getRect(title).left, greaterThanOrEqualTo(96));
    expect(tester.getRect(first()).left, greaterThan(96 + 200));
    expect(tester.getRect(first()).right, 900);
  });

  group('a page over the tabs', () {
    Future<MainTabProvider> open(WidgetTester tester, {Widget? page}) async {
      final tabs = MainTabProvider()..setIndex(3);
      await pumpWithIsland(
        tester,
        Builder(
          builder: (context) {
            MobileShellRegistry.instance.register(context);
            return Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => page ?? _page()),
                ),
                child: const Text('go'),
              ),
            );
          },
        ),
        tabs: tabs,
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      return tabs;
    }

    testWidgets('keeps its place on the island and the family handle',
        (tester) async {
      await open(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('island_home')),
          matching: find.text('Home'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('family_handle')), findsOneWidget);
    });

    for (final (key, index) in const [('home', 3), ('community', 2)]) {
      testWidgets('its island goes back to $key', (tester) async {
        final tabs = await open(tester);
        await tester.tap(find.byKey(Key('island_$key')));
        await tester.pumpAndSettle();
        expect(find.byType(KubusPage), findsNothing);
        expect(tabs.index, index);
      });
    }

    testWidgets('that asks before it is left stays, and so does the tab',
        (tester) async {
      var asked = 0;
      final tabs = await open(
        tester,
        page: PopScope(
          canPop: false,
          onPopInvokedWithResult: (_, __) => asked++,
          child: _page(),
        ),
      );
      await tester.tap(find.byKey(const Key('island_community')));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(find.byType(KubusPage), findsOneWidget);
      expect(tabs.index, 3);
    });
  });

  testWidgets('a turned phone keeps the place on the page', (tester) async {
    await pumpWithIsland(tester, _page(), size: const Size(430, 932));
    ScrollPosition position() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    position().jumpTo(300);
    await tester.pumpAndSettle();
    for (final size in const [Size(932, 430), Size(430, 932)]) {
      tester.view.physicalSize = size * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      expect(find.byType(KubusFamilyPull),
          size.width < 900 ? findsOneWidget : findsNothing);
      expect(position().pixels, 300, reason: '$size');
    }
  });
}
