part of 'backend_api_service.dart';

Map<String, dynamic> _authMap(http.Response response) {
  try {
    final decoded = _backendApiDecodeResponseMap(response);
    if (decoded != null) return decoded;
  } on FormatException {
    // A decoder exception includes the original input.
  }
  throw const FormatException('Invalid authentication response');
}

/// The cookie transition and the credential write have the same owner.
/// Only a fresh email login can issue a browser session.
Future<Map<String, dynamic>> _finishSignIn(
  BackendApiService service,
  AuthAttempt attempt,
  Map<String, dynamic> data,
  AuthSignInMethod method, {
  bool continuesSession = false,
  bool registration = false,
  String? signedInAs,
}) async {
  attempt.check();
  final epoch = attempt._epoch;
  if (data['success'] == false ||
      (!registration &&
          !attempt._confirming &&
          !continuesSession &&
          _browserSessionTokenOf(data) == null)) {
    throw const FormatException('Invalid sign-in response');
  }
  final wallet = attempt._wallet;
  if (wallet != null) {
    final token = _browserSessionTokenOf(data);
    final claims = service._tryDecodeJwtPayload(token ?? '');
    final authority = claims?['authLevel'] ??
        claims?['auth_level'] ??
        claims?['walletAuthority'] ??
        claims?['wallet_authority'];
    if (!WalletUtils.equals(
            service._tryExtractWalletFromToken(token), wallet) ||
        (authority != null &&
            _backendAuthLevelFromValue(authority.toString()) !=
                BackendAuthLevel.walletSigned)) {
      throw const DifferentAccountException();
    }
  }
  // A signature that renews a session never brings another account's.
  if (signedInAs != null &&
      !service._sameAuthenticatedAccount(
          signedInAs, _browserSessionTokenOf(data))) {
    throw const DifferentAccountException();
  }
  if (attempt._confirming) {
    attempt._accept(_browserSessionTokenOf(data));
    return const {'success': true};
  }
  if (continuesSession) {
    return _finishAccountAction(service, attempt, data);
  }
  try {
    if (method == AuthSignInMethod.email && !registration) {
      data = await _browserSessionIssueAfterEmailLogin(service, data, attempt);
    } else if (!_browserSessionServes(service, _browserSessionTokenOf(data))) {
      await _browserSessionEndForSignIn(service, data, attempt);
    }
    attempt.check();
    final committed = await service._persistTokenFromResponse(data,
        expectedEpoch: epoch, attempt: attempt);
    if (_browserSessionTokenOf(data) != null) {
      _rememberSignIn(service, data, method, committed,
          switched: attempt.account != service.authAccountKey);
    }
    return data;
  } finally {
    // Successful adoption already released the cookie. A failed or abandoned
    // issue must revoke before the next tab gets the lock, even if superseded.
    final keep = attempt._keepIssue;
    if (keep != null) {
      final generation = attempt._issuedGeneration;
      attempt._keepIssue = null;
      attempt._issuedGeneration = null;
      if (generation == service._browserLogoutIntentSeq) {
        service._browserRestoreBlocked = true;
        service._browserLogoutUnconfirmed = true;
        unawaited(_writeLogoutIntent(service)
            .whenComplete(() => keep.complete(false)));
      } else {
        keep.complete(false);
      }
    }
  }
}

void _rememberSignIn(BackendApiService service, Map<String, dynamic> data,
    AuthSignInMethod method, int epoch,
    {bool switched = false}) {
  if (epoch != service.authSessionEpoch) return;
  AuthAttempt.announce(() {
    unawaited(service.setLastSignInMethod(method, sessionEpoch: epoch));
    unawaited(() async {
      try {
        if (switched) {
          await _backendApiDropForeignSecurityStatus(service, unowned: true);
        }
        if (method != AuthSignInMethod.passkey &&
            epoch == service.authSessionEpoch) {
          await service.syncSecureAccountStatusFromResponse(data,
              sessionEpoch: epoch, fetchIfMissing: false);
        }
      } catch (_) {
        // A hint only.
      }
    }());
  });
}

