import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../backend_api_service.dart';

/// Which first step asked for the second one.
enum TwoFactorFirstFactor { email, wallet, google, passkey, verificationLink }

/// A first sign-in step answered with a question for the second step instead
/// of a session. Nothing was stored. The pending token lives only in memory and
/// is never part of the text of this exception.
class TwoFactorRequiredException implements Exception {
  const TwoFactorRequiredException({
    this.attempt,
    required this.pendingToken,
    required this.expiresAt,
    required this.firstFactor,
    required this.methods,
    this.recovery = const <String, dynamic>{},
    this.resetDelayHours,
  });

  final AuthAttempt? attempt;
  final String pendingToken;
  final DateTime expiresAt;
  final TwoFactorFirstFactor firstFactor;

  /// What the server takes: `totp`, `recovery_code`, `email_reset`.
  final Set<String> methods;

  /// A waiting reset by email, as the server describes it.
  final Map<String, dynamic> recovery;

  /// How long a reset by email waits, when the server says it.
  final int? resetDelayHours;

  /// Null for every answer that is not a challenge this app can continue.
  static TwoFactorRequiredException? tryParse(
    int statusCode,
    String body,
    TwoFactorFirstFactor firstFactor, [
    AuthAttempt? attempt,
  ]) {
    final decoded = _errorBody(statusCode == 403 ? body : null);
    if (decoded?['errorCode'] != 'TWO_FACTOR_REQUIRED') return null;
    final challenge = decoded!['twoFactor'];
    if (challenge is! Map) return null;
    final token = challenge['pendingToken'];
    if (token is! String || token.isEmpty) return null;
    final seconds = challenge['expiresInSeconds'];
    final methods = challenge['methods'];
    final recovery = challenge['recovery'];
    final delay = challenge['resetDelayHours'];
    return TwoFactorRequiredException(
      attempt: attempt,
      pendingToken: token,
      expiresAt: DateTime.now()
          .add(Duration(seconds: seconds is num ? seconds.toInt() : 300)),
      firstFactor: firstFactor,
      methods:
          methods is List ? methods.whereType<String>().toSet() : <String>{},
      recovery: recovery is Map
          ? Map<String, dynamic>.from(recovery)
          : const <String, dynamic>{},
      resetDelayHours: delay is int && delay > 0 ? delay : null,
    );
  }

  @override
  String toString() => 'TwoFactorRequiredException(${firstFactor.name})';
}

enum TwoFactorFailureKind {
  invalidCode,
  locked,
  expired,
  authenticatorUnavailable,
  offline,

  /// The server's general limit, which names no reason.
  tooMany,
  differentAccount,
  other,
}

/// A server answer that delays changing two-step protection after a password
/// reset. The server's eligibility time is kept in the device's local zone.
class TwoFactorPasswordCooldown {
  const TwoFactorPasswordCooldown(this.eligibleAt);

  final DateTime eligibleAt;

  static TwoFactorPasswordCooldown? tryParse(Object error) {
    if (error is! BackendApiRequestException) return null;
    final body = _errorBody(error.body);
    final reason = body?['ineligibleReason'] ?? body?['reason'];
    final code = body?['errorCode'] ?? body?['code'];
    if (reason != 'password_too_new' &&
        code != 'password_too_new' &&
        code != 'PASSWORD_TOO_NEW' &&
        code != 'TWO_FACTOR_PASSWORD_TOO_NEW') {
      return null;
    }
    final rawEligibleAt = body?['eligibleAt'];
    if (rawEligibleAt is! String) return null;
    final eligibleAt = DateTime.tryParse(rawEligibleAt);
    return eligibleAt == null
        ? null
        : TwoFactorPasswordCooldown(eligibleAt.toLocal());
  }
}

/// Why the second step did not give a session.
class TwoFactorFailure {
  const TwoFactorFailure(
    this.kind, {
    this.attemptsRemaining,
    this.retryAfter,
    this.recoveryCodeAllowed = false,
  });

  final TwoFactorFailureKind kind;
  final int? attemptsRemaining;
  final Duration? retryAfter;
  final bool recoveryCodeAllowed;

  static TwoFactorFailure from(Object error) {
    if (error is http.ClientException || error is TimeoutException) {
      return const TwoFactorFailure(TwoFactorFailureKind.offline);
    }
    if (error is DifferentAccountException) {
      return const TwoFactorFailure(TwoFactorFailureKind.differentAccount);
    }
    final body =
        error is BackendApiRequestException ? _errorBody(error.body) : null;
    if (error is BackendApiRequestException &&
        error.statusCode == 429 &&
        body?['errorCode'] == null) {
      return const TwoFactorFailure(TwoFactorFailureKind.tooMany);
    }
    final attempts = body?['attemptsRemaining'];
    final seconds = body?['retryAfterSeconds'];
    return TwoFactorFailure(
      switch (body?['errorCode']) {
        'TWO_FACTOR_CODE_INVALID' => TwoFactorFailureKind.invalidCode,
        'TWO_FACTOR_LOCKED' => TwoFactorFailureKind.locked,
        'TWO_FACTOR_PENDING_EXPIRED' => TwoFactorFailureKind.expired,
        'TWO_FACTOR_UNAVAILABLE' =>
          TwoFactorFailureKind.authenticatorUnavailable,
        _ => TwoFactorFailureKind.other,
      },
      attemptsRemaining: attempts is num ? attempts.toInt() : null,
      retryAfter: seconds is num ? Duration(seconds: seconds.toInt()) : null,
      recoveryCodeAllowed: body?['recoveryCodeAllowed'] == true,
    );
  }
}

/// A sign-in that should have confirmed one account answered for another. It is
/// dropped before anything of it is stored.
class DifferentAccountException implements Exception {
  const DifferentAccountException();
}

/// The confirmation is over: its session ended and cannot be renewed (the app
/// then signs out as usual), or it was left before the request was sent. Not a
/// different account, and nothing to show.
class ConfirmationExpiredException implements Exception {
  const ConfirmationExpiredException();

  @override
  String toString() => 'Sign in again';
}

/// The server's, or this app's memory of its, limit on sign-in attempts.
class AuthRateLimitedException implements Exception {
  const AuthRateLimitedException(this.message);

  final String message;

  @override
  String toString() => 'Exception: $message';
}

/// The server's question for the second step has ended unanswered.
class SignInAgainRequiredException implements Exception {
  const SignInAgainRequiredException();

  @override
  String toString() => 'Sign in again';
}

Map<String, dynamic>? _errorBody(String? body) {
  try {
    final decoded = jsonDecode(body ?? '');
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// The server wants a sign-in of the last ten minutes for this action.
bool isRecentSignInRequired(Object error) =>
    error is BackendApiRequestException && error.apiCode == 'REAUTH_REQUIRED';

bool isTwoFactorRequiredError(Object error) =>
    error is TwoFactorRequiredException ||
    error is BackendApiRequestException &&
        error.statusCode == 403 &&
        _errorBody(error.body)?['errorCode'] == 'TWO_FACTOR_REQUIRED';

String signInFailureMessage(
  Object error, {
  required String fallbackMessage,
  required String twoStepMessage,
}) =>
    isTwoFactorRequiredError(error) ? twoStepMessage : fallbackMessage;
