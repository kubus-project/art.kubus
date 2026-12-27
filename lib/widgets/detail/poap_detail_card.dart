import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_link.dart';
import 'detail_shell_components.dart';
import '../common/kubus_stock_icon.dart';

/// A claimable attendance record within its event or exhibition columns.
/// [code] is an internal identifier and is never shown as page copy.
class PoapDetailCard extends StatelessWidget {
  final String title;
  final String? description;
  final String? code;
  final String? iconUrl;
  final String? rarityLabel;
  final String? rewardLabel;
  final String? stateLabel;
  final String? eligibilityLabel;
  final String? eligibilityHint;
  final String? signedOutHint;
  final List<DetailContextItem> contextItems;
  final bool isClaimed;
  final bool canClaim;
  final bool isClaiming;
  final VoidCallback? onClaim;
  final String claimActionLabel;
  final String claimingActionLabel;

  const PoapDetailCard({
    super.key,
    required this.title,
    this.description,
    this.code,
    this.iconUrl,
    this.rarityLabel,
    this.rewardLabel,
    this.stateLabel,
    this.eligibilityLabel,
    this.eligibilityHint,
    this.signedOutHint,
    this.contextItems = const <DetailContextItem>[],
    this.isClaimed = false,
    this.canClaim = false,
    this.isClaiming = false,
    this.onClaim,
    required this.claimActionLabel,
    required this.claimingActionLabel,
  });

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    // One word for where the visitor stands, and none when the sentence below
    // already says it.
    final hasHint = (eligibilityHint ?? '').trim().isNotEmpty;
    final standing = isClaimed
        ? (stateLabel ?? eligibilityLabel)
        : hasHint
            ? null
            : (eligibilityLabel ?? stateLabel);
    final facts = <String>[
      for (final value in [standing, rarityLabel, rewardLabel])
        if (value != null && value.trim().isNotEmpty) value.trim(),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _IconBlock(iconUrl: iconUrl),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KubusFamilyBrandText(title, style: type.rowTitle),
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: KubusSpace.s8),
                    for (final fact in facts)
                      KubusFamilyBrandText(fact, style: type.smallStrong),
                  ],
                ],
              ),
            ),
          ],
        ),
        if ((description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusFamilyBrandText(description!.trim(), style: type.body),
        ],
        if ((eligibilityHint ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusFamilyBrandText(
            eligibilityHint!.trim(),
            style: type.body.copyWith(color: colors.secondary),
          ),
        ],
        if ((signedOutHint ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusFamilyBrandText(
            signedOutHint!.trim(),
            style: type.body.copyWith(color: colors.secondary),
          ),
        ],
        if (contextItems
            .where((item) => item.value.trim().isNotEmpty)
            .isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          DetailContextCluster(compact: true, items: contextItems),
        ],
        if (canClaim && onClaim != null) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusFlatLink(
            onPressed: isClaiming ? null : onClaim,
            icon: isClaiming ? Icons.hourglass_top : Icons.verified_outlined,
            label: isClaiming ? claimingActionLabel : claimActionLabel,
          ),
        ],
      ],
    );
  }
}

class _IconBlock extends StatelessWidget {
  const _IconBlock({this.iconUrl});

  final String? iconUrl;

  @override
  Widget build(BuildContext context) {
    final resolved = MediaUrlResolver.resolve(iconUrl);

    return SizedBox.square(
      dimension: KubusSpace.s55,
      child: resolved != null && resolved.trim().isNotEmpty
          ? Image.network(
              resolved,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _fallbackIcon(context),
            )
          : _fallbackIcon(context),
    );
  }

  Widget _fallbackIcon(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return ColoredBox(
      color: colors.offset,
      child: Center(
        child: KubusStockIcon(
          Icons.verified_outlined,
          size: 24,
          color: colors.secondary,
        ),
      ),
    );
  }
}