/// A replacement minted from a plain proof has no browser family, so a tab
/// with one renews that instead and hands its callers the live credential. A
/// tab or device without one takes the replacement: it names the new wallet.
Future<Map<String, dynamic>> _finishAccountAction(
  BackendApiService service,
  AuthAttempt attempt,
  Map<String, dynamic> data,
) async {
  attempt.check();
  final token = _browserSessionTokenOf(data) ?? data['token'];
  if (token != null) {
    if (token is! String ||
        attempt.account.isEmpty ||
        service._tokenAccountId(token) != attempt.account) {
      throw const DifferentAccountException();
    }
    if (service._browserSessionIsWeb() && _browserSessionIsBound(service)) {
      final restored = await _browserSessionRestoreIfDue(service,
          expectedBrowserSessionToken: service._authToken);
      if (!restored) throw const ConfirmationExpiredException();
      attempt.check();
      if (data.containsKey('token')) data['token'] = service._authToken;
      _backendApiResponsePayload(data)['token'] = service._authToken;
      data.remove('refreshToken');
      data.remove('refresh_token');
      _backendApiResponsePayload(data)
        ..remove('refreshToken')
        ..remove('refresh_token');
    } else {
      await service._persistTokenFromResponse(data,
          expectedEpoch: attempt._epoch, attempt: attempt);
    }
  }
  attempt.check();
  unawaited(service.syncSecureAccountStatusFromResponse(data,
      sessionEpoch: attempt._epoch, fetchIfMissing: false));
  return data;
}

/// The body of every sign-in: what it says, and the device it comes from.
Future<String> _backendApiSignInBody(Map<String, dynamic> body) async {
  final device = await DeviceIdentityService.instance.current();
  return jsonEncode(<String, dynamic>{
    ...body,
    if (device != null) 'device': device.toJson(),
  });
}

