@TestOn('browser')
library;

import 'dart:async';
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

import '../support/external_wallet_signer_matchers.dart';

const _walletStandardMainnetChain = 'solana:mainnet';
const _walletStandardDevnetChain = 'solana:devnet';

JSArray<JSString> _toJsStringArray(List<String> values) =>
    values.map((value) => value.toJS).toList().toJS;

JSArray<JSAny?> _toJsObjectArray(Iterable<JSObject> values) =>
    values.map<JSAny?>((value) => value).toList().toJS;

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

class _HeldDiscovery extends _FakeBrowserSolanaWalletService {
  _HeldDiscovery() : super(const <BrowserSolanaWalletDefinition>[]);

  final found = Completer<List<BrowserSolanaWalletDefinition>>();
  int connects = 0;

  @override
  Future<List<BrowserSolanaWalletDefinition>> discoverCompatibleWallets() =>
      found.future;

  @override
  Future<BrowserSolanaWalletConnectionResult> connect({
    required String walletId,
    required String chainId,
  }) async {
    connects++;
    throw StateError('No wallet may be asked any more.');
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

JSObject _walletStandardAccount({
  required String address,
  required List<String> chains,
  required int publicKeyByte,
}) {
  return JSObject()
    ..['address'] = address.toJS
    ..['publicKey'] =
        Uint8List.fromList(List<int>.filled(32, publicKeyByte)).toJS
    ..['chains'] = _toJsStringArray(chains)
    ..['features'] = _toJsStringArray(const <String>[
      'solana:signMessage',
      'solana:signTransaction',
    ]);
}

class _WalletStandardFixture {
  _WalletStandardFixture(this.wallet);

  final JSObject wallet;
  List<JSObject> accounts = <JSObject>[];
  List<JSObject>? connectResultAccounts;
  final List<JSObject> transactionAccounts = <JSObject>[];
  final List<String?> transactionChains = <String?>[];
  final List<JSObject> messageAccounts = <JSObject>[];
  JSFunction? changeListener;
  int changeSubscriptions = 0;
  int changeUnsubscriptions = 0;

  void replaceAccounts(List<JSObject> nextAccounts) {
    accounts = nextAccounts;
    wallet['accounts'] = _toJsObjectArray(accounts);
    changeListener?.callAsFunction(null, null);
  }
}

_WalletStandardFixture _registerWalletStandardWallet({
  required String name,
  required List<JSObject> accounts,
  required List<String> walletChains,
}) {
  final wallet = JSObject()
    ..['name'] = name.toJS
    ..['version'] = '1.0.0'.toJS
    ..['chains'] = _toJsStringArray(walletChains);
  final fixture = _WalletStandardFixture(wallet)..replaceAccounts(accounts);
  final connectFeature = JSObject()
    ..['version'] = '1.0.0'.toJS
    ..['connect'] = (() {
      final result = JSObject()
        ..['accounts'] =
            _toJsObjectArray(fixture.connectResultAccounts ?? fixture.accounts);
      return Future<JSAny?>.value(result).toJS;
    }).toJS;
  final signMessageFeature = JSObject()
    ..['version'] = '1.0.0'.toJS
    ..['signMessage'] = ((JSAny? requestValue) {
      final request = requestValue as JSObject;
      final account = request.getProperty<JSObject?>('account'.toJS);
      if (account != null) fixture.messageAccounts.add(account);
      final result = JSObject()
        ..['signature'] = Uint8List.fromList(<int>[5, 6]).toJS;
      return Future<JSAny?>.value(<JSAny?>[result].toJS).toJS;
    }).toJS;
  final signTransactionFeature = JSObject()
    ..['version'] = '1.0.0'.toJS
    ..['signTransaction'] = ((JSAny? requestValue) {
      final request = requestValue as JSObject;
      final account = request.getProperty<JSObject?>('account'.toJS);
      if (account != null) fixture.transactionAccounts.add(account);
      fixture.transactionChains.add(
        request.getProperty<JSString?>('chain'.toJS)?.toDart,
      );
      final result = JSObject()
        ..['signedTransaction'] = Uint8List.fromList(<int>[7, 8]).toJS;
      return Future<JSAny?>.value(<JSAny?>[result].toJS).toJS;
    }).toJS;
  final disconnectFeature = JSObject()
    ..['version'] = '1.0.0'.toJS
    ..['disconnect'] = (() => Future<JSAny?>.value(null).toJS).toJS;
  final eventsFeature = JSObject()
    ..['version'] = '1.0.0'.toJS
    ..['on'] = ((JSString? eventName, JSFunction listener) {
      if (eventName?.toDart == 'change') {
        fixture.changeSubscriptions++;
        fixture.changeListener = listener;
      }
      return (() {
        if (identical(fixture.changeListener, listener)) {
          fixture.changeListener = null;
        }
        fixture.changeUnsubscriptions++;
      }).toJS;
    }).toJS;
  final features = JSObject()
    ..['standard:connect'] = connectFeature
    ..['standard:disconnect'] = disconnectFeature
    ..['standard:events'] = eventsFeature
    ..['solana:signMessage'] = signMessageFeature
    ..['solana:signTransaction'] = signTransactionFeature;
  wallet['features'] = features;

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
  return fixture;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    ExternalWalletSignerService.instance
        .replaceBrowserWalletService(createBrowserSolanaWalletService());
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

  testWidgets('called off while wallets are looked for: no wallet is asked',
      (tester) async {
    final signer = ExternalWalletSignerService.instance;
    final wallets = _HeldDiscovery();
    signer.replaceBrowserWalletService(wallets);
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (value) {
      context = value;
      return const SizedBox.shrink();
    }));

    Object? error;
    final asked =
        signer.connect(context).then<void>((_) {}, onError: (Object e) {
      error = e;
    });
    await tester.pump();
    await signer.disconnect();
    wallets.found.complete(const <BrowserSolanaWalletDefinition>[
      BrowserSolanaWalletDefinition(
        id: 'phantom',
        name: 'Phantom',
        source: BrowserSolanaWalletSource.phantomInjected,
        isPhantom: true,
      ),
    ]);
    await tester.pump();
    await asked;

    expect(wallets.connects, 0);
    expect(error, externalWalletNotConnectedError);
    expect(signer.isConnected, isFalse);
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
    final mainnetAccount = _walletStandardAccount(
      address: 'mainnet-account-address',
      chains: <String>[_walletStandardMainnetChain],
      publicKeyByte: 1,
    );
    final multiClusterAccount = _walletStandardAccount(
      address: 'multi-cluster-account-address',
      chains: <String>[
        _walletStandardMainnetChain,
        _walletStandardDevnetChain,
      ],
      publicKeyByte: 2,
    );
    final fixture = _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Multi Cluster',
      accounts: <JSObject>[mainnetAccount, multiClusterAccount],
      walletChains: <String>[
        _walletStandardMainnetChain,
        _walletStandardDevnetChain,
      ],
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
    expect(result.address, 'multi-cluster-account-address');
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.devnet,
    );
    fixture.replaceAccounts(const <JSObject>[]);
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.otherChain,
    );
    fixture.replaceAccounts(<JSObject>[mainnetAccount, multiClusterAccount]);
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.devnet,
    );
    await service.signTransactionBase64(
      transactionBase64: base64Encode(<int>[1, 2]),
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(fixture.transactionAccounts.single, same(multiClusterAccount));
    expect(fixture.transactionChains, <String?>[_walletStandardDevnetChain]);

    final currentMultiClusterAccount = _walletStandardAccount(
      address: 'multi-cluster-account-address',
      chains: <String>[
        _walletStandardMainnetChain,
        _walletStandardDevnetChain,
      ],
      publicKeyByte: 3,
    );
    fixture.replaceAccounts(
        <JSObject>[mainnetAccount, currentMultiClusterAccount]);
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.devnet,
    );
    await service.signTransactionBase64(
      transactionBase64: base64Encode(<int>[1, 2]),
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(
      fixture.transactionAccounts.last,
      same(currentMultiClusterAccount),
    );
    expect(
      fixture.transactionChains,
      <String?>[_walletStandardDevnetChain, _walletStandardDevnetChain],
    );
    expect(
      await service.signMessageBase64(base64Encode(<int>[9])),
      base64Encode(<int>[5, 6]),
    );
    expect(fixture.messageAccounts.single, same(currentMultiClusterAccount));

    fixture.replaceAccounts(<JSObject>[
      _walletStandardAccount(
        address: 'different-mainnet-address',
        chains: <String>[_walletStandardMainnetChain],
        publicKeyByte: 4,
      ),
    ]);
    await expectLater(
      service.signTransactionBase64(
        transactionBase64: base64Encode(<int>[1, 2]),
        chainId: ApiKeys.solanaDevnetChainId,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('is not connected'),
        ),
      ),
    );
    expect(fixture.transactionAccounts, hasLength(2));
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.otherChain,
    );
    await service.disconnect();
  });

  test('a live sighting is remembered without dropping the picked connection',
      () async {
    final selectedAccount = _walletStandardAccount(
      address: 'selected-connect-result-address',
      chains: <String>[_walletStandardDevnetChain],
      publicKeyByte: 8,
    );
    final fixture = _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Delayed Account',
      accounts: <JSObject>[selectedAccount],
      walletChains: <String>[_walletStandardDevnetChain],
    )
      ..connectResultAccounts = <JSObject>[selectedAccount]
      ..replaceAccounts(const <JSObject>[]);
    final service = createBrowserSolanaWalletService();
    final wallet = (await service.discoverCompatibleWallets()).singleWhere(
      (candidate) => candidate.name == 'S1 Wallet Standard Delayed Account',
    );

    final result = await service.connect(
      walletId: wallet.id,
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(result.address, 'selected-connect-result-address');
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.devnet,
      reason: 'the connect result stays trusted while the live list is empty',
    );

    fixture.replaceAccounts(<JSObject>[selectedAccount]);
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.devnet,
    );
    fixture.replaceAccounts(const <JSObject>[]);
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.otherChain,
      reason: 'absence after the first live sighting no longer falls back',
    );
    await expectLater(
      service.signTransactionBase64(
        transactionBase64: base64Encode(<int>[1, 2]),
        chainId: ApiKeys.solanaDevnetChainId,
      ),
      throwsA(isA<StateError>()),
    );
    expect(fixture.transactionAccounts, isEmpty);
    await service.disconnect();
  });

  test('unseen account replacement refuses the connect-result account',
      () async {
    final selectedAccount = _walletStandardAccount(
      address: 'selected-unseen-address',
      chains: <String>[_walletStandardDevnetChain],
      publicKeyByte: 9,
    );
    final differentAccount = _walletStandardAccount(
      address: 'different-live-address',
      chains: <String>[_walletStandardDevnetChain],
      publicKeyByte: 10,
    );
    final fixture = _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Unseen Replacement',
      accounts: <JSObject>[selectedAccount],
      walletChains: <String>[_walletStandardDevnetChain],
    )
      ..connectResultAccounts = <JSObject>[selectedAccount]
      ..replaceAccounts(const <JSObject>[]);
    final service = createBrowserSolanaWalletService();
    final wallet = (await service.discoverCompatibleWallets()).single;

    await service.connect(
      walletId: wallet.id,
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(service.transactionChainState,
        ExternalWalletTransactionChainState.devnet);
    expect(fixture.changeSubscriptions, 1);

    fixture.replaceAccounts(<JSObject>[differentAccount]);
    fixture.replaceAccounts(const <JSObject>[]);
    expect(
      service.transactionChainState,
      ExternalWalletTransactionChainState.otherChain,
      reason: 'a different live account ended connect-result fallback',
    );
    await expectLater(
      service.signTransactionBase64(
        transactionBase64: base64Encode(<int>[1, 2]),
        chainId: ApiKeys.solanaDevnetChainId,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('is not connected.'),
        ),
      ),
    );
    expect(fixture.transactionAccounts, isEmpty);

    await service.disconnect();
    expect(fixture.changeUnsubscriptions, 1);
  });

  test('live-account sighting resets on reconnect and disconnect', () async {
    final selectedAccount = _walletStandardAccount(
      address: 'selected-reconnect-address',
      chains: <String>[_walletStandardDevnetChain],
      publicKeyByte: 11,
    );
    final fixture = _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Reconnect Reset',
      accounts: <JSObject>[selectedAccount],
      walletChains: <String>[_walletStandardDevnetChain],
    )
      ..connectResultAccounts = <JSObject>[selectedAccount]
      ..replaceAccounts(const <JSObject>[]);
    final service = createBrowserSolanaWalletService();
    final wallet = (await service.discoverCompatibleWallets()).single;

    await service.connect(
      walletId: wallet.id,
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(service.transactionChainState,
        ExternalWalletTransactionChainState.devnet);
    fixture.replaceAccounts(<JSObject>[selectedAccount]);
    expect(service.transactionChainState,
        ExternalWalletTransactionChainState.devnet);
    fixture.replaceAccounts(const <JSObject>[]);
    expect(service.transactionChainState,
        ExternalWalletTransactionChainState.otherChain);

    await service.disconnect();
    expect(fixture.changeUnsubscriptions, 1);

    // The connect result is trusted again after disconnect resets the bit.
    await service.connect(
      walletId: wallet.id,
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(service.transactionChainState,
        ExternalWalletTransactionChainState.devnet);
    expect(fixture.changeSubscriptions, 2);

    fixture.replaceAccounts(<JSObject>[selectedAccount]);
    fixture.replaceAccounts(const <JSObject>[]);
    expect(service.transactionChainState,
        ExternalWalletTransactionChainState.otherChain);

    // Connecting again while active exercises the new-connect reset alone.
    await service.connect(
      walletId: wallet.id,
      chainId: ApiKeys.solanaDevnetChainId,
    );
    expect(service.transactionChainState,
        ExternalWalletTransactionChainState.devnet);
    expect(fixture.changeUnsubscriptions, 2);

    await service.disconnect();
    expect(fixture.changeUnsubscriptions, 3);
  });

  test('Wallet Standard refuses a stale account before message signing',
      () async {
    final selectedAccount = _walletStandardAccount(
      address: 'selected-devnet-address',
      chains: <String>[_walletStandardDevnetChain],
      publicKeyByte: 5,
    );
    final fixture = _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Account Change',
      accounts: <JSObject>[selectedAccount],
      walletChains: <String>[_walletStandardDevnetChain],
    );
    final service = createBrowserSolanaWalletService();
    final wallet = (await service.discoverCompatibleWallets()).single;
    await service.connect(
      walletId: wallet.id,
      chainId: ApiKeys.solanaDevnetChainId,
    );
    fixture.replaceAccounts(<JSObject>[
      _walletStandardAccount(
        address: 'new-mainnet-address',
        chains: <String>[_walletStandardMainnetChain],
        publicKeyByte: 6,
      ),
    ]);

    await expectLater(
      service.signMessageBase64(base64Encode(<int>[1, 2])),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('is not connected'),
        ),
      ),
    );
    expect(fixture.messageAccounts, isEmpty);
  });

  test('Wallet Standard mainnet-only account keeps the existing connect error',
      () async {
    _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Mainnet Only',
      accounts: <JSObject>[
        _walletStandardAccount(
          address: 'mainnet-only-address',
          chains: <String>[_walletStandardMainnetChain],
          publicKeyByte: 7,
        ),
      ],
      walletChains: <String>[_walletStandardMainnetChain],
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

  test('Wallet Standard connection rejects an empty account list', () async {
    _registerWalletStandardWallet(
      name: 'S1 Wallet Standard Empty Accounts',
      accounts: <JSObject>[],
      walletChains: <String>[_walletStandardDevnetChain],
    );
    final service = createBrowserSolanaWalletService();
    final wallets = await service.discoverCompatibleWallets();

    await expectLater(
      service.connect(
        walletId: wallets.single.id,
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
