part of 'backend_api_service.dart';

bool _backendApiShouldQueuePublicActionAfterFailure(
  BackendApiService service, {
  http.Response? response,
  Object? error,
}) {
  if (service._publicFallbackService.mode == AppRuntimeMode.ipfsFallback) {
    return true;
  }

  if (response != null) {
    return service._isTransientWriteStatusCode(response.statusCode);
  }

  final status =
      error == null ? null : service._tryParseRequestFailedStatus(error);
  if (status != null) {
    return service._isTransientWriteStatusCode(status);
  }

  return error != null;
}

Future<void> _backendApiQueuePublicAction(
  BackendApiService service, {
  required _BackendPublicActionOwnerSnapshot owner,
  required String actionType,
  required String entityType,
  required String entityId,
  Map<String, dynamic> payload = const <String, dynamic>{},
}) async {
  owner.throwIfSessionChanged(service);
  if (!owner.canQueueForSession) {
    throw StateError('The signed-in account does not own a queue signer.');
  }
  await service._publicActionOutboxService.enqueueSignedAction(
    PublicActionDraftPayload(
      actionType: actionType,
      entityType: entityType,
      entityId: entityId,
      payload: payload,
    ),
    expectedWalletAddress: owner.queueWalletAddress,
    allowSignerFallback: owner.token.isEmpty && owner.accountKey.isEmpty,
    ownerIsCurrent: () => owner.stillOwnsQueue(service),
  );
}

/// Identity captured before a queueable action's first asynchronous boundary.
/// JWT account ids survive same-account token refreshes; opaque tokens can only
/// be matched exactly. An initially empty owner can bind to one lazy
/// credential-store restore only in its captured epoch.
class _BackendPublicActionOwnerSnapshot {
  _BackendPublicActionOwnerSnapshot._({
    required this.sessionEpoch,
    required this.accountKey,
    required this.walletAddress,
    required this.token,
    required this.hadPendingAccountSwitch,
  });

  factory _BackendPublicActionOwnerSnapshot.capture(
    BackendApiService service,
  ) {
    return _BackendPublicActionOwnerSnapshot._(
      sessionEpoch: service.authSessionEpoch,
      accountKey: service.pendingAuthAccountKey,
      walletAddress: service.authWalletAddress.trim(),
      token: (service.getAuthToken() ?? '').trim(),
      hadPendingAccountSwitch: service.hasPendingAccountSwitch,
    );
  }

  final int sessionEpoch;
  final String accountKey;
  final String walletAddress;
  final String token;
  final bool hadPendingAccountSwitch;
  String? _coldRestoredToken;
  String? _coldRestoredAccountKey;

  bool get canQueueForSession =>
      !hadPendingAccountSwitch &&
      accountKey.isNotEmpty &&
      walletAddress.isNotEmpty;

  String? get queueWalletAddress =>
      accountKey.isNotEmpty ? walletAddress : null;

  bool stillOwnsSession(BackendApiService service) {
    if (hadPendingAccountSwitch || service.hasPendingAccountSwitch) {
      return false;
    }

    final currentToken = (service.getAuthToken() ?? '').trim();
    final currentAccountKey = service.pendingAuthAccountKey;
    if (accountKey.isNotEmpty) {
      return currentAccountKey == accountKey;
    }
    if (token.isNotEmpty) {
      return currentToken == token;
    }

    if (_coldRestoredToken != null) {
      if (currentToken.isEmpty) return false;
      final restoredAccountKey = _coldRestoredAccountKey ?? '';
      return restoredAccountKey.isNotEmpty
          ? currentAccountKey == restoredAccountKey
          : currentToken == _coldRestoredToken;
    }

    if (service.authSessionEpoch != sessionEpoch) return false;
    if (currentToken.isEmpty && currentAccountKey.isEmpty) return true;

    // The only token adoption allowed for an initially empty owner is the
    // lazy credential-store restore, which does not advance the auth epoch.
    // Bind to that restored identity once; later account changes cannot be
    // adopted.
    if (currentToken.isNotEmpty) {
      _coldRestoredToken = currentToken;
      _coldRestoredAccountKey = currentAccountKey;
      return true;
    }
    return false;
  }

