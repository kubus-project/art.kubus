import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/email_registration_form.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:art_kubus/widgets/google_sign_in_web_button.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AuthMethodsPanelRegistrationMethods extends StatelessWidget {
  const AuthMethodsPanelRegistrationMethods({
    super.key,
    required this.embedded,
    required this.colorScheme,
    required this.roles,
    required this.showCompactEmailForm,
    required this.showInlineWalletFlow,
    required this.compactLayout,
    required this.enableWallet,
    required this.enableEmail,
    required this.enableGoogle,
    required this.showAlternativeMethods,
    required this.isGoogleSubmitting,
    required this.showPreferredGoogleContinuation,
    required this.emailFormShell,
    required this.inlineWalletSurface,
    required this.onShowCompactEmailForm,
    required this.onToggleAlternativeMethods,
    required this.onShowConnectWalletModal,
    required this.onGooglePressed,
    required this.onRevealAllRegistrationMethods,
    required this.onWebGoogleAuthResult,
    required this.onWebGoogleAuthError,
  });

  final bool embedded;
  final ColorScheme colorScheme;
  final KubusColorRoles roles;
  final bool showCompactEmailForm;
  final bool showInlineWalletFlow;
  final bool compactLayout;
  final bool enableWallet;
  final bool enableEmail;
  final bool enableGoogle;
  final bool showAlternativeMethods;
  final bool isGoogleSubmitting;

  /// The visitor already chose Google upstream (contextual gate) and this is
  /// web, where the Google Identity button needs a real user click. Show a
  /// focused "continue with Google" surface instead of repeating the generic
  /// Google/email/wallet choice.
  final bool showPreferredGoogleContinuation;
  final Widget emailFormShell;
  final Widget inlineWalletSurface;
  final VoidCallback onShowCompactEmailForm;
  final ValueChanged<bool> onToggleAlternativeMethods;
  final VoidCallback onShowConnectWalletModal;
  final VoidCallback onGooglePressed;

  /// Drops the focused Google continuation surface and shows the ordinary
  /// Google/email/wallet registration method picker.
  final VoidCallback onRevealAllRegistrationMethods;
  final Future<void> Function(GoogleAuthResult googleResult)
      onWebGoogleAuthResult;
  final ValueChanged<Object> onWebGoogleAuthError;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showSectionCopy = !embedded && !compactLayout;
    final emailSurface = Color.lerp(
      colorScheme.surface,
      colorScheme.primary,
      isDark ? 0.18 : 0.10,
    )!;
    final walletAccent = roles.web3MarketplaceAccent;
    final walletBorder = walletAccent.withValues(alpha: isDark ? 0.34 : 0.26);
    final methodGap = compactLayout ? KubusSpacing.sm : KubusSpacing.md;

    final web3 = AppConfig.allowsDestination(AppDestination.wallet);
    final registerMethods = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSectionCopy) ...[
          Text(
            showCompactEmailForm
                ? l10n.authOrUseEmail
                : web3
                    ? l10n.authRegisterSubtitle
                    : l10n.authStoreRegistration,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          Text(
            !web3
                ? l10n.authStoreDiscovery
                : showCompactEmailForm
                    ? l10n.authRegisterSubtitle
                    : l10n.authHighlightOptionalWeb3,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.66),
                  height: 1.45,
                ),
          ),
          SizedBox(height: compactLayout ? KubusSpacing.md : KubusSpacing.lg),
        ],
        if (!showCompactEmailForm && enableGoogle) ...[
          if (kIsWeb)
            GoogleSignInWebButton(
              colorScheme: colorScheme,
              isLoading: isGoogleSubmitting,
              onAuthResult: onWebGoogleAuthResult,
              onAuthError: onWebGoogleAuthError,
            )
          else
            GoogleSignInButton(
              onPressed: () async => onGooglePressed(),
              isLoading: isGoogleSubmitting,
              colorScheme: colorScheme,
            ),
          if (enableEmail || enableWallet) SizedBox(height: methodGap),
        ],
        if (!showCompactEmailForm && enableEmail) ...[
          KubusAuthMethodButton(
            onPressed: onShowCompactEmailForm,
            icon: Icons.email_outlined,
            label: l10n.authContinueWithEmail,
            variant: KubusButtonVariant.primary,
            backgroundColor: emailSurface,
            foregroundColor: colorScheme.onSurface,
            isFullWidth: true,
          ),
          if (enableWallet) SizedBox(height: methodGap),
        ],
        if (!showCompactEmailForm && enableWallet) ...[
          if (enableGoogle || enableEmail) ...[
            AuthMethodsPanelMethodDivider(label: l10n.commonOr),
            SizedBox(height: methodGap),
          ],
          KubusAuthMethodButton(
            onPressed: onShowConnectWalletModal,
            leading: Icon(
              Icons.account_balance_wallet_outlined,
              color: walletAccent,
            ),
            label: l10n.authUseWalletInstead,
            variant: KubusButtonVariant.secondary,
            foregroundColor: colorScheme.onSurface,
            borderColor: walletBorder,
            isFullWidth: true,
          ),
        ],
        if (showCompactEmailForm) ...[
          emailFormShell,
        ],
      ],
    );
    final constrainedRegisterMethods = Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: registerMethods,
      ),
    );

    final googleContinuation = Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showSectionCopy) ...[
              Text(
                l10n.authContinueWithGoogleLabel,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              SizedBox(
                  height: compactLayout ? KubusSpacing.md : KubusSpacing.lg),
            ],
            GoogleSignInWebButton(
              colorScheme: colorScheme,
              isLoading: isGoogleSubmitting,
              onAuthResult: onWebGoogleAuthResult,
              onAuthError: onWebGoogleAuthError,
            ),
            SizedBox(height: methodGap),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: onRevealAllRegistrationMethods,
                style: TextButton.styleFrom(
                  foregroundColor:
                      colorScheme.onSurface.withValues(alpha: 0.82),
                ),
                child: Text(l10n.authShowOtherOptions),
              ),
            ),
          ],
        ),
      ),
    );

    final Widget child;
    final String childKey;
    if (showInlineWalletFlow) {
      child = inlineWalletSurface;
      childKey = 'register-wallet-inline';
    } else if (showPreferredGoogleContinuation) {
      child = googleContinuation;
      childKey = 'register-google-continuation';
    } else {
      child = constrainedRegisterMethods;
      childKey = 'register-auth-forms';
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: KeyedSubtree(
        key: ValueKey<String>(childKey),
        child: child,
      ),
    );
  }
}

