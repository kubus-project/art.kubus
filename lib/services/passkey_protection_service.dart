import 'package:flutter/foundation.dart';

import '../config/config.dart';
import 'auth/two_factor_required.dart';
import 'backend_api_service.dart';
import 'passkey_error_mapper.dart';
import 'wallet_backup_passkey_service.dart';

/// A single account sign-in passkey credential as reported by the backend
/// (`GET /api/auth/passkey/credentials`).
class AccountPasskey {
  const AccountPasskey({
    required this.id,
    this.deviceLabel,
    this.purpose,
    this.prfSupported = false,
    this.createdAt,
    this.lastUsedAt,
  });

  final String id;
  final String? deviceLabel;
  final String? purpose;
  final bool prfSupported;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;

  static DateTime? _parseDate(Object? value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  factory AccountPasskey.fromJson(Map<String, dynamic> json) {
    return AccountPasskey(
      id: (json['id'] ?? '').toString(),
      deviceLabel: (json['deviceLabel'] ?? json['device_label'])?.toString(),
      purpose: (json['purpose'])?.toString(),
      prfSupported:
          json['prfSupported'] == true || json['prf_supported'] == true,
      createdAt: _parseDate(json['createdAt'] ?? json['created_at']),
      lastUsedAt: _parseDate(json['lastUsedAt'] ?? json['last_used_at']),
    );
  }
}

class AccountPasskeyStatus {
  const AccountPasskeyStatus({
    required this.passkeys,
    required this.accountSignInReady,
  });

  final List<AccountPasskey> passkeys;
  final bool accountSignInReady;

  static const empty = AccountPasskeyStatus(
      passkeys: <AccountPasskey>[], accountSignInReady: false);

  factory AccountPasskeyStatus.fromJson(Map<String, dynamic> json) {
    final list = json['passkeys'];
    final passkeys = list is List
        ? list
            .whereType<Map>()
            .map((e) => AccountPasskey.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <AccountPasskey>[];
    return AccountPasskeyStatus(
      passkeys: passkeys,
      accountSignInReady: json['accountSignInReady'] == true ||
          passkeys.any(
              (p) => p.purpose == 'account_sign_in' || p.purpose == 'both'),
    );
  }
}

/// Orchestrates account sign-in passkeys.
///
/// Account sign-in credentials live in `user_passkey_credentials` (no secrets);
/// wallet recovery credentials live in `wallet_backup_passkeys` and store only
/// PRF-wrapped recovery material. This service never sees or stores secrets.
class PasskeyProtectionService {
  const PasskeyProtectionService();

  bool get isAvailable => kIsWeb && AppConfig.isFeatureEnabled('passkeySignIn');

  Future<AccountPasskeyStatus> getAccountStatus(BackendApiService api) async {
    final data = await api.getAccountPasskeyStatus();
    final rawPasskeys = data['passkeys'];
    if (rawPasskeys is! List) {
      throw const FormatException('Account passkey status is incomplete.');
    }
    for (final raw in rawPasskeys) {
      if (raw is! Map || (raw['id'] ?? '').toString().trim().isEmpty) {
        throw const FormatException('Account passkey status is incomplete.');
      }
    }
    return AccountPasskeyStatus.fromJson(data);
  }

  @protected
  Future<bool> supported() async =>
      kIsWeb && await isWalletBackupPasskeySupported();

  @protected
  Future<Map<String, dynamic>> create(Map<String, dynamic> options) =>
      createWalletBackupPasskeyCredential(options);

  /// Registers an account sign-in passkey for the authenticated user.
  Future<AccountPasskey> registerAccountPasskey({
    required BackendApiService api,
    String? deviceLabel,
  }) async {
    const purpose = 'account_sign_in';
    final attempt = AuthAttempt.active ?? AuthAttempt();
    attempt.check();
    final available = await supported();
    attempt.check();
    if (!available) {
      throw const PasskeyAppException(
        PasskeyErrorCode.unavailable,
        'Passkeys are not available in this browser.',
      );
    }
    try {
      final options = await attempt.run(() =>
          api.getAccountPasskeyRegisterOptions(
              deviceLabel: deviceLabel, purpose: purpose));
      attempt.check();
      final credential = await create(options);
      attempt.check();
      final prfSupported = prfOutputFromResponse(credential) != null;
      final verify = await attempt.run(() => api.verifyAccountPasskeyRegister(
            responsePayload: withoutPrfOutput(credential),
            deviceLabel: deviceLabel,
            purpose: purpose,
            prfSupported: prfSupported,
          ));
      attempt.check();
      final passkeyPayload = verify['passkey'] is Map
          ? Map<String, dynamic>.from(verify['passkey'] as Map)
          : verify;
      return AccountPasskey.fromJson(passkeyPayload);
    } catch (error) {
      // The caller asks for a new sign-in and tries again.
      if (isRecentSignInRequired(error)) rethrow;
      throw mapBackendPasskeyException(error);
    }
  }

  Future<void> revokeAccountPasskey({
    required BackendApiService api,
    required String passkeyId,
  }) async {
    await api.revokeAccountPasskey(passkeyId: passkeyId);
  }
}
