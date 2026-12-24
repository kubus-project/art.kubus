import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/place_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../services/ar_error_messages.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_square_button.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../desktop/desktop_shell_scope.dart';

enum ArBlockedKind {
  cameraDenied,
  cameraPermanentlyDenied,
  cameraRestricted,
  unsupported,
  initializationFailure,
  sessionError,
}

/// A truthful AR entry state when the camera or session cannot be used.
///
/// It keeps the ordinary family navigation so a blocked camera never leaves a
/// blank screen or an inert mode dock behind it.
class ArBlockedPage extends StatelessWidget {
  const ArBlockedPage({
    super.key,
    required this.kind,
    this.sessionErrorCode,
    this.onAllowCamera,
    this.onOpenSettings,
    this.onRetry,
    @visibleForTesting this.isTabOverride,
    @visibleForTesting this.onContinueOverride,
  });

  final ArBlockedKind kind;
  final String? sessionErrorCode;
  final VoidCallback? onAllowCamera;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onRetry;

  @visibleForTesting
  final bool? isTabOverride;

  @visibleForTesting
  final VoidCallback? onContinueOverride;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final hostBack = DesktopPagePresentation.maybeOf(context)?.onBack;
    final pushed = ModalRoute.of(context)?.canPop ?? false;
    final isTab = isTabOverride ?? (!pushed && hostBack == null);

    String body() => switch (kind) {
          ArBlockedKind.cameraDenied ||
          ArBlockedKind.cameraPermanentlyDenied =>
            l10n.arPermissionBody,
          ArBlockedKind.cameraRestricted => l10n.arPermissionRestricted,
          ArBlockedKind.unsupported => l10n.arUnsupportedBody,
          ArBlockedKind.initializationFailure =>
            l10n.arInitializationFailedMessage,
          ArBlockedKind.sessionError => l10n.arSessionStoppedMessage,
        };

    String heading() => switch (kind) {
          ArBlockedKind.cameraDenied ||
          ArBlockedKind.cameraPermanentlyDenied ||
          ArBlockedKind.cameraRestricted =>
            l10n.arPermissionHeading,
          ArBlockedKind.unsupported => l10n.arUnsupportedHeading,
          ArBlockedKind.initializationFailure =>
            l10n.arInitializationFailedTitle,
          ArBlockedKind.sessionError => l10n.arSessionStoppedTitle,
        };

    String? actionLabel() => switch (kind) {
          ArBlockedKind.cameraDenied => l10n.arPermissionAllow,
          ArBlockedKind.cameraPermanentlyDenied =>
            l10n.arPermissionOpenSettings,
          ArBlockedKind.initializationFailure => l10n.commonRetry,
          ArBlockedKind.sessionError =>
            ArErrorMessages.isRetryable(sessionErrorCode ?? '')
                ? l10n.commonRetry
                : null,
          ArBlockedKind.cameraRestricted || ArBlockedKind.unsupported => null,
        };

    VoidCallback? action() => switch (kind) {
          ArBlockedKind.cameraDenied => onAllowCamera,
          ArBlockedKind.cameraPermanentlyDenied => onOpenSettings,
          ArBlockedKind.initializationFailure ||
          ArBlockedKind.sessionError =>
            onRetry,
          ArBlockedKind.cameraRestricted || ArBlockedKind.unsupported => null,
        };

    void continueBrowsing() {
      final override = onContinueOverride;
      if (override != null) {
        override();
      } else if (hostBack != null) {
        hostBack();
      } else if (pushed) {
        unawaited(Navigator.of(context).maybePop());
      } else {
        unawaited(openShellTab(context, KubusPlace.map.index));
      }
    }

    final label = actionLabel();
    final callback = action();
    return KubusPage(
      title: l10n.downloadViewInArWord,
      place: KubusPlace.ar,
      isTab: isTab,
      onBack: hostBack,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    headingLevel: 2,
                    child: Text(heading(), style: type.heading),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  KubusFamilyBrandText(body(), style: type.body),
                  if (label != null && callback != null) ...[
                    const SizedBox(height: KubusSpace.s34),
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 144,
                        minHeight: 48,
                      ),
                      child: KubusSquareButton(
                        label: label,
                        onPressed: callback,
                      ),
                    ),
                  ],
                  const SizedBox(height: KubusSpace.s21),
                  TextButton(
                    onPressed: continueBrowsing,
                    style: TextButton.styleFrom(
                      foregroundColor: KubusFamilyColors.of(context).active,
                      minimumSize: const Size(44, 48),
                      padding: EdgeInsets.zero,
                      shape: const RoundedRectangleBorder(),
                      textStyle: type.body.copyWith(
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                    child: Text(l10n.downloadAppContinueBrowsingButton),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
