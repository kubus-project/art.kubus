import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/community_group.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';

/// The Groups tab's two lists: the groups the caller belongs to or owns, then
/// public groups the caller can still join. A group moves from the second list
/// to the first when its membership changes, because both lists are derived
/// from the same directory state.
class CommunityGroupSections extends StatelessWidget {
  const CommunityGroupSections({
    super.key,
    required this.joinedGroups,
    required this.discoverableGroups,
    required this.cardBuilder,
    this.flat = false,
  });

  final List<CommunityGroupSummary> joinedGroups;
  final List<CommunityGroupSummary> discoverableGroups;
  final Widget Function(CommunityGroupSummary group) cardBuilder;

  /// The phone Feed's section heads: the phone h3, 21/800, set apart from the
  /// 17/600 names under them by size and space. Desktop keeps its own.
  final bool flat;

  /// 34 px (the group gap, contract 4.3) above a section head: the search
  /// field over the first one leaves 16, a group row over the second one 21.
  static const double _flatLeadGap = 34 - KubusSpacing.md;
  static const double _flatSectionGap = 34 - KubusSpace.s21;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (flat) const SizedBox(height: _flatLeadGap),
        if (joinedGroups.isNotEmpty) ...[
          _GroupSectionTitle(
            title: l10n.communityGroupsJoinedSectionTitle,
            flat: flat,
          ),
          ...joinedGroups.map(cardBuilder),
        ],
        if (joinedGroups.isNotEmpty && discoverableGroups.isNotEmpty)
          SizedBox(height: flat ? _flatSectionGap : KubusSpacing.md),
        if (discoverableGroups.isNotEmpty) ...[
          _GroupSectionTitle(
            title: l10n.communityGroupsDiscoverSectionTitle,
            flat: flat,
          ),
          ...discoverableGroups.map(cardBuilder),
        ],
      ],
    );
  }
}

class _GroupSectionTitle extends StatelessWidget {
  const _GroupSectionTitle({required this.title, required this.flat});

  final String title;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      // Heading to text is 21 px on the flat surfaces (contract 4.3).
      padding: EdgeInsets.only(bottom: flat ? 21 : KubusSpacing.sm),
      child: Semantics(
        container: true,
        header: true,
        child: Text(
          title,
          style: flat
              ? KubusTextStyles.flatSectionHead.copyWith(
                  color: KubusColorRoles.of(context).foreground,
                )
              : KubusTextStyles.sectionTitle.copyWith(
                  color: scheme.onSurface,
                ),
        ),
      ),
    );
  }
}
