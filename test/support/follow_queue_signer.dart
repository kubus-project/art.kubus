import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bind only the synthetic owner whose queue the test is about to seed.
void bindFollowQueueSigner(String actorWallet) {
  final outbox = PublicActionOutboxService();
  outbox.bindSigner(
    walletService: _FollowQueueSigner(actorWallet),
    walletAddressResolver: () => actorWallet,
  );
  addTearDown(outbox.resetForTesting);
}

class _FollowQueueSigner extends SolanaWalletService {
  _FollowQueueSigner(this.activePublicKey);

  @override
  final String activePublicKey;

  @override
  bool get hasActiveKeyPair => true;

  @override
  Future<String> signMessageBase64(String messageBase64) async =>
      throw StateError('This fixture only reads a pre-seeded queue.');
}
