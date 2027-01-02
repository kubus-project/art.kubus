import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

List<ArtworkWallItem> _works(int n, {void Function(int)? open}) => [
      for (var i = 0; i < n; i++)
        ArtworkWallItem(
            id: 'w$i',
            title: 'Work $i',
            credit: 'Maja Novak',
            onOpen: () => open?.call(i)),
    ];

Future<void> _pump(WidgetTester tester, Widget wall,
    {double width = 348, double scale = 1}) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: SingleChildScrollView(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: wall),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Offset _at(WidgetTester tester, int i) =>
    tester.getTopLeft(find.byKey(ValueKey('wall:w$i')));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('phone: two columns, the left one starts 55 lower',
      (tester) async {
    await _pump(tester, ArtworkWall(items: _works(4)));
    expect(_at(tester, 0), const Offset(0, 55));
    expect(_at(tester, 1).dx, 180.5);
    expect(_at(tester, 1).dy, 0);
    expect(tester.getSize(find.byKey(const ValueKey('wall:w0'))).width, 167.5);
    // The third work stands under the first one, the fourth under the second.
    expect(_at(tester, 2).dx, 0);
    expect(_at(tester, 3).dy, lessThan(_at(tester, 2).dy));
  });

  testWidgets('a narrower picture starts on the line of its caption',
      (tester) async {
    await _pump(
      tester,
      const ArtworkWall(items: [
        ArtworkWallItem(
            id: 'w0', title: 'Work', imageUrl: 'https://example.test/a.png'),
      ]),
    );
    final picture =
        tester.widget<KubusCachedImage>(find.byType(KubusCachedImage));
    expect(picture.fit, BoxFit.contain);
    expect(picture.alignment, Alignment.bottomLeft);
  });

  testWidgets('desktop: four columns stepping down 21', (tester) async {
    await _pump(tester, ArtworkWall(items: _works(4)), width: 899.67);
    for (var i = 0; i < 4; i++) {
      expect(_at(tester, i).dy, closeTo(21.0 * i, .01));
      expect(_at(tester, i).dx, closeTo(230.17 * i, .1));
    }
  });

  testWidgets('middle width: three columns', (tester) async {
    await _pump(tester, ArtworkWall(items: _works(3)), width: 622.33);
    expect([for (var i = 0; i < 3; i++) _at(tester, i).dy], [0, 21, 42]);
  });

  testWidgets('one work stands at the top; large text takes one column',
      (tester) async {
    await _pump(tester, ArtworkWall(items: _works(1)));
    expect(_at(tester, 0), Offset.zero);
    await _pump(tester, ArtworkWall(items: _works(3)), scale: 2);
    expect(_at(tester, 1).dx, 0);
    expect(_at(tester, 1).dy, greaterThan(_at(tester, 0).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text on a wide page keeps two columns', (tester) async {
    for (final profile in [false, true]) {
      await _pump(
        tester,
        ArtworkWall(items: _works(4), profileLayout: profile),
        width: 980,
        scale: 2,
      );
      expect({for (var i = 0; i < 4; i++) _at(tester, i).dx}, hasLength(2),
          reason: 'profile layout: $profile');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('large text keeps a 21 pixel gap between two wide columns',
      (tester) async {
    await _pump(tester, ArtworkWall(items: _works(4)), width: 981, scale: 2);
    final first = tester.getRect(find.byKey(const ValueKey('wall:w0')));
    final second = tester.getRect(find.byKey(const ValueKey('wall:w1')));
    expect(second.left - first.right, closeTo(21, 0.5));
  });

  testWidgets('twelve at a time until all sixty are shown', (tester) async {
    final shown = <int>[];
    await _pump(tester, ArtworkWall(items: _works(60), onShowMore: shown.add));
    Finder tiles() => find.byWidgetPredicate((w) {
          final key = w.key;
          return key is ValueKey<String> && key.value.startsWith('wall:w');
        });
    expect(tiles(), findsNWidgets(12));
    for (var tap = 0; tap < 4; tap++) {
      final more = find.text('Show more artworks');
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pump();
    }
    expect(tiles(), findsNWidgets(60));
    expect(shown, [24, 36, 48, 60]);
    expect(find.text('Show more artworks'), findsNothing);
  });

  testWidgets('a press opens; selection mode marks and speaks the choice',
      (tester) async {
    final opened = <int>[];
    final semantics = tester.ensureSemantics();
    await _pump(tester, ArtworkWall(items: _works(2, open: opened.add)));
    await tester.tap(find.text('Work 1'));
    expect(opened, [1]);
    expect(find.byKey(const ValueKey('wall-choice:w0:true')), findsNothing);

    await _pump(
        tester,
        ArtworkWall(
            items: _works(2, open: opened.add), selected: const {'w0'}));
    expect(find.byKey(const ValueKey('wall-choice:w0:true')), findsOneWidget);
    expect(find.byKey(const ValueKey('wall-choice:w1:false')), findsOneWidget);
    expect(
        tester.getSemantics(find.bySemanticsLabel('Work 0, Maja Novak')),
        matchesSemantics(
          label: 'Work 0, Maja Novak',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ));
    semantics.dispose();
  });

  testWidgets('screen reader order is the given order, not column order',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, ArtworkWall(items: _works(4)));
    final read = <String>[];
    void walk(SemanticsNode node) {
      if (node.label.startsWith('Work ')) read.add(node.label.split(',').first);
      node
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .forEach(walk);
    }

    walk(tester.getSemantics(find.byType(ArtworkWall)));
    semantics.dispose();
    expect(read, ['Work 0', 'Work 1', 'Work 2', 'Work 3']);
  });

  testWidgets('a pending work says so; a failed one can be asked again',
      (tester) async {
    var retried = 0;
    await _pump(
        tester,
        ArtworkWall(items: [
          const ArtworkWallItem(id: 'w0', state: ArtworkWallState.pending),
          ArtworkWallItem(
              id: 'w1',
              state: ArtworkWallState.failed,
              onRetry: () => retried++),
        ]));
    expect(find.text('Loading'), findsNothing);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.text('Failed to load'), findsOneWidget);
    final retry = tester.getSize(find
        .ancestor(of: find.text('Retry'), matching: find.byType(ConstrainedBox))
        .first);
    expect(retry.height, greaterThanOrEqualTo(44));
    expect(retry.width, greaterThanOrEqualTo(44));
    final bar = tester.widget<InlineLoading>(find.byType(InlineLoading));
    expect(bar.color, KubusFamilyColors.light.secondary);
    await tester.tap(find.text('Retry'));
    expect(retried, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets('no overflow in a scrolling page at $width, text $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('sl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: CustomScrollView(slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 21),
              sliver: SliverToBoxAdapter(
                child: ArtworkWall(items: [
                  ..._works(3),
                  const ArtworkWallItem(
                      id: 'p', state: ArtworkWallState.pending),
                  ArtworkWallItem(
                      id: 'f', state: ArtworkWallState.failed, onRetry: () {}),
                ]),
              ),
            ),
          ]),
        ),
      ));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
        await tester.pump();
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final still in [false, true]) {
    testWidgets('pictures rise once, 40 ms apart; reduced motion $still',
        (tester) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget page(double width) => MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                      width: width, child: ArtworkWall(items: _works(12))),
                ),
              ),
            ),
          );
      double y(int i) => tester.getTopLeft(find.text('Work $i')).dy;
      await tester.pumpWidget(page(348));
      final start = [y(0), y(1), y(11)];
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 190));
      final middle = [y(0), y(1)];
      await tester.pump(const Duration(milliseconds: 400));
      final rest = [y(0), y(1), y(11)];
      expect(start[0] - rest[0], still ? 0 : 8);
      expect(start[1] - rest[1], still ? 0 : 8);
      expect(start[2], rest[2], reason: 'below the first screen');
      expect(middle[0], rest[0]);
      expect(middle[1], still ? rest[1] : greaterThan(rest[1]));
      // Another column count does not play it again.
      await tester.pumpWidget(page(622));
      final again = y(0);
      await tester.pump(const Duration(milliseconds: 400));
      expect(y(0), again);
    });
  }

  testWidgets('a profile wall: equal 4:5 cells, each column 34 lower',
      (tester) async {
    await _pump(
      tester,
      ArtworkWall(items: _works(6), profileLayout: true),
      width: 688,
    );
    Size cell(int i) => tester.getSize(find
        .descendant(
            of: find.byKey(ValueKey('wall:w$i')), matching: find.byType(Stack))
        .first);
    final width = (688 - 2 * 21) / 3;
    for (var i = 0; i < 6; i++) {
      expect(cell(i).width, closeTo(width, .5));
      expect(cell(i).height, closeTo(width * 5 / 4, .5));
    }
    expect(_at(tester, 1).dy - _at(tester, 0).dy, closeTo(34, .5));
    expect(_at(tester, 2).dy - _at(tester, 1).dy, closeTo(34, .5));
  });

  testWidgets('seven stand four and three only where four columns fit',
      (tester) async {
    await _pump(
      tester,
      ArtworkWall(items: _works(7), profileLayout: true),
      width: 662,
    );
    expect(_at(tester, 3).dx, _at(tester, 0).dx);
    await _pump(
      tester,
      ArtworkWall(items: _works(7), profileLayout: true),
      width: 981,
    );
    expect(_at(tester, 3).dx, greaterThan(_at(tester, 2).dx));
  });
}
