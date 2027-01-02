import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/isometric_pulse.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/semantics_tree.dart';

Future<void> _pump(WidgetTester tester, Widget child, {bool still = false}) =>
    tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Center(
            child: SizedBox(width: 1440, child: Column(children: [child]))),
      ),
    ));

void main() {
  // The tile drawing covers only a short stretch of a very flat box.
  testWidgets('a flat loading bar is a plain line over the whole width',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    for (final height in [2.0, 4.0]) {
      await _pump(tester, InlineLoading(height: height, color: Colors.blue));
      final line = find.byType(LinearProgressIndicator);
      expect(tester.getSize(line), Size(1440, height));
      final bar = tester.widget<LinearProgressIndicator>(line);
      expect(bar.value, isNull);
      expect(bar.color, Colors.blue);
      expect(bar.borderRadius, BorderRadius.zero);
      expect(
          spokenNodes(tester).map((node) => node.label), contains('Loading'));
    }
    await _pump(tester, const InlineLoading(height: 4), still: true);
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        1);
    await _pump(tester, const InlineLoading(height: 4, progress: .25));
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        .25);
    semantics.dispose();
  });

  testWidgets('a square loading mark keeps its tiles', (tester) async {
    await _pump(tester, const InlineLoading(width: 40, height: 40));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byType(IsometricPulse), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('a width-only loading mark uses the same tiles', (tester) async {
    await _pump(tester, const InlineLoading(width: 40));
    expect(find.byType(IsometricPulse), findsOneWidget);
    expect(tester.getSize(find.byType(IsometricPulse)).width, 40);
  });

  testWidgets('a square loading mark stands still with reduced motion',
      (tester) async {
    await _pump(tester, const InlineLoading.square(), still: true);
    expect(tester.hasRunningAnimations, isFalse);
    await _pump(tester, const InlineLoading.square());
    expect(tester.hasRunningAnimations, isTrue);
  });
}
