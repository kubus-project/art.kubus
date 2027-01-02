import 'package:art_kubus/widgets/common/kubus_action_tile.dart';
import 'package:art_kubus/widgets/common/kubus_hover_response.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _longTitle =
    'Institucionalno središče za razstave, dogodke in sodelovanje';

Widget _app(Widget child) => MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(1440, 900)),
        child: Scaffold(body: child),
      ),
    );

KubusActionTile _tile(String title) => KubusActionTile(
      title: title,
      icon: Icons.map_outlined,
      accent: const Color(0xFF14B8A6),
      onTap: () {},
    );

void main() {
  group('KubusActionTile semantic identity (one idea, one expression)', () {
    testWidgets('the destination glyph appears once, as decoration only',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 220, child: _tile('Map')),
      )));
      expect(find.byIcon(Icons.map_outlined), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(KubusGhostGlyph),
          matching: find.byIcon(Icons.map_outlined),
        ),
        findsOneWidget,
      );
      // The ghost glyph is never announced and never takes a tap; the tile
      // speaks only its title, as a button.
      expect(
        find.descendant(
          of: find.byType(KubusGhostGlyph),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
      final node = tester.getSemantics(find.byType(KubusActionTile));
      final data = node.getSemanticsData();
      expect(data.label, 'Map');
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('a narrow parent wraps a long title', (tester) async {
      await tester.pumpWidget(_app(Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 140, child: _tile(_longTitle)),
      )));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(KubusActionTile)).width, 140);
    });
  });
}
