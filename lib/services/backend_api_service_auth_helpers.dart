part of 'backend_api_service.dart';

/// One operation, including its prompts, browser renewal and single retry.
/// Browser renewal may rotate a bearer within the same session.
class AuthAttempt {
  AuthAttempt({this.accountHeld})
      : account = BackendApiService().authAccountKey,
        _epoch = BackendApiService().authSessionEpoch;

  final String account;
  final bool Function()? accountHeld;
  int _epoch;
  String? _committedAccount;
  String? _wallet;
  void requireWallet(String address) => _wallet = address;
  bool _cancelled = false;
  bool _confirming = false;
  int? _issuedGeneration;
  Completer<bool>? _keepIssue;
  String? _proof;
  Object? _invocation;
  String? _requested;
  String? _sent;
  bool get _retrying => _invocation != null;
  static final _retry = Object();
  static AuthAttempt? get active => _active;

  bool get confirming => _confirming;
  bool get hasProof => current && _proof != null;

  void _sessionChanged() {
    if (!_ownsSession) cancel();
  }

  void discardProof() {
    BackendApiService().authSessionChanges.removeListener(_sessionChanged);
    _proof = null;
  }

  void _accept(String? token) {
    check();
    discardProof();
    final api = BackendApiService();
    if (account.isEmpty ||
        api._tokenAccountId(api._authToken) != account ||
        api._tokenAccountId(token) != account) {
      throw const DifferentAccountException();
    }
    _proof = token;
    api.authSessionChanges.addListener(_sessionChanged);
  }

  Future<T> confirm<T>(Future<T> Function() prompt) async {
    check();
    if (account.isEmpty || _confirming || _retrying) {
      throw const ConfirmationExpiredException();
    }
    discardProof();
    _confirming = true;
    try {
      return await run(prompt);
    } catch (_) {
      discardProof();
      rethrow;
    } finally {
      _confirming = false;
    }
  }

  /// Only this invocation can send the proof. A future that outlives it
  /// inherits the zone but finds no credential there.
  Future<T> retry<T>(Future<T> Function() action,
      {bool Function()? open}) async {
    if (!hasProof || _retrying || _confirming) {
      throw const ConfirmationExpiredException();
    }
    final invocation = _invocation = Object();
    try {
      return await run(() => runZoned(action, zoneValues: {_retry: invocation}),
          open: open);
    } finally {
      discardProof();
      _invocation = null;
      _sent = null;
    }
  }

  bool get _usingProof =>
      _retrying && identical(Zone.current[_retry], _invocation);

  String? _takeProof(String route) {
    if (!_usingProof || !hasProof) return null;
    const options = 'POST /api/auth/passkey/register/options';
    const verify = 'POST /api/auth/passkey/register/verify';
    final requested = _requested ?? route;
    if (_sent == options) {
      if (route != verify) return null;
    } else if (_sent != null ||
        (route != requested && !(route == options && requested == verify))) {
      return null;
    }
    _sent = route;
    final token = _proof;
    if (route != options) discardProof();
    return token;
  }

  bool _renewalUnavailable = false;
  bool get renewalUnavailable => _renewalUnavailable && current;

  Future<void> ensureLiveSession() async {
    check();
    final api = BackendApiService();
    final token = api._authToken ?? '';
    if (AuthGatingService.isAccessTokenValid(token)) return;
    if (!_browserSessionSameIdentity(api, token, token)) _expired();
    final live = await run(() => api.restoreExistingSession());
    check();
    if (!live && api.browserSessionRestoreUnavailable) {
      _renewalUnavailable = true;
      throw const ConfirmationExpiredException();
    }
    if (!live) _expired();
  }

  Never _expired() {
    requestSignIn();
    throw const ConfirmationExpiredException();
  }

  void requestSignIn() {
    check();
    cancel();
    final api = BackendApiService();
    // Only the session's own expiry can invoke the ordinary sign-in gate.
    announce(() {
      unawaited(api.clearAuth());
      api._askToSignInAgain('/session/confirmation');
    });
  }

  static final _scope = Object();
  static final _route = Object();
  static AuthAttempt? get _active => Zone.current[_scope] as AuthAttempt?;

  bool get _ownsSession =>
      _epoch >= BackendApiService()._sessionStartEpoch &&
      BackendApiService().pendingAuthAccountKey ==
          (_committedAccount ?? account);

  bool get sameSession => _ownsSession && (accountHeld?.call() ?? true);

  bool get current =>
      !_cancelled &&
      sameSession &&
      (!identical(_active, this) ||
          ((Zone.current[_route] as bool Function()?)?.call() ?? true));

  void check() {
    if (!current) throw const ConfirmationExpiredException();
    _epoch = BackendApiService().authSessionEpoch;
  }

  void cancel() {
    _cancelled = true;
    discardProof();
  }

