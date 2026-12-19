@TestOn('browser')
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:art_kubus/config/api_keys.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/browser_solana_wallet_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:web/web.dart' as web;

const _walletStandardMainnetChain = 'solana:mainnet';
const _walletStandardDevnetChain = 'solana:devnet';

JSArray<JSString> _toJsStringArray(List<String> values) =>
    values.map((value) => value.toJS).toList().toJS;

class _FakeBrowserSolanaWalletService implements BrowserSolanaWalletService {
  _FakeBrowserSolanaWalletService(this.wallets);

  final List<BrowserSolanaWalletDefinition> wallets;

  @override
  ExternalWalletTransactionChainState get transactionChainState =>
      ExternalWalletTransactionChainState.otherChain;

  @override
  Future<List<BrowserSolanaWalletDefinition>>
      discoverCompatibleWallets() async {
    return wallets;
  }

  @override
  Future<BrowserSolanaWalletConnectionResult> connect({
    required String walletId,
    required String chainId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    throw UnimplementedError();
  }

  @override
  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) async {
    throw UnimplementedError();
  }
}

Widget _buildHarness() {
  return MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: ChangeNotifierProvider<WalletProvider>.value(
      value: WalletProvider(deferInit: true),
      child: const Scaffold(
        body: ConnectWallet(
          initialStep: 3,
          embedded: true,
        ),
      ),
    ),
  );
}

void _registerWalletStandardWallet({
  required String name,
  required List<String> accountChains,
  required List<String> walletChains,
  required List<String?> transactionChains,
}) {
  final account = JSObject()
    ..['address'] = 'wallet-standard-address'.toJS
    ..['chains'] = _toJsStringArray(accountChains);
  final connectResult = JSObject()..['accounts'] = <JSAny?>[account].toJS;
  final connectFeature = JSObject()..['connect'] = (() => connectResult).toJS;
  final signMessageFeature = JSObject()
    ..['signMessage'] = ((JSAny? _) => <JSAny?>[].toJS).toJS;
  final signTransactionFeature = JSObject()
    ..['signTransaction'] = ((JSAny? requestValue) {
      final request = requestValue as JSObject;
      transactionChains.add(
        request.getProperty<JSString?>('chain'.toJS)?.toDart,
      );
      final result = JSObject()
        ..['signedTransaction'] = Uint8List.fromList(<int>[7, 8]).toJS;
      return <JSAny?>[result].toJS;
    }).toJS;
  final features = JSObject()
    ..['standard:connect'] = connectFeature
    ..['solana:signMessage'] = signMessageFeature
    ..['solana:signTransaction'] = signTransactionFeature;
  final wallet = JSObject()
    ..['name'] = name.toJS
    ..['version'] = '1.0.0'.toJS
    ..['chains'] = _toJsStringArray(walletChains)
    ..['features'] = features;

  final appReadyListener = ((web.Event event) {
    final detail =
        JSObject.fromInteropObject(event).getProperty<JSObject?>('detail'.toJS);
    if (detail == null) return;
    final register = detail.getProperty<JSFunction?>('register'.toJS);
    register?.callAsFunction(detail, wallet);
  }).toJS;
  web.window.addEventListener('wallet-standard:app-ready', appReadyListener);
  addTearDown(() {
    web.window
        .removeEventListener('wallet-standard:app-ready', appReadyListener);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    ExternalWalletSignerService.instance.resetBrowserWalletService();
  });

  testWidgets('web chooser hides dead WalletConnect URI and QR controls',
      (tester) async {
    ExternalWalletSignerService.instance.replaceBrowserWalletService(
      _FakeBrowserSolanaWalletService(
        const <BrowserSolanaWalletDefinition>[
          BrowserSolanaWalletDefinition(
            id: 'phantom',
            name: 'Phantom',
            source: BrowserSolanaWalletSource.phantomInjected,
            isPhantom: true,
          ),
          BrowserSolanaWalletDefinition(
            id: 'solflare',
            name: 'Solflare',
            source: BrowserSolanaWalletSource.walletStandard,
          ),
        ],
      ),
    );

    await tester.pumpWidget(_buildHarness());
    await tester.pumpAndSettle();

    expect(find.text('Choose a browser wallet'), findsOneWidget);
    expect(find.text('Phantom'), findsOneWidget);
    expect(find.text('Solflare'), findsOneWidget);
    expect(find.text('Open all wallets'), findsNothing);
    expect(find.text('Scan QR code'), findsNothing);
    expect(find.text('External wallet session'), findsNothing);
  });

  testWidgets('web local-wallet view appears when Reown is not configured',
      (tester) async {
    ExternalWalletSignerService.instance.replaceBrowserWalletService(
      _FakeBrowserSolanaWalletService(
        const <BrowserSolanaWalletDefinition>[],
      ),
    );

    await tester.pumpWidget(_buildHarness());
    await tester.pumpAndSettle();

    expect(find.text('No compatible browser wallet detected'), findsOneWidget);
    expect(find.text('Open all wallets'), findsNothing);
    expect(
      find.textContaining('Install or enable MetaMask'),
      findsOneWidget,
    );
    expect(find.text('Rescan browser wallets'), findsOneWidget);
    expect(find.text('Scan QR code'), findsNothing);
    expect(find.text('External wallet session'), findsNothing);
  });

  test(
      'Wallet Standard connects and signs with the Wallet Standard Devnet name',
      () async {
    final transactionChains = <String?>[];
    _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Multi Cluster',
      accountChains: <String>[
        _walletStandardMainnetChain,
        _walletStandardDevnetChain,
      ],
      walletChains: <String>[
        _walletStandardMainnetChain,
        _walletStandardDevnetChain,
      ],
      transactionChains: transactionChains,
    );
    final service = createBrowserSolanaWalletService();
    final wallets = await service.discoverCompatibleWallets();
    final wallet = wallets.singleWhere(
      (candidate) => candidate.name == 'S1 Wallet Standard Multi Cluster',
    );

    final result = await service.connect(
      walletId: wallet.id,
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(result.address, 'wallet-standard-address');
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.devnet,
    );
    expect(
      await service.signTransactionBase64(
        transactionBase64: base64Encode(<int>[1, 2]),
        chainId: ApiKeys.solanaDevnetChainId,
      ),
      base64Encode(<int>[7, 8]),
    );
    expect(transactionChains, <String?>[_walletStandardDevnetChain]);
    await service.disconnect();
  });

  test('Wallet Standard mainnet-only account keeps the existing connect error',
      () async {
    _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Mainnet Only',
      accountChains: <String>[_walletStandardMainnetChain],
      walletChains: <String>[_walletStandardMainnetChain],
      transactionChains: <String?>[],
    );
    final service = createBrowserSolanaWalletService();
    final wallets = await service.discoverCompatibleWallets();
    final wallet = wallets.singleWhere(
      (candidate) => candidate.name == 'S1 Wallet Standard Mainnet Only',
    );

    await expectLater(
      service.connect(
        walletId: wallet.id,
        chainId: ApiKeys.solanaDevnetChainId,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('did not expose a compatible Solana account'),
        ),
      ),
    );
  });
}
