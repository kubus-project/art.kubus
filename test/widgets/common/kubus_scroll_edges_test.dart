import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_scroll_edges.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('dialog shows an edge below overflowing words only',
      (tester) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<BorderStyle> bottomEdge(String words) async {
      // The dialog of the words before goes with its page.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => KubusAlertDialog(
                    title: const Text('Words'),
                    content: Text(words),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final edges = find.byType(KubusScrollEdges);
      expect(edges, findsOneWidget);
      final edgeRect = tester.getRect(edges);
      final scroll = find.descendant(
        of: find.byType(KubusAlertDialog),
        matching: find.byType(SingleChildScrollView),
      );
      expect(edgeRect, tester.getRect(scroll.first));
      final painted = tester.widget<DecoratedBox>(find
          .descendant(
            of: edges,
            matching: find.byType(DecoratedBox),
          )
          .first);
      final border = painted.decoration as BoxDecoration;
      expect(border.border, isA<Border>());
      return (border.border! as Border).bottom.style;
    }

    final overflowing =
        await bottomEdge(List<String>.filled(220, 'curatorial').join(' '));
    expect(overflowing, BorderStyle.solid);

    final fitting = await bottomEdge('A few words fit beside the buttons.');
    expect(fitting, BorderStyle.none);
  });
}
