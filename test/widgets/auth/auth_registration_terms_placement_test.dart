import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/auth/account_terms_line.dart';
import 'package:art_kubus/widgets/auth_methods_panel_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _registration(Locale locale, String state) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: AuthMethodsPanelRegistrationMethods(
            embedded: false,
            colorScheme: const ColorScheme.light(),
            roles: KubusColorRoles.light,
            showCompactEmailForm: state == 'email',
            showInlineWalletFlow: state == 'wallet',
            compactLayout: false,
            enableWallet: true,
            enableEmail: true,
            enableGoogle: true,
            showAlternativeMethods: true,
            isGoogleSubmitting: false,
            showPreferredGoogleContinuation: state == 'google',
            emailFormShell: const Text('email submit form'),
            inlineWalletSurface: const Text('wallet account form'),
            onShowCompactEmailForm: () {},
            onToggleAlternativeMethods: (_) {},
            onShowConnectWalletModal: () {},
            onGooglePressed: () {},
            onRevealAllRegistrationMethods: () {},
            onWebGoogleAuthResult: (_) async {},
            onWebGoogleAuthError: (_) {},
          ),
        ),
      ),
    );

void main() {
  for (final locale in const [Locale('en'), Locale('sl')]) {
    for (final state in ['methods', 'email', 'google', 'wallet']) {
      testWidgets('${locale.languageCode}: $state has one account terms line',
          (tester) async {
        await tester.pumpWidget(_registration(locale, state));
        expect(find.byType(AccountTermsLine), findsOneWidget);
      });
    }
  }
}
