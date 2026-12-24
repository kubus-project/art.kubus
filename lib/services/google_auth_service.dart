import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config/api_keys.dart';
import '../config/config.dart';

/// Lightweight wrapper around GoogleSignIn to centralize clientId usage and
/// return a stable payload for backend auth.
class GoogleAuthResult {
  GoogleAuthResult({
    required this.idToken,
    this.serverAuthCode,
    required this.email,
    required this.displayName,
  });

  final String idToken;
  final String? serverAuthCode;
  final String email;
  final String? displayName;
}

enum GoogleSignInAttemptStatus { completed, cancelled, timedOut }

class GoogleSignInAttempt {
  const GoogleSignInAttempt._(this.status, this.result);

  const GoogleSignInAttempt.completed(GoogleAuthResult result)
      : this._(GoogleSignInAttemptStatus.completed, result);
  const GoogleSignInAttempt.cancelled()
      : this._(GoogleSignInAttemptStatus.cancelled, null);
  const GoogleSignInAttempt.timedOut()
      : this._(GoogleSignInAttemptStatus.timedOut, null);

  final GoogleSignInAttemptStatus status;
  final GoogleAuthResult? result;

  bool get timedOut => status == GoogleSignInAttemptStatus.timedOut;
}

class _GoogleAuthConfigurationException implements Exception {
  const _GoogleAuthConfigurationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GoogleAuthService {
  GoogleAuthService._();
  static final GoogleAuthService _instance = GoogleAuthService._();
  factory GoogleAuthService() => _instance;

  bool _initialized = false;

  /// How long a sheet or window of Google's may stay unanswered before the
  /// page stops waiting for it. A later answer is dropped.
  static const Duration interactiveLimit = Duration(minutes: 3);

  Future<GoogleAuthResult?> Function()? _signInOverrideForTesting;

  @visibleForTesting
  void setSignInOverrideForTesting(
    Future<GoogleAuthResult?> Function()? override,
  ) {
    _signInOverrideForTesting = override;
  }

  static const List<String> _webServerAuthScopes = <String>[
    'openid',
    'email',
    'profile',
  ];

  bool get _isApplePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  bool get _isAndroidPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String? _trimmedOrNull(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String? _selectedClientId() {
    if (kIsWeb) {
      return _trimmedOrNull(ApiKeys.googleWebClientId);
    }
    if (_isApplePlatform) {
      return _trimmedOrNull(ApiKeys.googleIosClientId) ??
          _trimmedOrNull(ApiKeys.googleClientId);
    }
    if (_isAndroidPlatform) {
      return null;
    }
    return _trimmedOrNull(ApiKeys.googleClientId);
  }

  String? _selectedServerClientId() {
    if (kIsWeb) {
      return null;
    }
    return _trimmedOrNull(ApiKeys.googleWebClientId);
  }

  String? configurationIssue() {
    if (kIsWeb) {
      return _selectedClientId() == null
          ? 'Missing Google web client ID.'
          : null;
    }

    if (_selectedServerClientId() == null) {
      return 'Missing Google web/server client ID.';
    }

    if (_isApplePlatform && _selectedClientId() == null) {
      return 'Missing Google iOS client ID.';
    }

    return null;
  }

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    final selectedClientId = _selectedClientId();
    final serverClientId = _selectedServerClientId();

    // GoogleSignIn 7.x: Initialize with clientId and serverClientId
    // Note: GoogleSignIn.instance is a singleton, configure before use
    try {
      await GoogleSignIn.instance.initialize(
        clientId: selectedClientId,
        serverClientId: serverClientId,
      );
      _initialized = true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GoogleAuthService: Failed to initialize: $e');
      }
      rethrow;
    }
  }

