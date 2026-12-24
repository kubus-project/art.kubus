import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/map/panels/kubus_detail_panel.dart';
import 'package:art_kubus/widgets/map/panels/marker_info_detail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('KubusDetailPanel renders provided sections for each kind',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                height: 220,
                child: KubusDetailPanel(
                  kind: DetailPanelKind.artwork,
                  presentation: PanelPresentation.sidePanel,
                  header: DetailHeader(
                    closeTooltip: 'Close',
                    onClose: () {},
                  ),
                  sections: const [
                    Text('Artwork section'),
                  ],
                ),
              ),
              SizedBox(
                height: 220,
                child: KubusDetailPanel(
                  kind: DetailPanelKind.exhibition,
                  presentation: PanelPresentation.sidePanel,
                  header: DetailHeader(
                    closeTooltip: 'Close',
                    onClose: () {},
                  ),
                  sections: const [
                    Text('Exhibition section'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Artwork section'), findsOneWidget);
    expect(find.text('Exhibition section'), findsOneWidget);
  });

  testWidgets('DetailHeader close callback and action callback are triggered',
      (tester) async {
    var closeTapped = 0;
    var actionTapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: Scaffold(
          body: SizedBox(
            height: 260,
            child: KubusDetailPanel(
              kind: DetailPanelKind.artwork,
              presentation: PanelPresentation.sidePanel,
              header: DetailHeader(
                closeTooltip: 'Close',
                onClose: () => closeTapped += 1,
              ),
              sections: [
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => actionTapped += 1,
                      child: const Text('Action'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.tap(find.text('Action'));
    await tester.pump();

    expect(closeTapped, 1);
    expect(actionTapped, 1);
  });

  testWidgets('the panel is flat: no glass, gradient or rounded corner',
      (tester) async {
    await tester.pumpWidget(_host(KubusDetailPanel(
      kind: DetailPanelKind.artwork,
      presentation: PanelPresentation.sidePanel,
      header: DetailHeader(closeTooltip: 'Close', onClose: () {}),
      sections: const [Text('Artwork section')],
    )));

    final panel = find.byType(KubusDetailPanel);
    expect(find.descendant(of: panel, matching: find.byType(BackdropFilter)),
        findsNothing);
    final decorations = tester
        .widgetList<DecoratedBox>(
            find.descendant(of: panel, matching: find.byType(DecoratedBox)))
        .map((box) => box.decoration)
        .whereType<BoxDecoration>();
    expect(decorations.where((d) => d.gradient != null), isEmpty);
    expect(decorations.where((d) => d.borderRadius != null), isEmpty);
    expect(tester.getSize(find.byTooltip('Close')), const Size(48, 48));
  });

  testWidgets('a short panel scrolls as a whole and keeps its actions',
      (tester) async {
    var opened = 0;
    var saved = 0;
    await tester.pumpWidget(_host(
      KubusDetailPanel(
        kind: DetailPanelKind.artwork,
        presentation: PanelPresentation.sidePanel,
        header: DetailHeader(closeTooltip: 'Close', onClose: () {}),
        sections: [
          MapDetailContent(
            kindColor: Colors.orange,
            kind: 'Artwork',
            title: 'A long title of a work on a public wall',
            facts: const [(KubusGlyph.locate, '120 m')],
            primaryLabel: 'View details',
            onPrimary: () => opened++,
            actions: [
              MarkerInfoDetailAction(
                icon: Icons.bookmark_border,
                label: '',
                tooltip: 'Save',
                onTap: () => saved++,
              ),
            ],
            description: 'Words about the work.',
          ),
        ],
      ),
      height: 118,
    ));

    final title = tester
        .widget<Text>(find.text('A long title of a work on a public wall'));
    expect(title.style!.fontSize, 21);
    expect(title.maxLines, isNull);
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      expect(text.style!.fontSize, greaterThanOrEqualTo(15), reason: text.data);
    }

    await tester.ensureVisible(find.text('View details'));
    await tester.pump();
    await tester.tap(find.text('View details'));
    await tester.ensureVisible(find.byTooltip('Save'));
    await tester.pump();
    expect(tester.getSize(find.byTooltip('Save')).height,
        greaterThanOrEqualTo(48));
    expect(
        tester.getSize(find.byTooltip('Save')).width, greaterThanOrEqualTo(48));
    await tester.tap(find.byTooltip('Save'));
    expect(opened, 1);
    expect(saved, 1);
    expect(tester.takeException(), isNull);
  });
}

Widget _host(Widget panel, {double height = 600}) => MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        body: SizedBox(width: 324, height: height, child: panel),
      ),
    );
