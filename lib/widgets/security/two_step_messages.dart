import '../../l10n/app_localizations.dart';
import '../../services/auth/two_factor_required.dart';

/// What to say when the server does not take a code.
String twoStepFailureMessage(AppLocalizations l, TwoFactorFailure failure) {
  final wait = failure.retryAfter ?? Duration.zero;
  final minutes = (wait.inSeconds / 60).ceil().clamp(1, 1 << 30);
  return switch (failure.kind) {
    TwoFactorFailureKind.invalidCode =>
      l.twoStepCodeInvalid(failure.attemptsRemaining ?? 1),
    TwoFactorFailureKind.locked => minutes < 60
        ? l.twoStepLockedMinutes(minutes)
        : l.twoStepLockedHours((minutes / 60).ceil()),
    TwoFactorFailureKind.expired => l.twoStepPendingExpired,
    TwoFactorFailureKind.offline => l.stateNetworkDescription,
    TwoFactorFailureKind.tooMany => l.twoStepTooMany,
    TwoFactorFailureKind.differentAccount => l.reauthSheetWrongAccount,
    _ => l.twoStepUnavailable,
  };
}
