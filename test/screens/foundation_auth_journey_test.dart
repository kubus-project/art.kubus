import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/services/passkey_error_mapper.dart';
import 'foundation_shell_test.dart' as shell;
import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/signed_in_profile.dart';
import '../support/account_session_fixture.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/screens/auth/register_screen.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/island_harness.dart';
import '../support/qa_font_loader.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';

Finder k(String name) => find.byKey(Key(name));

class _Success implements PostAuthCoordinator {
  @override
  dynamic noSuchMethod(Invocation i) => Future.value(PostAuthResult(
        completed: true,
        routeName: '/main',
        isSessionCurrent: () => true,
      ));
}

void savedTests() {
  for (final width in [390.0, 1440.0]) {
    for (final result in ['success', 'back', 'skip', 'password']) {
      final phone = width == 390;
      testWidgets('Saved verification $width $result', (t) async {
        installEmptySecureStorage();
        SharedPreferences.setMockInitialValues({});
        BackendApiService().setHttpClient(MockClient((req) async =>
            req.url.path.endsWith('/login/email')
                ? http.Response(
                    result == 'password'
                        ? '{"errorCode":"EMAIL_PASSWORD_NOT_CONFIGURED"}'
                        : '{"requiresEmailVerification":true}',
                    result == 'password' ? 400 : 403,
                    headers: {'content-type': 'application/json'})
                : http.Response('{"success":true,"data":[]}', 200,
                    headers: {'content-type': 'application/json'})));
        final profile = ProfileProvider();
        final prior = FlutterError.onError;
        addTearDown(AccountSessionFixture.end);
        final errors = await pumpProductSurface(t,
            size: Size(width, 900),
            profileProvider: profile,
            extraProviders: [
              ChangeNotifierProvider(create: (_) => PresenceProvider()),
              ChangeNotifierProvider(
                  create: (_) => DeferredOnboardingProvider()),
              ChangeNotifierProvider(
                  create: (_) => PublicEntityTakeoverProvider()),
            ],
            child: !phone
                ? const DesktopShell()
                : const KubusPage(
                    title: 'Edit', place: KubusPlace.home, slivers: []),
            routes: {
              '/main': (_) => const MainApp(),
              '/verify-email': (_) =>
                  const VerifyEmailScreen(email: 'test@example.invalid'),
              '/sign-in': (c) => SignInScreen(
                  redirectRoute: (ModalRoute.of(c)!.settings.arguments
                      as Map?)?['redirectRoute'],
                  postAuthCoordinator: _Success()),
            });
        FlutterError.onError = prior;
        final l = AppLocalizations.of(t.element(k('island_home')))!;
        t.element(k('island_home')).read<MainTabProvider>().setIndex(3);
        if (phone) {
          await t.longPress(k('island_home'));
          await shell.advance(t);
        }
        await t.tap(k(phone ? 'island_open_saved' : 'island_saved'));
        await shell.advance(t);
        await t.tap(find.text(l.activationGateHaveAccount));
        await shell.advance(t);

        await t.tap(find.text(l.authContinueWithEmail));
        await shell.advance(t);
        await t.enterText(find.byType(TextField).first, 'test@example.invalid');
        await t.enterText(find.byType(TextField).last, 'fake-test-only');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await shell.advance(t);
        await shell.advance(t);
        if (result == 'password') {
          // Lead's ruling of 23 December: the same sentence as a wrong
          // password.
          expect(
              find.text(AuthEmailSignInAlternatives.fromConfig()
                  .refusedEmailSignInMessage(l)),
              findsWidgets);
          await shell.finish(t, errors);
          return;
        }
        expect(find.byType(VerifyEmailScreen), findsOneWidget);
        if (result == 'back') {
          await t.binding.handlePopRoute();
        } else {
          await t.tap(find.text(l.commonSignIn));
          await shell.advance(t);
          await shell.advance(t);
        }
        if (result == 'skip') {
          await t.tap(find.text(l.commonSkip).first);
        }
        if (result != 'success') {
          await shell.advance(t);
          await shell.advance(t);
          profile.setCurrentUser(
              signedInProfile(accountId: 'fixture').currentUser!);
          await shell.advance(t);
          expect(find.byType(SavedItemsScreen), findsNothing);
          await shell.finish(t, errors);
          return;
        }
        final dynamic state = t.state(find.byType(SignInScreen));
        profile
            .setCurrentUser(signedInProfile(accountId: 'fixture').currentUser!);
        await state.debugTriggerAuthSuccess(<String, dynamic>{});
        await shell.advance(t);
        await shell.advance(t);
        expect(find.byType(SavedItemsScreen), findsOneWidget);
        await t.binding.handlePopRoute();
        await shell.advance(t);
        expect(find.byType(SavedItemsScreen), findsNothing);
        await shell.finish(t, errors);
      });
    }
  }
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  savedTests();
  for (final lang in ['en', 'sl']) {
    test('passkey error offers only available methods $lang', () async {
      final l = await AppLocalizations.delegate.load(Locale(lang));
      final failure = mapWebAuthnException('unknown');
      expect(
          signInPasskeyError(l, failure),
          AppConfig.enableWeb3
              ? l.authPasskeySignInFailed
              : '${l.authPasskeySignInFailed}. ${l.authStoreMethods}');
      final cancelled = passkeyCancelledException();
      // A prompt the person closed says nothing (ruling after signin-8).
      expect(signInPasskeyError(l, cancelled), isNull);
      final serverFailure = BackendApiRequestException(
        statusCode: 500,
        path: '/api/account/passkeys',
        body: '{"message":"SERVER RAW PASSKEY TEXT"}',
      );
      final serverMessage = signInPasskeyError(l, serverFailure);
      expect(serverMessage, isNot(contains('SERVER RAW PASSKEY TEXT')));
      expect(
        serverMessage,
        AppConfig.enableWeb3
            ? l.authPasskeySignInFailed
            : '${l.authPasskeySignInFailed}. ${l.authStoreMethods}',
      );
    });
    testWidgets('registration wording $lang', (t) async {
      await pumpWithIsland(
          t,
          ChangeNotifierProvider(
              create: (_) => LocaleProvider(), child: const RegisterScreen()),
          size: const Size(1440, 900),
          locale: Locale(lang));
      await t.pumpAndSettle();
      final l = AppLocalizations.of(t.element(find.byType(RegisterScreen)))!;
      final text = t
          .widgetList<RichText>(find.byType(RichText))
          .map((w) => w.text.toPlainText())
          .toList();
      expect(text, isNot(contains(l.authStoreMethods)));
      expect(text, isNot(contains(l.authHighlightNoFees)));
      // One heading, one lead line (R47): the sentence stands once, and it
      // is the same one in every build.
      expect(text.where((v) => v == l.authRegisterLead), hasLength(1));
    });
    testWidgets('linked account progress $lang', (t) async {
      await pumpWithIsland(
          t,
          const Scaffold(
              body: PostAuthLoadingContent(
                  stage: PostAuthStage.securingWallet,
                  step: 0,
                  running: true,
                  onRetry: null,
                  onBack: null)),
          size: const Size(1440, 900),
          locale: Locale(lang));
      final l =
          AppLocalizations.of(t.element(find.byType(PostAuthLoadingContent)))!;
      // Securing a wallet or an account is one step to a visitor: signing in.
      expect(find.text(l.postAuthStepSignIn), findsOneWidget);
      expect(find.text(l.postAuthSecuringWallet), findsNothing);
    });
  }
}
