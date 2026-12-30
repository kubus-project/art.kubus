import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/activity/advanced_analytics_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/analytics/figures_support.dart';

void main() {
  /// The route as the app opens it, with its figures loaded.
  Future<List<String>> openRoute(WidgetTester tester, Size size) async {
    final builder = ShellRoutes.builders[ShellRoutes.analytics]!;
    final errors = await pumpFigures(
      tester,
      api: FiguresApi(),
      size: size,
      child: Builder(builder: (context) => builder(context)),
    );
    await settleFigures(tester);
    return errors;
  }

  /// The one head of the page: its title, once.
  void expectOneHead(WidgetTester tester) {
    final title = tester.widget<KubusSquareTitle>(
      find.byType(KubusSquareTitle),
    );
    expect(
      title.title,
      lookupAppLocalizations(const Locale('en')).analyticsFiguresTitle,
    );
  }

  testWidgets('the direct analytics route uses the desktop shell at desktop',
      (tester) async {
    final errors = await openRoute(tester, const Size(1440, 900));

    expect(find.byType(DesktopShell), findsOneWidget);
    expect(find.byType(AdvancedAnalyticsScreen), findsOneWidget);
    expectOneHead(tester);
    // The one Back is the rail's (R65): the page draws none of its own.
    final back = find.byKey(const ValueKey<String>('page_back'));
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(back, findsOneWidget);
    expect(
      find.descendant(of: find.byType(KubusUprightIslands), matching: back),
      findsOneWidget,
    );
    expect(errors, isEmpty);
  });

  testWidgets('Back on the direct address goes to the shell place under it',
      (tester) async {
    await openRoute(tester, const Size(1440, 900));
    await tester.tap(find.byKey(const ValueKey<String>('page_back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(AdvancedAnalyticsScreen), findsNothing);
    expect(find.byType(DesktopShell), findsOneWidget);
  });

  testWidgets('the 1024 px direct route opens the desktop figure page',
      (tester) async {
    final errors = await openRoute(tester, const Size(1024, 900));

    expect(find.byType(DesktopShell), findsOneWidget);
    expect(find.byType(AdvancedAnalyticsScreen), findsOneWidget);
    expectOneHead(tester);
    expect(errors, isEmpty);
  });

  testWidgets('the direct analytics route stays a phone page on a phone',
      (tester) async {
    final errors = await openRoute(tester, const Size(390, 844));

    expect(find.byType(DesktopShell), findsNothing);
    expect(find.byType(AdvancedAnalyticsScreen), findsOneWidget);
    expectOneHead(tester);
    expect(errors, isEmpty);
  });
}
