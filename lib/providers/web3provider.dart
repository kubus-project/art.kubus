import 'package:flutter/material.dart';
import 'package:kubus_web3_runtime/solana.dart' show Ed25519HDKeyPair;

import '../config/api_keys.dart';
import '../models/wallet.dart';
import '../providers/wallet_provider.dart';
import '../services/solana_wallet_service.dart';

class Web3Provider extends ChangeNotifier {
  @visibleForTesting
  static int debugConstructionCount = 0;

  final SolanaWalletService _solanaService;
  WalletProvider? _walletProvider;
  VoidCallback? _walletListener;

  bool _initialized = false;
  bool _initializing = false;
  String? _initializeError;

  Web3Provider({SolanaWalletService? solanaWalletService})
      : _solanaService = solanaWalletService ?? SolanaWalletService() {
    assert(() {
      debugConstructionCount += 1;
      return true;
    }());
  }

  void bindWalletProvider(WalletProvider walletProvider) {
    if (identical(_walletProvider, walletProvider)) return;

    final listener = _walletListener;
    if (_walletProvider != null && listener != null) {
      _walletProvider!.removeListener(listener);
    }

    _walletProvider = walletProvider;
    _walletListener = () {
      _initializeError = walletProvider.lastError;
      notifyListeners();
    };
    walletProvider.addListener(_walletListener!);
    _initializeError = walletProvider.lastError;
    notifyListeners();
  }

  WalletProvider get _boundWalletProvider {
    final provider = _walletProvider;
    if (provider == null) {
      throw StateError('Web3Provider is not bound to WalletProvider.');
    }
    return provider;
  }

  // Wallet forwarders below are signing state, not identity: the wallet this
  // device can sign for. Who is signed in is the profile provider's answer.
  bool get hasWalletIdentity => _walletProvider?.hasWalletIdentity ?? false;
  bool get hasSigner => _walletProvider?.hasSigner ?? false;
  bool get canTransact => _walletProvider?.authority.canTransact ?? false;
  bool get isReadOnlySession =>
      _walletProvider?.authority.isReadOnlyWallet ?? false;
  bool get isConnected => canTransact;
  Wallet? get wallet => _walletProvider?.wallet;
  String get walletAddress => _walletProvider?.currentWalletAddress ?? '';

  /// The KUB8 this wallet holds, known by its mint (any token may call itself
  /// "KUB8"). Null while the balance of an existing wallet has not been read.
  double? get kub8Balance {
    final holdings = _walletProvider;
    if (holdings == null || walletAddress.trim().isEmpty) return 0.0;
    if (holdings.wallet == null || !holdings.holdingsAreCurrent) return null;
    return holdings.getTokenByMint(ApiKeys.kub8MintAddress)?.balance ?? 0.0;
  }

  String get currentNetwork =>
      _walletProvider?.currentSolanaNetwork ?? _solanaService.currentNetwork;
  List<WalletTransaction> get transactions =>
      List.unmodifiable(_walletProvider?.transactions ?? const []);
  double get achievementTokenTotal =>
      _walletProvider?.achievementTokenTotal ?? 0.0;
  String get kub8TokenAddress => ApiKeys.kub8MintAddress;
  bool get isInitialized => _initialized;
  bool get isInitializing => _initializing;
  String? get initializeError => _initializeError;

  Future<void> initialize({bool attemptRestore = true}) async {
    final walletProvider = _walletProvider;
    if (walletProvider == null) {
      _initialized = true;
      _initializeError = null;
      notifyListeners();
      return;
    }

    if (_initialized || _initializing) return;

    _initializing = true;
    _initializeError = null;
    notifyListeners();
    try {
      if (attemptRestore) {
        await walletProvider.initialize();
      }
      _initializeError = walletProvider.lastError;
    } catch (e) {
      _initializeError = e.toString();
      rethrow;
    } finally {
      _initialized = true;
      _initializing = false;
      notifyListeners();
    }
  }

