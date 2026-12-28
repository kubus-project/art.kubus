import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Widget _app(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a held Google request shows one localized retry problem',
      (tester) async {
    late GoogleSignInAttempt attempt;
    await tester.runAsync(() async {
      final request = Completer<GoogleAuthResult?>();
      attempt = await runGoogleSignInAttempt(
        signIn: () => request.future,
        timeout: const Duration(milliseconds: 1),
      );
    });

    void retry() {}
    await tester.pumpWidget(_app(Builder(builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      final problem = googleSignInAttemptProblem(
        attempt,
        timeoutMessage: l10n.authGoogleSignInFailed,
      );
      return problem == null
          ? const SizedBox.shrink()
          : KubusProblemLine(
              problem,
              retryLabel: l10n.commonRetry,
              onRetry: retry,
            );
    })));

    expect(find.byType(KubusProblemLine), findsOneWidget);
    expect(
      find.text('Google sign-in failed. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a completed null Google request stays silent', (tester) async {
    final attempt = await runGoogleSignInAttempt(
      signIn: () async => null,
      timeout: const Duration(milliseconds: 1),
    );

    await tester.pumpWidget(_app(Builder(builder: (context) {
      final problem = googleSignInAttemptProblem(
        attempt,
        timeoutMessage: AppLocalizations.of(context)!.authGoogleSignInFailed,
      );
      return problem == null
          ? const SizedBox.shrink()
          : KubusProblemLine(
              problem,
              retryLabel: AppLocalizations.of(context)!.commonRetry,
              onRetry: () {},
            );
    })));

    expect(find.byType(KubusProblemLine), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });
}
