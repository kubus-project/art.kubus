part of 'backend_api_service.dart';

/// Every first sign-in step, by the path it posts to.
const Map<String, TwoFactorFirstFactor> _twoFactorFirstSteps = {
  '/api/auth/login/email': TwoFactorFirstFactor.email,
  '/api/auth/login': TwoFactorFirstFactor.wallet,
  '/api/auth/register': TwoFactorFirstFactor.wallet,
  '/api/auth/login/google': TwoFactorFirstFactor.google,
  '/api/auth/login/google/code': TwoFactorFirstFactor.google,
  '/api/auth/passkey/login/verify': TwoFactorFirstFactor.passkey,
  '/api/auth/verify-email': TwoFactorFirstFactor.verificationLink,
};

/// The one place that turns the server's question into
/// [TwoFactorRequiredException], before any caller can store a token.
http.Response _throwIfSecondStepAsked(
    String path, http.Response response, AuthAttempt attempt) {
  final firstFactor = _twoFactorFirstSteps[path];
  if (firstFactor == null) return response;
  final challenge = TwoFactorRequiredException.tryParse(
      response.statusCode, response.body, firstFactor, attempt);
  if (challenge != null) throw challenge;
  return response;
}

/// Sends the code and then does what the first step does on success.
Future<Map<String, dynamic>> _backendApiCompleteTwoFactorSignIn(
  BackendApiService service, {
  required TwoFactorRequiredException challenge,
  String? code,
  String? recoveryCode,
  bool byEmailReset = false,
}) async {
  final attempt = challenge.attempt ?? service._signInAttempt();
  attempt.check();
  if (attempt.confirming && byEmailReset) {
    throw const ConfirmationExpiredException();
  }
  if (attempt._confirming) await attempt.ensureLiveSession();
  try {
    final path = byEmailReset
        ? '/api/auth/two-factor/recovery/complete'
        : '/api/auth/two-factor/sign-in';
    final response = await service._sendAuthRequest(
      attempt: attempt,
      'POST',
      path,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
      body: await _backendApiSignInBody({
        'pendingToken': challenge.pendingToken,
        if (code != null) 'code': code,
        if (recoveryCode != null) 'recoveryCode': recoveryCode,
      }),
    );
    if (response.statusCode != 200) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    }
    final data = _authMap(response);
    attempt.check();
    // Only the verification screen can decide whether this link is ours.
    if (challenge.firstFactor == TwoFactorFirstFactor.verificationLink) {
      return data;
    }
    final method = switch (challenge.firstFactor) {
      TwoFactorFirstFactor.email => AuthSignInMethod.email,
      TwoFactorFirstFactor.wallet => AuthSignInMethod.wallet,
      TwoFactorFirstFactor.google => AuthSignInMethod.google,
      TwoFactorFirstFactor.passkey => AuthSignInMethod.passkey,
      TwoFactorFirstFactor.verificationLink =>
        throw StateError('Unexpected link'),
    };
    return await _finishSignIn(service, attempt, data, method);
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.completeTwoFactorSignIn failed (${e.runtimeType})');
    rethrow;
  }
}

/// Anonymous recovery needs only the pending token. A confirmation also
/// requires the original account's live bearer.
Future<TwoFactorRecovery> _backendApiStartTwoFactorRecovery(
  BackendApiService service,
  TwoFactorRequiredException challenge,
) async {
  final attempt = challenge.attempt ?? service._signInAttempt();
  attempt.check();
  if (attempt._confirming) await attempt.ensureLiveSession();
  const path = '/api/auth/two-factor/recovery/start';
  final response = await service._sendAuthRequest(
    'POST',
    path,
    includeAuth: false,
    headers: service._getHeaders(includeAuth: false),
    attempt: attempt,
    body: jsonEncode({'pendingToken': challenge.pendingToken}),
  );
  final decoded = response.statusCode == 202 || response.statusCode == 200
      ? _authMap(response)
      : null;
  final recovery = TwoFactorRecovery.tryParse(decoded?['data']);
  if (recovery == null) {
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  }
  return recovery;
}

Future<List<String>> _backendApiTwoFactorRecoveryCodes(
  Map<String, dynamic> response,
) async {
  final data = response['data'];
  final codes = data is Map ? data['recoveryCodes'] : null;
  if (codes is! List || codes.isEmpty) {
    throw const FormatException('No recovery codes in the answer');
  }
  return codes.whereType<String>().toList(growable: false);
}

/// Turns two-step sign-in on. The other devices are signed out, and this one
/// goes on with the token the answer carries, when it carries one.
Future<List<String>> _backendApiEnableTwoFactor(
  BackendApiService service,
  String code,
) async {
  final attempt = AuthAttempt._active ?? AuthAttempt();
  final response = await _backendApiAccountSecurityRequest(
      service, 'POST', '/api/auth/two-factor/enable',
      body: {'code': code});
  final codes = await _backendApiTwoFactorRecoveryCodes(response);
  try {
    if (_browserSessionTokenOf(response) != null) {
      await _finishAccountAction(service, attempt, response);
    }
  } catch (e) {
    // The codes are shown once; a session that moved on must not lose them.
    AppConfig.debugPrint(
        'BackendApiService.enableTwoFactor: token not kept (${e.runtimeType})');
  }
  return codes;
}
