// ignore_for_file: invalid_runtime_check_with_js_interop_types

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:kubus_web3_runtime/bs58.dart' as bs58;
import 'package:flutter/foundation.dart';
import 'package:kubus_web3_runtime/encoder.dart';
import 'package:web/web.dart' as web;

import 'browser_solana_wallet_service.dart';
import 'external_wallet_chain_state.dart';

BrowserSolanaWalletService createBrowserSolanaWalletService() =>
    _BrowserSolanaWalletServiceWeb();

class _BrowserSolanaWalletServiceWeb implements BrowserSolanaWalletService {
  final Map<String, _BrowserWalletAdapter> _discoveredWallets =
      <String, _BrowserWalletAdapter>{};

  _BrowserWalletAdapter? _activeWallet;

  @override
  ExternalWalletTransactionChainState get transactionChainState =>
      _activeWallet?.transactionChainState ??
      ExternalWalletTransactionChainState.otherChain;

  @override
  Future<List<BrowserSolanaWalletDefinition>>
      discoverCompatibleWallets() async {
    _log('starting injected wallet discovery');

    final discovered = <_BrowserWalletAdapter>[];
    final seen = <String>{};

    void addWallet(_BrowserWalletAdapter adapter) {
      final key = adapter.dedupeKey;
      if (!seen.add(key)) {
        return;
      }
      discovered.add(adapter);
    }

    final phantomInjected = _discoverInjectedPhantom();
    if (phantomInjected != null) {
      addWallet(phantomInjected);
    }

    for (final wallet in await _discoverWalletStandardWallets()) {
      addWallet(wallet);
    }

    discovered.sort((a, b) {
      final byPriority = a.sortPriority.compareTo(b.sortPriority);
      if (byPriority != 0) return byPriority;
      return a.definition.name.toLowerCase().compareTo(
            b.definition.name.toLowerCase(),
          );
    });

    _discoveredWallets
      ..clear()
      ..addEntries(
        discovered.map(
          (wallet) => MapEntry<String, _BrowserWalletAdapter>(
            wallet.definition.id,
            wallet,
          ),
        ),
      );

    _log(
      'discovered ${discovered.length} compatible wallet(s): '
      '${discovered.map((wallet) => wallet.definition.name).join(', ')}',
    );

    return discovered.map((wallet) => wallet.definition).toList(
          growable: false,
        );
  }

  @override
  Future<BrowserSolanaWalletConnectionResult> connect({
    required String walletId,
    required String chainId,
  }) async {
    final wallet = await _resolveWallet(walletId);
    _log(
      'connecting to ${wallet.definition.name} '
      'via ${wallet.definition.source.name} on $chainId',
    );
    final result = await wallet.connect(chainId: chainId);
    _activeWallet = wallet;
    _log(
      'connected browser wallet ${wallet.definition.name} '
      'at ${result.address}',
    );
    return result;
  }

