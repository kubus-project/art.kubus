import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../services/walking_location_service.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../navigation/walking_navigation_models.dart';

/// Localized feedback for "center on me", shared by the phone and desktop maps
/// so both report the same outcome in the same words.
abstract final class MapRecenterFeedback {
  /// Lets a test stand in for the web build.
  @visibleForTesting
  static bool? debugIsWeb;

  /// A browser has no app settings to open: only the person can lift the block,
  /// in the site's own settings.
  static bool blockedInBrowser(WalkingLocationAccessStatus status) =>
      status == WalkingLocationAccessStatus.permissionDeniedPermanently &&
      (debugIsWeb ?? kIsWeb);

  static void showLocating(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    if (messenger == null || l10n == null) return;
    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.mapCenterOnMeLocating)),
    );
  }

  static void hideLocating(BuildContext context) {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
  }

  /// Why there is no location, and the action that can change it.
  static ({String message, String label, VoidCallback action}) describe(
    AppLocalizations l10n, {
    required WalkingLocationAccessStatus status,
    required WalkingLocationApi api,
    required VoidCallback onRetry,
  }) =>
      switch (status) {
        WalkingLocationAccessStatus.permissionDenied => (
            message: l10n.mapCenterOnMePermissionDenied,
            label: l10n.walkingNavigationAllowLocation,
            action: onRetry,
          ),
        WalkingLocationAccessStatus.permissionDeniedPermanently
            when blockedInBrowser(status) =>
          (
            message: l10n.mapCenterOnMePermissionBlockedBrowser,
            label: l10n.walkingNavigationRetry,
            action: onRetry,
          ),
        WalkingLocationAccessStatus.permissionDeniedPermanently => (
            message: l10n.mapCenterOnMePermissionBlocked,
            label: l10n.walkingNavigationOpenAppSettings,
            action: () => unawaited(api.openAppSettings()),
          ),
        WalkingLocationAccessStatus.serviceDisabled => (
            message: l10n.mapCenterOnMeServicesDisabled,
            label: l10n.walkingNavigationOpenLocationSettings,
            action: () => unawaited(api.openLocationSettings()),
          ),
        WalkingLocationAccessStatus.timedOut => (
            message: l10n.mapCenterOnMeTimedOut,
            label: l10n.walkingNavigationRetry,
            action: onRetry,
          ),
        _ => (
            message: l10n.mapLocationUnavailableToast,
            label: l10n.walkingNavigationRetry,
            action: onRetry,
          ),
      };

  /// Explains a failed explicit request and offers the action that fixes it.
  static void showUnavailable(
    BuildContext context, {
    required WalkingLocationAccessStatus status,
    required WalkingLocationApi api,
    required VoidCallback onRetry,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    if (messenger == null || l10n == null) return;

    final (:message, :label, :action) =
        describe(l10n, status: status, api: api, onRetry: onRetry);

    messenger.showKubusSnackBar(
      SnackBar(
          content: Text(message),
          action: SnackBarAction(label: label, onPressed: action)),
      tone: KubusSnackBarTone.warning,
    );
  }
}