  /// Tells the rest of the app about a session. What the listeners start (feeds,
  /// messages, timers) belongs to the session, not to the page that signed in,
  /// and must go on after that page has closed.
  static T announce<T>(T Function() tell) =>
      runZoned(tell, zoneValues: {_scope: null, _route: null, _retry: null});

  /// Carry ownership through existing asynchronous action and signer callbacks
  /// without changing their public signatures. A child route may leave first.
  /// How many sign-in steps are under way in this tab.
  static int _running = 0;

  Future<T> run<T>(Future<T> Function() step, {bool Function()? open}) async {
    check();
    _running++;
    try {
      return await runZoned(step, zoneValues: {
        _scope: this,
        if (open != null) _route: open,
      });
    } finally {
      _running--;
    }
  }
}

Future<int> _backendApiPersistTokenFromResponse(
  BackendApiService service,
  Map<String, dynamic> body, {
  required int expectedEpoch,
  AuthAttempt? attempt,
}) async {
  if (expectedEpoch != service.authSessionEpoch) {
    throw StateError('Authentication session ended');
  }
  final payload = _backendApiResponsePayload(body);
  final token = payload['token'] as String? ?? body['token'] as String?;
  final refresh = payload['refreshToken'] as String? ??
      payload['refresh_token'] as String? ??
      body['refreshToken'] as String? ??
      body['refresh_token'] as String?;
  if (token != null && token.isNotEmpty) {
    return service._commitAuthSession(token,
        refreshToken: refresh, expectedEpoch: expectedEpoch, attempt: attempt);
  }
  return service.authSessionEpoch;
}

Map<String, dynamic> _backendApiResponsePayload(Map<String, dynamic> body) {
  return body['data'] is Map<String, dynamic>
      ? body['data'] as Map<String, dynamic>
      : body;
}

Map<String, dynamic>? _backendApiMapOrNull(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }
  return null;
}

/// Preference keys that describe the signed-in account's email and security
/// status. They are account data: every sign-out removes them, and the next
/// sign-in repopulates them from the backend.
const List<String> secureAccountStatusPrefKeys = <String>[
  PreferenceKeys.secureAccountEmail,
  PreferenceKeys.secureAccountEmailVerifiedV1,
  PreferenceKeys.secureAccountStatusCacheV1,
  PreferenceKeys.secureAccountStatusCacheTsV1,
];

/// The account id the cached status belongs to, or empty.
String _backendApiSecureStatusOwner(SharedPreferences prefs) {
  try {
    final decoded = jsonDecode(
        prefs.getString(PreferenceKeys.secureAccountStatusCacheV1) ?? '');
    if (decoded is Map) return (decoded['accountId'] ?? '').toString();
  } catch (_) {
    // No cache, or one nobody can be named for.
  }
  return '';
}

/// Drops details kept for someone else than the account now signed in. With
/// [unowned], also details that name nobody.
Future<void> _backendApiDropForeignSecurityStatus(
  BackendApiService service, {
  bool unowned = false,
}) async {
  final account = service.authAccountKey;
  if (account.isEmpty) return;
  final prefs = await SharedPreferences.getInstance();
  final owner = _backendApiSecureStatusOwner(prefs);
  if (owner == account || (owner.isEmpty && !unowned)) return;
  if (service.authAccountKey != account) return;
  await Future.wait(secureAccountStatusPrefKeys.map(prefs.remove));
}

/// Whether a request captured under [sessionEpoch] belongs to a session that
/// has since ended. A null epoch means the caller did not capture one.
bool _backendApiSessionEpochStale(int? sessionEpoch) =>
    AuthAttempt._active?.current == false ||
    (sessionEpoch != null &&
        sessionEpoch != BackendApiService()._authSessionEpoch);

Future<void> _backendApiPersistSecureAccountStatus({
  required bool hasEmail,
  required bool hasPassword,
  required String? email,
  required bool emailVerified,
  required bool emailAuthEnabled,
  int? sessionEpoch,
}) async {
  final prefs = await SharedPreferences.getInstance();
  // Checked before every write: each await can yield to a sign-out, and a
  // response for a session that has ended must not write the previous
  // account's email or status back.
  if (_backendApiSessionEpochStale(sessionEpoch)) return;
  final normalizedEmail = (email ?? '').trim();
  if (!hasEmail || normalizedEmail.isEmpty) {
    await prefs.remove(PreferenceKeys.secureAccountEmail);
    if (_backendApiSessionEpochStale(sessionEpoch)) return;
    await prefs.setBool(
      PreferenceKeys.secureAccountEmailVerifiedV1,
      false,
    );
  } else {
    await prefs.setString(PreferenceKeys.secureAccountEmail, normalizedEmail);
    if (_backendApiSessionEpochStale(sessionEpoch)) return;
    await prefs.setBool(
      PreferenceKeys.secureAccountEmailVerifiedV1,
      emailVerified,
    );
  }

  if (_backendApiSessionEpochStale(sessionEpoch)) return;
  await prefs.setString(
    PreferenceKeys.secureAccountStatusCacheV1,
    jsonEncode(<String, dynamic>{
      'accountId': BackendApiService().authAccountKey,
      'hasEmail': hasEmail,
      'hasPassword': hasPassword,
      'email': hasEmail ? normalizedEmail : null,
      'emailVerified': emailVerified,
      'emailAuthEnabled': emailAuthEnabled,
    }),
  );
  if (_backendApiSessionEpochStale(sessionEpoch)) return;
  await prefs.setInt(
    PreferenceKeys.secureAccountStatusCacheTsV1,
    DateTime.now().millisecondsSinceEpoch,
  );
}

