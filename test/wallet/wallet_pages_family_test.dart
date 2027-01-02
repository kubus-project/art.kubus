import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/models/collectible.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/providers/collectibles_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/nft_gallery.dart';
import 'package:art_kubus/screens/web3/wallet/qr_scanner_screen.dart';
import 'package:art_kubus/screens/web3/wallet/receive_token_screen.dart';
import 'package:art_kubus/screens/web3/wallet/send_token_screen.dart';
import 'package:art_kubus/screens/web3/wallet/token_swap.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/wallet_holdings_empty.dart';
import 'package:art_kubus/widgets/wallet/kubus_token_choice_row.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/wallet_transaction_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kubus_web3_runtime/qr_flutter.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/map_shell_providers.dart';
import '../support/product_surface_harness.dart';

const _walletAddress = '11111111111111111111111111111111';
const _homeKey = Key('wallet_page_test_home');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Send. fits the family page and keeps its action reachable',
      (tester) async {
    for (final width in <double>[390, 1440]) {
      await _pumpPage(
        tester,
        width: width,
        buildPage: (_) => const SendTokenScreen(),
      );

      expect(
        find.byType(KubusPage),
        findsOneWidget,
        reason: 'Send. must use the family page at $width px.',
      );
      final submit = find.byKey(
        const Key('send_action_submit'),
        skipOffstage: false,
      );
      await tester.ensureVisible(submit);
      expect(submit, findsOneWidget);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(SendTokenScreen)),
      )!;
      expect(find.text(l10n.sendTokenSummaryUsdValueLabel), findsNothing);
      // A wallet that can sign has nothing missing to tell of here.
      await tester.drag(
          find.byType(CustomScrollView).last, const Offset(0, -500));
      await tester.pump();
      expect(find.text(l10n.walletSecurityStatusTitle), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'a standalone wallet can return to the shell on phone and desktop',
      (tester) async {
    final api = BackendApiService();
    api.setHttpClient(
      MockClient((_) async => http.Response('{}', 404)),
    );
    addTearDown(() => api.setHttpClient(
          MockClient((_) async => http.Response('{}', 404)),
        ));

    for (final width in <double>[390, 1440]) {
      final wallet = _PageWalletProvider();
      final collectibles = _PageCollectiblesProvider();
      addTearDown(wallet.dispose);
      addTearDown(collectibles.dispose);
      final onError = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        child: const WalletHome(),
        size: Size(width, 960),
        useLiveMediaQuery: true,
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<WalletProvider>.value(value: wallet),
          ChangeNotifierProvider<CollectiblesProvider>.value(
            value: collectibles,
          ),
          ...mapShellProviders(),
        ],
      );
      FlutterError.onError = onError;
      expect(errors, isEmpty);
      final back = find.byTooltip(
        AppLocalizations.of(tester.element(find.byType(WalletHome)))!
            .commonBack,
      );
      expect(back, findsOneWidget, reason: 'standalone wallet at $width px');
      await tester.tap(back);
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump(const Duration(milliseconds: 300));
      }

      if (width < 900) {
        expect(find.byType(MainApp), findsOneWidget,
            reason: 'phone wallet returns to the main shell');
      } else {
        expect(find.byType(DesktopShell), findsOneWidget,
            reason: 'desktop wallet returns to the desktop shell');
      }
      expect(find.byType(WalletHome), findsNothing);
      // The next width starts with an app of its own.
      await tester.pumpWidget(const SizedBox.shrink());
    }
  }, skip: !AppConfig.web3Enabled);

  testWidgets(
      'transaction amount stays whole at phone width with enlarged text',
      (tester) async {
    final transaction = WalletTransaction(
      id: 'long-amount',
      signature: 'long-amount-signature',
      type: TransactionType.receive,
      status: TransactionStatus.confirmed,
      direction: WalletTransactionDirection.self,
      token: 'KUB8',
      amount: 1234567.123456789,
      timestamp: DateTime.utc(2026, 12, 26, 12),
    );

    await _pumpPage(
      tester,
      width: 390,
      buildPage: (_) =>
          Scaffold(body: WalletTransactionCard(transaction: transaction)),
    );

    expect(find.text('1234567.123456789 KUB8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Receive. keeps the QR dark on a light square in both themes',
      (tester) async {
    for (final entry in <(double, bool)>[(390, false), (1440, true)]) {
      final (width, dark) = entry;
      await _pumpPage(
        tester,
        width: width,
        dark: dark,
        buildPage: (_) => const ReceiveTokenScreen(),
      );

      expect(find.byType(KubusPage), findsOneWidget);
      final qrFinder = find.byType(QrImageView);
      expect(qrFinder, findsOneWidget);
      final qr = tester.widget<QrImageView>(qrFinder);
      expect(qr.backgroundColor, KubusFamilyColors.light.ground);
      expect(qr.eyeStyle.color, KubusFamilyColors.light.ink);
      expect(qr.dataModuleStyle.color, KubusFamilyColors.light.ink);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ReceiveTokenScreen)),
      )!;
      expect(find.text(l10n.receiveTokenCopyAddressButton), findsOneWidget);
      expect(find.text(l10n.receiveTokenSidebarShareAction), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('clipboard denial says so and exposes the full request text',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(code: 'clipboard-denied');
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await _pumpPage(
      tester,
      width: 390,
      buildPage: (_) => const ReceiveTokenScreen(),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ReceiveTokenScreen)),
    )!;

    await tester.ensureVisible(find.text(l10n.postDetailCopyLink));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.postDetailCopyLink));
    await tester.pumpAndSettle();

    expect(find.text(l10n.walletCopyUnavailableToast), findsOneWidget);
    expect(find.text(l10n.shareLinkCopiedToast), findsNothing);
    expect(find.byType(SelectableText), findsNWidgets(2));
  });

  testWidgets('balances that did not load are never called an empty wallet',
      (tester) async {
    for (final page in <Widget>[
      const SendTokenScreen(),
      const ReceiveTokenScreen(),
    ]) {
      late _PageWalletProvider wallet;
      await _pumpPage(
        tester,
        width: 390,
        buildPage: (value) {
          wallet = value..unread = true;
          return page;
        },
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(page.runtimeType)),
      )!;

      expect(find.text(_didNotLoad(page, l10n)), findsOneWidget,
          reason: '${page.runtimeType}');
      expect(find.text(l10n.sendTokenNoTokensMessage), findsNothing);
      expect(find.text(l10n.receiveTokenNoTokensMessage), findsNothing);
      final retry = find.text(l10n.commonRetry);
      await Scrollable.ensureVisible(tester.element(retry), alignment: 0.5);
      await tester.pump();
      await tester.tap(retry);
      expect(wallet.refreshes, 1, reason: '${page.runtimeType}');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a failed refresh is said above the rows read earlier',
      (tester) async {
    for (final page in <Widget>[
      const SendTokenScreen(),
      const ReceiveTokenScreen(),
    ]) {
      await _pumpPage(
        tester,
        width: 390,
        buildPage: (value) {
          value
            ..unread = true
            ..keepsRows = true;
          return page;
        },
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(page.runtimeType)),
      )!;
      expect(find.text(_didNotLoad(page, l10n)), findsOneWidget,
          reason: '${page.runtimeType}');
      expect(find.byType(KubusTokenChoiceRow), findsWidgets);
      expect(find.text(l10n.walletTokenMissing), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Scan. fits the family page and keeps Back reachable',
      (tester) async {
    for (final width in <double>[390, 1440]) {
      await _pumpPage(
        tester,
        width: width,
        buildPage: (_) => const QRScannerScreen(),
      );

      expect(find.byType(KubusPage), findsOneWidget);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(QRScannerScreen)),
      )!;
      expect(find.byTooltip(l10n.commonBack), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Scan. success panel retains the exact payment amount',
      (tester) async {
    for (final amountText in <String>['0.000000001', '1.00004']) {
      await _pumpPage(
        tester,
        width: 390,
        buildPage: (_) => const QRScannerScreen(),
      );
      final scannerState =
          tester.state(find.byType(QRScannerScreen)) as dynamic;
      scannerState.handleRawValueForTesting(
        'solana:$_walletAddress?amt=$amountText',
      );
      await tester.pump();
      expect(find.text(amountText), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    }
  });

  testWidgets('Editions. fits and keeps its empty state action reachable',
      (tester) async {
    for (final width in <double>[390, 1440]) {
      await _pumpPage(
        tester,
        width: width,
        buildPage: (_) => const NFTGallery(),
      );

      expect(find.byType(KubusPage), findsOneWidget);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(NFTGallery)),
      )!;
      expect(
        find.text(l10n.walletHomeNoCollectiblesDescription),
        findsOneWidget,
      );
      expect(find.text(l10n.commonRefresh), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Editions. uses the shared photo wall when work has an image',
      (tester) async {
    final series = CollectibleSeries(
      id: 'test-series',
      name: 'Test edition',
      description: '',
      artworkId: 'test-artwork',
      creatorAddress: '11111111111111111111111111111111',
      totalSupply: 1,
      rarity: null,
      type: CollectibleType.nft,
      mintPrice: 0,
      imageUrl: 'https://example.invalid/test-edition.png',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final collectible = Collectible(
      id: 'test-collectible',
      seriesId: series.id,
      tokenId: '1',
      ownerAddress: _walletAddress,
      status: CollectibleStatus.minted,
      mintedAt: DateTime.utc(2026, 1, 1),
    );

    for (final width in <double>[390, 1440]) {
      await _pumpPage(
        tester,
        width: width,
        ownedCollectibles: <Collectible>[collectible],
        collectibleSeries: <CollectibleSeries>[series],
        buildPage: (_) => const NFTGallery(),
      );

      expect(find.byType(ArtworkWall), findsOneWidget);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(NFTGallery)))!;
      expect(find.textContaining(l10n.walletGalleryStatusMinted),
          findsAtLeastNWidgets(1));
      expect(find.textContaining('Issued as digital edition'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'Swap. keeps its enabled action or current disabled state reachable',
      (tester) async {
    for (final width in <double>[390, 1440]) {
      await _pumpPage(
        tester,
        width: width,
        buildPage: (_) => const TokenSwap(),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(TokenSwap)),
      )!;
      if (AppConfig.isFeatureEnabled('tokenSwap')) {
        expect(find.byType(KubusPage), findsOneWidget);
        expect(find.text(l10n.walletSecurityStatusTitle), findsNothing);
        final submit = find.byKey(
          const Key('wallet_swap_submit'),
          skipOffstage: false,
        );
        await tester.ensureVisible(submit);
        expect(submit, findsOneWidget);
      } else {
        expect(
          find.text(l10n.walletSwapTemporarilyDisabledTitle),
          findsOneWidget,
        );
        expect(
          find.text(l10n.walletSwapTemporarilyDisabledDescription),
          findsOneWidget,
        );
        expect(find.text(l10n.commonBack), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Swap. says holdings could not be read while retained rows stay usable',
    (tester) async {
      await _pumpPage(
        tester,
        width: 390,
        configureWallet: (wallet) {
          wallet
            ..unread = true
            ..keepsRows = true;
        },
        buildPage: (_) => const TokenSwap(),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(TokenSwap)),
      )!;
      expect(find.byType(WalletHoldingsProblem), findsOneWidget);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.walletSwapMaxAction), findsOneWidget);
      expect(find.byKey(const Key('wallet_swap_submit')), findsOneWidget);
    },
    skip: !AppConfig.isFeatureEnabled('tokenSwap'),
  );
}

/// Receive names the part that did not load, Send the whole.
String _didNotLoad(Widget page, AppLocalizations l10n) =>
    page is ReceiveTokenScreen
        ? l10n.receiveTokenBalanceDidNotLoad
        : l10n.commonDidNotLoad;

Future<void> _pumpPage(
  WidgetTester tester, {
  required double width,
  required Widget Function(_PageWalletProvider wallet) buildPage,
  void Function(_PageWalletProvider wallet)? configureWallet,
  bool dark = false,
  List<Collectible> ownedCollectibles = const <Collectible>[],
  List<CollectibleSeries> collectibleSeries = const <CollectibleSeries>[],
}) async {
  await tester.binding.setSurfaceSize(Size(width, 960));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final theme = ThemeProvider();
  final profile = ProfileProvider();
  final notifications = NotificationProvider();
  final wallet = _PageWalletProvider();
  configureWallet?.call(wallet);
  final collectibles = _PageCollectiblesProvider(
    owned: ownedCollectibles,
    series: collectibleSeries,
  );
  final platform = PlatformProvider();
  addTearDown(theme.dispose);
  addTearDown(profile.dispose);
  addTearDown(notifications.dispose);
  addTearDown(wallet.dispose);
  addTearDown(collectibles.dispose);

  // A fresh app each time: a pushed page would stay over the new home.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<NotificationProvider>.value(
          value: notifications,
        ),
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<CollectiblesProvider>.value(
          value: collectibles,
        ),
        ChangeNotifierProvider<PlatformProvider>.value(value: platform),
      ],
      child: MaterialApp(
        theme: theme.lightTheme,
        darkTheme: theme.darkTheme,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        locale: const Locale('sl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(1.3),
          ),
          child: child!,
        ),
        home: const Scaffold(key: _homeKey),
      ),
    ),
  );

  final homeContext = tester.element(find.byKey(_homeKey));
  Navigator.of(homeContext).push(
    MaterialPageRoute<void>(builder: (_) => buildPage(wallet)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

class _PageWalletProvider extends WalletProvider {
  _PageWalletProvider()
      : super(
          deferInit: true,
          solanaWalletService: SolanaWalletService(),
        );

  /// The network did not answer and nothing was read before.
  bool unread = false;
  int refreshes = 0;

  @override
  bool get holdingsReadFailed => unread;

  /// It was the balance that did not come; the history has its own mark.
  @override
  bool get balanceReadFailed => unread;

  /// Rows read before the failure stay.
  bool keepsRows = false;

  @override
  Future<void> refreshData() async => refreshes++;

  final List<Token> _tokens = <Token>[
    Token(
      id: 'test-kub8',
      name: 'KUB8',
      symbol: 'KUB8',
      type: TokenType.governance,
      balance: 12.5,
      value: 0,
      contractAddress: 'native',
      decimals: 8,
      network: 'devnet',
    ),
    Token(
      id: 'test-sol',
      name: 'SOL',
      symbol: 'SOL',
      type: TokenType.native,
      balance: 2.5,
      value: 0,
      contractAddress: 'native',
      decimals: 9,
      network: 'devnet',
    ),
  ];

  @override
  WalletAuthoritySnapshot get authority => const WalletAuthoritySnapshot(
        state: WalletAuthorityState.localSignerReady,
        signerSource: WalletSignerSource.local,
        walletAddress: _walletAddress,
        hasLocalSigner: true,
        hasExternalSigner: false,
        externalWalletConnected: false,
        externalWalletName: null,
        hasEncryptedBackup: false,
        encryptedBackupStatusKnown: true,
        hasPasskeyProtection: false,
        mnemonicBackupRequired: false,
        recoveryNeeded: false,
      );

  @override
  String? get currentWalletAddress => _walletAddress;

  @override
  String get currentSolanaNetwork => 'devnet';

  @override
  List<Token> get tokens => unread && !keepsRows ? const <Token>[] : _tokens;

  @override
  Future<void> ensureWalletData({
    Duration maxAge = const Duration(minutes: 2),
  }) async {}

  Token? getTokenBySymbol(String symbol) {
    for (final token in _tokens) {
      if (token.symbol == symbol) return token;
    }
    return null;
  }

  @override
  Token? getTokenByMint(String? mint) =>
      mint == null ? null : getTokenBySymbol('KUB8');

  @override
  List<WalletTransaction> getTransactionsByType(TransactionType type) =>
      const <WalletTransaction>[];
}

class _PageCollectiblesProvider extends CollectiblesProvider {
  _PageCollectiblesProvider({
    this.owned = const <Collectible>[],
    this.series = const <CollectibleSeries>[],
  });

  final List<Collectible> owned;
  final List<CollectibleSeries> series;

  @override
  bool hasReadCollectiblesOf(String walletAddress) => true;

  @override
  List<CollectibleSeries> get allSeries => series;

  @override
  List<Collectible> get allCollectibles => owned;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> refreshWalletCollectibleIndex(
    String walletAddress, {
    bool force = false,
  }) async {}

  @override
  List<Collectible> getCollectiblesByOwner(String ownerAddress) => owned;
}
