import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_rail_ground.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The approved drawings: over a photograph Back stands on its block, on plain
/// ground it is the arrow alone.
void main() {
  late KubusRailGround ground;
  setUp(() => ground = KubusRailGround());

  Future<void> show(
    WidgetTester tester, {
    double? pictureLeft,
    bool shown = true,
    bool back = true,
    ScrollController? scroll,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Stack(children: [
        Offstage(
          offstage: !shown,
          child: TickerMode(
            enabled: shown,
            child: KubusIslandScope(
              uprightInset: 0,
              railGround: ground,
              openPlaces: () {},
              child: ListView(controller: scroll, children: [
                SizedBox(
                  height: 600,
                  child: Stack(children: [
                    if (pictureLeft != null)
                      Positioned(
                        left: pictureLeft,
                        top: 0,
                        width: 800,
                        height: 600,
                        child: const KubusRailPicture(
                            child: ColoredBox(color: Colors.teal)),
                      ),
                  ]),
                ),
                const SizedBox(height: 2000),
              ]),
            ),
          ),
        ),
        Positioned(
          left: 40,
          top: 0,
          bottom: 0,
          width: 56,
          child: ListenableBuilder(
            listenable: ground,
            builder: (_, __) => KubusUprightIslandLayout(
              entries: const [],
              onPressed: (_) {},
              onOpen: () {},
              onBack: back ? () {} : null,
              onPicture: ground.isPicture,
              squareKey: ground.square,
            ),
          ),
        ),
      ]),
    ));
    await tester.pump();
    await tester.pump();
  }

  Finder block(Type square) => find.descendant(
      of: find.byType(square), matching: find.byType(KubusOffsetBlock));

  testWidgets('the block stands only over a picture', (tester) async {
    await show(tester);
    expect(find.byType(KubusBackSquare), findsOneWidget);
    expect(block(KubusBackSquare), findsNothing);

    await show(tester, pictureLeft: 0);
    expect(block(KubusBackSquare), findsOneWidget);

    // An upright photograph, or a page in the middle of a very wide window,
    // starts beside the menu.
    await show(tester, pictureLeft: 300);
    ground.lookAgain();
    await tester.pump();
    await tester.pump();
    expect(block(KubusBackSquare), findsNothing);
  });

  testWidgets('the family sign follows the same rule', (tester) async {
    await show(tester, back: false);
    expect(block(KubusFamilySquare), findsNothing);
    await show(tester, back: false, pictureLeft: 0);
    expect(block(KubusFamilySquare), findsOneWidget);
  });

  testWidgets('a picture scrolled away takes the block with it',
      (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await show(tester, pictureLeft: 0, scroll: scroll);
    expect(block(KubusBackSquare), findsOneWidget);
    scroll.jumpTo(580);
    await tester.pump();
    await tester.pump();
    expect(block(KubusBackSquare), findsNothing);
    scroll.jumpTo(2000);
    await tester.pump();
    await tester.pump();
    expect(block(KubusBackSquare), findsNothing);
    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump();
    expect(block(KubusBackSquare), findsOneWidget);
  });

  testWidgets('a covered page counts no more', (tester) async {
    await show(tester, pictureLeft: 0);
    expect(block(KubusBackSquare), findsOneWidget);
    await show(tester, pictureLeft: 0, shown: false);
    await tester.pump();
    expect(block(KubusBackSquare), findsNothing);
  });

  testWidgets('leaving the page and the menu is safe', (tester) async {
    await show(tester, pictureLeft: 0);
    ground.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
