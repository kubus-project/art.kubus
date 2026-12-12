import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/community_group.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';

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

  /// The phone Feed's list heads: Sofia Sans 17/600. Desktop keeps its own.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (joinedGroups.isNotEmpty) ...[
          _GroupSectionTitle(
            title: l10n.communityGroupsJoinedSectionTitle,
            flat: flat,
          ),
          ...joinedGroups.map(cardBuilder),
        ],
        if (joinedGroups.isNotEmpty && discoverableGroups.isNotEmpty)
          const SizedBox(height: KubusSpacing.md),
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
      padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
      child: Text(
        title,
        style: flat
            ? KubusTextStyles.flatListHead.copyWith(
                color: KubusColorRoles.of(context).foreground,
              )
            : KubusTextStyles.sectionTitle.copyWith(
                color: scheme.onSurface,
              ),
      ),
    );
  }
}