bool _statusMatchesAccount(Map<String, dynamic> status, String? account) =>
    const ['accountId', 'account_id', 'userId', 'user_id']
        .every((key) => status[key] == null || status[key] == account);

Map<String, dynamic> _backendApiNormalizeSecurityStatusMap(
  Map<String, dynamic> data,
) {
  final email = (data['email'] ?? '').toString().trim();
  final hasEmail = data['hasEmail'] == true || email.isNotEmpty;
  return <String, dynamic>{
    'hasEmail': hasEmail,
    'hasPassword': data['hasPassword'] == true,
    'email': hasEmail ? email : null,
    'emailVerified': data['emailVerified'] == true,
    'emailAuthEnabled': data['emailAuthEnabled'] != false,
  };
}

Future<Map<String, dynamic>> _backendApiGetCachedSecureAccountStatus(
  BackendApiService service,
) async {
  final prefs = await SharedPreferences.getInstance();
  final account = service.authAccountKey;
  try {
    final decoded = jsonDecode(
        prefs.getString(PreferenceKeys.secureAccountStatusCacheV1) ?? '');
    if (account.isNotEmpty &&
        decoded is Map<String, dynamic> &&
        decoded['accountId'] == account &&
        _statusMatchesAccount(decoded, account) &&
        (decoded['hasEmail'] == true || decoded['email'] == null) &&
        (decoded['email'] == null || decoded['email'] is String)) {
      return service._normalizeSecurityStatusMap(decoded);
    }
  } catch (_) {
    // Missing or damaged account record.
  }
  return <String, dynamic>{};
}

Future<void> _backendApiSyncSecureAccountStatusFromResponse(
  BackendApiService service,
  Map<String, dynamic> body, {
  required bool fetchIfMissing,
  int? sessionEpoch,
}) async {
  try {
    if (!AppConfig.isFeatureEnabled('emailAuth')) return;

    final payload = service._responsePayload(body);
    await _backendApiDropForeignSecurityStatus(service);
    // A registration still to be verified signs nobody in: its details are
    // not those of this account, nor of whoever signs in next.
    if (service.isResponseForAnotherAccount(body) ||
        (payload['requiresEmailVerification'] == true &&
            !service.hasAuthSession)) {
      return;
    }
    final securityStatus = service._mapOrNull(payload['securityStatus']) ??
        service._mapOrNull(body['securityStatus']);
    if (securityStatus != null) {
      if (!_statusMatchesAccount(securityStatus, service.authAccountKey)) {
        return;
      }
      final normalized = service._normalizeSecurityStatusMap(securityStatus);
      await service._persistSecureAccountStatus(
        hasEmail: normalized['hasEmail'] == true,
        hasPassword: normalized['hasPassword'] == true,
        email: normalized['email']?.toString(),
        emailVerified: normalized['emailVerified'] == true,
        emailAuthEnabled: normalized['emailAuthEnabled'] != false,
        sessionEpoch: sessionEpoch,
      );
      return;
    }

    final user =
        service._mapOrNull(payload['user']) ?? service._mapOrNull(body['user']);
    if (user != null) {
      final email = (user['email'] ?? '').toString().trim();
      final hasEmail = email.isNotEmpty;
      final hasVerificationFlag = user.containsKey('emailVerified') ||
          user.containsKey('email_verified');
      if (hasEmail || hasVerificationFlag) {
        await service._persistSecureAccountStatus(
          hasEmail: hasEmail,
          hasPassword: false,
          email: hasEmail ? email : null,
          emailVerified:
              user['emailVerified'] == true || user['email_verified'] == true,
          emailAuthEnabled: true,
          sessionEpoch: sessionEpoch,
        );
        return;
      }
    }

    if (fetchIfMissing &&
        !_backendApiSessionEpochStale(sessionEpoch) &&
        (service._authToken ?? '').trim().isNotEmpty) {
      await service.syncSecureAccountStatusToPrefs();
    }
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.syncSecureAccountStatusFromResponse failed (${e.runtimeType})',
    );
  }
}
