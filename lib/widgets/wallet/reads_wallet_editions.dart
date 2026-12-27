import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../providers/collectibles_provider.dart';
import '../../providers/wallet_provider.dart';

/// Reads the editions of the wallet in use when the page opens, and again when
/// another wallet takes its place: a restored one, or that of another account.
mixin ReadsWalletEditions<T extends StatefulWidget> on State<T> {
  String _askedFor = '';
  final _reading = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wallet =
        (Provider.of<WalletProvider>(context).currentWalletAddress ?? '')
            .trim();
    final editions = Provider.of<CollectiblesProvider>(context);
    if (wallet.isEmpty) {
      _askedFor = '';
      return;
    }
    if (wallet == _askedFor &&
        (_reading.contains(wallet) ||
            editions.hasReadCollectiblesOf(wallet) ||
            editions.collectiblesReadFailedFor(wallet))) {
      return;
    }
    _askedFor = wallet;
    if (!_reading.add(wallet)) return;
    unawaited(editions
        .refreshWalletCollectibleIndex(wallet)
        .whenComplete(() => _reading.remove(wallet)));
  }

  /// Reads the editions of the wallet in use once more, because someone asked.
  Future<void> readEditionsAgain() async {
    final wallet =
        (context.read<WalletProvider>().currentWalletAddress ?? '').trim();
    if (wallet.isEmpty) return;
    await context
        .read<CollectiblesProvider>()
        .refreshWalletCollectibleIndex(wallet, force: true);
  }
}
