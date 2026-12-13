import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/collab_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/profile_provider.dart';
import 'kubus_place.dart';

/// The places as they are now: what this visitor has, what is unread, what is
/// locked. Rebuilds [context] when any of it changes.
List<KubusIslandEntry> watchKubusIslandEntries(
  BuildContext context, {
  required Set<KubusPlace> selected,
  required bool desktop,
}) {
  final l10n = AppLocalizations.of(context)!;
  final account = context
      .select<ProfileProvider, ({bool signedIn, String? name, String? handle})>(
    (profile) => (
      signedIn: profile.isSignedIn,
      name: profile.currentUser?.displayName,
      handle: profile.currentUser?.username,
    ),
  );
  final places = resolveKubusPlaces(signedIn: account.signedIn);
  final unread = context
      .select<NotificationProvider, ({int activity, int messages, int total})>(
    (notifications) => (
      activity: notifications.unreadCount,
      messages: notifications.messageUnreadCount,
      total: notifications.totalUnreadCount,
    ),
  );
  final invites = places.contains(KubusPlace.invites)
      ? context.select<CollabProvider, int>(
          (collab) => collab.pendingInviteCount,
        )
      : 0;

  return [
    for (final place in places)
      () {
        // The desktop bell has its own square, so Community counts messages
        // there. On the phone Community is the only square and counts both.
        final (count, spoken) = switch (place) {
          KubusPlace.community when desktop => (
              unread.messages,
              l10n.desktopMessagesUnreadSemantics(unread.messages),
            ),
          KubusPlace.community => (
              unread.total,
              l10n.mobileNavCommunityUnreadSemantics(unread.total),
            ),
          KubusPlace.notifications => (
              unread.activity,
              l10n.islandNotificationsUnread(unread.activity),
            ),
          KubusPlace.invites => (invites, l10n.islandInvitesWaiting(invites)),
          _ => (0, null),
        };
        final handle = account.handle;
        return KubusIslandEntry(
          place: place,
          label: place == KubusPlace.profile && !account.signedIn
              ? (desktop ? l10n.commonSignIn : l10n.mobileNavAccount)
              : place.label(l10n),
          unread: count,
          unreadLabel: spoken,
          selected: selected.contains(place),
          lockedLabel: place.needsAccount && !account.signedIn
              ? l10n.commonSignIn
              : null,
          detail: place == KubusPlace.profile && desktop && handle != null
              ? '@$handle'
              : null,
          spokenDetail: place == KubusPlace.profile && desktop && handle != null
              ? '${account.name ?? ''} @$handle'.trim()
              : null,
        );
      }(),
  ];
}
