import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/glass_capabilities_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/web3/wallet/mnemonic_reveal_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_backup_protection_screen.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/security/security_hub_view.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);

  final String walletAddress = '7YgP1dXwz9exampleWallet111111111111111111';

  @override
  String? get currentWalletAddress => walletAddress;

  @override
  bool get hasLocalSigner => true;

  @override
  bool get hasSigner => true;

  @override
  WalletAuthoritySnapshot get authority => WalletAuthoritySnapshot(
        state: WalletAuthorityState.localSignerReady,
        signerSource: WalletSignerSource.local,
        walletAddress: walletAddress,
        hasLocalSigner: true,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: false,
        encryptedBackupStatusKnown: true,
        hasPasskeyProtection: false,
        mnemonicBackupRequired: true,
        recoveryNeeded: false,
      );

  @override
  Future<bool> hasPinOrThrow() async => false;

  @override
  Future<bool> canUseBiometrics() async => false;

  @override
  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async => true;

  // Deliberately fake: never a real recovery phrase.
  @override
  Future<String?> readCachedMnemonic() async =>
      'test words only not a real phrase at all';
}

class _RouteWallet extends WalletProvider {
  _RouteWallet() : super(deferInit: true);

  Completer<String?>? accountWalletAnswer;
  Completer<void>? accountWalletReadStarted;
  int accountWalletReads = 0;
  int deletionRiskReads = 0;
  int importCalls = 0;
  int readOnlyAssignments = 0;
  int outsideWalletCalls = 0;

  final String walletAddress = '7YgP1dXwz9exampleWallet111111111111111111';

  @override
  String? get currentWalletAddress => null;

  @override
  bool get hasSigner => false;

  @override
  Future<String?> readAccountWallet() {
    accountWalletReads++;
    final started = accountWalletReadStarted;
    if (started != null && !started.isCompleted) started.complete();
    return accountWalletAnswer?.future ?? Future<String?>.value(null);
  }

  @override
  Future<String> deriveWalletAddressFromMnemonic(String mnemonic) async =>
      walletAddress;

  @override
  Future<CachedMnemonicDeletionRisk> getCachedMnemonicDeletionRisk({
    String? replacedBy,
  }) async {
    deletionRiskReads++;
    return const CachedMnemonicDeletionRisk(mayBeLost: false);
  }

  @override
  Future<String> importWalletFromMnemonic(
    String mnemonic, {
    DerivedKeyPairResult? preDerived,
    bool markBackedUp = true,
    bool syncBackend = true,
    int? expectedAuthEpoch,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    importCalls++;
    return walletAddress;
  }

  @override
  Future<void> setReadOnlyWalletIdentity(
    String address, {
    bool persist = true,
    bool loadData = true,
    bool syncBackend = false,
    int? expectedAuthEpoch,
    String? expectedAccountKey,
    AccountCacheScope? accountScope,
    bool Function()? sessionStillValid,
  }) async {
    readOnlyAssignments++;
  }

  @override
  Future<ExternalWalletConnectionResult?> connectExternalWallet(
    BuildContext context, {
    bool allowReplacingWalletIdentity = false,
    String? browserWalletId,
    bool preferBrowserWallet = true,
    bool syncBackend = true,
    VoidCallback? onApproved,
  }) async {
    outsideWalletCalls++;
    return null;
  }
}

/// A stand-in for the desktop shell: a permanent sidebar plus the content
/// column that shows only the top of the pushed-screen stack, as the real
/// shell does.
class _ShellHost extends StatefulWidget {
  const _ShellHost({required this.onStateChanged, this.address});

  final VoidCallback onStateChanged;
  final String? address;

  @override
  State<_ShellHost> createState() => _ShellHostState();
}

class _ShellHostState extends State<_ShellHost> {
  final List<Widget> stack = <Widget>[];
  Object? _backIdentity;
  bool Function()? _backHandler;

