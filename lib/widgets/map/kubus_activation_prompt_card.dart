import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/onboarding_completion_navigation.dart';
import '../../models/protected_action_requirements.dart';
import '../../providers/activation_prompt_provider.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_map_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../kubus_button.dart';

/// Non-blocking invitation to create an account, shown after a visitor has
/// demonstrated interest.
///
/// Renders nothing until [ActivationPromptProvider] arms it. It is a card, not
/// a modal: the map stays interactive everywhere except the card's own surface
/// (callers wrap it in a map overlay blocker), and callers position it so it
/// never covers map attribution or the primary controls.
class KubusActivationPromptCard extends StatefulWidget {
  const KubusActivationPromptCard({super.key, this.maxWidth = 420});

  final double maxWidth;

  @override
  State<KubusActivationPromptCard> createState() =>
      _KubusActivationPromptCardState();
}

class _KubusActivationPromptCardState extends State<KubusActivationPromptCard> {
  bool _reported = false;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ActivationPromptProvider>();
    if (!provider.shouldPrompt) {
      _reported = false;
      return const SizedBox.shrink();
    }

    if (!_reported) {
      _reported = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) provider.markPresented();
      });
    }

    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final sideInset = MediaQuery.sizeOf(context).width < KubusGrid.tabletFrom
        ? KubusSpace.s21
        : KubusSpacing.md;

    return Semantics(
      container: true,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.maxWidth),
          // A square block on the ground with the family's offset, like the
          // map panels; the prompt is no sheet over the map.
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: sideInset),
            child: KubusOffsetBlock(
              child: Material(
                color: colors.ground,
                shape: Border.all(color: colors.offset, width: 2),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KubusSpace.s21,
                    KubusSpace.s8,
                    KubusSpace.s8,
                    KubusSpace.s21,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.only(top: KubusSpace.s13),
                              child: KubusFamilyBrandText(
                                l10n.activationPromptTitle,
                                style: type.rowTitle,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: provider.dismiss,
                            icon: const KubusIcon(KubusGlyph.close, size: 20),
                            tooltip: l10n.activationPromptDismiss,
                            color: colors.ink,
                            constraints: const BoxConstraints(
                              minWidth: KubusMapMetrics.mobileControlSize,
                              minHeight: KubusMapMetrics.mobileControlSize,
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: KubusSpace.s13),
                        child: KubusFamilyBrandText(
                          l10n.activationPromptBody,
                          style: type.body.copyWith(color: colors.secondary),
                        ),
                      ),
                      const SizedBox(height: KubusSpace.s21),
                      Padding(
                        padding: const EdgeInsets.only(right: KubusSpace.s13),
                        child: KubusButton(
                          form: true,
                          isFullWidth: true,
                          label: l10n.activationPromptCta,
                          onPressed: () async {
                            final navigator = Navigator.of(context);
                            await provider.accept();
                            // This is proactive account acquisition, not a
                            // legacy standalone registration detour. Map
                            // browsing remains public; accepting the
                            // invitation creates an account (and verifies its
                            // email) and nothing else: no role, profile,
                            // wallet or permissions. Completion pops back to
                            // the map the visitor was exploring.
                            await navigator.pushNamed(
                              '/onboarding',
                              arguments: <String, Object?>{
                                'initialStepId': 'account',
                                'completionRoute': '/map',
                                'makesAccount': true,
                                'requirements': ProtectedActionRequirements
                                    .accountOnly.storageValue,
                                'completionNavigation':
                                    OnboardingCompletionNavigation
                                        .returnToOrigin.storageValue,
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
