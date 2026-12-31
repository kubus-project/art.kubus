import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_connect_wallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regression coverage for the desktop connect-wallet composition.
///
/// The embedded [ConnectWallet] uses Expanded/SizedBox.expand internally, so the
/// desktop wrapper must always hand it a bounded height — both in the wide
/// two-column branch and the narrow single-column branch. These tests pump the
/// screen across the supported desktop/tablet widths and assert no layout
/// exception (overflow / unbounded-height) is thrown.
Widget _harness({Widget? screen}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      // The phone island asks who is signed in and what is new.
      ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider()),
      ChangeNotifierProvider<ProfileProvider>(create: (_) => ProfileProvider()),
      ChangeNotifierProvider<WalletProvider>.value(
        value: WalletProvider(deferInit: true),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: screen ?? const DesktopConnectWalletScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // 390 and 768 / 840 hit the narrow single-column branch (< 880); 1024,
  // 1280 and 1440 hit the wide two-column branch (>= 880).
  for (final width in <double>[390, 768, 840, 1024, 1280, 1440]) {
    testWidgets('renders without layout overflow at ${width.toInt()}px width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ConnectWallet), findsOneWidget);
    });
  }

  testWidgets('phone and desktop choices are plain family option rows',
      (tester) async {
    for (final width in <double>[390, 1440]) {
      await tester.binding.setSurfaceSize(Size(width, 1024));
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();

      expect(find.byType(KubusOptionRow), findsNWidgets(3));
      expect(find.byType(LiquidGlassCard), findsNothing);
      expect(find.byType(LiquidGlassPanel), findsNothing);
      expect(find.text('Create a new wallet'), findsOneWidget);
      expect(find.text('Link existing wallet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  testWidgets('phone and tablet wallet choices explain account recovery once',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final width in <double>[390, 768]) {
      await tester.binding.setSurfaceSize(Size(width, 1024));
      await tester.pumpWidget(_harness(screen: const ConnectWallet()));
      await tester.pumpAndSettle();
      final l10n =
          AppLocalizations.of(tester.element(find.byType(ConnectWallet)))!;
      final clarifier = find.text(l10n.walletSecurityBackendBackupClarifier);
      expect(clarifier, findsOneWidget);
      expect(
        tester.getTopLeft(clarifier).dy,
        greaterThan(
          tester.getBottomRight(find.byType(KubusOptionRow).last).dy,
        ),
      );
    }

    await tester.binding.setSurfaceSize(const Size(1280, 1024));
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    final desktopL10n =
        AppLocalizations.of(tester.element(find.byType(ConnectWallet)))!;
    expect(
      find.text(desktopL10n.walletSecurityBackendBackupClarifier),
      findsOneWidget,
    );
  });

  testWidgets(
      'recovery phrase entry is a flat form at phone and desktop widths',
      (tester) async {
    for (final width in <double>[390, 1440]) {
      await tester.binding.setSurfaceSize(Size(width, 1024));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link existing wallet').first);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Import wallet'), findsWidgets);
      expect(find.byType(LiquidGlassCard), findsNothing);
      expect(find.byType(LiquidGlassPanel), findsNothing);
      expect(tester.takeException(), isNull);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  testWidgets(
      'Back from a sub-step returns to the options and never to a sibling step',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1024));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_harness(screen: const ConnectWallet()));
    await tester.pumpAndSettle();
    expect(find.text('Create a new wallet'), findsWidgets);

    // Create -> Back used to land on the neighbouring "Import wallet" step.
    await tester.tap(find.text('Create a new wallet').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(KubusIcon).first);
    await tester.pumpAndSettle();
    expect(find.text('Import wallet'), findsNothing);
    expect(find.text('Link existing wallet'), findsWidgets);
    expect(find.text('Create a new wallet'), findsWidgets);

    // Import -> Back returns to the options as well.
    await tester.tap(find.text('Link existing wallet').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(KubusIcon).first);
    await tester.pumpAndSettle();
    expect(find.text('Link existing wallet'), findsWidgets);
    expect(find.text('Create a new wallet'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'desktop flow: one calm header, no repeated title, no per-step title mismatch',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1024));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // The options step used to say "Connect wallet" three times (column, header, hero card).
    // The one heading is now the painted page title.
    final heading = find.byWidgetPredicate(
      (w) => w is KubusSquareTitle && w.title == 'Wallet',
    );
    expect(heading, findsOneWidget);
    expect(find.text('Connect wallet'), findsNothing);
    expect(find.text('Secure your wallet'), findsNothing);

    // A sub-step keeps the same header; its own title is only in the body.
    await tester.tap(find.text('Link existing wallet').first);
    await tester.pumpAndSettle();
    expect(heading, findsOneWidget);
    expect(find.text('Connect wallet'), findsNothing);
    expect(find.text('Import wallet'), findsWidgets);
    expect(find.text('Secure your wallet'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
