import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:flutter/material.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/pending_action_intent.dart';
import '../../utils/activation_copy.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_sheet.dart';
import '../google_sign_in_button.dart';
import '../home/home_parts.dart';
import '../kubus_auth_method_button.dart';
import '../kubus_button.dart';

/// What the visitor chose on the contextual activation surface.
enum ActivationGateChoice { google, email, wallet, signIn, dismissed }

/// Value-first conversion surface shown when a guest attempts an
/// identity-dependent action.
///
/// It explains what completing authentication *gives* them ("Save this artwork
/// to your collection") rather than what the app requires. Dismissing is always
/// one tap and always returns to exactly where they were — public browsing is
/// never interrupted or degraded.
Future<ActivationGateChoice> showContextualActivationSheet(
  BuildContext context, {
  required PendingActionType? actionType,
  required PendingActionTargetType? targetType,
  required String fallbackActionLabel,
  String? body,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final choice = await showKubusSheet<ActivationGateChoice>(
    context: context,
    closesWithAccount: false,
    title: ActivationCopy.gateTitle(
      l10n,
      actionType: actionType,
      targetType: targetType,
      fallbackActionLabel: fallbackActionLabel,
    ),
    builder: (_) => _ActivationChoices(
      actionKept: actionType != null,
      body: body,
    ),
  );
  return choice ?? ActivationGateChoice.dismissed;
}

class _ActivationChoices extends StatelessWidget {
  const _ActivationChoices({required this.actionKept, this.body});

  /// Whether the person pressed something that waits for the account.
  final bool actionKept;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    void choose(ActivationGateChoice choice) =>
        Navigator.of(context).pop(choice);

    final methods = <Widget>[
      if (AppConfig.isFeatureEnabled('googleAuth'))
        GoogleSignInButton(
          isLoading: false,
          colorScheme: Theme.of(context).colorScheme,
          onPressed: () async => choose(ActivationGateChoice.google),
        ),
      if (AppConfig.isFeatureEnabled('emailAuth'))
        KubusAuthMethodButton(
          label: l10n.activationGateContinueWithEmail,
          leading: const KubusIcon(KubusGlyph.mail, size: 24),
          variant: KubusButtonVariant.secondary,
          onPressed: () => choose(ActivationGateChoice.email),
        ),
      if (AppConfig.enableWeb3 && AppConfig.enableWalletConnect)
        KubusAuthMethodButton(
          label: l10n.authUseWalletInstead,
          leading: const KubusIcon(KubusGlyph.wallet, size: 24),
          variant: KubusButtonVariant.secondary,
          onPressed: () => choose(ActivationGateChoice.wallet),
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          body ??
              (actionKept
                  ? l10n.introActionBeforeMethod
                  : ActivationCopy.gateBody(l10n)),
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s21),
        for (final method in methods) ...[
          method,
          const SizedBox(height: KubusSpace.s13),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: KubusSpace.s21,
          children: [
            HomeLink(
              l10n.activationGateHaveAccount,
              () => choose(ActivationGateChoice.signIn),
              start: true,
            ),
            HomeLink(
              l10n.activationGateNotNow,
              () => choose(ActivationGateChoice.dismissed),
              start: true,
            ),
          ],
        ),
      ],
    );
  }
}