  void _back() {
    final handler = _backHandler;
    if (handler != null && handler()) return;
    setState(() {
      stack.removeLast();
      _backIdentity = null;
      _backHandler = null;
    });
  }

  void _backHandlerChanged(Object identity, bool Function()? handler) {
    if (handler == null && identical(identity, _backIdentity)) {
      _backIdentity = null;
      _backHandler = null;
    } else if (stack.isNotEmpty && identical(identity, stack.last)) {
      _backIdentity = identity;
      _backHandler = handler;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasBack = stack.isNotEmpty;
    return DesktopShellScope(
      pushScreen: (screen) => setState(() => stack.add(screen)),
      currentScreenIdentity: stack.isEmpty ? null : stack.last,
      onBackHandlerChanged: _backHandlerChanged,
      popScreen: () => setState(() => stack.removeLast()),
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: stack.isNotEmpty,
      child: Row(
        children: [
          SizedBox(
            key: ValueKey('shell-sidebar'),
            width: 80,
            child: hasBack
                ? TextButton(
                    key: const ValueKey('shell-rail-back'),
                    onPressed: _back,
                    child: const Text('Back'),
                  )
                : const Text('sidebar'),
          ),
          Expanded(
            child: stack.isNotEmpty
                ? KubusIslandScope(
                    uprightInset: KubusIslandMetrics.uprightInset(
                      MediaQuery.sizeOf(context).width,
                    ),
                    railHasBack: hasBack,
                    openPlaces: () {},
                    child: stack.last,
                  )
                : Builder(
                    builder: (context) => TextButton(
                      onPressed: () {
                        final address = widget.address;
                        if (address == null) {
                          unawaited(openWalletBackupProtection(
                            context,
                            onBackupStateChanged: () async =>
                                widget.onStateChanged(),
                          ));
                        } else {
                          unawaited(ActivityNavigation.openDestination(
                            context,
                            AppDestination.resolve(address),
                          ));
                        }
                      },
                      child: Text(widget.address == null
                          ? 'open backup'
                          : 'open ${widget.address}'),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

Widget _app(
  Widget home, {
  WalletProvider? wallet,
  Size? viewport,
}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<GlassCapabilitiesProvider>(
          create: (_) => GlassCapabilitiesProvider(),
        ),
        // The phone island of the page reads these.
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<WalletProvider>.value(
          value: wallet ?? _Wallet(),
        ),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => ProfileProvider()
            ..setCurrentUser(UserProfile(
              id: 'signed-in-owner',
              userId: 'signed-in-owner',
              walletAddress: '7YgP1dXwz9exampleWallet111111111111111111',
              username: 'owner',
              displayName: 'Owner',
              bio: '',
              avatar: '',
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            )),
        ),
        ChangeNotifierProvider<SecurityGateProvider>(
          create: (_) => SecurityGateProvider(),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: viewport == null
            ? home
            : MediaQuery(
                data: MediaQueryData(size: viewport),
                child: home,
              ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets(
      'Show phrase stays inside the desktop shell and Back returns to backup',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var backupStateChanges = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: _ShellHost(onStateChanged: () => backupStateChanges++),
        ),
        viewport: const Size(1440, 1000),
      ),
    );

    // 1. Backup protection opens in the shell.
    await tester.tap(find.text('open backup'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SecurityHubView), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-sidebar')), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isFalse, reason: 'no full-screen route yet');

    // 2. Show phrase: still inside the shell, no route pushed.
    await tester.ensureVisible(find.text('Show phrase'));
    await tester.pump();
    await tester.tap(find.text('Show phrase'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MnemonicRevealScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-sidebar')), findsOneWidget,
        reason: 'the sidebar must survive the nested recovery step');
    expect(navigator.canPop(), isFalse,
        reason: 'the phrase must not open as a full-screen route');

    // 3. Closing returns to the backup screen, still in the shell, and
    //    reports that the backup state may have changed.
    final reveal = tester.widget<MnemonicRevealScreen>(
      find.byType(MnemonicRevealScreen),
    );
    reveal.onShellExit!(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MnemonicRevealScreen), findsNothing);
    expect(find.byType(SecurityHubView), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-sidebar')), findsOneWidget);
    expect(backupStateChanges, 1);
  });

  testWidgets('the visible Back control walks the shell stack, not a route',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        Scaffold(body: _ShellHost(onStateChanged: () {})),
        viewport: const Size(1440, 1000),
      ),
    );
    await tester.tap(find.text('open backup'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Show phrase'));
    await tester.pump();
    await tester.tap(find.text('Show phrase'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MnemonicRevealScreen), findsOneWidget);

    // Back from the phrase returns to the backup screen.
    expect(find.byKey(const ValueKey('shell-rail-back')), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shell-rail-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MnemonicRevealScreen), findsNothing);
    expect(find.byType(SecurityHubView), findsOneWidget);

    // Back from the backup screen returns to the caller, still without a route.
    expect(find.byKey(const ValueKey('shell-rail-back')), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shell-rail-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SecurityHubView), findsNothing);
    expect(find.text('open backup'), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-sidebar')), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isFalse);
  });

  testWidgets('without a shell the phrase is still an ordinary route',
      (tester) async {
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(
      const WalletBackupProtectionScreen(),
      viewport: const Size(390, 820),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.ensureVisible(find.text('Show phrase'));
    await tester.pump();
    await tester.tap(find.text('Show phrase'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MnemonicRevealScreen), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isTrue);
  });

  // Beside the upright menu the title has three columns: the short word.
  for (final (address, pageTitle)
      in <(String, String Function(AppLocalizations, bool wide))>[
    ('/wallet/backup', (l10n, _) => l10n.securityPageTitle),
    for (final address in ['/connect-wallet', '/import-wallet'])
      (
        address,
        (l10n, wide) =>
            wide ? l10n.walletHomeTitle : l10n.connectWalletChooseTitle
      ),
  ]) {
    for (final size in const <Size>[Size(390, 820), Size(1440, 1000)]) {
      testWidgets(
          '$address opens with one page head at ${size.width.toInt()}px',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Both wallet routes are for somebody without a wallet that can sign:
        // with one they show the connected page, not the steps.
        final routeWallet = address == '/wallet/backup' ? null : _RouteWallet();
        if (routeWallet != null) addTearDown(routeWallet.dispose);
        if (size.width == 1440) {
          await tester.pumpWidget(_app(
              Scaffold(
                body: _ShellHost(onStateChanged: () {}, address: address),
              ),
              wallet: routeWallet,
              viewport: size));
        } else {
          await tester.pumpWidget(_app(
              Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () =>
                        unawaited(ActivityNavigation.openDestination(
                      context,
                      AppDestination.resolve(address),
                    )),
                    child: Text('open $address'),
                  ),
                ),
              ),
              wallet: routeWallet,
              viewport: size));
        }
        final l10n =
            AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
        await tester.tap(find.text('open $address'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(KubusPage), findsOneWidget);
        expect(find.byType(KubusSquareTitle), findsOneWidget);
        expect(
          tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
          pageTitle(l10n, size.width == 1440),
        );
        if (size.width == 1440) {
          expect(find.byKey(const ValueKey('shell-sidebar')), findsOneWidget);
          expect(find.byKey(const ValueKey('shell-rail-back')), findsOneWidget);
          expect(find.byKey(const Key('page_back')), findsNothing);
        } else {
          expect(find.byKey(const Key('page_back')), findsOneWidget);
          expect(find.byType(KubusPhoneIsland), findsOneWidget);
        }
        if (address == '/connect-wallet') {
          expect(find.byTooltip(l10n.commonClose), findsNothing);
          expect(find.text(l10n.connectWalletCreateTitle), findsOneWidget);
          expect(
              find.text(l10n.connectWalletLinkExistingTitle), findsOneWidget);
          expect(
            find.text(l10n.connectWalletOptionWalletConnectTitle),
            findsOneWidget,
          );
        }
        if (address == '/import-wallet') {
          expect(find.text(l10n.connectWalletCreateTitle), findsNothing);
          expect(find.byType(TextField), findsOneWidget);
        }
        if (address != '/wallet/backup') {
          // From a step opened inside the page Back leads to the choices; an
          // address of the step itself has nothing above it.
          if (address == '/connect-wallet') {
            await tester.tap(find.text(l10n.connectWalletLinkExistingTitle));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
            if (size.width == 1440) {
              await tester.tap(find.byKey(const ValueKey('shell-rail-back')));
            } else {
              await tester.tap(find.byKey(const Key('page_back')));
            }
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
            expect(find.text(l10n.connectWalletCreateTitle), findsOneWidget);
          }
          if (size.width == 1440) {
            await tester.tap(find.byKey(const ValueKey('shell-rail-back')));
          } else {
            await tester.tap(find.byKey(const Key('page_back')));
          }
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          // The leaving page is taken down one frame after its transition.
          await tester.pump(const Duration(milliseconds: 350));
          if (size.width == 1440) {
            expect(find.byKey(const ValueKey('shell-sidebar')), findsOneWidget);
            expect(find.byType(ConnectWallet), findsNothing);
          } else {
            expect(find.byType(ConnectWallet), findsNothing);
          }
        }
      }, skip: !AppConfig.enableWeb3);
    }
  }

  for (final action in <String>['import', 'outside wallet']) {
    testWidgets('Back cancels $action while the account wallet is loading',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      AccountSessionFixture.start(
        accountId: 'account-b',
        wallet: '7YgP1dXwz9exampleWallet111111111111111111',
      );
      addTearDown(AccountSessionFixture.end);
      final wallet = _RouteWallet()
        ..accountWalletAnswer = Completer<String?>()
        ..accountWalletReadStarted = Completer<void>();
      addTearDown(wallet.dispose);

      await tester.pumpWidget(
        _app(
          Scaffold(
            body: _ShellHost(onStateChanged: () {}, address: '/connect-wallet'),
          ),
          wallet: wallet,
          viewport: const Size(1440, 1000),
        ),
      );
      await tester.tap(find.text('open /connect-wallet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ConnectWallet)),
      )!;

      if (action == 'import') {
        await tester.tap(find.text(l10n.connectWalletLinkExistingTitle));
        await tester.pump();
        await tester.enterText(
          find.byType(TextField),
          'abandon abandon abandon abandon abandon abandon '
          'abandon abandon abandon abandon abandon about',
        );
        final import =
            find.widgetWithText(KubusButton, l10n.connectWalletImportButton);
        await tester.ensureVisible(import);
        await tester.tap(import);
      } else {
        await tester.tap(find.text(l10n.connectWalletOptionWalletConnectTitle));
        await tester.pump();
        final state =
            tester.state<State<ConnectWallet>>(find.byType(ConnectWallet));
        unawaited(
          (state as dynamic).debugConnectExternalWallet() as Future<void>,
        );
      }
      await tester.pump();
      await wallet.accountWalletReadStarted!.future;

      await tester.tap(find.byKey(const ValueKey('shell-rail-back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(l10n.connectWalletCreateTitle), findsOneWidget);
      expect(find.text(l10n.connectWalletLinkExistingTitle), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shell-rail-back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(ConnectWallet), findsNothing);

      wallet.accountWalletAnswer!.complete(wallet.walletAddress);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(wallet.accountWalletReads, 1);
      expect(wallet.deletionRiskReads, 0);
      expect(wallet.importCalls, 0);
      expect(wallet.readOnlyAssignments, 0);
      expect(wallet.outsideWalletCalls, 0);
      expect(find.text(l10n.walletPhraseLossWarningTitle), findsNothing);
    }, skip: !AppConfig.enableWeb3);
  }
}
