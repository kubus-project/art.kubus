import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/dao.dart';
import '../../utils/kubus_family_tokens.dart';
import '../avatar_widget.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_icon.dart';
import 'governance_parts.dart';
import '../../utils/token_amount_display.dart';

/// One delegate as a ruled row: portrait, name, how many trust them and their
/// voting power. The server does not measure how often they take part.
/// Pressable only for someone who may delegate.
class GovernanceDelegateRow extends StatelessWidget {
  const GovernanceDelegateRow({super.key, required this.delegate, this.onTap});

  final Delegate delegate;
  final VoidCallback? onTap;

  static String details(AppLocalizations l10n, Delegate delegate) => [
        l10n.governanceTrustCount(delegate.delegatorCount),
        '${formatTokenAmount(delegate.votingPower.toDouble())} KUB8',
        l10n.daoDelegateActiveLabel,
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final words = details(l10n, delegate);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
      child: Row(
        children: [
          ExcludeSemantics(
            child: AvatarWidget(
              wallet: delegate.address,
              displayName: delegate.name,
              avatarUrl: delegate.avatarUrl,
              radius: 24,
              cornerRadiusFactor: 0,
              fetchMissingAvatar: false,
              enableProfileNavigation: false,
              showStatusIndicator: false,
            ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusFamilyBrandText(delegate.name, style: type.rowTitle),
                Text(words, style: type.small),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: KubusSpace.s8),
            KubusIcon(
              KubusGlyph.chevron,
              size: 16,
              color: KubusFamilyColors.of(context).secondary,
              quarterTurns: 3,
            ),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GovernanceRule(),
        if (onTap == null)
          MergeSemantics(child: row)
        else
          KubusFlatTap(
            onTap: onTap!,
            semanticLabel: '${delegate.name}, $words',
            child: ExcludeSemantics(child: row),
          ),
      ],
    );
  }
}
