import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/qa_font_loader.dart';

Widget _buildHarness({
  required Widget child,
  required double width,
}) {
  return MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: MediaQuery(
      data: MediaQueryData(size: Size(width, 900)),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  Future<void> advance(WidgetTester tester, {required bool settle}) async {
    if (settle) {
      await tester.pumpAndSettle();
      return;
    }
    for (var index = 0; index < 6; index += 1) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openWalletEntryMenuIfNeeded(
    WidgetTester tester, {
    bool settle = true,
  }) async {
    final l10n = AppLocalizationsEn();
    final walletEntryLabels = <String>{
      l10n.authUseWalletInstead,
      l10n.authConnectWalletButton,
    };

    for (final label in walletEntryLabels) {
      final button = find.text(label);
      if (button.evaluate().isNotEmpty) {
        await tester.tap(button.first);
        await advance(tester, settle: settle);
        return;
      }
    }

    final showOtherOptions = find.text(l10n.authShowOtherOptions);
    if (showOtherOptions.evaluate().isNotEmpty) {
      await tester.tap(showOtherOptions.first);
      await advance(tester, settle: settle);
    }

    Finder? revealedWalletEntry;
    for (final label in walletEntryLabels) {
      final button = find.text(label);
      if (button.evaluate().isNotEmpty) {
        revealedWalletEntry = button;
        break;
      }
    }
    expect(revealedWalletEntry, isNotNull);
    await tester.tap(revealedWalletEntry!.first);
    await advance(tester, settle: settle);
  }

  testWidgets(
      'sign-in wallet menu shows the three wallet entry options on mobile',
      (tester) async {
    await tester.pumpWidget(
      _buildHarness(
        child: const SignInScreen(embedded: true),
        width: 500,
      ),
    );
    await tester.pumpAndSettle();

    await openWalletEntryMenuIfNeeded(tester);

    final l10n = AppLocalizationsEn();
    expect(
        find.text(l10n.connectWalletOptionWalletConnectTitle), findsOneWidget);
    expect(find.text(l10n.connectWalletCreateTitle), findsOneWidget);
    expect(find.text(l10n.connectWalletLinkExistingTitle), findsOneWidget);
    expect(find.byType(LiquidGlassPanel), findsNothing);
    // The wallet step carries no pills (ruling after signin-8).
    expect(find.text(l10n.connectWalletAdvancedBadge), findsNothing);
  });

  testWidgets(
      'registration wallet menu shows the same wallet entry options on desktop',
      (tester) async {
    await tester.pumpWidget(
      _buildHarness(
        child: const AuthMethodsPanel(embedded: true),
        width: 1100,
      ),
    );
    await tester.pumpAndSettle();

    await openWalletEntryMenuIfNeeded(tester);

    final l10n = AppLocalizationsEn();
    expect(
        find.text(l10n.connectWalletOptionWalletConnectTitle), findsOneWidget);
    expect(find.text(l10n.connectWalletCreateTitle), findsOneWidget);
    expect(find.text(l10n.connectWalletLinkExistingTitle), findsOneWidget);
    expect(find.byType(LiquidGlassPanel), findsNothing);
    // The wallet step carries no pills (ruling after signin-8).
    expect(find.text(l10n.connectWalletAdvancedBadge), findsNothing);
  });

  testWidgets('embedded wallet choices offer other options at their left edge',
      (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _buildHarness(
        child: const SignInScreen(embedded: true),
        width: 500,
      ),
    );
    await advance(tester, settle: false);
    await openWalletEntryMenuIfNeeded(tester, settle: false);

    final connectWallet = find.byType(ConnectWallet);
    final l10n = AppLocalizations.of(tester.element(connectWallet))!;
    final showOtherOptions = find.text(l10n.authShowOtherOptions);
    final chooseTitle = find.text(l10n.connectWalletChooseTitle);
    expect(connectWallet, findsOneWidget);
    expect(showOtherOptions, findsOneWidget);
    expect(chooseTitle, findsOneWidget);
    expect(
      find.descendant(
        of: connectWallet,
        matching: find.text(l10n.commonBack),
      ),
      findsNothing,
    );
    expect(
      tester.getTopLeft(showOtherOptions).dx,
      closeTo(tester.getTopLeft(chooseTitle).dx, 0.5),
    );
  });
}
