import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/attestation.dart';
import '../providers/attestation_provider.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/kubus_family_brand.dart';
import 'common/kubus_icon.dart';
import 'home/home_parts.dart' show HomeHeading, HomeLink, HomeMessage;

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

        final type = KubusFamilyType.of(context);
        final rows = _buildRows(context, provider);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            HomeHeading(title),
            const SizedBox(height: KubusSpace.s8),
            Container(height: 1, color: KubusColorRoles.of(context).rule),
            const SizedBox(height: KubusSpace.s13),
            if ((subtitle ?? '').trim().isNotEmpty) ...<Widget>[
              KubusFamilyBrandText(subtitle!, style: type.small),
              const SizedBox(height: KubusSpace.s13),
            ],
            if (provider.isLoading && provider.attestations.isEmpty)
              HomeMessage(l10n.commonLoading)
            else if (provider.lastError != null && provider.totalCount == 0)
              HomeMessage(
                l10n.commonDidNotLoad,
                retry: () => unawaited(provider.refresh(force: true)),
              )
            else if (rows.isEmpty)
              Text(l10n.recognitionBadgePanelEmpty, style: type.body)
            else
              for (final (index, row) in rows.indexed) ...<Widget>[
                if (index > 0) const SizedBox(height: KubusSpace.s8),
                row,
              ],
          ],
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

    final rows = _buildRows(context, provider);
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

  List<Widget> _buildRows(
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
}
