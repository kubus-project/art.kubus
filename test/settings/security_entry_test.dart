import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/settings_fixture.dart';
import '../support/settings_navigation.dart';

Map<String, dynamic> _securityResponse() => <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'capabilities': <String, dynamic>{'sessionControls': true},
        'sessions': <String, dynamic>{
          'lifetime': 'standard',
          'options': <String>['standard', '1d'],
          'pendingLifetime': null,
          'pendingFrom': null,
          'signedOutEverywhereAt': null,
        },
      },
    };

Finder _pageHead(String title) =>
    find.byWidgetPredicate((w) => w is KubusSquareTitle && w.title == title);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final size in [
    const Size(390, 844),
    const Size(1024, 900),
    const Size(1440, 900),
    const Size(2400, 1000),
  ]) {
    testWidgets(
      'a signed-in account without a wallet opens sign-in security at ${size.width.toInt()} px',
      (tester) async {
        await settingsFixture(tester, size);
        await openSetting(
          tester,
          size.width >= 1024
              ? 'desktop_settings_sidebar_item_3'
              : 'settings_row_security',
        );

        expect(find.byType(SettingsScreen), findsOneWidget);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(SettingsScreen)),
        )!;
        // The phone draws the page's name at its head; the wide window names it
        // in the list and over its column.
        expect(
          size.width >= 1024
              ? find.text(l10n.settingsPageSecurity)
              : _pageHead(l10n.settingsPageSecurity),
          size.width >= 1024 ? findsNWidgets(2) : findsOneWidget,
        );
        expect(find.text(l10n.securityHubAccountSignInGroup), findsOneWidget);
        expect(find.byKey(const Key('settings_confirmation')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('phone security destination fits at 320 px and 200% text',
      (tester) async {
    await settingsFixture(tester, const Size(320, 760), scale: 2);
    await openSetting(tester, 'settings_row_security');

    expect(
        _pageHead(AppLocalizations.of(
          tester.element(find.byType(SettingsScreen)),
        )!
            .settingsPageSecurity),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'store build keeps account security and returns a wallet-only account to sign-in',
    (tester) async {
      final provider = AccountSecurityProvider(
        fetch: () async => _securityResponse(),
        signOutEverywhere: () async {},
      )..bindAccount(
          accountId: 'sample',
          isSignedIn: true,
          hasAccountToken: true,
        );
      addTearDown(provider.dispose);
      await settingsFixture(
        tester,
        const Size(390, 844),
        email: false,
        walletOnly: true,
        accountSecurityProvider: provider,
      );
      await openSetting(tester, 'settings_row_security');
      for (var attempt = 0; attempt < 8; attempt++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SettingsScreen)),
      )!;

      expect(find.text(l10n.securityHubAccountSignInGroup), findsOneWidget);
      expect(find.text(l10n.securityHubSignInLengthTitle), findsOneWidget);
      expect(find.text(l10n.settingsSetPinTileTitle), findsOneWidget);
      expect(find.text(l10n.settingsAutoLockTileTitle), findsOneWidget);
      expect(find.text(l10n.securityHubWalletAccessState), findsNothing);
      expect(find.text(l10n.securityHubWalletRecoveryPasskey), findsNothing);
      var visibleCopy = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
          .join(' ')
          .toLowerCase();
      expect(visibleCopy, isNot(contains('wallet')));
      expect(visibleCopy, isNot(contains('web3')));

      await tester.tap(find.text(l10n.securityHubSignOutEverywhereAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.securityHubSignOutEverywhereAction).last);
      await tester.pump();
      // Clearing the stored sign-in waits behind a lock with time limits.
      await tester.pump(const Duration(seconds: 12));
      await tester.pump(const Duration(milliseconds: 400));

      expect(BackendApiService().hasAuthSession, isFalse);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(ConnectWallet), findsNothing);
      visibleCopy = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
          .join(' ')
          .toLowerCase();
      expect(visibleCopy, isNot(contains('wallet')));
      expect(visibleCopy, isNot(contains('web3')));
      expect(tester.takeException(), isNull);
    },
    skip: AppConfig.isFeatureEnabled('web3'),
  );
}
