import 'package:art_kubus/utils/kubus_map_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/map/kubus_map_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('body geometry tracks extended nav, safe area, and keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 844);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewPadding);

    for (final keyboardInset in <double>[0, 300, -1]) {
      final effectiveKeyboardInset = keyboardInset < 0 ? 0.0 : keyboardInset;
      var actualReservation = -1.0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(393, 844),
              padding: EdgeInsets.only(
                bottom: keyboardInset < 0 ? 24 : 0,
              ),
              viewPadding: const EdgeInsets.only(bottom: 24),
              viewInsets: EdgeInsets.only(bottom: effectiveKeyboardInset),
            ),
            child: Scaffold(
              extendBody: true,
              resizeToAvoidBottomInset: true,
              bottomNavigationBar:
                  keyboardInset == 0 ? const SizedBox(height: 88) : null,
              body: Builder(
                builder: (context) {
                  actualReservation = MediaQuery.paddingOf(context).bottom;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        actualReservation,
        keyboardInset == 0 ? 88 : (keyboardInset < 0 ? 24 : 0),
      );
    }
  });

  testWidgets('compact attribution target is stable from first frame onward', (
    tester,
  ) async {
    final semanticsHandle = tester.ensureSemantics();
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: KubusMapAttributionControl(
              key: key,
              compact: true,
              semanticsLabel: 'Map attribution',
              minHeight: KubusMapMetrics.mobileControlSize,
              onPressed: () {},
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byKey(key)), const Size(48, 48));
    expect(find.byType(KubusIcon), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(tester.getSize(find.byKey(key)), const Size(48, 48));

    final semantics = tester
        .getSemantics(find.bySemanticsLabel(RegExp('Map attribution')))
        .getSemanticsData();
    expect(semantics.label, contains('Map attribution'));
    expect(semantics.label, contains(kubusMapAttributionCredit));
    expect(semantics.hasAction(SemanticsAction.tap), isTrue);
    semanticsHandle.dispose();
  });
}
