import 'package:art_kubus/widgets/common/kubus_stock_icon.dart';
import 'package:art_kubus/providers/themeprovider.dart';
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

  testWidgets('the family empty state keeps its words in one live region',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(host(const Center(
      child: EmptyStateCard(
        title: 'No posts yet',
        description: 'Follow people to see their posts here.',
      ),
    )));
    expect(find.byType(KubusStockIcon), findsNothing);
    expect(find.text('No posts yet'), findsOneWidget);
    expect(find.text('Follow people to see their posts here.'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
          'No posts yet. Follow people to see their posts here.'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('the family state action is square and responds', (tester) async {
    var taps = 0;
    await tester.pumpWidget(host(Center(
      child: EmptyStateCard(
        title: 'No art nearby',
        description: 'Try again later.',
        showAction: true,
        actionLabel: 'Refresh',
        onAction: () => taps++,
      ),
    )));
    final button = find.widgetWithText(TextButton, 'Refresh');
    expect(button, findsOneWidget);
    expect(tester.getSize(button).height, 48);
    expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
    expect(
        tester
            .widget<TextButton>(button)
            .style!
            .shape!
            .resolve(<WidgetState>{}),
        const RoundedRectangleBorder());
    await tester.tap(button);
    expect(taps, 1);
  });

  testWidgets('the family empty state fits a fixed-height slot',
      (tester) async {
    await tester.pumpWidget(host(const Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: 200,
        child: EmptyStateCard(title: 'No records', description: 'None yet.'),
      ),
    )));
    expect(tester.getSize(find.byType(EmptyStateCard)).height, 200);
    expect(tester.takeException(), isNull);
  });
}
