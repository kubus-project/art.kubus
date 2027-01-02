import 'package:art_kubus/widgets/common/kubus_action_tile.dart';
import 'package:art_kubus/widgets/detail/shared_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {double textScale = 1, double width = 320}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 700),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('a settings destination is one compact action tile',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(
      SharedSettingsDestinationTile(
        title: 'Security settings',
        subtitle: '2FA: Disabled, Auto-lock: 5 minutes',
        icon: Icons.security,
        onTap: () => taps++,
      ),
    ));

    final tile = tester.widget<KubusActionTile>(find.byType(KubusActionTile));
    expect(tile.subtitle, '2FA: Disabled, Auto-lock: 5 minutes');
    // No foreground icon square: the glyph is the cropped ghost only.
    expect(
      find.descendant(
        of: find.byType(KubusActionTile),
        matching: find.byIcon(Icons.security),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.arrow_forward_ios), findsNothing);
    await tester.tap(find.byType(KubusActionTile));
    expect(taps, 1);
  });

  for (final scale in const [1.0, 1.3, 2.0]) {
    testWidgets('long copy wraps without overflow at 320 px, ${scale}x text',
        (tester) async {
      await tester.pumpWidget(_app(
        Column(
          children: [
            SharedSettingsDestinationTile(
              title: 'Upravljanje računa in nastavitve zasebnosti',
              subtitle:
                  'Vrsta računa: standardni, obvestila: vklopljena, samodejno '
                  'zaklepanje po petih minutah neaktivnosti',
              icon: Icons.manage_accounts,
              onTap: () {},
            ),
          ],
        ),
        textScale: scale,
      ));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(KubusActionTile)).width, 320);
    });
  }

  testWidgets('a destination is a button named by its words, spoken once',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(
      SharedSettingsDestinationTile(
        title: 'Secure your account',
        subtitle: 'Add email and password',
        icon: Icons.lock_outline,
        onTap: () {},
      ),
    ));
    final data =
        tester.getSemantics(find.byType(KubusActionTile)).getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(
      '${data.label} ${data.hint}',
      allOf(contains('Secure your account'), contains('Add email')),
    );
    // The copy is spoken once, through the label and hint.
    expect(find.bySemanticsLabel(RegExp('^Secure your account\$')),
        findsOneWidget);
    handle.dispose();
  });
}
