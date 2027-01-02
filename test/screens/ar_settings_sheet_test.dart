import 'package:art_kubus/screens/art/ar_sheets.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the flash square follows the light while the sheet is open',
      (tester) async {
    final flash = ValueNotifier<bool>(false);
    addTearDown(flash.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ArSettingsSheet(
            flashLabel: 'Flash',
            flash: flash,
            onToggleFlash: () {},
            clearAllLabel: 'Clear all',
            onClearAll: () {},
            resetLabel: 'Reset AR session',
            onReset: () {},
          ),
        ),
      ),
    );

    expect(
      tester.widget<KubusCheckSquare>(find.byType(KubusCheckSquare)).value,
      isFalse,
    );

    flash.value = true;
    await tester.pump();
    expect(
      tester.widget<KubusCheckSquare>(find.byType(KubusCheckSquare)).value,
      isTrue,
    );
    expect(
      tester
          .widget<KubusIcon>(find.descendant(
              of: find.byType(KubusCheckSquare),
              matching: find.byType(KubusIcon)))
          .glyph,
      KubusGlyph.check,
    );
  });

  testWidgets('settings expose only actions with real effects', (tester) async {
    var flashChanges = 0;
    var clears = 0;
    var resets = 0;
    void toggleFlash() => flashChanges++;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Material(
          child: ArSettingsSheet(
            flashLabel: 'Flash',
            flash: ValueNotifier<bool>(false),
            onToggleFlash: toggleFlash,
            clearAllLabel: 'Clear all',
            onClearAll: () => clears++,
            resetLabel: 'Reset AR session',
            onReset: () => resets++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Flash'));
    await tester.pump();
    expect(flashChanges, 1);
    expect(find.text('Scanner overlay'), findsNothing);
    expect(find.text('Show feature points'), findsNothing);
    expect(find.text('Show planes'), findsNothing);
    expect(find.text('Auto-detect surfaces'), findsNothing);
    expect(find.text('Debug info'), findsNothing);
    expect(find.text('Model scale'), findsNothing);
    expect(find.text('Create artwork location marker'), findsNothing);

    await tester.tap(find.text('Clear all'));
    await tester.tap(find.text('Reset AR session'));
    expect(clears, 1);
    expect(resets, 1);
  });

  testWidgets('a failed artwork read offers one retry without claiming empty',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ArArtworkChoiceSheet(
            works: const [],
            emptyLabel: 'This did not load.',
            didNotLoad: true,
            retryLabel: 'Retry',
            onRetry: () => retries++,
            byArtist: (artist) => 'By $artist',
          ),
        ),
      ),
    );

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('No works in AR yet.'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });
}