  @override
  Future<void> disconnect() async {
    final wallet = _activeWallet;
    _activeWallet = null;
    if (wallet == null) return;
    try {
      await wallet.disconnect();
      _log('disconnected browser wallet ${wallet.definition.name}');
    } catch (error) {
      _log('disconnect ignored for ${wallet.definition.name}: $error');
    }
  }

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    final wallet = _requireActiveWallet();
    return wallet.signMessageBase64(messageBase64);
  }

  @override
  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) async {
    final wallet = _requireActiveWallet();
    return wallet.signTransactionBase64(
      transactionBase64: transactionBase64,
      chainId: chainId,
    );
  }

  _BrowserWalletAdapter _requireActiveWallet() {
    final wallet = _activeWallet;
    if (wallet == null) {
      throw StateError('No browser wallet is connected.');
    }
    return wallet;
  }

  Future<_BrowserWalletAdapter> _resolveWallet(String walletId) async {
    final existing = _discoveredWallets[walletId];
    if (existing != null) {
      return existing;
    }

    await discoverCompatibleWallets();
    final refreshed = _discoveredWallets[walletId];
    if (refreshed != null) {
      return refreshed;
    }

    throw StateError('Browser wallet "$walletId" is no longer available.');
  }

  _InjectedPhantomWalletAdapter? _discoverInjectedPhantom() {
    final windowObject = JSObject.fromInteropObject(web.window);
    final phantomContainer = _getObjectProperty(windowObject, 'phantom');
    final solanaFromContainer = phantomContainer == null
        ? null
        : _getObjectProperty(phantomContainer, 'solana');
    final windowSolana = _getObjectProperty(windowObject, 'solana');
    final provider = _pickInjectedPhantomProvider(
      solanaFromContainer,
      windowSolana,
    );

    if (provider == null) {
      return null;
    }

    if (!_hasFunction(provider, 'connect') ||
        !_hasFunction(provider, 'signMessage') ||
        !_hasFunction(provider, 'request')) {
      _log('phantom provider detected but required methods are missing');
      return null;
    }

    return _InjectedPhantomWalletAdapter(provider);
  }

  JSObject? _pickInjectedPhantomProvider(JSObject? a, JSObject? b) {
    for (final candidate in <JSObject?>[a, b]) {
      if (candidate == null) continue;
      final isPhantom = _readBool(candidate, 'isPhantom') ||
          _readBool(candidate, 'isPhantomBrowser');
      if (isPhantom) {
        return candidate;
      }
    }
    return null;
  }

  Future<List<_BrowserWalletAdapter>> _discoverWalletStandardWallets() async {
    final registerApi = JSObject();
    final wallets = <JSObject>[];
    final walletKeys = <String>{};

    void registerWallet(JSAny? walletA,
        [JSAny? walletB, JSAny? walletC, JSAny? walletD]) {
      for (final candidate in <JSAny?>[walletA, walletB, walletC, walletD]) {
        if (candidate is! JSObject) continue;
        final name = _readString(candidate, 'name');
        final version = _readString(candidate, 'version');
        if (name == null || version == null || version.isEmpty) continue;
        final key = '$name::$version';
        if (walletKeys.add(key)) {
          wallets.add(candidate);
        }
      }
    }

    registerApi['register'] = registerWallet.toJS;

    final registerListener = ((web.Event event) {
      final eventObject = JSObject.fromInteropObject(event);
      final detail = eventObject.getProperty<JSAny?>('detail'.toJS);
      if (detail is JSFunction) {
        detail.callAsFunction(detail, registerApi);
      }
    }).toJS;

    web.window.addEventListener(
      'wallet-standard:register-wallet',
      registerListener,
    );

    try {
      final appReadyEvent = web.CustomEvent(
        'wallet-standard:app-ready',
        web.CustomEventInit(detail: registerApi),
      );
      web.window.dispatchEvent(appReadyEvent);
      _pumpDeprecatedNavigatorWallets(registerApi);
      await Future<void>.delayed(const Duration(milliseconds: 120));
    } finally {
      web.window.removeEventListener(
        'wallet-standard:register-wallet',
        registerListener,
      );
    }

    return wallets
        .map<_BrowserWalletAdapter?>(
          (wallet) => _WalletStandardBrowserWalletAdapter.tryCreate(wallet),
        )
        .whereType<_BrowserWalletAdapter>()
        .toList(growable: false);
  }

  void _pumpDeprecatedNavigatorWallets(JSObject registerApi) {
    final navigatorObject = JSObject.fromInteropObject(web.window.navigator);
    final walletsValue = navigatorObject.getProperty<JSAny?>('wallets'.toJS);
    if (walletsValue is! JSArray<JSAny?>) {
      return;
    }
    for (final callback in walletsValue.toDart) {
      if (callback is JSFunction) {
        callback.callAsFunction(callback, registerApi);
      }
    }
  }

  void _log(String message) {
    if (!kDebugMode) return;
    debugPrint('BrowserSolanaWalletService: $message');
  }
}

abstract class _BrowserWalletAdapter {
  BrowserSolanaWalletDefinition get definition;
  String get dedupeKey;
  int get sortPriority;
  ExternalWalletTransactionChainState get transactionChainState;

  Future<BrowserSolanaWalletConnectionResult> connect({
    required String chainId,
  });

  Future<void> disconnect();

  Future<String> signMessageBase64(String messageBase64);

  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  });
}

class _InjectedPhantomWalletAdapter implements _BrowserWalletAdapter {
  _InjectedPhantomWalletAdapter(this._provider);

  final JSObject _provider;

  @override
  final BrowserSolanaWalletDefinition definition =
      const BrowserSolanaWalletDefinition(
    id: 'browser-phantom',
    name: 'Phantom',
    source: BrowserSolanaWalletSource.phantomInjected,
    isPhantom: true,
  );

  @override
  String get dedupeKey => 'phantom';

  @override
  int get sortPriority => 0;

  @override
  ExternalWalletTransactionChainState get transactionChainState =>
      ExternalWalletTransactionChainState.notReported;

