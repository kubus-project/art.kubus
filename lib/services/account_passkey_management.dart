import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import '../providers/security_gate_provider.dart';
import '../services/backend_api_service.dart';
import 'passkey_error_mapper.dart';
import 'passkey_protection_service.dart';
import 'wallet_backup_passkey_service.dart';

/// Shared account sign-in passkey checks and service calls for Settings.
/// SecurityHubView can adopt this helper without changing its current UI.
class AccountPasskeyManagement {
  const AccountPasskeyManagement({
    this.service = const PasskeyProtectionService(),
    this.supportCheck = isWalletBackupPasskeySupported,
    this.supportedOverride,
    this.statusOverride,
    this.addOverride,
    this.removeOverride,
  });

  final PasskeyProtectionService service;
  final Future<bool> Function() supportCheck;
  final bool? supportedOverride;
  final Future<AccountPasskeyStatus> Function()? statusOverride;
  final Future<void> Function(String)? addOverride;
  final Future<void> Function(String)? removeOverride;

  Future<bool> isSupported() async =>
      supportedOverride ??
      (service.isAvailable && kIsWeb && await supportCheck());

  Future<bool> verifyLocalAction(SecurityGateProvider gate) =>
      gate.requireSensitiveActionVerification();

  Future<AccountPasskeyStatus> load(BackendApiService api) =>
      statusOverride?.call() ?? service.getAccountStatus(api);

  Future<void> add(BackendApiService api, String deviceLabel) async {
    if (addOverride != null) return addOverride!(deviceLabel);
    await service.registerAccountPasskey(
      api: api,
      deviceLabel: deviceLabel,
      purpose: 'account_sign_in',
    );
  }

  Future<void> remove(BackendApiService api, String id) =>
      removeOverride?.call(id) ??
      service.revokeAccountPasskey(api: api, passkeyId: id);

  String friendlyError(Object error, AppLocalizations l10n) {
    return localizedPasskeyUserMessage(error, l10n);
  }
}
