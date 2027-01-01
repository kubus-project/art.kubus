import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../core/page_address.dart';
import '../../models/collab_invite.dart';
import '../../providers/collab_provider.dart';
import '../../providers/profile_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/profile_handle.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/common/kubus_flat_link.dart';
import '../../widgets/common/kubus_personal_page.dart';
import '../../widgets/common/kubus_empty_state.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/states/kubus_product_states.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

/// Collaboration inbox: pending invitations to help manage an event,
/// exhibition, artwork or collection.
///
/// Each invitation states what it is (INVITATION · entity type), who sent
/// it, the role offered and when it arrived or expires. Actions follow the
/// product grammar: Accept (primary), Decline (secondary), View (quiet).
/// This is actionable collaboration state, so it is not styled as a generic
/// notification row.
class InvitesInboxScreen extends StatefulWidget implements DesktopStripTitle {
  final bool embedded;

  const InvitesInboxScreen({super.key, this.embedded = false});

  @override
  String desktopStripTitle(BuildContext context) =>
      AppLocalizations.of(context)!.profileInvitesTooltip;

  @override
  State<InvitesInboxScreen> createState() => _InvitesInboxScreenState();
}

class _InvitesInboxScreenState extends State<InvitesInboxScreen>
    with KubusPageAddress<InvitesInboxScreen> {
  @override
  String get pageAddress => '/invites';

  final Set<String> _busy = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh();
    });
  }

  Future<void> _refresh() async {
    final profile = context.read<ProfileProvider?>();
    // The invitations follow the account.
    if (profile?.isAccountUnread ?? false) return profile!.readAccountAgain();
    final provider = context.read<CollabProvider>();
    try {
      await provider.refreshInvites();
    } catch (_) {
      // Provider keeps error state.
    }
  }

  void _signIn() {
    Navigator.of(context).pushNamed('/sign-in');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final provider = context.watch<CollabProvider>();
    final profile = context.watch<ProfileProvider?>();
    final unread = profile?.isAccountUnread ?? false;
    final loading = provider.isLoading || (profile?.isAccountArriving ?? false);

    final invites =
        provider.invitesInbox.where((i) => i.isPending).toList(growable: false);
    // Classified from the caught failure (HTTP status or transport error),
    // never from the provider's display string, and never shown raw.
    final loadError = provider.invitesError;
    final hasError = loadError != null;
    // A session that was refused asks to sign in; every other failed read is
    // the family's one line.
    Widget failure({required bool compact}) =>
        classifyKubusFailure(loadError) == KubusFailureKind.authentication
            ? KubusStateView.fromError(loadError,
                compact: compact,
                scrolls: false,
                onRetry: _refresh,
                onSignIn: _signIn)
            : HomeMessage(l10n.commonDidNotLoad, retry: _refresh);

    final children = <Widget>[
      // An empty page says one sentence, so the intro waits for invitations.
      if (invites.isNotEmpty) ...[
        Text(l10n.collabInboxIntro, style: type.body),
        const SizedBox(height: KubusSpace.s34),
      ],
      if (hasError && invites.isNotEmpty) ...[
        failure(compact: true),
        const SizedBox(height: KubusSpace.s21),
      ],
      if (unread && invites.isEmpty)
        HomeMessage(l10n.commonDidNotLoad, retry: _refresh)
      else if (loading && invites.isEmpty)
        const KubusSectionLoading(rows: 3, rowHeight: 132)
      else if (hasError && invites.isEmpty)
        failure(compact: false)
      else if (invites.isEmpty)
        // Pull-to-refresh remains available on the empty state.
        KubusEmptyState(
          message: l10n.collabEmptyTitle,
          actionLabel: l10n.collabEmptyAction,
          onAction: () => openCommunityDiscovery(context),
        )
      else
        for (final (i, invite) in invites.indexed) ...[
          if (i > 0) const SizedBox(height: KubusSpace.s34),
          InviteRow(
            invite: invite,
            isBusy: _busy.contains(invite.id),
            onAccept: () => _accept(invite),
            onDecline: () => _decline(invite),
            onOpen: () => _openEntity(invite),
          ),
        ],
    ];

    return KubusPersonalPage(
      title: l10n.profileInvitesTooltip,
      place: KubusPlace.invites,
      embedded: widget.embedded,
      onRefresh: _refresh,
      desktopContent: invites.isEmpty && !unread && !loading && !hasError
          ? KubusEmptyState(
              message: l10n.collabEmptyTitle,
              actionLabel: l10n.collabEmptyAction,
              onAction: () => openCommunityDiscovery(context),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
      children: children,
    );
  }

  Future<void> _runAction(
    CollabInvite invite,
    Future<void> Function() action, {
    required String success,
    required String failure,
  }) async {
    if (_busy.contains(invite.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    final generation = context.read<CollabProvider>().sessionGeneration;
    setState(() => _busy.add(invite.id));
    try {
      await action();
      if (!mounted ||
          generation != context.read<CollabProvider>().sessionGeneration) {
        return;
      }
      messenger.showKubusSnackBar(SnackBar(content: Text(success)));
    } catch (_) {
      if (!mounted ||
          generation != context.read<CollabProvider>().sessionGeneration) {
        return;
      }
      messenger.showKubusSnackBar(
        SnackBar(content: Text(failure)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy.remove(invite.id));
    }
  }

  Future<void> _accept(CollabInvite invite) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<CollabProvider>();
    return _runAction(
      invite,
      () => provider.acceptInvite(invite.id),
      success: l10n.collabAcceptedToast,
      failure: l10n.collabAcceptFailedToast,
    );
  }

  Future<void> _decline(CollabInvite invite) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<CollabProvider>();
    return _runAction(
      invite,
      () => provider.declineInvite(invite.id),
      success: l10n.collabDeclinedToast,
      failure: l10n.collabDeclineFailedToast,
    );
  }

  void _openEntity(CollabInvite invite) {
    final type = invite.entityType.trim().toLowerCase();
    final id = invite.entityId;

    void cannotOpen() {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content:
              Text(AppLocalizations.of(context)!.collabCannotOpenItemToast),
        ),
      );
    }

    if (id.trim().isEmpty) {
      cannotOpen();
      return;
    }

    if (type == 'events' || type == 'event') {
      unawaited(
        CreatorShellNavigation.openEventDetailWorkspace(
          context,
          eventId: id,
        ),
      );
      return;
    }

    if (type == 'exhibitions' || type == 'exhibition') {
      unawaited(
        CreatorShellNavigation.openExhibitionDetailWorkspace(
          context,
          exhibitionId: id,
        ),
      );
      return;
    }

    if (type == 'artworks' || type == 'artwork') {
      openArtwork(context, id, source: 'collab_invite');
      return;
    }

    if (type == 'collections' || type == 'collection') {
      unawaited(
        CreatorShellNavigation.openCollectionDetailWorkspace(
          context,
          collectionId: id,
        ),
      );
      return;
    }

    cannotOpen();
  }
}

