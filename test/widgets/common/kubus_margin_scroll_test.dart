import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_margin_scroll.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/profile/family_page_measure.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _scrollList(ScrollController controller) => ListView.builder(
      controller: controller,
      itemCount: 40,
      itemBuilder: (_, __) => const SizedBox(height: 80),
    );

Future<void> _wheel(
  WidgetTester tester,
  double x, {
  double y = 400,
  Offset delta = const Offset(0, 180),
}) async {
  await tester.sendEventToBinding(
    PointerScrollEvent(
      kind: PointerDeviceKind.mouse,
      position: Offset(x, y),
      scrollDelta: delta,
    ),
  );
  await tester.pump();
}

/// Stands for the browser's own view of the map.
class _MapView extends PlatformViewController {
  @override
  int get viewId => 1;

  @override
  Future<void> clearFocus() async {}

  @override
  Future<void> dispatchPointerEvent(PointerEvent event) async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('the wheel over the map does not move the list beside it',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final nearby = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DesktopShellFrame(
          child: Stack(children: [
            Positioned.fill(
              child: PlatformViewSurface(
                controller: _MapView(),
                hitTestBehavior: PlatformViewHitTestBehavior.opaque,
                gestureRecognizers: const {},
              ),
            ),
            Positioned(
              left: 160,
              top: 100,
              bottom: 40,
              width: 320,
              child: Material(child: _scrollList(nearby)),
            ),
          ]),
        ),
      ),
    ));

    await _wheel(tester, 900);
    expect(nearby.offset, 0);
    await _wheel(tester, 300);
    expect(nearby.offset, 180);
    await tester.pumpWidget(const SizedBox.shrink());
    nearby.dispose();
  });

  for (final width in <double>[1565, 2000, 2560]) {
    testWidgets('a shell page scrolls once from both margins at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      final pageScroll = ScrollController();
      var railSignals = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DesktopShellFrame(
            island: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerSignal: (_) => railSignals++,
              child: const SizedBox(width: 56, height: 480),
            ),
            child: _scrollList(pageScroll),
          ),
        ),
      ));

      await _wheel(tester, 4);
      expect(pageScroll.offset, 180);
      final afterLeft = pageScroll.offset;
      await _wheel(tester, width - 4);
      expect(pageScroll.offset, afterLeft + 180);

      final beforeRail = pageScroll.offset;
      await _wheel(tester, 60);
      expect(railSignals, 1);
      expect(pageScroll.offset, beforeRail);
      await tester.pumpWidget(const SizedBox.shrink());
      pageScroll.dispose();
    });

    testWidgets('outside wheel events reach the matching split pane at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      final leftScroll = ScrollController();
      final rightScroll = ScrollController();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DesktopShellFrame(
            child: Row(
              children: [
                Expanded(child: _scrollList(leftScroll)),
                Expanded(child: _scrollList(rightScroll)),
              ],
            ),
          ),
        ),
      ));

      await _wheel(tester, 4);
      expect(leftScroll.offset, 180);
      expect(rightScroll.offset, 0);
      await _wheel(tester, width - 4);
      expect(rightScroll.offset, 180);
      expect(leftScroll.offset, 180);

      await tester.pumpWidget(const SizedBox.shrink());
      leftScroll.dispose();
      rightScroll.dispose();
    });

    testWidgets(
        'a standalone measured page forwards outside wheel events at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      final scroll = ScrollController();
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: FamilyPageMeasure(
            child: GestureDetector(
              onTap: () => taps++,
              child: _scrollList(scroll),
            ),
          ),
        ),
      ));

      await _wheel(tester, 4);
      expect(scroll.offset, 180);
      await _wheel(tester, width - 4);
      expect(scroll.offset, 360);
      await tester.tapAt(const Offset(4, 400));
      await tester.pump();
      await tester.tapAt(Offset(width - 4, 400));
      await tester.pump();
      expect(taps, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      scroll.dispose();
    });

    testWidgets(
        'a standalone KubusPage forwards outside wheel events at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      final scroll = ScrollController();
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: KubusPage(
          title: 'Wide standalone',
          place: KubusPlace.home,
          island: false,
          showBack: false,
          controller: scroll,
          slivers: [
            SliverList.builder(
              itemCount: 40,
              itemBuilder: (_, __) => const SizedBox(height: 80),
            ),
          ],
        ),
      ));

      await _wheel(tester, 4);
      expect(scroll.offset, 180);
      final afterLeft = scroll.offset;
      await _wheel(tester, width - 4);
      expect(scroll.offset, afterLeft + 180);

      await tester.pumpWidget(const SizedBox.shrink());
      scroll.dispose();
    });

    testWidgets('Community inner frame forwards outside wheel events at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      final boardScroll = ScrollController();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DesktopShellFrame(
            fullWidth: true,
            child: DesktopShellFrame(child: _scrollList(boardScroll)),
          ),
        ),
      ));

      expect(find.byType(KubusMarginScroll), findsOneWidget);
      await _wheel(tester, 4);
      expect(boardScroll.offset, 180);
      final afterLeft = boardScroll.offset;
      await _wheel(tester, width - 4);
      expect(boardScroll.offset, afterLeft + 180);

      await tester.pumpWidget(const SizedBox.shrink());
      boardScroll.dispose();
    });
  }

  testWidgets('nested margin listeners resolve one 40 pixel wheel step',
      (tester) async {
    tester.view.physicalSize = const Size(2560, 800);
    tester.view.devicePixelRatio = 1;
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: KubusMarginScroll(
          child: KubusMarginScroll(
            child: Center(
              child: SizedBox(width: 1440, child: _scrollList(scroll)),
            ),
          ),
        ),
      ),
    ));

    await _wheel(tester, 4, delta: const Offset(0, 40));
    expect(scroll.offset, 40);
    await tester.pumpWidget(const SizedBox.shrink());
    scroll.dispose();
  });

  testWidgets('the shell owns margin routing around a measured KubusPage',
      (tester) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DesktopShellFrame(
        child: FamilyPageMeasure(
          child: KubusPage(
            title: 'Wide standalone',
            place: KubusPlace.home,
            island: false,
            showBack: false,
            controller: scroll,
            slivers: [
              SliverList.builder(
                itemCount: 40,
                itemBuilder: (_, __) => const SizedBox(height: 80),
              ),
            ],
          ),
        ),
      ),
    ));

    expect(find.byType(KubusMarginScroll), findsOneWidget);
    await _wheel(tester, 4);
    expect(scroll.offset, 180);
    await tester.pumpWidget(const SizedBox.shrink());
    scroll.dispose();
  });

  testWidgets('a finger from the margin moves only its nearest column',
      (tester) async {
    tester.view.physicalSize = const Size(2560, 800);
    tester.view.devicePixelRatio = 1;
    final leftScroll = ScrollController();
    final rightScroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DesktopShellFrame(
          child: Row(
            children: [
              Expanded(child: _scrollList(leftScroll)),
              Expanded(child: _scrollList(rightScroll)),
            ],
          ),
        ),
      ),
    ));

    final gesture = await tester.startGesture(
      const Offset(4, 450),
      kind: PointerDeviceKind.touch,
    );
    await gesture.moveBy(const Offset(0, -160));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(leftScroll.offset, greaterThan(80));
    expect(rightScroll.offset, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    leftScroll.dispose();
    rightScroll.dispose();
  });

  testWidgets('shell Home margin keeps diagonal and changed-finger drags',
      (tester) async {
    tester.view.physicalSize = const Size(2560, 800);
    tester.view.devicePixelRatio = 1;
    final homeScroll = ScrollController();
    final neighborScroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DesktopShellFrame(
          child: Row(
            children: [
              Expanded(child: _scrollList(homeScroll)),
              Expanded(child: _scrollList(neighborScroll)),
            ],
          ),
        ),
      ),
    ));
    homeScroll.jumpTo(500);
    neighborScroll.jumpTo(350);
    await tester.pump();

    final firstFinger = await tester.startGesture(
      const Offset(4, 400),
      pointer: 1,
      kind: PointerDeviceKind.touch,
    );
    final secondFinger = await tester.startGesture(
      const Offset(4, 650),
      pointer: 2,
      kind: PointerDeviceKind.touch,
    );
    await secondFinger.moveTo(const Offset(4, 640));
    await tester.pump();
    expect(homeScroll.offset, closeTo(510, 1));
    expect(neighborScroll.offset, 350);
    await secondFinger.up();
    await firstFinger.up();
    await tester.pump();

    final beforeDiagonal = homeScroll.offset;
    final diagonal = await tester.startGesture(
      const Offset(4, 450),
      pointer: 3,
      kind: PointerDeviceKind.touch,
    );
    await diagonal.moveTo(const Offset(4, 400));
    await tester.pump();
    final afterVertical = homeScroll.offset;
    expect(afterVertical, greaterThan(beforeDiagonal));
    await diagonal.moveBy(const Offset(2, -40));
    await tester.pump();
    expect(homeScroll.offset, closeTo(afterVertical + 40, 1));
    expect(neighborScroll.offset, 350);
    await diagonal.up();
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    homeScroll.dispose();
    neighborScroll.dispose();
  });

  testWidgets('a horizontal row does not take a vertical wheel step',
      (tester) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    final pageScroll = ScrollController();
    final rowScroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DesktopShellFrame(
          child: ListView(
            controller: pageScroll,
            children: [
              SizedBox(
                height: 100,
                child: ListView(
                  controller: rowScroll,
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var index = 0; index < 8; index++)
                      const SizedBox(width: 160, height: 100),
                  ],
                ),
              ),
              for (var index = 0; index < 40; index++)
                const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    ));

    await _wheel(tester, 4, y: 50);
    expect(pageScroll.offset, 180);
    expect(rowScroll.offset, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    pageScroll.dispose();
    rowScroll.dispose();
  });

  testWidgets('a dialog scrolls without moving the page behind it',
      (tester) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    final pageScroll = ScrollController();
    final dialogScroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: FamilyPageMeasure(child: _scrollList(pageScroll))),
    ));
    showDialog<void>(
      context: tester.element(find.byType(Scaffold)),
      builder: (_) => Dialog(
        child:
            SizedBox(width: 360, height: 240, child: _scrollList(dialogScroll)),
      ),
    );
    await tester.pumpAndSettle();

    await _wheel(tester, 1000, y: 400);
    expect(dialogScroll.offset, 180);
    expect(pageScroll.offset, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    pageScroll.dispose();
    dialogScroll.dispose();
  });

  testWidgets('a page at its end stays there after a margin wheel event',
      (tester) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: FamilyPageMeasure(child: _scrollList(scroll))),
    ));
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    final end = scroll.offset;

    await _wheel(tester, 4);
    expect(scroll.offset, end);
    await tester.pumpWidget(const SizedBox.shrink());
    scroll.dispose();
  });

  testWidgets('shift mouse wheel keeps Flutter axis modifiers in margin',
      (tester) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: FamilyPageMeasure(child: _scrollList(scroll))),
    ));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await _wheel(tester, 4, delta: const Offset(20, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(scroll.offset, 20);
    await tester.pumpWidget(const SizedBox.shrink());
    scroll.dispose();
  });
}
