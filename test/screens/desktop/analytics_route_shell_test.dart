import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop_profile;
import 'package:art_kubus/screens/activity/advanced_analytics_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../features/analytics/figures_support.dart';
import '../../support/map_shell_providers.dart';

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

  for (final (label, route) in <(String, String)>[
    ('/map', ShellRoutes.map),
    ('/community', ShellRoutes.community),
    ('/analytics', ShellRoutes.analytics),
  ]) {
    testWidgets('$label keeps a dirty desktop editor through narrow and back',
        (tester) async {
      final requests = <http.Request>[];
      // The shell tells the server who is present; that is no profile data.
      Iterable<http.Request> writes() => requests.where((request) =>
          request.method != 'GET' &&
          !request.url.path.startsWith('/api/presence/'));
      BackendApiService().setHttpClient(
        MockClient((request) async {
          requests.add(request);
          return http.Response('{}', 404);
        }),
      );
      addTearDown(() => BackendApiService().setHttpClient(http.Client()));
      final builder = ShellRoutes.builders[route]!;
      final errors = await pumpFigures(
        tester,
        api: FiguresApi(),
        size: const Size(1280, 900),
        child: MediaQuery.fromView(
          view: tester.view,
          child: Builder(builder: builder),
        ),
        extraProviders: mapShellProviders(),
      );
      await settleFigures(tester);
      expect(errors, isEmpty);
      expect(find.byType(DesktopShell), findsOneWidget);

      // The first look at the map stands over everything until it is skipped.
      final skip = find.text('Skip');
      if (skip.evaluate().isNotEmpty) {
        await tester.tap(skip);
        await settleFigures(tester);
      }
      await tester.tap(find.byKey(const Key('island_profile')));
      await settleFigures(tester);
      final edit = find.byKey(const ValueKey<String>('profile-edit-button'));
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(desktop_profile.ProfileEditScreen), findsOneWidget);
      final writesBeforeTyping = writes().length;
      final bio = find.byKey(const Key('profile_edit_field_bio'));
      await tester.ensureVisible(bio);
      await tester.pump();
      await tester.enterText(bio, 'Keep these words while the window narrows');
      await tester.pump(const Duration(seconds: 1));

      tester.view.physicalSize = const Size(899, 900);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(DesktopShell), findsOneWidget,
          reason: '$label keeps the held desktop shell');
      expect(find.byKey(const Key('profile_edit_field_bio')), findsOneWidget);
      expect(
        tester.widget<TextFormField>(bio).controller!.text,
        'Keep these words while the window narrows',
      );

      tester.view.physicalSize = const Size(1280, 900);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(DesktopShell), findsOneWidget);
      expect(
        tester.widget<TextFormField>(bio).controller!.text,
        'Keep these words while the window narrows',
      );

      tester.view.physicalSize = const Size(899, 900);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey<String>('page_back')));
      await tester.pump();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(desktop_profile.ProfileEditScreen)),
      )!;
      expect(find.text(l10n.creatorLeaveTitle), findsOneWidget);
      await tester.tap(find.text(l10n.creatorLeave));
      await settleFigures(tester);

      expect(find.byType(DesktopShell), findsNothing,
          reason: 'the phone layout follows as soon as the editor is left');
      if (route == ShellRoutes.analytics) {
        expect(find.byType(AdvancedAnalyticsScreen), findsOneWidget,
            reason: 'the direct analytics address keeps its page on phone');
        expect(find.byType(MainApp), findsNothing);
      } else {
        expect(find.byType(MainApp), findsOneWidget);
      }
      expect(
        writes(),
        hasLength(writesBeforeTyping),
        reason: 'narrowing and discarding the editor do not save profile data',
      );
      expect(errors, isEmpty);
    });
  }
}