  @override
  Future<BrowserSolanaWalletConnectionResult> connect({
    required String chainId,
  }) async {
    await _awaitPromise(_provider.callMethodVarArgs<JSAny?>(
      'connect'.toJS,
      const <JSAny?>[],
    ));
    final address = _readProviderAddress(_provider);
    if (address == null || address.isEmpty) {
      throw StateError('Phantom connected without a Solana public key.');
    }
    return BrowserSolanaWalletConnectionResult(
      address: address,
      walletName: definition.name,
    );
  }

  @override
  Future<void> disconnect() async {
    if (!_hasFunction(_provider, 'disconnect')) return;
    await _awaitPromise(_provider.callMethodVarArgs<JSAny?>(
      'disconnect'.toJS,
      const <JSAny?>[],
    ));
  }

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    final messageBytes = base64Decode(messageBase64);
    final result = await _awaitPromise(
      _provider.callMethodVarArgs<JSAny?>(
        'signMessage'.toJS,
        <JSAny?>[
          messageBytes.toJS,
          'utf8'.toJS,
        ],
      ),
    );
    final signature = _extractBytesProperty(result, 'signature');
    return base64Encode(signature);
  }

  @override
  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) async {
    final request = _buildPhantomTransactionRequest(
      method: 'signTransaction',
      transactionBase64: transactionBase64,
    );
    final result = await _awaitPromise(
      _provider.callMethodVarArgs<JSAny?>(
        'request'.toJS,
        <JSAny?>[request],
      ),
    );
    if (result is! JSObject || !_hasFunction(result, 'serialize')) {
      throw StateError('Phantom did not return a serializable transaction.');
    }
    final serialized = result.callMethodVarArgs<JSAny?>(
      'serialize'.toJS,
      const <JSAny?>[],
    );
    return base64Encode(_coerceBytes(serialized));
  }

  JSObject _buildPhantomTransactionRequest({
    required String method,
    required String transactionBase64,
  }) {
    final unsigned = SignedTx.decode(transactionBase64);
    final encodedMessage = bs58.base58.encode(
      Uint8List.fromList(unsigned.compiledMessage.toByteArray().toList()),
    );
    return _createJsObject(<String, JSAny?>{
      'method': method.toJS,
      'params': _createJsObject(<String, JSAny?>{
        'message': encodedMessage.toJS,
      }),
    });
  }
}

class _WalletStandardBrowserWalletAdapter implements _BrowserWalletAdapter {
  _WalletStandardBrowserWalletAdapter._(this._wallet, this.definition);

  final JSObject _wallet;
  String? _pickedAccountAddress;
  JSObject? _connectResultAccount;
  WalletStandardAccountSnapshot? _connectResultAccountSnapshot;
  bool _hasSeenLiveAccountList = false;

  @override
  final BrowserSolanaWalletDefinition definition;

  static const String _standardConnect = 'standard:connect';
  static const String _standardDisconnect = 'standard:disconnect';
  static const String _standardEvents = 'standard:events';
  static const String _solanaSignMessage = 'solana:signMessage';
  static const String _solanaSignTransaction = 'solana:signTransaction';

  JSObject? _standardEventsFeature;
  JSFunction? _walletChangeListener;
  JSFunction? _unsubscribeWalletChange;

  static _WalletStandardBrowserWalletAdapter? tryCreate(JSObject wallet) {
    final name = _readString(wallet, 'name');
    if (name == null || name.isEmpty) {
      return null;
    }

    final features = _getObjectProperty(wallet, 'features');
    if (features == null ||
        !_hasObjectFeature(features, _standardConnect) ||
        !_hasObjectFeature(features, _solanaSignMessage) ||
        !_hasObjectFeature(features, _solanaSignTransaction)) {
      return null;
    }

    final supportsSolana = _supportsSolana(wallet);
    if (!supportsSolana) {
      return null;
    }

    final normalizedName =
        name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return _WalletStandardBrowserWalletAdapter._(
      wallet,
      BrowserSolanaWalletDefinition(
        id: 'wallet-standard-$normalizedName',
        name: name,
        source: BrowserSolanaWalletSource.walletStandard,
        isPhantom: normalizedName == 'phantom',
      ),
    );
  }

  @override
  String get dedupeKey => definition.isPhantom
      ? 'phantom'
      : 'wallet-standard:${definition.name.toLowerCase()}';

  @override
  int get sortPriority {
    final normalized = definition.name.toLowerCase();
    if (normalized == 'phantom') return 1;
    if (normalized == 'solflare') return 2;
    if (normalized == 'backpack') return 3;
    return 50;
  }