class AuthMethodsPanelEmailFormShell extends StatelessWidget {
  const AuthMethodsPanelEmailFormShell({
    super.key,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.usernameController,
    required this.requireUsername,
    required this.emailError,
    required this.passwordError,
    required this.confirmPasswordError,
    required this.usernameError,
    required this.onSubmit,
    required this.isSubmitting,
    required this.compact,
    required this.onBack,
  });

  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final TextEditingController usernameController;
  final bool requireUsername;
  final String? emailError;
  final String? passwordError;
  final String? confirmPasswordError;
  final String? usernameError;
  final VoidCallback onSubmit;
  final bool isSubmitting;
  final bool compact;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EmailRegistrationForm(
          emailController: emailController,
          passwordController: passwordController,
          confirmPasswordController: confirmPasswordController,
          usernameController: usernameController,
          requireUsername: requireUsername,
          showUsernameInCompact: requireUsername,
          emailError: emailError,
          passwordError: passwordError,
          confirmPasswordError: confirmPasswordError,
          usernameError: usernameError,
          onSubmit: onSubmit,
          isSubmitting: isSubmitting,
          compact: compact,
          autofocusEmail: true,
          submitLabel: l10n.authContinueWithEmail,
          submittingLabel: l10n.commonWorking,
        ),
        const SizedBox(height: KubusSpacing.sm),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: onBack,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.82),
            ),
            child: Text(l10n.commonBack),
          ),
        ),
      ],
    );
  }
}

class AuthMethodsPanelInlineWalletSurface extends StatelessWidget {
  const AuthMethodsPanelInlineWalletSurface({
    super.key,
    required this.initialStep,
    required this.requiredWalletAddress,
    required this.onRequestClose,
    required this.onFlowComplete,
  });

  final int initialStep;
  final String? requiredWalletAddress;
  final VoidCallback onRequestClose;
  final ValueChanged<Object?> onFlowComplete;

  @override
  Widget build(BuildContext context) {
    return ConnectWallet(
      embedded: true,
      authInline: true,
      initialStep: initialStep,
      telemetryAuthFlow: 'signup',
      requiredWalletAddress: requiredWalletAddress,
      onRequestClose: onRequestClose,
      onFlowComplete: onFlowComplete,
    );
  }
}

class AuthMethodsPanelMethodDivider extends StatelessWidget {
  const AuthMethodsPanelMethodDivider({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final resolvedLabel = label ??
        (AppConfig.allowsDestination(AppDestination.wallet)
            ? l10n.authHighlightOptionalWeb3
            : l10n.commonOr);

    return Row(
      children: [
        Expanded(
          child: Divider(
            color: scheme.outlineVariant.withValues(alpha: 0.4),
            height: 1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.md),
          child: Text(
            resolvedLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.56),
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        Expanded(
          child: Divider(
            color: scheme.outlineVariant.withValues(alpha: 0.4),
            height: 1,
          ),
        ),
      ],
    );
  }
}
