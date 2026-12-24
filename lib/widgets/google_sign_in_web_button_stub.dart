import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/google_auth_service.dart';
import 'google_sign_in_button.dart';

/// Web-only Google Sign-In button.
///
/// On non-web platforms this widget falls back to the standard
/// [GoogleSignInButton] flow.
class GoogleSignInWebButton extends StatelessWidget {
  const GoogleSignInWebButton({
    super.key,
    required this.onAuthResult,
    this.onAuthError,
    this.onAuthTimeout,
    required this.isLoading,
    required this.colorScheme,
    this.onBusyChanged,
    this.enabled = true,
  });

  /// True from the press until the window has answered or been given up.
  final ValueChanged<bool>? onBusyChanged;
  final bool enabled;

  final Future<void> Function(GoogleAuthResult result) onAuthResult;
  final void Function(Object error)? onAuthError;
  final ValueChanged<String>? onAuthTimeout;
  final bool isLoading;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GoogleSignInButton(
      isLoading: isLoading,
      enabled: enabled,
      colorScheme: colorScheme,
      onPressed: () async {
        onBusyChanged?.call(true);
        try {
          // A window nobody answers is distinct from a person closing it.
          final attempt = await runGoogleSignInAttempt(
            signIn: GoogleAuthService().signIn,
          );
          if (!context.mounted) return;
          final timeoutProblem = googleSignInAttemptProblem(
            attempt,
            timeoutMessage: l10n.authGoogleSignInFailed,
          );
          if (timeoutProblem != null) {
            onAuthTimeout?.call(timeoutProblem);
            return;
          }
          final result = attempt.result;
          if (result == null) {
            return;
          }
          await onAuthResult(result);
        } catch (error) {
          onAuthError?.call(error);
        } finally {
          onBusyChanged?.call(false);
        }
      },
    );
  }
}