  @override
  ExternalWalletTransactionChainState get transactionChainState {
    final resolution = _accountResolution();
    return resolution.use == WalletStandardAccountUse.none
        ? ExternalWalletTransactionChainState.otherChain
        : ExternalWalletTransactionChainState.devnet;
  }

  @override
  Future<BrowserSolanaWalletConnectionResult> connect({
    required String chainId,
  }) async {
    final replacingConnection = _pickedAccountAddress != null;
    _unsubscribeWalletChanges();
    if (replacingConnection) _clearPickedAccount();
    final walletChainId = walletStandardChainIdFromCaip2ChainId(chainId);
    if (walletChainId == null) {
      throw StateError(
        '${definition.name} did not expose a compatible Solana account.',
      );
    }

    final connectFeature = _getFeatureObject(_wallet, _standardConnect);
    final connectResult = await _awaitPromise(
      connectFeature.callMethodVarArgs<JSAny?>(
        'connect'.toJS,
        const <JSAny?>[],
      ),
    );
    final accounts = _extractWalletAccounts(connectResult);
    final connectedAccounts =
        accounts.isEmpty ? _extractWalletAccounts(_wallet) : accounts;
    final accountIndex = walletStandardAccountIndexForWalletChain(
      connectedAccounts.map((account) => _readStringList(account, 'chains')),
      walletChainId: walletChainId,
    );
    final account =
        accountIndex == null ? null : connectedAccounts[accountIndex];
    if (account == null) {
      throw StateError(
        '${definition.name} did not expose a compatible Solana account.',
      );
    }

    final address = _readString(account, 'address');
    if (address == null || address.isEmpty) {
      throw StateError('${definition.name} returned an empty wallet address.');
    }
    _pickedAccountAddress = address;
    _connectResultAccount = account;
    _connectResultAccountSnapshot = WalletStandardAccountSnapshot(
      address: address,
      chains: _readStringList(account, 'chains'),
    );
    final resolution = _accountResolution();
    _hasSeenLiveAccountList = resolution.hasSeenLiveAccount;
    if (resolution.use == WalletStandardAccountUse.none) {
      _clearPickedAccount();
      throw StateError(
        '${definition.name} did not expose a compatible Solana account.',
      );
    }
    _subscribeToWalletChanges();

    return BrowserSolanaWalletConnectionResult(
      address: address,
      walletName: definition.name,
    );
  }

  @override
  Future<void> disconnect() async {
    _unsubscribeWalletChanges();
    _clearPickedAccount();
    final features = _getObjectProperty(_wallet, 'features');
    if (features == null || !_hasObjectFeature(features, _standardDisconnect)) {
      return;
    }

    final disconnectFeature = _getFeatureObject(_wallet, _standardDisconnect);
    await _awaitPromise(
      disconnectFeature.callMethodVarArgs<JSAny?>(
        'disconnect'.toJS,
        const <JSAny?>[],
      ),
    );
  }

  @override
  Future<String> signMessageBase64(String messageBase64) async {
    final account = _accountForSigning();
    if (account == null) {
      throw StateError('${definition.name} is not connected.');
    }
    final feature = _getFeatureObject(_wallet, _solanaSignMessage);
    final messageBytes = base64Decode(messageBase64);
    final result = await _awaitPromise(
      feature.callMethodVarArgs<JSAny?>(
        'signMessage'.toJS,
        <JSAny?>[
          _createJsObject(<String, JSAny?>{
            'account': account,
            'message': messageBytes.toJS,
          }),
        ],
      ),
    );
    final outputs = _coerceJsObjectList(result);
    if (outputs.isEmpty) {
      throw StateError(
          '${definition.name} did not return a message signature.');
    }
    final signature = _extractBytesProperty(outputs.first, 'signature');
    return base64Encode(signature);
  }

  @override
  Future<String> signTransactionBase64({
    required String transactionBase64,
    required String chainId,
  }) async {
    final walletChainId = walletStandardChainIdFromCaip2ChainId(chainId);
    if (walletChainId == null) {
      throw StateError('Unsupported Wallet Standard Solana chain.');
    }

    final account = _accountForSigning();
    if (account == null) {
      throw StateError('${definition.name} is not connected.');
    }
    final feature = _getFeatureObject(_wallet, _solanaSignTransaction);
    final transactionBytes = base64Decode(transactionBase64);
    final result = await _awaitPromise(
      feature.callMethodVarArgs<JSAny?>(
        'signTransaction'.toJS,
        <JSAny?>[
          _createJsObject(<String, JSAny?>{
            'account': account,
            'transaction': transactionBytes.toJS,
            'chain': walletChainId.toJS,
          }),
        ],
      ),
    );
    final outputs = _coerceJsObjectList(result);
    if (outputs.isEmpty) {
      throw StateError(
          '${definition.name} did not return a signed transaction.');
    }
    final signedTransaction =
        _extractBytesProperty(outputs.first, 'signedTransaction');
    return base64Encode(signedTransaction);
  }

