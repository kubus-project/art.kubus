import 'dart:async';

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/attestation.dart';
import '../providers/attestation_provider.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/kubus_flat_panel.dart';
import 'common/kubus_icon.dart';
import 'home/home_parts.dart' show HomeLink;

class AttestationBadgePanel extends StatelessWidget {
  const AttestationBadgePanel({
    super.key,
    required this.title,
    this.subtitle,
    this.compact = false,
    this.profileSection = false,
  });

  final String title;
  final String? subtitle;
  final bool compact;
  final bool profileSection;

  @override
  Widget build(BuildContext context) {
    return Consumer<AttestationProvider>(
      builder: (context, provider, _) {
        final l10n = AppLocalizations.of(context)!;
        if (profileSection) return _buildProfileSection(context, provider);

        final roles = KubusColorRoles.of(context);
        final scheme = Theme.of(context).colorScheme;

        Widget child;
        if (provider.isLoading && provider.attestations.isEmpty) {
          child = const Center(
            child: SizedBox(
              height: 20,
              width: 20,
              child: InlineLoading(tileSize: 4),
            ),
          );
        } else {
          final badges = _buildBadges(context, provider);
          child = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: KubusSpacing.sm,
                runSpacing: KubusSpacing.sm,
                children: badges,
              ),
              if (provider.lastError != null &&
                  provider.totalCount == 0) ...<Widget>[
                const SizedBox(height: KubusSpacing.sm),
                Text(
                  l10n.recognitionBadgePanelLoadFailed,
                  style: KubusTextStyles.detailCaption.copyWith(
                    color: scheme.error.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ],
          );
        }

        return KubusFlatPanel(
          borderRadius: BorderRadius.circular(KubusRadius.surface),
          padding: EdgeInsets.all(compact ? KubusSpacing.md : KubusSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  // The title names the panel; every badge below carries its
                  // own glyph, so the header needs no icon tile of its own.
                  Expanded(
                    child: Text(
                      title,
                      style: KubusTextStyles.detailCardTitle.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (provider.totalCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KubusSpacing.sm,
                        vertical: KubusSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: roles.active.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(KubusRadius.xl),
                        border: KubusBorders.contextTile(roles.active),
                      ),
                      child: Text(
                        '${provider.totalCount}',
                        style: KubusTextStyles.compactBadge.copyWith(
                          color: roles.foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                const SizedBox(height: KubusSpacing.xs),
                Text(
                  subtitle!,
                  style: KubusTextStyles.detailCaption.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.68),
                  ),
                ),
              ],
              const SizedBox(height: KubusSpacing.sm),
              child,
            ],
          ),
        );
      },
    );
  }

  Widget _buildProfileSection(
    BuildContext context,
    AttestationProvider provider,
  ) {
    final type = KubusFamilyType.of(context);
    if (provider.isLoading) {
      return const SizedBox.shrink();
    }
    if (provider.totalCount == 0) {
      if (provider.lastError == null) return const SizedBox.shrink();
      final l10n = AppLocalizations.of(context)!;
      return Wrap(
        spacing: KubusSpace.s13,
        runSpacing: KubusSpace.s8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(l10n.commonDidNotLoad, style: type.small),
          HomeLink(
            l10n.commonRetry,
            () => unawaited(provider.refresh(force: true)),
            start: true,
          ),
        ],
      );
    }

    final rows = _buildProfileBadges(context, provider);
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: type.section),
        const SizedBox(height: KubusSpace.s13),
        for (var index = 0; index < rows.length; index++) ...<Widget>[
          rows[index],
          if (index + 1 < rows.length) const SizedBox(height: KubusSpace.s8),
        ],
      ],
    );
  }

  List<Widget> _buildProfileBadges(
    BuildContext context,
    AttestationProvider provider,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final badges = <Widget>[];

    void addBadge({
      required String label,
      required int count,
      required KubusGlyph icon,
    }) {
      if (count <= 0) return;
      badges.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            KubusIcon(icon, size: 21),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Text(
                '$label · $count',
                style: KubusFamilyType.of(context).body,
              ),
            ),
          ],
        ),
      );
    }

    addBadge(
      label: l10n.recognitionBadgePanelAttendance,
      count: provider.countByType(AttestationType.attendance),
      icon: KubusGlyph.event,
    );
    addBadge(
      label: l10n.recognitionBadgePanelParticipation,
      count: provider.countByType(AttestationType.participationProof),
      icon: KubusGlyph.community,
    );
    addBadge(
      label: l10n.recognitionBadgePanelApproval,
      count: provider.countByType(AttestationType.approval),
      icon: KubusGlyph.verified,
    );
    addBadge(
      label: l10n.recognitionBadgePanelCuratorial,
      count: provider.countByType(AttestationType.curatorial),
      icon: KubusGlyph.artwork,
    );
    addBadge(
      label: l10n.recognitionBadgePanelInstitutional,
      count: provider.countByType(AttestationType.institutional),
      icon: KubusGlyph.institution,
    );
    addBadge(
      label: l10n.recognitionBadgePanelCollectibleProof,
      count: provider.countByType(AttestationType.collectibleProof),
      icon: KubusGlyph.award,
    );
    addBadge(
      label: l10n.recognitionBadgePanelMinted,
      count: provider.mintedCount,
      icon: KubusGlyph.token,
    );

    return badges;
  }

  List<Widget> _buildBadges(
      BuildContext context, AttestationProvider provider) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final badges = <Widget>[];

    void addBadge({
      required String label,
      required int count,
      required IconData icon,
      required Color color,
    }) {
      if (count <= 0) return;
      badges.add(_AttestationChip(
        label: '$label · $count',
        icon: icon,
        color: color,
      ));
    }

    addBadge(
      label: l10n.recognitionBadgePanelAttendance,
      count: provider.countByType(AttestationType.attendance),
      icon: Icons.place_outlined,
      color: roles.statBlue,
    );
    addBadge(
      label: l10n.recognitionBadgePanelParticipation,
      count: provider.countByType(AttestationType.participationProof),
      icon: Icons.event_available_outlined,
      color: roles.statTeal,
    );
    addBadge(
      label: l10n.recognitionBadgePanelApproval,
      count: provider.countByType(AttestationType.approval),
      icon: Icons.task_alt,
      color: roles.positiveAction,
    );
    addBadge(
      label: l10n.recognitionBadgePanelCuratorial,
      count: provider.countByType(AttestationType.curatorial),
      icon: Icons.auto_awesome_outlined,
      color: roles.statAmber,
    );
    addBadge(
      label: l10n.recognitionBadgePanelInstitutional,
      count: provider.countByType(AttestationType.institutional),
      icon: Icons.account_balance_outlined,
      color: roles.web3InstitutionAccent,
    );
    addBadge(
      label: l10n.recognitionBadgePanelCollectibleProof,
      count: provider.countByType(AttestationType.collectibleProof),
      icon: Icons.collections_bookmark_outlined,
      color: roles.web3MarketplaceAccent,
    );
    addBadge(
      label: l10n.recognitionBadgePanelMinted,
      count: provider.mintedCount,
      icon: Icons.verified,
      color: roles.web3MarketplaceAccent,
    );

    if (badges.isEmpty) {
      return <Widget>[
        Text(
          l10n.recognitionBadgePanelEmpty,
          style: KubusTextStyles.detailCaption.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.68),
          ),
        ),
      ];
    }

    return badges;
  }
}

class _AttestationChip extends StatelessWidget {
  const _AttestationChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpacing.sm,
        vertical: KubusSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(KubusRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: KubusSpacing.xs),
          Text(
            label,
            style: KubusTextStyles.detailCaption.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
