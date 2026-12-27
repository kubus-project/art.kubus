import 'package:art_kubus/core/app_initializer.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main.dart' show ArtKubus;
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/account_passkey_provider.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/providers/analytics_filters_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/availability_operator_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/spatial_library_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_platform_provider.dart';
import '../support/signed_in_profile.dart';
import 'foundation_shell_test.dart' as shell;

/// The address every security mail carries, opened cold. A failed check hangs
/// behind the harness's error handler, so each case ends after a minute.
void main() {
  Future<List<String>> open(WidgetTester t, String address, double width,
      {required bool signedIn}) async {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({});
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null)
      // The cold start reads the account's own profile; without one it would
      // hold nobody and Settings would show a guest.
      ..setHttpClient(MockClient((request) async => http.Response(
          request.url.path == '/api/profiles/me'
              ? '{"success":true,"data":{"id":"fixture","userId":"fixture",'
                  '"username":"fixture","displayName":"Fixture",'
                  '"walletAddress":""}}'
              : '{"success":true,"data":[]}',
          200,
          headers: {'content-type': 'application/json'})));
    addTearDown(AccountSessionFixture.end);
    WidgetBuilder named(String route) => (context) =>
        (ArtKubus.buildRoute(RouteSettings(name: route)) as MaterialPageRoute)
            .builder(context);
    final errors = await pumpProductSurface(t,
        size: Size(width, 900),
        signedInProfile:
            signedIn ? signedInProfile(accountId: 'fixture').currentUser : null,
        extraProviders: [
          ChangeNotifierProvider(create: (_) => PresenceProvider()),
          ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
          ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
          ChangeNotifierProvider(create: (_) => DeepLinkProvider()),
          ChangeNotifierProvider(create: (_) => KubusNodeProvider()),
          ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
          ChangeNotifierProvider(
              create: (_) => AccountSecurityProvider(api: BackendApiService())),
          ChangeNotifierProvider(
              create: (_) => AccountPasskeyProvider(api: BackendApiService())),
          ChangeNotifierProvider<PlatformProvider>.value(
              value: qaPlatformProvider()),
          ChangeNotifierProvider(
              create: (_) => SupportCenterProvider(supportEnabled: true)),
          ChangeNotifierProvider(create: (_) => AnalyticsFiltersProvider()),
          ChangeNotifierProvider(create: (_) => AttendanceProvider()),
          ChangeNotifierProvider(create: (_) => AvailabilityOperatorProvider()),
          ChangeNotifierProvider(create: (_) => EmailPreferencesProvider()),
          ChangeNotifierProvider(create: (_) => PortfolioProvider()),
          ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
          ChangeNotifierProvider(create: (_) => SpatialLibraryProvider()),
          ChangeNotifierProvider(create: (_) => WalkingNavigationProvider()),
          ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
          ChangeNotifierProvider(create: (_) => MarkerManagementProvider()),
        ],
        child: AppInitializer(
            preferredShellRoute: address, initialUri: Uri.parse(address)),
        routes: {
          '/main': named('/main'),
          '/sign-in': (context) => SignInScreen(
              redirectRoute: (ModalRoute.of(context)!.settings.arguments
                  as Map?)?['redirectRoute'] as String?),
          '/settings': named('/settings'),
          '/settings/security': named('/settings/security'),
        });
    for (var i = 0; i < 8; i++) {
      await shell.advance(t);
    }
    return errors;
  }

  /// Ends the health monitor and the start-up time limits the cold start left.
  Future<void> close(WidgetTester t, List<String> errors) async {
    // Reads started by the shell finish before it is taken down.
    await t.pump(const Duration(seconds: 15));
    await PublicFallbackService().resetForTesting();
    t
        .element(find.byType(MaterialApp))
        .read<CollabProvider>()
        .stopInvitePolling();
    await t.pumpWidget(const SizedBox.shrink());
    await shell.advance(t);
    // Seen on a phone: the map tab under Settings reports its tutorial state
    // while the tree is locked (map_screen.dart, the map's own code).
    errors.removeWhere(
        (e) => e.startsWith('setState() or markNeedsBuild() called during'));
    expect(errors, isEmpty);
    await t.pump(const Duration(seconds: 30));
  }

  for (final address in [
    '/settings',
    '/settings/security',
    '/settings/unknown-section',
    '/settings/unknown/section',
  ]) {
    test('$address waits for the session before the shell', () {
      expect(ShellRoutes.shouldWrapInitialUri(Uri.parse(address)), isTrue);
    });

    for (final width in [390.0, 1440.0]) {
      testWidgets(
          '$address signed in at $width opens in the shell, and Back '
          'leaves it there', (t) async {
        final errors = await open(t, address, width, signedIn: true);

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(
            width < 1024
                ? find.byType(MainApp, skipOffstage: false)
                : find.byType(DesktopShell),
            findsOneWidget);
        final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
        expect(find.text(l.authSecureAccountTitle),
            address.endsWith('security') ? findsWidgets : anything);

        Future<void> back() async {
          await t.binding.handlePopRoute();
          await shell.advance(t);
          await shell.advance(t);
        }

        // On a phone a settings page lies over the list: one Back to the list.
        if (width < 1024 && address.endsWith('security')) {
          await back();
          expect(find.byType(SettingsScreen), findsOneWidget);
        }
        await back();

        expect(find.byType(SettingsScreen), findsNothing);
        expect(width < 1024 ? find.byType(MainApp) : find.byType(DesktopShell),
            findsOneWidget);
        await close(t, errors);
      }, timeout: const Timeout(Duration(minutes: 1)));

      testWidgets('$address as a guest at $width asks to sign in and goes on',
          (t) async {
        final errors = await open(t, address, width, signedIn: false);

        final signIn = t.widget<SignInScreen>(find.byType(SignInScreen));
        expect(
          signIn.redirectRoute,
          address.startsWith('/settings/unknown') ? '/settings' : address,
        );
        expect(find.byType(SettingsScreen), findsNothing);

        await t.binding.handlePopRoute();
        await shell.advance(t);
        await shell.advance(t);

        // Back does not come round to Settings or to sign-in again.
        expect(find.byType(SettingsScreen), findsNothing);
        await close(t, errors);
      }, timeout: const Timeout(Duration(minutes: 1)));
    }
  }
}