  WalletStandardAccountResolution _accountResolution() {
    final pickedAddress = _pickedAccountAddress;
    final connectSnapshot = _connectResultAccountSnapshot;
    if (pickedAddress == null || connectSnapshot == null) {
      return WalletStandardAccountResolution(
        use: WalletStandardAccountUse.none,
        hasSeenLiveAccount: _hasSeenLiveAccountList,
      );
    }

    final snapshots = _extractWalletAccounts(_wallet).map((account) {
      final address = _readString(account, 'address');
      if (address == null || address.isEmpty) return null;
      return WalletStandardAccountSnapshot(
        address: address,
        chains: _readStringList(account, 'chains'),
      );
    }).whereType<WalletStandardAccountSnapshot>();
    final resolution = resolveWalletStandardAccount(
      pickedAddress: pickedAddress,
      connectResultAccount: connectSnapshot,
      hasSeenLiveAccount: _hasSeenLiveAccountList,
      currentAccounts: snapshots,
    );
    // Remember live-list evidence only; a read never clears or replaces the
    // picked connection. Any published list ends connect-result fallback.
    if (resolution.hasSeenLiveAccount) {
      _hasSeenLiveAccountList = true;
    }
    return resolution;
  }

  JSObject? _accountForSigning() {
    final pickedAddress = _pickedAccountAddress;
    final connectResultAccount = _connectResultAccount;
    final connectSnapshot = _connectResultAccountSnapshot;
    if (pickedAddress == null ||
        connectResultAccount == null ||
        connectSnapshot == null) {
      return null;
    }

    final liveAccounts = _extractWalletAccounts(_wallet);
    final accountsBySnapshot = <WalletStandardAccountSnapshot, JSObject>{};
    for (final account in liveAccounts) {
      final address = _readString(account, 'address');
      if (address == null || address.isEmpty) continue;
      accountsBySnapshot[WalletStandardAccountSnapshot(
        address: address,
        chains: _readStringList(account, 'chains'),
      )] = account;
    }
    final resolution = resolveWalletStandardAccount(
      pickedAddress: pickedAddress,
      connectResultAccount: connectSnapshot,
      hasSeenLiveAccount: _hasSeenLiveAccountList,
      currentAccounts: accountsBySnapshot.keys,
    );
    _hasSeenLiveAccountList = resolution.hasSeenLiveAccount;
    switch (resolution.use) {
      case WalletStandardAccountUse.connectResult:
        return connectResultAccount;
      case WalletStandardAccountUse.liveAccount:
        final snapshot = resolution.account;
        return snapshot == null ? null : accountsBySnapshot[snapshot];
      case WalletStandardAccountUse.none:
        return null;
    }
  }

  void _clearPickedAccount() {
    _pickedAccountAddress = null;
    _connectResultAccount = null;
    _connectResultAccountSnapshot = null;
    _hasSeenLiveAccountList = false;
  }

  void _subscribeToWalletChanges() {
    final features = _getObjectProperty(_wallet, 'features');
    final events =
        features == null ? null : _getObjectProperty(features, _standardEvents);
    if (events == null || !_hasFunction(events, 'on')) return;

    final listener = ((JSAny? _) {
      _accountResolution();
    }).toJS;
    final unsubscribe = events.callMethodVarArgs<JSAny?>(
      'on'.toJS,
      <JSAny?>['change'.toJS, listener],
    );
    _standardEventsFeature = events;
    _walletChangeListener = listener;
    _unsubscribeWalletChange = unsubscribe is JSFunction ? unsubscribe : null;
  }

  void _unsubscribeWalletChanges() {
    final events = _standardEventsFeature;
    final unsubscribe = _unsubscribeWalletChange;
    final listener = _walletChangeListener;
    _standardEventsFeature = null;
    _walletChangeListener = null;
    _unsubscribeWalletChange = null;
    if (events == null || unsubscribe == null || listener == null) return;
    try {
      unsubscribe.callAsFunction(events);
    } catch (_) {
      // Wallet Standard event cleanup must not prevent a new connection.
    }
  }
}