  GoogleAuthResult resultFromAccount(GoogleSignInAccount account) {
    final auth = account.authentication;
    final idToken = auth.idToken;

    if (idToken == null || idToken.isEmpty) {
      throw const _GoogleAuthConfigurationException(
        'Google sign-in configuration error: No ID token returned.',
      );
    }

    return GoogleAuthResult(
      idToken: idToken,
      // google_sign_in 7.x no longer provides serverAuthCode via the auth
      // object. This remains for backward compatibility with backend calls.
      serverAuthCode: null,
      email: account.email,
      displayName: account.displayName,
    );
  }

  /// Starts a single interactive Google sign-in flow and returns the result.
  ///
  /// This intentionally avoids silent/lightweight auth attempts here because
  /// those flows are easy to duplicate from multiple entry surfaces and can
  /// lead to unstable UX on mobile.
  Future<GoogleAuthResult?> signIn() async {
    if (!AppConfig.enableGoogleAuth) {
      throw Exception('Google sign-in is disabled by feature flag.');
    }

    final signInOverride = _signInOverrideForTesting;
    if (signInOverride != null) return signInOverride();

    final configurationError = configurationIssue();
    if (configurationError != null) {
      throw Exception(configurationError);
    }

    await ensureInitialized();

    try {
      if (kIsWeb) {
        final serverAuth =
            await GoogleSignIn.instance.authorizationClient.authorizeServer(
          _webServerAuthScopes,
        );
        final code = (serverAuth?.serverAuthCode ?? '').trim();
        if (code.isEmpty) {
          return null;
        }
        return GoogleAuthResult(
          idToken: '',
          serverAuthCode: code,
          email: '',
          displayName: null,
        );
      }

      final account = await GoogleSignIn.instance.authenticate();
      return resultFromAccount(account);
    } on _GoogleAuthConfigurationException {
      rethrow;
    } on GoogleSignInException catch (e) {
      if (_isConfigurationException(e)) {
        throw Exception(_configurationExceptionMessage(e));
      }
      if (kDebugMode) {
        debugPrint('GoogleAuthService: sign-in cancelled or unavailable: $e');
      }
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GoogleAuthService: sign-in failed: $e');
      }
      return null;
    }
  }

  bool _isConfigurationException(GoogleSignInException exception) {
    return exception.code ==
            GoogleSignInExceptionCode.clientConfigurationError ||
        exception.code == GoogleSignInExceptionCode.providerConfigurationError;
  }

  String _configurationExceptionMessage(GoogleSignInException exception) {
    final description = (exception.description ?? '').trim();
    if (description.isEmpty) {
      return 'Google sign-in configuration error: ${exception.code.name}.';
    }
    return 'Google sign-in configuration error: $description';
  }

  /// Sign out the current user.
  /// - Mobile: Removes account from the device
  /// - Web: Clears the session (user can still be signed in to Google account in browser)
  Future<void> signOut() async {
    if (!_initialized) {
      return;
    }

    try {
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GoogleAuthService.signOut: $e');
      }
    }
  }

  /// Disconnect the app's access to the user's Google account.
  /// - Mobile: Removes account and disconnects app
  /// - Web: Disconnects app access (user remains signed in to Google)
  Future<void> disconnect() async {
    if (!_initialized) {
      return;
    }

    try {
      await GoogleSignIn.instance.disconnect();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GoogleAuthService.disconnect: $e');
      }
    }
  }
}

/// Keeps an unanswered Google prompt distinct from a prompt the person closed.
Future<GoogleSignInAttempt> runGoogleSignInAttempt({
  required Future<GoogleAuthResult?> Function() signIn,
  Duration timeout = GoogleAuthService.interactiveLimit,
}) async {
  try {
    final result = await signIn().timeout(timeout);
    return result == null
        ? const GoogleSignInAttempt.cancelled()
        : GoogleSignInAttempt.completed(result);
  } on TimeoutException {
    return const GoogleSignInAttempt.timedOut();
  }
}

/// A timeout has a retry message; a deliberate close stays quiet.
String? googleSignInAttemptProblem(
  GoogleSignInAttempt attempt, {
  required String timeoutMessage,
}) =>
    attempt.timedOut ? timeoutMessage : null;