  bool stillOwnsQueue(BackendApiService service) {
    if (!stillOwnsSession(service)) return false;
    if (accountKey.isEmpty) return true;
    final currentWalletAddress = service.authWalletAddress.trim();
    return walletAddress.isNotEmpty &&
        currentWalletAddress.isNotEmpty &&
        WalletUtils.equals(currentWalletAddress, walletAddress);
  }

  void throwIfSessionChanged(BackendApiService service) {
    if (!stillOwnsSession(service)) {
      throw StateError('Authentication session changed during public action.');
    }
  }
}

String _backendApiQueueUnavailableMessage(String entityType) {
  switch (entityType.trim().toLowerCase()) {
    case 'artwork':
      return 'Artwork actions are unavailable while the app is running on public snapshot fallback.';
    case 'post':
      return 'Post actions are unavailable while the app is running on public snapshot fallback.';
    case 'profile':
      return 'Follow actions are unavailable while the app is running on public snapshot fallback.';
    default:
      return 'This action is unavailable while the app is running on public snapshot fallback.';
  }
}

void _backendApiThrowIfIpfsFallbackUnavailable(
  BackendApiService service,
  String featureLabel,
) {
  if (service._publicFallbackService.mode != AppRuntimeMode.ipfsFallback) {
    return;
  }
  throw Exception(
    '$featureLabel is unavailable while the app is running on public snapshot fallback.',
  );
}

Map<String, dynamic>? _backendApiDecodeResponseMap(http.Response response) {
  if (response.body.isEmpty) {
    return null;
  }

  final decoded = jsonDecode(response.body);
  if (decoded is Map<String, dynamic>) {
    return decoded;
  }
  if (decoded is Map) {
    return Map<String, dynamic>.from(decoded);
  }
  return null;
}

int? _backendApiTryIntValue(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value);
  }
  return null;
}

bool? _backendApiTryBoolValue(dynamic value) {
  if (value is bool) {
    return value;
  }
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (const <String>['true', '1', 'yes', 'y', 'on'].contains(normalized)) {
      return true;
    }
    if (const <String>['false', '0', 'no', 'n', 'off'].contains(normalized)) {
      return false;
    }
  }
  if (value is num) {
    return value != 0;
  }
  return null;
}

int? _backendApiExtractIntFromResponse(
  http.Response response,
  List<String> keys,
) {
  final decoded = _backendApiDecodeResponseMap(response);
  if (decoded == null) {
    return null;
  }

  final candidates = <Map<String, dynamic>>[
    decoded,
    if (decoded['data'] is Map<String, dynamic>)
      decoded['data'] as Map<String, dynamic>,
    if (decoded['data'] is Map)
      Map<String, dynamic>.from(decoded['data'] as Map),
  ];

  for (final candidate in candidates) {
    for (final key in keys) {
      final value = _backendApiTryIntValue(candidate[key]);
      if (value != null) {
        return value;
      }
    }
  }

  return null;
}