Future<JSAny?> _awaitPromise(JSAny? result) async {
  if (result is JSPromise<JSAny?>) {
    return result.toDart;
  }
  return result;
}

JSObject _createJsObject(Map<String, JSAny?> properties) {
  final object = JSObject();
  for (final entry in properties.entries) {
    object[entry.key] = entry.value;
  }
  return object;
}

JSObject? _getObjectProperty(JSObject object, String property) {
  final value = object.getProperty<JSAny?>(property.toJS);
  return value is JSObject ? value : null;
}

bool _hasFunction(JSObject object, String name) {
  final value = object.getProperty<JSAny?>(name.toJS);
  return value is JSFunction;
}

bool _hasObjectFeature(JSObject features, String name) {
  final feature = features.getProperty<JSAny?>(name.toJS);
  return feature is JSObject;
}

JSObject _getFeatureObject(JSObject wallet, String featureName) {
  final features = _getObjectProperty(wallet, 'features');
  if (features == null) {
    throw StateError('Wallet features are unavailable.');
  }
  final feature = features.getProperty<JSAny?>(featureName.toJS);
  if (feature is! JSObject) {
    throw StateError('Wallet feature "$featureName" is unavailable.');
  }
  return feature;
}

bool _supportsSolana(JSObject wallet) {
  final walletChains = _readStringList(wallet, 'chains');
  if (walletChains.any((chain) => chain.startsWith('solana:'))) {
    return true;
  }

  final accounts = _extractWalletAccounts(wallet);
  return accounts.any((account) {
    return _readStringList(account, 'chains')
        .any((chain) => chain.startsWith('solana:'));
  });
}

List<JSObject> _coerceJsObjectList(JSAny? value) {
  if (value is JSArray<JSAny?>) {
    return value.toDart.whereType<JSObject>().toList(growable: false);
  }
  if (value is JSObject) {
    return <JSObject>[value];
  }
  return const <JSObject>[];
}

List<JSObject> _extractWalletAccounts(JSAny? source) {
  if (source is! JSObject) return const <JSObject>[];
  final accounts = source.getProperty<JSAny?>('accounts'.toJS);
  if (accounts is! JSArray<JSAny?>) {
    return const <JSObject>[];
  }
  return accounts.toDart.whereType<JSObject>().toList(growable: false);
}

String? _readProviderAddress(JSObject provider) {
  final publicKey = provider.getProperty<JSAny?>('publicKey'.toJS);
  return _stringifyPublicKey(publicKey);
}

String? _stringifyPublicKey(JSAny? publicKey) {
  if (publicKey is JSString) {
    return publicKey.toDart;
  }
  if (publicKey is JSObject && _hasFunction(publicKey, 'toString')) {
    final value = publicKey.callMethodVarArgs<JSAny?>(
      'toString'.toJS,
      const <JSAny?>[],
    );
    if (value is JSString) {
      return value.toDart;
    }
  }
  return null;
}

String? _readString(JSObject object, String property) {
  final value = object.getProperty<JSAny?>(property.toJS);
  if (value is JSString) {
    return value.toDart;
  }
  return null;
}

bool _readBool(JSObject object, String property) {
  final value = object.getProperty<JSAny?>(property.toJS);
  if (value is JSBoolean) {
    return value.toDart;
  }
  return false;
}

List<String> _readStringList(JSObject object, String property) {
  final value = object.getProperty<JSAny?>(property.toJS);
  if (value is! JSArray<JSAny?>) {
    return const <String>[];
  }

  return value.toDart
      .whereType<JSString>()
      .map((item) => item.toDart)
      .toList(growable: false);
}

Uint8List _extractBytesProperty(JSAny? source, String property) {
  if (source is! JSObject) {
    throw StateError('Expected object result with "$property".');
  }
  final value = source.getProperty<JSAny?>(property.toJS);
  return _coerceBytes(value);
}

Uint8List _coerceBytes(JSAny? value) {
  if (value is JSUint8Array) {
    return value.toDart;
  }
  if (value is JSArrayBuffer) {
    return JSUint8Array(value).toDart;
  }
  if (value is JSArray<JSAny?>) {
    final values = value.toDart;
    return Uint8List.fromList(
      values.map<int>((entry) => (entry as JSNumber).toDartInt).toList(),
    );
  }
  throw StateError('Expected byte array from browser wallet.');
}
