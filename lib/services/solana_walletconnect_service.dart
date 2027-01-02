
import 'external_wallet_signer_service.dart';

/// Compatibility wrapper for older WalletConnect call sites.
///
/// The app no longer acts as a wallet-side WalletKit signer. External wallet
/// readiness is owned by [ExternalWalletSignerService] and then bound into
/// WalletProvider as an external signer.
class SolanaWalletConnectService {
  SolanaWalletConnectService._internal();

  static final SolanaWalletConnectService instance =
      SolanaWalletConnectService._internal();

  final ExternalWalletSignerService _externalSigner =
      ExternalWalletSignerService.instance;

  Function(String? reason)? onDisconnected;
  Function(String error)? onError;

  void updateActiveWalletAddress(String? address) {
    // External wallet state is address-bound by WalletProvider. This method is
    // retained so older wallet identity updates do not create signer semantics.
  }

  Future<void> disconnect() async {
    await _externalSigner.disconnect();
    onDisconnected?.call('External wallet disconnected');
  }
}
