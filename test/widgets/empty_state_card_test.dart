import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
      'announces the empty-state title and description as a live region',
      (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: EmptyStateCard(
              title: 'No records',
              description: 'Create one to get started.',
            ),
          ),
        ),
      ),
    );

    final finder = find.bySemanticsLabel(
      'No records. Create one to get started.',
    );
    expect(finder, findsOneWidget);
    expect(
      tester.getSemantics(finder).flagsCollection.isLiveRegion,
      isTrue,
    );

    semantics.dispose();
  });

  Widget host(Widget body) => ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
        child: MaterialApp(home: Scaffold(body: body)),
      );

  testWidgets('hugs its content under a Center instead of filling the screen',
      (tester) async {
    await tester.pumpWidget(host(const Center(
      child: EmptyStateCard(title: 'No records', description: 'None yet.'),
    )));
    final height = tester.getSize(find.byType(EmptyStateCard)).height;
    expect(height, lessThan(300));
  });

  testWidgets('fills a fixed-height slot', (tester) async {
    await tester.pumpWidget(host(const Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: 400,
        child: EmptyStateCard(title: 'No records', description: 'None yet.'),
      ),
    )));
    expect(tester.getSize(find.byType(EmptyStateCard)).height, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the flat state draws no fill, border or radius and reads at 15 px or '
      'more; the default keeps its surface', (tester) async {
    final semantics = tester.ensureSemantics();
    Iterable<BoxDecoration> decorations() => tester
        .widgetList<DecoratedBox>(find.descendant(
            of: find.byType(EmptyStateCard),
            matching: find.byType(DecoratedBox)))
        .map((box) => box.decoration)
        .whereType<BoxDecoration>();

    await tester.pumpWidget(host(const Center(
      child: EmptyStateCard(
        flat: true,
        title: 'No posts yet',
        description: 'Follow people to see their posts here.',
      ),
    )));
    expect(decorations(), isEmpty);
    final title = tester.widget<Text>(find.text('No posts yet'));
    expect(title.style!.fontFamily, KubusTypography.contentFamily);
    expect(title.style!.fontSize, 17);
    expect(title.style!.fontWeight, FontWeight.w600);
    final description = tester
        .widget<Text>(find.text('Follow people to see their posts here.'));
    expect(description.style!.fontFamily, KubusTypography.contentFamily);
    expect(description.style!.fontSize, 15);
    // Still announced as one live region.
    expect(
      find.bySemanticsLabel(
          'No posts yet. Follow people to see their posts here.'),
      findsOneWidget,
    );

    await tester.pumpWidget(host(const Center(
      child: EmptyStateCard(title: 'No records', description: 'None yet.'),
    )));
    final surface = decorations().single;
    expect(surface.border, isNotNull);
    expect(surface.borderRadius, isNot(BorderRadius.zero));
    semantics.dispose();
  });
}
