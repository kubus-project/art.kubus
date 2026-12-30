import 'package:flutter/widgets.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../common/kubus_glyph.dart';

/// The three headings of the open island.
enum KubusPlaceGroup {
  places,
  yours,
  labs;

  String label(AppLocalizations l10n) => switch (this) {
        places => l10n.islandGroupPlaces,
        yours => l10n.islandGroupYours,
        labs => l10n.islandGroupLabs,
      };
}

/// Everywhere the island leads, in its order.
///
/// The first five are the island itself on every size; their order is the tab
/// order of the phone shell.
enum KubusPlace {
  map(KubusGlyph.map, KubusPlaceGroup.places, route: '/explore'),
  ar(KubusGlyph.ar, KubusPlaceGroup.places, route: '/ar'),
  community(KubusGlyph.community, KubusPlaceGroup.places, route: '/community'),
  home(KubusGlyph.home, KubusPlaceGroup.places, route: '/home'),
  profile(KubusGlyph.profile, KubusPlaceGroup.places),
  studio(
    KubusGlyph.studio,
    KubusPlaceGroup.yours,
    route: '/artist-studio',
    needsAccount: true,
  ),
  institution(
    KubusGlyph.institution,
    KubusPlaceGroup.yours,
    route: '/institution',
    needsAccount: true,
  ),
  node(
    KubusGlyph.node,
    KubusPlaceGroup.yours,
    route: '/kubus-node',
    needsAccount: true,
  ),
  saved(KubusGlyph.save, KubusPlaceGroup.yours, needsAccount: true),
  invites(KubusGlyph.invite, KubusPlaceGroup.yours),
  notifications(KubusGlyph.bell, KubusPlaceGroup.yours),
  settings(KubusGlyph.settings, KubusPlaceGroup.yours),
  wallet(KubusGlyph.wallet, KubusPlaceGroup.labs, route: '/wallet'),
  editions(
    KubusGlyph.artwork,
    KubusPlaceGroup.labs,
    route: '/marketplace',
    needsAccount: true,
  ),
  governance(
    KubusGlyph.community,
    KubusPlaceGroup.labs,
    route: '/governance',
    needsAccount: true,
  );

  const KubusPlace(
    this.glyph,
    this.group, {
    this.route,
    this.needsAccount = false,
  });

  final KubusGlyph glyph;
  final KubusPlaceGroup group;

  /// The desktop shell's route, for a place that is a page of its own there.
  final String? route;

  /// A signed-out visitor sees it with a lock; pressing it opens sign-in.
  final bool needsAccount;

  /// The island at rest.
  static const List<KubusPlace> main = [map, ar, community, home, profile];

  /// The second island on desktop.
  static const List<KubusPlace> beside = [
    notifications,
    invites,
    saved,
    settings,
    wallet,
  ];

  /// What the upright menu marks for a page of [place]: its own square, or
  /// Profile's where it has none there.
  static Set<KubusPlace> lit(KubusPlace? place) => {
        if (place != null) ...{
          place,
          if (!main.contains(place) && !beside.contains(place)) profile,
        },
      };

  /// The place that is current while the desktop shell shows [route].
  static KubusPlace ofRoute(String route) => switch (route) {
        '/explore' => map,
        '/ar' => ar,
        '/community' || '/messages' => community,
        // What is one's own, or not among the five, belongs to Profile.
        '/artist-studio' ||
        '/institution' ||
        '/kubus-node' ||
        '/marketplace' ||
        '/governance' ||
        '/wallet' =>
          profile,
        _ => home,
      };

  String label(AppLocalizations l10n) => switch (this) {
        map => l10n.mobileNavMap,
        ar => l10n.mobileNavAr,
        community => l10n.mobileNavCommunity,
        home => l10n.mobileNavHome,
        profile => l10n.mobileNavProfile,
        studio => l10n.islandStudio,
        institution => l10n.islandInstitution,
        node => l10n.desktopShellNavNode,
        saved => l10n.islandSaved,
        invites => l10n.profileInvitesTooltip,
        notifications => l10n.commonNotifications,
        settings => l10n.navigationScreenSettings,
        wallet => l10n.navigationScreenWallet,
        editions => l10n.desktopShellNavTrade,
        governance => l10n.islandGovernance,
      };
}

/// The places this build and this visitor have. Pure, so the rules can be
/// tested without a shell.
///
/// Creator and institution work is never hidden by role: each workspace checks
/// its own access, and a person can be both.
List<KubusPlace> resolveKubusPlaces({
  required bool signedIn,
  bool? web3,
  bool? nodes,
  bool? invites,
}) {
  final hasNodes = nodes ?? AppConfig.isFeatureEnabled('availabilityNodes');
  final hasInvites = invites ?? AppConfig.isFeatureEnabled('collabInvites');
  return [
    for (final place in KubusPlace.values)
      if (switch (place) {
        KubusPlace.node => hasNodes,
        KubusPlace.invites => hasInvites && signedIn,
        _ => AppConfig.allowsDestination(place.route ?? place.name, web3: web3),
      })
        place,
  ];
}

/// One place as the island shows it right now.
@immutable
class KubusIslandEntry {
  const KubusIslandEntry({
    required this.place,
    required this.label,
    this.unread = 0,
    this.unreadLabel,
    this.selected = false,
    this.lockedLabel,
    this.detail,
    this.spokenDetail,
  });

  final KubusPlace place;
  final String label;

  /// Draws the blue square; the number is spoken through [unreadLabel] and
  /// written in the open island.
  final int unread;
  final String? unreadLabel;
  final bool selected;

  /// What a signed-out visitor must do first. Null when the place is open.
  final String? lockedLabel;

  /// A second piece of information in the open island, such as the handle.
  final String? detail;
  final String? spokenDetail;

  bool get locked => lockedLabel != null;

  Key get key => Key('island_${place.name}');

  String get semanticLabel => [
        label,
        if (unread > 0) unreadLabel ?? '$unread',
        if (lockedLabel != null) lockedLabel!,
        if (detail != null) spokenDetail ?? detail!,
      ].join(', ');
}
