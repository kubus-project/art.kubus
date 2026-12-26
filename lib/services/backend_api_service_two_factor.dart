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
http.Response _throwIfSecondStepAsked(String path, http.Response response) {
  final firstFactor = _twoFactorFirstSteps[path];
  if (firstFactor == null) return response;
  final challenge = TwoFactorRequiredException.tryParse(
      response.statusCode, response.body, firstFactor);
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
  final confirming = service.confirmingAccount;
  if (confirming != null) {
    await service.renewConfirmingSession();
  }
  var sessionEpoch = service._authSessionEpoch;
  try {
    final path = byEmailReset
        ? '/api/auth/two-factor/recovery/complete'
        : '/api/auth/two-factor/sign-in';
    final response = await service._sendAuthRequest(
      confirming: confirming,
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
    var data = jsonDecode(response.body) as Map<String, dynamic>;
    final AuthSignInMethod method;
    switch (challenge.firstFactor) {
      case TwoFactorFirstFactor.verificationLink:
        // As after the link itself: the verify screen stores the session.
        await service.syncSecureAccountStatusFromResponse(data,
            sessionEpoch: sessionEpoch);
        return data;
      case TwoFactorFirstFactor.email:
        data = await _browserSessionIssueAfterEmailLogin(service, data,
            expectedEpoch: sessionEpoch);
        method = AuthSignInMethod.email;
      case TwoFactorFirstFactor.wallet:
        await _browserSessionEndForSignIn(service, data);
        method = AuthSignInMethod.wallet;
      case TwoFactorFirstFactor.google:
        await _browserSessionEndForSignIn(service, data);
        method = AuthSignInMethod.google;
      case TwoFactorFirstFactor.passkey:
        await _browserSessionEndForSignIn(service, data);
        method = AuthSignInMethod.passkey;
    }
    sessionEpoch = await service._persistTokenFromResponse(data,
        expectedEpoch: sessionEpoch);
    if (method != AuthSignInMethod.passkey) {
      await service.syncSecureAccountStatusFromResponse(
        data,
        sessionEpoch: sessionEpoch,
        fetchIfMissing: false,
      );
    }
    await service.setLastSignInMethod(method, sessionEpoch: sessionEpoch);
    return data;
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.completeTwoFactorSignIn failed (${e.runtimeType})');
    rethrow;
  }
}

/// Asks for two-step sign-in to be removed by email. Only the pending token is
/// sent; the sign-in stays open for a code.
Future<TwoFactorRecovery> _backendApiStartTwoFactorRecovery(
  BackendApiService service,
  TwoFactorRequiredException challenge,
) async {
  const path = '/api/auth/two-factor/recovery/start';
  final response = await service._sendAuthRequest(
    'POST',
    path,
    includeAuth: false,
    headers: service._getHeaders(includeAuth: false),
    body: jsonEncode({'pendingToken': challenge.pendingToken}),
  );
  final decoded = response.statusCode == 202 || response.statusCode == 200
      ? service._decodeResponseMap(response)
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
  final sessionEpoch = service._authSessionEpoch;
  final response = await _backendApiAccountSecurityRequest(
      service, 'POST', '/api/auth/two-factor/enable',
      body: {'code': code});
  final codes = await _backendApiTwoFactorRecoveryCodes(response);
  try {
    await service._persistTokenFromResponse(response,
        expectedEpoch: sessionEpoch);
  } catch (e) {
    // The codes are shown once; a session that moved on must not lose them.
    AppConfig.debugPrint(
        'BackendApiService.enableTwoFactor: token not kept (${e.runtimeType})');
  }
  return codes;
}