Future<Map<String, dynamic>> _backendApiRegisterWallet(
  BackendApiService service, {
  required String walletAddress,
  String? username,
}) async {
  final attempt = service._signInAttempt()..check();
  if (attempt._confirming) {
    await attempt.ensureLiveSession();
  }
  try {
    if (!attempt._confirming) service.setPreferredWalletAddress(walletAddress);
    final body = {
      'walletAddress': walletAddress,
      if (username != null) 'username': username,
    };
    const path = '/api/auth/register';
    final response = await service._sendAuthRequest(
      attempt: attempt,
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      // A profile bootstrap, not a sign-in: its token is not kept, so it names
      // no device.
      body: jsonEncode(body),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = _authMap(response);
      if (attempt._confirming) {
        attempt._accept(_browserSessionTokenOf(data));
        return const {'success': true};
      }
      return data;
    }
    throw BackendApiRequestException(
        statusCode: response.statusCode, path: path, body: response.body);
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.registerWallet failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiLoginWithWallet(
  BackendApiService service, {
  required String walletAddress,
  required String signature,
  required String message,
  int? expectedEpoch,
  String? signedInAs,
}) async {
  final attempt = service._signInAttempt()..check();
  if (attempt._confirming) {
    final before = service._authSessionEpoch;
    await attempt.ensureLiveSession();
    // The renewal is this session going on, not another one.
    if (expectedEpoch == before) expectedEpoch = service._authSessionEpoch;
  }
  if (expectedEpoch != null && expectedEpoch != attempt._epoch) {
    throw StateError('Authentication session changed');
  }
  try {
    const path = '/api/auth/login';
    final response = await service._sendAuthRequest(
      attempt: attempt,
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      body: await _backendApiSignInBody({
        'walletAddress': walletAddress,
        'signature': signature,
        'message': message,
      }),
    );

    if (response.statusCode == 200) {
      final data = _authMap(response);
      return await _finishSignIn(
        service,
        attempt,
        data,
        AuthSignInMethod.wallet,
        signedInAs: signedInAs,
      );
    }
    throw BackendApiRequestException(
        statusCode: response.statusCode, path: path, body: response.body);
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.loginWithWallet failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiRegisterWithEmail(
  BackendApiService service, {
  required String email,
  required String password,
  String? username,
  String? displayName,
  String? walletAddress,
  Map<String, String>? termsAccepted,
  bool includeAuth = false,
}) async {
  final attempt = service._signInAttempt()..check();
  if (attempt._confirming) {
    await attempt.ensureLiveSession();
  }
  try {
    const path = '/api/auth/register/email';
    final uri = service._buildApiUri(service.baseUrl, path);
    final key = service._rateLimitKey('POST', uri);
    // The page says how long to wait, so the wait travels with the refusal.
    BackendApiRequestException limited() => _limitedRequest(service, key, path);
    if (service._isRateLimited(key)) throw limited();
    const profileDisplayNameMaxLength = 100;
    final normalizedDisplayName =
        displayName?.replaceAll(RegExp(r'\s+'), ' ').trim();
    final sanitizedDisplayName = (normalizedDisplayName == null ||
            normalizedDisplayName.isEmpty)
        ? null
        : (normalizedDisplayName.length > profileDisplayNameMaxLength
            ? normalizedDisplayName.substring(0, profileDisplayNameMaxLength)
            : normalizedDisplayName);
    final body = {
      'email': email,
      'password': password,
      if (username != null && username.isNotEmpty) 'username': username,
      if (sanitizedDisplayName != null) 'displayName': sanitizedDisplayName,
      if (walletAddress != null && walletAddress.isNotEmpty)
        'walletAddress': walletAddress,
      if (termsAccepted != null) 'termsAccepted': termsAccepted,
    };
    final response = await service._sendAuthRequest(
      attempt: attempt,
      'POST',
      path,
      includeAuth: includeAuth,
      headers: service._getHeaders(includeAuth: includeAuth),
      body: await _backendApiSignInBody(body),
    );
    // The limiter answers in plain text: read the status before the body.
    if (response.statusCode == 429) {
      service._markRateLimited(key, response, defaultWindowMs: 900000);
      throw limited();
    }
    final data = _authMap(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return await _finishSignIn(service, attempt, data, AuthSignInMethod.email,
          registration: true, continuesSession: includeAuth);
    }
    if (response.statusCode == 404) {
      throw Exception(
        'Email registration endpoint not available on the backend (received 404). Ensure the server is updated and ENABLE_EMAIL_AUTH=true.',
      );
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.registerWithEmail failed (${e.runtimeType})');
    rethrow;
  }
}

BackendApiRequestException _limitedRequest(
  BackendApiService service,
  String key,
  String path,
) =>
    BackendApiRequestException(
      statusCode: 429,
      path: path,
      retryAfter: service._rateLimitResets[key]?.difference(DateTime.now()),
    );

Future<Map<String, dynamic>> _backendApiLoginWithEmail(
  BackendApiService service, {
  required String email,
  required String password,
}) async {
  final attempt = service._signInAttempt()..check();
  if (attempt._confirming) {
    await attempt.ensureLiveSession();
  }
  try {
    const path = '/api/auth/login/email';
    final uri = service._buildApiUri(service.baseUrl, path);
    final key = service._rateLimitKey('POST', uri);
    // The page says how long to wait, so the wait travels with the refusal.
    BackendApiRequestException limited() => _limitedRequest(service, key, path);
    if (service._isRateLimited(key)) throw limited();
    final response = await service._sendAuthRequest(
      attempt: attempt,
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      body: await _backendApiSignInBody({'email': email, 'password': password}),
    );
    // The limiter answers in plain text: read the status before the body.
    if (response.statusCode == 429) {
      service._markRateLimited(key, response, defaultWindowMs: 900000);
      throw limited();
    }
    final data = _authMap(response);
    if (response.statusCode == 200) {
      return await _finishSignIn(
          service, attempt, data, AuthSignInMethod.email);
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.loginWithEmail failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetPasskeyLoginOptions(
  BackendApiService service, {
  String? email,
}) async {
  try {
    const path = '/api/auth/passkey/login/options';
    final response = await service._sendAuthRequest(
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(),
      body: jsonEncode(<String, dynamic>{
        if ((email ?? '').trim().isNotEmpty) 'email': email!.trim(),
      }),
    );
    if (response.statusCode == 429) {
      throw BackendApiRequestException(
        statusCode: 429,
        path: path,
        retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
      );
    }
    final data = _authMap(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return data['data'] is Map<String, dynamic>
          ? data['data'] as Map<String, dynamic>
          : data;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getPasskeyLoginOptions failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiVerifyPasskeyLogin(
  BackendApiService service, {
  required Map<String, dynamic> responsePayload,
}) async {
  final attempt = service._signInAttempt()..check();
  if (attempt._confirming) {
    await attempt.ensureLiveSession();
  }
  try {
    const path = '/api/auth/passkey/login/verify';
    final response = await service._sendAuthRequest(
      attempt: attempt,
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(),
      body: await _backendApiSignInBody(<String, dynamic>{
        'response': responsePayload,
      }),
    );
    if (response.statusCode == 429) {
      throw BackendApiRequestException(
        statusCode: 429,
        path: path,
        retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
      );
    }
    final data = _authMap(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return await _finishSignIn(
          service, attempt, data, AuthSignInMethod.passkey);
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.verifyPasskeyLogin failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetAccountPasskeyRegisterOptions(
  BackendApiService service, {
  String? deviceLabel,
  String? purpose,
}) async {
  try {
    final uri =
        Uri.parse('${service.baseUrl}/api/auth/passkey/register/options');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        if ((deviceLabel ?? '').trim().isNotEmpty)
          'deviceLabel': deviceLabel!.trim(),
        if ((purpose ?? '').trim().isNotEmpty) 'purpose': purpose!.trim(),
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getAccountPasskeyRegisterOptions failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiVerifyAccountPasskeyRegister(
  BackendApiService service, {
  required Map<String, dynamic> responsePayload,
  String? deviceLabel,
  String? purpose,
  bool prfSupported = false,
}) async {
  try {
    final uri =
        Uri.parse('${service.baseUrl}/api/auth/passkey/register/verify');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'response': responsePayload,
        if ((deviceLabel ?? '').trim().isNotEmpty)
          'deviceLabel': deviceLabel!.trim(),
        if ((purpose ?? '').trim().isNotEmpty) 'purpose': purpose!.trim(),
        'prfSupported': prfSupported,
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.verifyAccountPasskeyRegister failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetAccountPasskeyStatus(
  BackendApiService service,
) async {
  try {
    final uri = Uri.parse('${service.baseUrl}/api/auth/passkey/credentials');
    final response = await service._get(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
    );
    if (response.statusCode == 200) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getAccountPasskeyStatus failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiRevokeAccountPasskey(
  BackendApiService service, {
  required String passkeyId,
}) async {
  try {
    final uri = Uri.parse(
        '${service.baseUrl}/api/auth/passkey/${Uri.encodeComponent(passkeyId.trim())}');
    final response = await service._delete(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
    );
    if (response.statusCode == 200) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.revokeAccountPasskey failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiResendEmailVerificationRequest(
  BackendApiService service, {
  required String email,
  required bool includeAuth,
}) async {
  final sessionEpoch = service._authSessionEpoch;
  try {
    const path = '/api/auth/resend-verification';
    final uri = service._buildApiUri(service.baseUrl, path);
    final key = service._rateLimitKey('POST', uri);
    if (service._isRateLimited(key)) {
      throw _limitedRequest(service, key, path);
    }
    if (includeAuth) {
      await service.loadAuthToken();
      if ((service._authToken ?? '').trim().isEmpty) {
        throw Exception('Authentication required');
      }
    }
    final normalizedEmail = email.trim();
    final response = await service._sendAuthRequest(
      'POST',
      path,
      includeAuth: includeAuth,
      headers: service._getHeaders(includeAuth: includeAuth),
      body: normalizedEmail.isEmpty
          ? jsonEncode(<String, dynamic>{})
          : jsonEncode(<String, dynamic>{'email': normalizedEmail}),
    );
    if (response.statusCode == 200) {
      final data = _authMap(response);
      await service.syncSecureAccountStatusFromResponse(
        data,
        sessionEpoch: sessionEpoch,
        fetchIfMissing: false,
      );
      return data;
    }
    if (response.statusCode == 429) {
      service._markRateLimited(key, response, defaultWindowMs: 900000);
      throw _limitedRequest(service, key, path);
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.resendEmailVerification failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetEmailVerificationStatus(
  BackendApiService service, {
  required String email,
}) async {
  try {
    const path = '/api/auth/email-status';
    final response = await service._sendAuthRequest(
      'GET',
      path,
      queryParameters: {'email': email.trim()},
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
    );
    if (response.statusCode == 200) {
      final raw = _authMap(response);
      final data = raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
      return {'verified': data['verified'] == true};
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getEmailVerificationStatus failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetAccountSecurityStatus(
  BackendApiService service,
) async {
  try {
    final account = service._tokenAccountId(service._authToken);
    final session = service._sessionStartEpoch;
    const path = '/api/auth/account-security-status';
    final response = await service._sendAuthRequest(
      'GET',
      path,
      includeAuth: true,
      headers: service._getHeaders(),
    );
    if (response.statusCode == 200) {
      final raw = _authMap(response);
      final data = raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
      if (raw['success'] == false ||
          service.isResponseForAnotherAccount(raw) ||
          !_statusMatchesAccount(data, account) ||
          data['hasEmail'] is! bool ||
          (data['hasEmail'] == true &&
              (data['email'] is! String ||
                  (data['email'] as String).trim().isEmpty))) {
        return <String, dynamic>{};
      }
      final status = service._normalizeSecurityStatusMap(data);
      if (account != null &&
          session == service._sessionStartEpoch &&
          account == service.pendingAuthAccountKey) {
        service._liveSecurityEmail =
            (account: account, email: service._confirmationEmail(status));
      }
      return status;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getAccountSecurityStatus failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<void> _backendApiSyncSecureAccountStatusToPrefs(
  BackendApiService service,
) async {
  var sessionEpoch = service._authSessionEpoch;
  try {
    if (!AppConfig.isFeatureEnabled('emailAuth')) return;
    final status = await service.getAccountSecurityStatus();
    if (status.isEmpty) return;

    await service._persistSecureAccountStatus(
      hasEmail: status['hasEmail'] == true,
      hasPassword: status['hasPassword'] == true,
      email: status['email']?.toString(),
      emailVerified: status['emailVerified'] == true,
      emailAuthEnabled: status['emailAuthEnabled'] != false,
      sessionEpoch: sessionEpoch,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.syncSecureAccountStatusToPrefs failed (${e.runtimeType})',
    );
  }
}

Future<Map<String, dynamic>> _backendApiAddPasswordToCurrentAccount(
  BackendApiService service, {
  required String password,
}) async {
  var sessionEpoch = service._authSessionEpoch;
  try {
    const path = '/api/auth/account-security/password';
    final response = await service._sendAuthRequest(
      'POST',
      path,
      includeAuth: true,
      headers: service._getHeaders(),
      body: jsonEncode(<String, dynamic>{'password': password}),
    );
    if (response.statusCode == 429) {
      throw BackendApiRequestException(
        statusCode: 429,
        path: path,
        retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
      );
    }
    final data = _authMap(response);
    if (response.statusCode == 200) {
      await service.syncSecureAccountStatusFromResponse(data,
          sessionEpoch: sessionEpoch);
      return data;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.addPasswordToCurrentAccount failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiVerifyEmail(
  BackendApiService service, {
  required String token,
}) async {
  try {
    final attempt = AuthAttempt();
    const path = '/api/auth/verify-email';
    final uri = service._buildApiUri(service.baseUrl, path);
    final key = service._rateLimitKey('POST', uri);
    if (service._isRateLimited(key)) {
      throw Exception(service._rateLimitMessage(key));
    }
    final response = await service._sendAuthRequest(
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      attempt: attempt,
      body: await _backendApiSignInBody({'token': token}),
    );
    if (response.statusCode == 200) {
      return _authMap(response);
    }
    if (response.statusCode == 429) {
      service._markRateLimited(key, response, defaultWindowMs: 900000);
      throw Exception(service._rateLimitMessage(key));
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.verifyEmail failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiForgotPassword(
  BackendApiService service, {
  required String email,
}) async {
  try {
    const path = '/api/auth/forgot-password';
    final uri = service._buildApiUri(service.baseUrl, path);
    final key = service._rateLimitKey('POST', uri);
    // The page says how long to wait, so the wait travels with the refusal.
    BackendApiRequestException limited() => _limitedRequest(service, key, path);
    if (service._isRateLimited(key)) throw limited();
    final response = await service._sendAuthRequest(
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      body: jsonEncode({'email': email}),
    );
    if (response.statusCode == 200) {
      return _authMap(response);
    }
    if (response.statusCode == 429) {
      service._markRateLimited(key, response, defaultWindowMs: 900000);
      throw limited();
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.forgotPassword failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiResetPassword(
  BackendApiService service, {
  required String token,
  required String newPassword,
}) async {
  try {
    const path = '/api/auth/reset-password';
    final uri = service._buildApiUri(service.baseUrl, path);
    final key = service._rateLimitKey('POST', uri);
    // The page says how long to wait, so the wait travels with the refusal.
    BackendApiRequestException limited() => _limitedRequest(service, key, path);
    if (service._isRateLimited(key)) throw limited();
    final response = await service._sendAuthRequest(
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      body: jsonEncode({'token': token, 'newPassword': newPassword}),
    );
    if (response.statusCode == 200) {
      return _authMap(response);
    }
    if (response.statusCode == 429) {
      service._markRateLimited(key, response, defaultWindowMs: 900000);
      throw limited();
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.resetPassword failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiLoginWithGoogle(
  BackendApiService service, {
  String? idToken,
  String? code,
  String? email,
  String? username,
  String? walletAddress,
  String? displayName,
  String origin = 'signin',
}) async {
  final attempt = service._signInAttempt()..check();
  if (attempt._confirming) {
    await attempt.ensureLiveSession();
  }
  try {
    final normalizedIdToken = (idToken ?? '').trim();
    final normalizedCode = (code ?? '').trim();
    final hasIdToken = normalizedIdToken.isNotEmpty;
    final hasServerAuthCode = normalizedCode.isNotEmpty;

    if (!hasIdToken && !hasServerAuthCode) {
      throw Exception('Google sign-in did not return credentials');
    }

    final isCodeFlow = !hasIdToken && hasServerAuthCode;
    final endpoint =
        isCodeFlow ? '/api/auth/login/google/code' : '/api/auth/login/google';
    AppConfig.debugPrint(
      'BackendApiService.loginWithGoogle selecting endpoint=$endpoint '
      'hasIdToken=$hasIdToken hasServerAuthCode=$hasServerAuthCode',
    );
    final uri = service._buildApiUri(service.baseUrl, endpoint);
    final key = service._rateLimitKey('POST', uri);

    if (service._isRateLimited(key)) {
      throw Exception(service._rateLimitMessage(key));
    }

    final body = {
      if (isCodeFlow) 'code': normalizedCode,
      if (!isCodeFlow) 'idToken': normalizedIdToken,
      'origin': origin,
      if (email != null && email.isNotEmpty) 'email': email,
      if (username != null && username.isNotEmpty) 'username': username,
      if (walletAddress != null && walletAddress.isNotEmpty)
        'walletAddress': walletAddress,
      if (displayName != null && displayName.isNotEmpty)
        'displayName': displayName,
    };

    final response = await service._sendAuthRequest(
      attempt: attempt,
      'POST',
      endpoint,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      body: await _backendApiSignInBody(body),
    );
    // The limiter answers in plain text: read the status before the body.
    if (response.statusCode == 429) {
      service._markRateLimited(key, response, defaultWindowMs: 900000);
      try {
        final prefs = await SharedPreferences.getInstance();
        attempt.check();
        final resetAt = service._rateLimitResets[key];
        if (resetAt != null) {
          await prefs.setInt(
            'rate_limit_auth_google_until',
            resetAt.millisecondsSinceEpoch,
          );
        }
      } catch (_) {}
      throw Exception(service._rateLimitMessage(key));
    }
    final data = _authMap(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return await _finishSignIn(
          service, attempt, data, AuthSignInMethod.google);
    }
    if (response.statusCode == 404) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.loginWithGoogle failed (${e.runtimeType})');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiBindAuthenticatedWallet(
  BackendApiService service,
  String walletAddress, {
  String? signature,
  required Duration timeout,
  void Function(String account)? onAccepted,
  void Function(bool open)? onWire,
}) async {
  try {
    // A bind from a session-bound bearer continues that browser session; any
    // other bind is a new bearer for a stateless login, so the cookie ends.
    final attempt = AuthAttempt._active ?? AuthAttempt();
    const path = '/api/auth/bind-wallet';
    // Only the dispatched account and wallet own this decision. The live
    // session may already have changed when the server finally answers.
    final account = service._tokenAccountId(service._authToken);
    void recordDecision(http.Response? response) {
      onWire?.call(false);
      if (response == null ||
          onAccepted == null ||
          attempt.account.isEmpty ||
          (response.statusCode != 200 && response.statusCode != 201)) {
        return;
      }
      final data = _authMap(response);
      final replacement = _browserSessionTokenOf(data);
      final payload = _backendApiResponsePayload(data);
      final user = payload['user'] is Map ? payload['user'] as Map : payload;
      final id = user['userId'] ?? user['user_id'] ?? user['id'];
      final wallet = user['walletAddress'] ?? user['wallet_address'];
      final tokenWallet = service._tryExtractWalletFromToken(replacement);
      if (data['success'] == false ||
          account != attempt.account ||
          (id != null && id.toString().trim() != account) ||
          (wallet != null &&
              !WalletUtils.equals(wallet.toString(), walletAddress)) ||
          (tokenWallet != null &&
              tokenWallet.isNotEmpty &&
              !WalletUtils.equals(tokenWallet, walletAddress)) ||
          (replacement != null &&
              service._tokenAccountId(replacement) != account) ||
          (replacement == null && data['success'] != true)) {
        throw const DifferentAccountException();
      }
      onAccepted(attempt.account);
    }

    final normalizedSignature = (signature ?? '').trim();
    final response = await attempt.run(() => service._sendAuthRequest(
          'POST',
          path,
          // Bound the wire answer, never abandon a future that can still commit.
          timeout: timeout,
          onBindResponse: recordDecision,
          onDispatch: () => onWire?.call(true),
          includeAuth: true,
          headers: service._getHeaders(includeAuth: true),
          body: jsonEncode(<String, dynamic>{
            'walletAddress': walletAddress,
            if (normalizedSignature.isNotEmpty)
              'signature': normalizedSignature,
          }),
        ));
    final data = _authMap(response);
    if (response.statusCode == 200 || response.statusCode == 201) {
      attempt.check();
      final continuesSession = _browserSessionIsBound(service);
      final replacement = _browserSessionTokenOf(data);
      if (data['success'] == false) {
        throw const FormatException('Invalid wallet link response');
      }
      // Older bind responses can carry a plain account token. Only a
      // credential from the current browser family may replace its bearer.
      final held = service._authToken ?? '';
      final losesFamily = continuesSession &&
          replacement != null &&
          _browserSessionSameIdentity(service, held, held) &&
          !_browserSessionSameIdentity(service, held, replacement);
      if (losesFamily ||
          (attempt._usingProof && attempt._sent == 'POST $path')) {
        return await _finishAccountAction(service, attempt, data);
      }
      if (!continuesSession) {
        await _browserSessionEndForSignIn(service, data, attempt);
      }
      attempt.check();
      final sessionEpoch = await service._persistTokenFromResponse(data,
          expectedEpoch: attempt._epoch, attempt: attempt);
      attempt.check();
      if (continuesSession && replacement != null) {
        service._browserBoundToken = replacement;
      }
      unawaited(service.syncSecureAccountStatusFromResponse(data,
          sessionEpoch: sessionEpoch));
      return data;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.bindAuthenticatedWallet failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<EncryptedWalletBackupDefinition?> _backendApiGetEncryptedWalletBackup(
  BackendApiService service, {
  String? walletAddress,
}) async {
  try {
    final normalizedWallet = (walletAddress ?? '').trim();
    final uri = Uri.parse('${service.baseUrl}/api/wallet-backup').replace(
      queryParameters: normalizedWallet.isEmpty
          ? null
          : <String, String>{'walletAddress': normalizedWallet},
    );
    final response = await service._get(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
    );
    if (response.statusCode == 200) {
      final raw = _authMap(response);
      final data = raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
      return EncryptedWalletBackupDefinition.fromJson(data);
    }
    if (response.statusCode == 404) {
      return null;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getEncryptedWalletBackup failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<EncryptedWalletBackupDefinition> _backendApiPutEncryptedWalletBackup(
  BackendApiService service,
  EncryptedWalletBackupDefinition definition,
) async {
  try {
    final uri = Uri.parse('${service.baseUrl}/api/wallet-backup');
    final response = await service._put(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(definition.toApiPayload()),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      final data = raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
      return EncryptedWalletBackupDefinition.fromJson(data);
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.putEncryptedWalletBackup failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<void> _backendApiDeleteEncryptedWalletBackup(
  BackendApiService service, {
  String? walletAddress,
}) async {
  try {
    final normalizedWallet = (walletAddress ?? '').trim();
    final uri = Uri.parse('${service.baseUrl}/api/wallet-backup').replace(
      queryParameters: normalizedWallet.isEmpty
          ? null
          : <String, String>{'walletAddress': normalizedWallet},
    );
    final response = await service._delete(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      return;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.deleteEncryptedWalletBackup failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>>
    _backendApiGetWalletBackupPasskeyRegistrationOptions(
  BackendApiService service, {
  required String walletAddress,
  String? nickname,
}) async {
  try {
    final uri = Uri.parse(
        '${service.baseUrl}/api/wallet-backup/passkey/register/options');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'walletAddress': walletAddress.trim(),
        if ((nickname ?? '').trim().isNotEmpty) 'nickname': nickname!.trim(),
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getWalletBackupPasskeyRegistrationOptions failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiVerifyWalletBackupPasskeyRegistration(
  BackendApiService service, {
  required String walletAddress,
  required Map<String, dynamic> responsePayload,
  String? nickname,
  String? encryptedWrappedRecoveryKey,
  String? encryptedWrappedRecoveryKeyNonce,
  String? prfSalt,
  String? wrappingAlgorithm,
  bool prfSupported = false,
}) async {
  try {
    final uri = Uri.parse(
        '${service.baseUrl}/api/wallet-backup/passkey/register/verify');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'walletAddress': walletAddress.trim(),
        if ((nickname ?? '').trim().isNotEmpty) 'nickname': nickname!.trim(),
        'response': responsePayload,
        if ((encryptedWrappedRecoveryKey ?? '').trim().isNotEmpty)
          'encryptedWrappedRecoveryKey': encryptedWrappedRecoveryKey!.trim(),
        if ((encryptedWrappedRecoveryKeyNonce ?? '').trim().isNotEmpty)
          'encryptedWrappedRecoveryKeyNonce':
              encryptedWrappedRecoveryKeyNonce!.trim(),
        if ((prfSalt ?? '').trim().isNotEmpty) 'prfSalt': prfSalt!.trim(),
        if ((wrappingAlgorithm ?? '').trim().isNotEmpty)
          'wrappingAlgorithm': wrappingAlgorithm!.trim(),
        'prfSupported': prfSupported,
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.verifyWalletBackupPasskeyRegistration failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetWalletBackupPasskeyRecoveryStatus(
  BackendApiService service, {
  String? walletAddress,
}) async {
  try {
    final normalizedWallet = (walletAddress ?? '').trim();
    final uri = Uri.parse('${service.baseUrl}/api/wallet/backup/passkey/status')
        .replace(
      queryParameters: normalizedWallet.isEmpty
          ? null
          : <String, String>{'walletAddress': normalizedWallet},
    );
    final response = await service._get(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
    );
    if (response.statusCode == 200) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getWalletBackupPasskeyRecoveryStatus failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<List<WalletBackupPasskeyDefinition>>
    _backendApiGetWalletRecoveryPasskeys(
  BackendApiService service, {
  String? walletAddress,
}) async {
  try {
    final normalizedWallet = (walletAddress ?? '').trim();
    final uri = Uri.parse(
      '${service.baseUrl}/api/wallet-backup/passkey-recovery/credentials',
    ).replace(
      queryParameters: normalizedWallet.isEmpty
          ? null
          : <String, String>{'walletAddress': normalizedWallet},
    );
    final response = await service._get(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
    );
    if (response.statusCode == 200) {
      final raw = _authMap(response);
      final data = raw['data'];
      final passkeysRaw =
          data is Map ? data['passkeys'] ?? data['credentials'] : data;
      if (passkeysRaw is List) {
        return passkeysRaw
            .whereType<Map>()
            .map((item) => WalletBackupPasskeyDefinition.fromJson(
                  Map<String, dynamic>.from(item),
                ))
            .toList(growable: false);
      }
      return const <WalletBackupPasskeyDefinition>[];
    }
    if (response.statusCode == 404) {
      return const <WalletBackupPasskeyDefinition>[];
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } on BackendApiRequestException catch (e) {
    if (e.statusCode == 404) {
      return const <WalletBackupPasskeyDefinition>[];
    }
    rethrow;
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getWalletRecoveryPasskeys failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiRevokeWalletRecoveryPasskey(
  BackendApiService service, {
  required String id,
  String? walletAddress,
}) async {
  final normalizedId = id.trim();
  if (normalizedId.isEmpty) {
    throw const EncryptedWalletBackupException('Passkey id is required.');
  }
  try {
    final normalizedWallet = (walletAddress ?? '').trim();
    final uri = Uri.parse(
      '${service.baseUrl}/api/wallet-backup/passkey-recovery/credentials/${Uri.encodeComponent(normalizedId)}',
    ).replace(
      queryParameters: normalizedWallet.isEmpty
          ? null
          : <String, String>{'walletAddress': normalizedWallet},
    );
    final response = await service._delete(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      if (response.body.trim().isEmpty) {
        return <String, dynamic>{'revoked': true, 'id': normalizedId};
      }
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.revokeWalletRecoveryPasskey failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetWalletBackupPasskeyRecoverOptions(
  BackendApiService service, {
  required String walletAddress,
}) async {
  try {
    final uri = Uri.parse(
        '${service.baseUrl}/api/wallet/backup/passkey/recover/options');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'walletAddress': walletAddress.trim(),
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getWalletBackupPasskeyRecoverOptions failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiVerifyWalletBackupPasskeyRecover(
  BackendApiService service, {
  required String walletAddress,
  required Map<String, dynamic> responsePayload,
}) async {
  try {
    final uri = Uri.parse(
        '${service.baseUrl}/api/wallet/backup/passkey/recover/verify');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'walletAddress': walletAddress.trim(),
        'response': responsePayload,
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.verifyWalletBackupPasskeyRecover failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetWalletBackupPasskeyAuthOptions(
  BackendApiService service, {
  required String walletAddress,
}) async {
  try {
    final uri =
        Uri.parse('${service.baseUrl}/api/wallet-backup/passkey/auth/options');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'walletAddress': walletAddress.trim(),
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.getWalletBackupPasskeyAuthOptions failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiVerifyWalletBackupPasskeyAuth(
  BackendApiService service, {
  required String walletAddress,
  required Map<String, dynamic> responsePayload,
}) async {
  try {
    final uri =
        Uri.parse('${service.baseUrl}/api/wallet-backup/passkey/auth/verify');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'walletAddress': walletAddress.trim(),
        'response': responsePayload,
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final raw = _authMap(response);
      return raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.verifyWalletBackupPasskeyAuth failed (${e.runtimeType})',
    );
    rethrow;
  }
}

Future<void> _backendApiEmitWalletBackupEvent(
  BackendApiService service, {
  required String walletAddress,
  required String eventType,
}) async {
  try {
    final uri = Uri.parse('${service.baseUrl}/api/wallet-backup/events');
    final response = await service._post(
      uri,
      includeAuth: true,
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode(<String, dynamic>{
        'walletAddress': walletAddress.trim(),
        'eventType': eventType.trim(),
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  } catch (e) {
    AppConfig.debugPrint(
      'BackendApiService.emitWalletBackupEvent failed (${e.runtimeType})',
    );
    rethrow;
  }
}