  Future<String> createWallet() async {
    final result = await _boundWalletProvider.createWallet();
    return result['address']!;
  }

  Future<void> importWallet(
    String mnemonic, {
    int? accountIndex,
    int? changeIndex,
    DerivationPathType? pathType,
  }) async {
    if (mnemonic.trim().isEmpty) {
      throw ArgumentError('Mnemonic cannot be empty');
    }

    DerivedKeyPairResult? preDerived;
    if (accountIndex != null || changeIndex != null || pathType != null) {
      final resolvedAccount = accountIndex ?? 0;
      final resolvedChange = changeIndex ?? 0;
      final resolvedPath = pathType ?? DerivationPathType.standard;
      final solanaKeyPair = await _solanaService.generateKeyPairFromMnemonic(
        mnemonic,
        accountIndex: resolvedAccount,
        changeIndex: resolvedChange,
        pathType: resolvedPath,
      );
      final hdKeyPair = await (resolvedPath == DerivationPathType.legacy
          ? Ed25519HDKeyPair.fromMnemonic(mnemonic, account: resolvedAccount)
          : Ed25519HDKeyPair.fromMnemonic(
              mnemonic,
              account: resolvedAccount,
              change: resolvedChange,
            ));
      preDerived = DerivedKeyPairResult(
        keyPair: solanaKeyPair,
        hdKeyPair: hdKeyPair,
        pathType: resolvedPath,
        accountIndex: resolvedAccount,
        changeIndex: resolvedChange,
      );
    }

    await _boundWalletProvider.importWalletFromMnemonic(
      mnemonic,
      preDerived: preDerived,
    );
  }

  Future<void> connectExistingWallet(String publicKey) async {
    await _boundWalletProvider.connectWalletWithAddress(publicKey);
  }

  Future<void> disconnectWallet() async {
    await _boundWalletProvider.disconnectWallet();
  }

  Future<void> updateBalances() async {
    await _boundWalletProvider.refreshData();
  }

  Future<String> sendKub8(String toAddress, double amount) async {
    final result = await _boundWalletProvider.sendTransaction(
      token: ApiKeys.kub8MintAddress,
      amount: amount,
      toAddress: toAddress,
    );
    return result?.primarySignature ?? '';
  }

  Future<String> swapSolToKub8(double solAmount) async {
    if (!_boundWalletProvider.authority.canTransact) {
      throw Exception('Wallet signer required for swaps');
    }
    final quote = await _boundWalletProvider.previewSwapQuote(
      fromToken: 'native',
      toToken: ApiKeys.kub8MintAddress,
      amount: solAmount,
    );
    if (quote == null) return '';
    final submission = await _boundWalletProvider.swapTokens(
      fromToken: 'native',
      toToken: ApiKeys.kub8MintAddress,
      fromAmount: solAmount,
      toAmount: quote.outputAmount,
      quote: quote,
      slippage: 0.005,
    );
    if (submission == null) return '';
    await _boundWalletProvider.refreshData();
    return submission.primarySignature;
  }

  Future<String> mintArtworkNFT(Map<String, dynamic> metadata) async {
    if (!_boundWalletProvider.authority.canTransact) {
      throw Exception('Wallet signer required for digital edition creation');
    }
    if (!_boundWalletProvider.hasLocalSigner) {
      throw Exception('Local signer required for digital edition creation');
    }
    return _boundWalletProvider.solanaWalletService!
        .mintNft(metadata: metadata);
  }

  String formatBalance(double balance, {int decimals = 2}) {
    return balance.toStringAsFixed(decimals);
  }

  String formatAddress(String address, {int startChars = 6, int endChars = 4}) {
    if (address.length <= startChars + endChars) return address;
    return '${address.substring(0, startChars)}...${address.substring(address.length - endChars)}';
  }

  @override
  void dispose() {
    final listener = _walletListener;
    if (_walletProvider != null && listener != null) {
      _walletProvider!.removeListener(listener);
    }
    super.dispose();
  }
}
