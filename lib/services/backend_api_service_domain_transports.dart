part of 'backend_api_service.dart';

enum BackendAuthLevel {
  unknown,
  bootstrap,
  accountLinked,
  walletSigned,
}

BackendAuthLevel _backendAuthLevelFromValue(String? value) {
  final normalized = (value ?? '').trim().toLowerCase();
  switch (normalized) {
    case 'bootstrap':
      return BackendAuthLevel.bootstrap;
    case 'account_linked':
    case 'accountlinked':
      return BackendAuthLevel.accountLinked;
    case 'wallet_signed':
    case 'walletsigned':
      return BackendAuthLevel.walletSigned;
    default:
      return BackendAuthLevel.unknown;
  }
}

class BackendSessionStateDto {
  const BackendSessionStateDto({
    required this.hasBackendSession,
    required this.authLevel,
    this.walletAddress,
    this.email,
  });

  final bool hasBackendSession;
  final BackendAuthLevel authLevel;
  final String? walletAddress;
  final String? email;
}

class BackendAuthSessionTransport {
  const BackendAuthSessionTransport(this._service);

  final BackendApiService _service;

  Future<BackendSessionStateDto> restoreStoredSession() async {
    final hasBackendSession = await _service.restoreExistingSession();
    return BackendSessionStateDto(
      hasBackendSession: hasBackendSession,
      authLevel: _service.getCurrentAuthLevel(),
      walletAddress: _service.getCurrentAuthWalletAddress(),
      email: _service.getCurrentAuthEmail(),
    );
  }

  Future<Map<String, dynamic>> registerWalletBootstrap({
    required String walletAddress,
    String? username,
  }) {
    return _service.registerWallet(
      walletAddress: walletAddress,
      username: username,
    );
  }
}

class BackendRecoveryTransport {
  const BackendRecoveryTransport(this._service);

  final BackendApiService _service;

  Future<EncryptedWalletBackupDefinition?> getEncryptedWalletBackup({
    String? walletAddress,
  }) {
    return _service.getEncryptedWalletBackup(walletAddress: walletAddress);
  }

  Future<EncryptedWalletBackupDefinition> putEncryptedWalletBackup(
    EncryptedWalletBackupDefinition definition,
  ) {
    return _service.putEncryptedWalletBackup(definition);
  }

  Future<void> deleteEncryptedWalletBackup({String? walletAddress}) {
    return _service.deleteEncryptedWalletBackup(walletAddress: walletAddress);
  }

  Future<Map<String, dynamic>> getPasskeyRegistrationOptions({
    required String walletAddress,
    String? nickname,
  }) {
    return _service.getWalletBackupPasskeyRegistrationOptions(
      walletAddress: walletAddress,
      nickname: nickname,
    );
  }

  Future<Map<String, dynamic>> verifyPasskeyRegistration({
    required String walletAddress,
    required Map<String, dynamic> responsePayload,
    String? nickname,
    String? encryptedWrappedRecoveryKey,
    String? encryptedWrappedRecoveryKeyNonce,
    String? prfSalt,
    String? wrappingAlgorithm,
    bool prfSupported = false,
  }) {
    return _service.verifyWalletBackupPasskeyRegistration(
      walletAddress: walletAddress,
      responsePayload: responsePayload,
      nickname: nickname,
      encryptedWrappedRecoveryKey: encryptedWrappedRecoveryKey,
      encryptedWrappedRecoveryKeyNonce: encryptedWrappedRecoveryKeyNonce,
      prfSalt: prfSalt,
      wrappingAlgorithm: wrappingAlgorithm,
      prfSupported: prfSupported,
    );
  }

  Future<Map<String, dynamic>> revokeWalletRecoveryPasskey({
    required String id,
    String? walletAddress,
  }) {
    return _service.revokeWalletRecoveryPasskey(
      id: id,
      walletAddress: walletAddress,
    );
  }

  Future<Map<String, dynamic>> getPasskeyRecoverOptions({
    required String walletAddress,
  }) {
    return _service.getWalletBackupPasskeyRecoverOptions(
      walletAddress: walletAddress,
    );
  }

  Future<Map<String, dynamic>> verifyPasskeyRecover({
    required String walletAddress,
    required Map<String, dynamic> responsePayload,
  }) {
    return _service.verifyWalletBackupPasskeyRecover(
      walletAddress: walletAddress,
      responsePayload: responsePayload,
    );
  }

  Future<void> emitBackupEvent({
    required String walletAddress,
    required String eventType,
  }) {
    return _service.emitWalletBackupEvent(
      walletAddress: walletAddress,
      eventType: eventType,
    );
  }
}

class BackendCollectiblesAttestationsTransport {
  const BackendCollectiblesAttestationsTransport(this._service);

  final BackendApiService _service;

  Future<List<UnifiedAttestation>> listMyAttestations({
    String? walletAddress,
  }) {
    return _service.getMyAttestations(
      walletAddress: walletAddress,
    );
  }
}

extension BackendApiDomainAccess on BackendApiService {
  BackendAuthSessionTransport get session => BackendAuthSessionTransport(this);

  BackendSignedActionTransport get signedActions =>
      BackendSignedActionTransport(this);

  BackendRecoveryTransport get recovery => BackendRecoveryTransport(this);

  BackendWalletSettlementTransport get walletSettlements =>
      BackendWalletSettlementTransport(this);

  BackendCollectiblesAttestationsTransport get attestations =>
      BackendCollectiblesAttestationsTransport(this);

  BackendAuthLevel getCurrentAuthLevel() {
    final claims = getCurrentAuthTokenClaims();
    if (claims == null) return BackendAuthLevel.unknown;
    final raw = (claims['authLevel'] ??
            claims['auth_level'] ??
            claims['walletAuthority'] ??
            claims['wallet_authority'] ??
            '')
        .toString();
    return _backendAuthLevelFromValue(raw);
  }
}
