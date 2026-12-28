@TestOn('browser')
library;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/widgets/google_sign_in_web_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _buildSignInApp() {
  return ChangeNotifierProvider<WalletProvider>(
    create: (_) => WalletProvider(deferInit: true),
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const Scaffold(body: SignInScreen(embedded: true)),
    ),
  );
}

Future<void> _setAuthFailure(int statusCode, {String? errorCode}) async {
  final body = errorCode == null ? '{}' : '{"errorCode":"$errorCode"}';
  BackendApiService().setHttpClient(
    MockClient((_) async => http.Response(
          body,
          statusCode,
          headers: const {'content-type': 'application/json'},
        )),
  );
}

Future<AppLocalizations> _pumpSignIn(WidgetTester tester) async {
  await tester.pumpWidget(_buildSignInApp());
  await tester.pump();
  return AppLocalizations.of(tester.element(find.byType(SignInScreen)))!;
}

Future<void> _deliverGoogleResultThroughRenderedButton(
  WidgetTester tester,
) async {
  final button = tester.widget<GoogleSignInWebButton>(
    find.byType(GoogleSignInWebButton),
  );
  // As the button does it: its window opens, answers, and closes. An answer
  // nobody asked for is not taken.
  button.onBusyChanged!(true);
  await button.onAuthResult(
    GoogleAuthResult(
      idToken: 'fake-google-token',
      email: 'person@example.test',
      displayName: 'Test Person',
    ),
  );
  button.onBusyChanged!(false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    GoogleAuthService().setSignInOverrideForTesting(null);
  });

  tearDown(() {
    GoogleAuthService().setSignInOverrideForTesting(null);
    BackendApiService().setAuthTokenForTesting(null);
  });

  testWidgets(
      'rendered web Google binding displays the two-step update message',
      (tester) async {
    await _setAuthFailure(403, errorCode: 'TWO_FACTOR_REQUIRED');
    final l10n = await _pumpSignIn(tester);

    expect(find.byType(GoogleSignInWebButton), findsOneWidget);
    await _deliverGoogleResultThroughRenderedButton(tester);

    expect(find.text(l10n.authTwoStepNeedsUpdate), findsOneWidget);
  });

  testWidgets('rendered web Google binding keeps unrelated 403 copy',
      (tester) async {
    await _setAuthFailure(403);
    final l10n = await _pumpSignIn(tester);

    expect(find.byType(GoogleSignInWebButton), findsOneWidget);
    await _deliverGoogleResultThroughRenderedButton(tester);

    expect(find.text(l10n.authGoogleSignInFailed), findsOneWidget);
  });
}
