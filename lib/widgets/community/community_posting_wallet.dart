import 'package:shared_preferences/shared_preferences.dart';

import '../../services/stored_wallet_address.dart';

/// Wallet address stored for the current account, or null when the account
/// has no wallet (email-only accounts). Mirrors the mobile posting gate.
Future<String?> readCommunityPostingWallet() async {
  final prefs = await SharedPreferences.getInstance();
  return StoredWalletAddress.read(prefs);
}

/// True when a post was rejected because the account has no wallet. The
/// backend answers 403 with `{ errorCode: 'WALLET_REQUIRED' }`, and
/// BackendApiRequestException.toString() carries that response body.
bool isCommunityWalletRequiredError(Object error) {
  return error.toString().contains('WALLET_REQUIRED');
}
