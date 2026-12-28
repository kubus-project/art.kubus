import 'package:art_kubus/widgets/common/kubus_stock_icon.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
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
      'more; the default draws none either (plan S4)', (tester) async {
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

    // It brings no space of its own above or below: the caller sets it.
    expect(
        tester.getTopLeft(find.byType(KubusStockIcon)).dy -
            tester.getTopLeft(find.byType(EmptyStateCard)).dy,
        0);

    await tester.pumpWidget(host(const Center(
      child: EmptyStateCard(title: 'No records', description: 'None yet.'),
    )));
    expect(decorations().where((d) => d.border != null), isEmpty);
    expect(find.byType(KubusStockIcon), findsNothing);
    semantics.dispose();
  });

  testWidgets(
      'the flat state\'s action is a square text link of at least 48 px; the '
      'default has one ink action (plan S4)', (tester) async {
    var taps = 0;
    Widget state({required bool flat}) => host(Center(
          child: EmptyStateCard(
            flat: flat,
            title: 'No art nearby',
            description: 'Try again later.',
            showAction: true,
            actionLabel: 'Refresh',
            onAction: () => taps++,
          ),
        ));
    await tester.pumpWidget(state(flat: true));
    expect(find.byType(KubusButton), findsNothing);
    final link = find.widgetWithText(TextButton, 'Refresh');
    expect(link, findsOneWidget);
    expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(link).width, greaterThanOrEqualTo(48));
    final style = tester.widget<TextButton>(link).style!;
    expect(
        style.shape!.resolve(<WidgetState>{}), const RoundedRectangleBorder());
    expect(style.textStyle!.resolve(<WidgetState>{})!.fontSize, 15);
    expect(style.foregroundColor!.resolve(<WidgetState>{}),
        KubusColorRoles.of(tester.element(link)).active);
    // Centred under the centred words.
    expect(tester.getCenter(find.text('Refresh')).dx,
        closeTo(tester.getCenter(find.text('No art nearby')).dx, 0.5));
    await tester.tap(link);
    expect(taps, 1);

    await tester.pumpWidget(state(flat: false));
    final button = find.widgetWithText(TextButton, 'Refresh');
    expect(tester.getSize(button).height, 48);
    expect(
        tester
            .widget<TextButton>(button)
            .style!
            .shape!
            .resolve(<WidgetState>{}),
        const RoundedRectangleBorder());
    await tester.tap(button);
    expect(taps, 2);
  });

  testWidgets('the flat state fits a fixed-height slot', (tester) async {
    await tester.pumpWidget(host(const Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: 200,
        child: EmptyStateCard(
            flat: true, title: 'No records', description: 'None yet.'),
      ),
    )));
    expect(tester.getSize(find.byType(EmptyStateCard)).height, 200);
    expect(tester.takeException(), isNull);
  });
}
