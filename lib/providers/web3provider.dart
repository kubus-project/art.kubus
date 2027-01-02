import 'package:flutter/material.dart';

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
      notifyListeners();
    };
    walletProvider.addListener(_walletListener!);
    notifyListeners();
  }

  // Wallet forwarders below are signing state, not identity: the wallet this
  // device can sign for. Who is signed in is the profile provider's answer.
  bool get hasWalletIdentity => _walletProvider?.hasWalletIdentity ?? false;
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

  Future<void> initialize({bool attemptRestore = true}) async {
    final walletProvider = _walletProvider;
    if (walletProvider == null) {
      _initialized = true;
      notifyListeners();
      return;
    }

    if (_initialized || _initializing) return;

    _initializing = true;
    notifyListeners();
    try {
      if (attemptRestore) {
        await walletProvider.initialize();
      }
    } finally {
      _initialized = true;
      _initializing = false;
      notifyListeners();
    }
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