Future<http.Response?> _backendApiSendQueueablePublicAction(
  BackendApiService service, {
  required String method,
  required String path,
  required String actionType,
  required String entityType,
  required String entityId,
  String? walletAddress,
  Map<String, dynamic> payload = const <String, dynamic>{},
  Object? body,
  Encoding? encoding,
  bool isIdempotent = false,
}) async {
  final owner = _BackendPublicActionOwnerSnapshot.capture(service);
  owner.throwIfSessionChanged(service);

  if (service._publicFallbackService.mode == AppRuntimeMode.ipfsFallback) {
    if (!service._publicActionOutboxService.canQueueSignedActions ||
        !owner.canQueueForSession) {
      throw Exception(_backendApiQueueUnavailableMessage(entityType));
    }
    await _backendApiQueuePublicAction(
      service,
      owner: owner,
      actionType: actionType,
      entityType: entityType,
      entityId: entityId,
      payload: payload,
    );
    return null;
  }

  try {
    await service._ensureAuthBeforeRequest(walletAddress: walletAddress);
  } catch (error) {
    if (kDebugMode) {
      AppConfig.debugPrint(
        'BackendApiService: auth prep for $entityType:$actionType failed: $error',
      );
    }
  }

  owner.throwIfSessionChanged(service);

  final requestAbort = Completer<void>();
  void abortIfOwnerChanged() {
    if (!owner.stillOwnsSession(service) && !requestAbort.isCompleted) {
      requestAbort.complete();
    }
  }

  AccountIdentity.addListener(abortIfOwnerChanged);
  http.Response? response;
  Object? error;
  try {
    response = await service._request(
      method,
      service._buildApiUri(AppConfig.baseApiUrl, path),
      includeAuth: true,
      headers: service._getHeaders(),
      body: body,
      encoding: encoding,
      isIdempotent: isIdempotent,
      abort: requestAbort,
      onDispatch: () => owner.throwIfSessionChanged(service),
    );
  } catch (caughtError) {
    error = caughtError;
  } finally {
    AccountIdentity.removeListener(abortIfOwnerChanged);
  }

  if (response != null && service._isSuccessStatus(response.statusCode)) {
    return response;
  }

  if (!owner.stillOwnsSession(service)) {
    if (error != null) throw error;
    throw BackendApiRequestException(
      statusCode: response?.statusCode ?? 0,
      path: path,
      body: response?.body ?? '',
    );
  }

  if (_backendApiShouldQueuePublicActionAfterFailure(
    service,
    response: response,
    error: error,
  )) {
    if (!service._publicActionOutboxService.canQueueSignedActions ||
        !owner.canQueueForSession) {
      if (error != null) {
        throw error;
      }
      throw BackendApiRequestException(
        statusCode: response?.statusCode ?? 0,
        path: path,
        body: response?.body ?? '',
      );
    }
    await _backendApiQueuePublicAction(
      service,
      owner: owner,
      actionType: actionType,
      entityType: entityType,
      entityId: entityId,
      payload: payload,
    );
    return response;
  }

  if (error != null) {
    throw error;
  }

  throw BackendApiRequestException(
    statusCode: response?.statusCode ?? 0,
    path: path,
    body: response?.body ?? '',
  );
}

class BackendSignedActionTransport {
  const BackendSignedActionTransport(this._service);

  final BackendApiService _service;

  bool hasWalletSignedSessionFor(String walletAddress) {
    final token = (_service.getAuthToken() ?? '').trim();
    final currentWallet = (_service.getCurrentAuthWalletAddress() ?? '').trim();
    if (token.isEmpty || !WalletUtils.equals(currentWallet, walletAddress)) {
      return false;
    }
    return _service.getCurrentAuthLevel() == BackendAuthLevel.walletSigned;
  }

  Future<WalletAuthChallengeDto> requestWalletChallenge(
    String walletAddress,
  ) {
    return _service.requestWalletAuthChallenge(walletAddress);
  }

  Future<AuthSessionPayload> ensureWalletSignedSession({
    required String walletAddress,
    required Future<String> Function(String message) signMessage,
    int? expectedEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) {
    return _service.ensureSessionForActiveSigner(
      walletAddress: walletAddress,
      signMessage: signMessage,
      expectedEpoch: expectedEpoch,
      allowUnauthenticatedSignIn: allowUnauthenticatedSignIn,
    );
  }

  Future<bool> issueDebugWalletToken(String walletAddress) {
    return _service.issueDebugTokenForWallet(walletAddress);
  }
}
