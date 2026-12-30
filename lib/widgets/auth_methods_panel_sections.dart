import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart' show AuthOtherWays;
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/email_registration_form.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:art_kubus/widgets/google_sign_in_web_button.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/widgets/auth/account_terms_line.dart';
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
    this.onGoogleTimeout,
    this.onRetryProblem,
    required this.onRevealAllRegistrationMethods,
    required this.onWebGoogleAuthResult,
    required this.onWebGoogleAuthError,
    this.held = false,
    this.onGoogleBusyChanged,
    this.problem,
  });

  /// Why the last try with a method stopped, said above the methods.
  final String? problem;

  /// A request is out: nothing else may be started.
  final bool held;
  final ValueChanged<bool>? onGoogleBusyChanged;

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
  final ValueChanged<String>? onGoogleTimeout;
  final VoidCallback? onRetryProblem;

  /// Drops the focused Google continuation surface and shows the ordinary
  /// Google/email/wallet registration method picker.
  final VoidCallback onRevealAllRegistrationMethods;
  final Future<void> Function(GoogleAuthResult googleResult)
      onWebGoogleAuthResult;
  final ValueChanged<Object> onWebGoogleAuthError;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const methodGap = KubusSpace.s13;

    final registerMethods = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!showCompactEmailForm && problem != null) ...[
          KubusProblemLine(
            problem!,
            retryLabel: l10n.commonRetry,
            onRetry: onRetryProblem,
          ),
          const SizedBox(height: methodGap),
        ],
        if (!showCompactEmailForm && enableGoogle) ...[
          if (kIsWeb)
            GoogleSignInWebButton(
              colorScheme: colorScheme,
              isLoading: isGoogleSubmitting,
              enabled: !held,
              onBusyChanged: onGoogleBusyChanged,
              onAuthTimeout: onGoogleTimeout,
              onAuthResult: onWebGoogleAuthResult,
              onAuthError: onWebGoogleAuthError,
            )
          else
            GoogleSignInButton(
              onPressed: () async => onGooglePressed(),
              isLoading: isGoogleSubmitting,
              enabled: !held,
              colorScheme: colorScheme,
            ),
          if (enableEmail || enableWallet) SizedBox(height: methodGap),
        ],
        if (!showCompactEmailForm && enableEmail) ...[
          KubusAuthMethodButton(
            onPressed: held ? null : onShowCompactEmailForm,
            leading: const KubusIcon(KubusGlyph.mail, size: 24),
            label: l10n.authContinueWithEmail,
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
            onPressed: held ? null : onShowConnectWalletModal,
            leading: const KubusIcon(KubusGlyph.wallet, size: 24),
            label: l10n.authUseWalletInstead,
            isFullWidth: true,
          ),
        ],
        if (showCompactEmailForm) ...[
          emailFormShell,
          const AccountTermsLine(),
        ] else ...[
          const AccountTermsLine(),
        ],
      ],
    );
    final googleContinuation = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem != null) ...[
          KubusProblemLine(
            problem!,
            retryLabel: l10n.commonRetry,
            onRetry: onRetryProblem,
          ),
          const SizedBox(height: methodGap),
        ],
        GoogleSignInWebButton(
          colorScheme: colorScheme,
          isLoading: isGoogleSubmitting,
          enabled: !held,
          onBusyChanged: onGoogleBusyChanged,
          onAuthTimeout: onGoogleTimeout,
          onAuthResult: onWebGoogleAuthResult,
          onAuthError: onWebGoogleAuthError,
        ),
        const AccountTermsLine(),
        SizedBox(height: methodGap),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: held ? null : onRevealAllRegistrationMethods,
            child: Text(l10n.authShowOtherOptions),
          ),
        ),
      ],
    );

    final Widget child;
    final String childKey;
    if (showInlineWalletFlow) {
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          inlineWalletSurface,
          const AccountTermsLine(),
        ],
      );
      childKey = 'register-wallet-inline';
    } else if (showPreferredGoogleContinuation) {
      child = googleContinuation;
      childKey = 'register-google-continuation';
    } else {
      // A host's box has a fixed height; large text grows past it.
      // Held at the top: the switcher would centre the shorter column.
      child = embedded
          ? Align(
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(child: registerMethods),
            )
          : registerMethods;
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
    this.passwordVisibilityResetVersion = 0,
    required this.isSubmitting,
    required this.compact,
    required this.onBack,
    this.problem,
  });

  final String? problem;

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
  final int passwordVisibilityResetVersion;
  final bool isSubmitting;
  final bool compact;

  /// Null on a page, whose own Back leads out of the form.
  final VoidCallback? onBack;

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
          passwordVisibilityResetVersion: passwordVisibilityResetVersion,
          onSubmit: onSubmit,
          isSubmitting: isSubmitting,
          problem: problem,
          compact: compact,
          autofocusEmail: true,
          submitLabel: l10n.authContinueWithEmail,
          submittingLabel: l10n.commonWorking,
        ),
        if (onBack != null) ...[
          const SizedBox(height: KubusSpacing.sm),
          // The page around the form has the one Back; this says where it leads.
          AuthOtherWays(onPressed: onBack),
        ],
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
    required this.onSigningInChanged,
    this.back,
  });

  final ConnectWalletBack? back;
  final ValueChanged<bool> onSigningInChanged;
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
      onSigningInChanged: onSigningInChanged,
      back: back,
    );
  }
}

class AuthMethodsPanelMethodDivider extends StatelessWidget {
  const AuthMethodsPanelMethodDivider({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final resolvedLabel = label ??
        (AppConfig.allowsDestination(AppDestination.wallet)
            ? l10n.authHighlightOptionalWeb3
            : l10n.commonOr);

    return Text(resolvedLabel, style: KubusFamilyType.of(context).small);
  }
}
