import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/account_identity.dart';
import 'wallet_provider.dart';

/// Public Feed reads and in-flight writes belong to the same person through
/// guest sign-in, session restoration and wallet binding.
abstract class CommunitySession extends ChangeNotifier {
  CommunitySession() {
    AccountIdentity.addListener(_identityChanged);
    AccountIdentity.addSessionStartListener(_identityChanged);
  }

  String _account = AccountIdentity.accountKey;
  WalletProvider? _wallet;
  String _address = '';
  int _session = 0;
  int _viewer = 0;

  int get session => _session;
  int get viewer => _viewer;
  bool get signedIn => _account.isNotEmpty;

  void bindWalletProvider(WalletProvider wallet) {
    if (_wallet != wallet) {
      _wallet?.removeListener(_walletChanged);
      _wallet = wallet..addListener(_walletChanged);
    }
    _walletChanged();
  }

  void _walletChanged() {
    final address = _wallet?.currentWalletAddress?.trim() ?? '';
    if (address == _address) return;
    final walletArrived = _address.isEmpty && address.isNotEmpty;
    _address = address;
    if (signedIn && walletArrived) _resetSession();
  }

  void _identityChanged() {
    final next = AccountIdentity.accountKey;
    if (_account == next) return;
    _account = next;
    _resetSession();
  }

  void _resetSession() {
    _session++;
    _viewer++;
    clearAccount();
    notifyListeners();
  }

  @protected
  void clearAccount();

  /// Only mounted consumers demand missing rows. Recheck after build so two
  /// surfaces sharing the same provider start just one request.
  void loadWhenMissing(bool Function() missing, Future<void> Function() load) {
    if (!missing()) return;
    final epoch = session;
    scheduleMicrotask(() {
      if (epoch == session && missing()) unawaited(load());
    });
  }

  @override
  void dispose() {
    _session++;
    _viewer++;
    _wallet?.removeListener(_walletChanged);
    AccountIdentity.removeListener(_identityChanged);
    AccountIdentity.removeSessionStartListener(_identityChanged);
    super.dispose();
  }
}