/// One pending invitation.
class InviteRow extends StatelessWidget {
  const InviteRow({
    super.key,
    required this.invite,
    required this.onAccept,
    required this.onDecline,
    required this.onOpen,
    this.isBusy = false,
  });

  final CollabInvite invite;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onOpen;
  final bool isBusy;

  static String entityLabel(AppLocalizations l10n, String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'events':
      case 'event':
        return l10n.collabEntityEvent;
      case 'exhibitions':
      case 'exhibition':
        return l10n.collabEntityExhibition;
      case 'artworks':
      case 'artwork':
        return l10n.collabEntityArtwork;
      case 'collections':
      case 'collection':
        return l10n.collabEntityCollection;
      default:
        return l10n.collabEntityItem;
    }
  }

  static String roleLabel(AppLocalizations l10n, String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'admin':
        return l10n.collabRoleAdmin;
      case 'publisher':
        return l10n.collabRolePublisher;
      case 'editor':
        return l10n.collabRoleEditor;
      case 'curator':
        return l10n.collabRoleCurator;
      case 'viewer':
      default:
        return l10n.collabRoleViewer;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final material = MaterialLocalizations.of(context);
    final invitedBy = invite.invitedBy;

    final displayName = (invitedBy?.displayName ?? '').trim();
    final username = ProfileHandle.normalize(invitedBy?.username);
    final senderName = displayName.isNotEmpty
        ? displayName
        : (username ?? l10n.collabUnknownSender);
    final seed = (invitedBy?.walletAddress ??
            invitedBy?.username ??
            invitedBy?.id ??
            senderName)
        .toString();
    final entity = entityLabel(l10n, invite.entityType);
    final role = roleLabel(l10n, invite.role);

    final dates = <String>[
      if (invite.createdAt != null)
        l10n.collabInviteReceived(
            material.formatMediumDate(invite.createdAt!.toLocal())),
      if (invite.expiresAt != null)
        l10n.collabInviteExpires(
            material.formatMediumDate(invite.expiresAt!.toLocal())),
    ];

    return Semantics(
      container: true,
      label: l10n.collabInviteSemantic(entity, role, senderName),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KubusIdentityAvatar(
                  avatarUrl: invitedBy?.avatarUrl,
                  wallet: seed,
                  subjectId: invite.invitedByUserId,
                  radius: 22,
                  allowFabricatedFallback: true,
                  enableProfileNavigation: false,
                ),
                const SizedBox(width: KubusSpace.s13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.collabInviteFrom(senderName),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: type.rowTitle),
                      Text('${l10n.collabInviteNotion} · $entity',
                          style: type.small),
                      Text(l10n.collabInviteRole(role),
                          style: type.small.copyWith(color: colors.ink)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (dates.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(dates.join('  ·  '), style: type.small),
          ],
          const SizedBox(height: KubusSpace.s13),
          Wrap(
            spacing: KubusSpace.s8,
            runSpacing: KubusSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              KubusButton(
                onPressed: isBusy ? null : onAccept,
                isLoading: isBusy,
                label: l10n.collabAccept,
                form: true,
              ),
              KubusButton(
                onPressed: isBusy ? null : onDecline,
                label: l10n.collabDecline,
                form: true,
                variant: KubusButtonVariant.secondary,
              ),
              // A text action is underlined (R64); where it starts a line
              // it stands on the edge.
              KubusFlatLink(
                onPressed: onOpen,
                label: l10n.commonView,
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
