import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/community_group.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_session.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_glyph.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_pressable.dart';
import '../home/home_parts.dart' show HomeLink, HomePhoto;
import '../inline_loading.dart';

/// Names one membership change in the feed's `busy` set: whose it is and which
/// group. Asked with anything else, a card never shows that it is under way.
String communityMembershipKey(
  CommunityHubProvider hub,
  CommunityGroupSummary group,
) =>
    '${hub.session}:${group.id}';

/// Join or leave from a group card. A guest is asked for an account first, as
/// on the group page. [busy] belongs to the feed, so a rebuilt card cannot
/// start a second request.
Future<void> toggleCommunityGroupMembership(
  BuildContext context,
  CommunityGroupSummary group, {
  required String sourceScreen,
  required Set<String> busy,
  required VoidCallback onBusyChanged,
  required VoidCallback onFailed,
}) async {
  if (!group.isMember && !group.isOwner) {
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      requirements: ProtectedActionRequirements.accountOnly,
      actionLabel: AppLocalizations.of(context)!.commonJoin,
      returnRoute: '/community',
      sourceScreen: sourceScreen,
    );
    if (!context.mounted || !authenticated) return;
  }
  final hub = context.read<CommunityHubProvider>();
  final fence = CommunitySessionFence(hub);
  final key = communityMembershipKey(hub, group);
  if (!busy.add(key)) return;
  onBusyChanged();
  try {
    await hub.changeMembership(group);
  } catch (e) {
    if (!fence.isCurrent) return;
    if (kDebugMode) {
      debugPrint('$sourceScreen: failed to update group membership: $e');
    }
    if (context.mounted) onFailed();
  } finally {
    busy.remove(key);
    if (context.mounted) onBusyChanged();
  }
}

class CommunityGroupCard extends StatelessWidget {
  const CommunityGroupCard({
    super.key,
    required this.group,
    required this.onOpenGroupFeed,
    this.onToggleMembership,
    this.isMembershipActionInFlight = false,
  });

  final CommunityGroupSummary group;
  final VoidCallback onOpenGroupFeed;
  final VoidCallback? onToggleMembership;
  final bool isMembershipActionInFlight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final groupName =
        group.name.trim().isEmpty ? l10n.commonGroup : group.name.trim();
    final visibility = group.isPublic ? l10n.commonPublic : l10n.commonPrivate;
    final facts = group.memberCount > 0
        ? '$visibility · ${l10n.commonMembersCount(group.memberCount)}'
        : visibility;
    final about = _about(l10n);
    final actionBelow = MediaQuery.textScalerOf(context).scale(15) > 20;

    Widget membership() {
      if (group.isOwner || onToggleMembership == null) {
        return Text(
          _membershipLabel(l10n),
          style: KubusFamilyType.of(context).control,
        );
      }
      if (isMembershipActionInFlight) {
        return InlineLoading.square(
          size: 20,
          tileSize: 4,
          color: roles.active,
          semanticLabel: l10n.commonLoading,
        );
      }
      return HomeLink(
        _membershipLabel(l10n),
        onToggleMembership!,
        icon: group.isMember ? KubusGlyph.check : KubusGlyph.add,
        start: true,
        semanticLabel: '${_membershipLabel(l10n)} $groupName',
      );
    }

    final openGroup = KubusPressable(
      label: [groupName, facts, if (about != null) about].join(', '),
      onPressed: onOpenGroupFeed,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.square(
            dimension: 48,
            child: HomePhoto(group.coverImage, glyph: KubusGlyph.community),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusFamilyBrandText(
                  groupName,
                  style: KubusTextStyles.flatListHead.copyWith(
                    color: roles.foreground,
                  ),
                ),
                const SizedBox(height: KubusSpace.s8),
                Text(
                  facts,
                  style: KubusTypography.content(
                    fontSize: 15,
                    height: 1.45,
                    color: roles.foregroundMuted,
                  ),
                ),
                if (about != null) ...[
                  const SizedBox(height: KubusSpace.s8),
                  KubusFamilyBrandText(
                    about,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: KubusTypography.content(
                      fontSize: 15,
                      height: 1.45,
                      color: roles.foreground,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: openGroup),
              if (!actionBelow) ...[
                const SizedBox(width: KubusSpace.s13),
                membership(),
              ],
            ],
          ),
          if (actionBelow)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 48 + KubusSpace.s13,
                top: KubusSpace.s8,
              ),
              child: membership(),
            ),
        ],
      ),
    );
  }

  /// What helps at this row: a member sees what is new in the group, everybody
  /// else what the group is about. Where one is missing the other stands.
  String? _about(AppLocalizations l10n) {
    final post = group.latestPost;
    final said = post?.content?.trim() ?? '';
    final at = post?.createdAt;
    final latest = said.isEmpty
        ? ''
        : at == null
            ? said
            : '${KubusDateFormat.relative(l10n, at)} · $said';
    final description = group.description?.trim() ?? '';
    final lines = group.isMember || group.isOwner
        ? [latest, description]
        : [description, latest];
    for (final line in lines) {
      if (line.isNotEmpty) return line;
    }
    return null;
  }

  String _membershipLabel(AppLocalizations l10n) {
    if (group.isOwner) return l10n.commonOwner;
    if (group.isMember) return l10n.commonJoined;
    return l10n.commonJoin;
  }
}
