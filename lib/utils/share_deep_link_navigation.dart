import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_navigator.dart';
import '../core/public_entry_navigation.dart';
import '../core/shell_routes.dart';
import '../core/startup_trace.dart';
import '../providers/main_tab_provider.dart';
import '../providers/map_deep_link_provider.dart';
import '../providers/public_entity_takeover_provider.dart';
import 'map_navigation.dart';
import '../screens/desktop/desktop_shell.dart';
import '../screens/art/collection_detail_screen.dart';
import '../screens/community/post_detail_screen.dart';
import '../screens/events/event_detail_screen.dart';
import '../screens/events/exhibition_detail_screen.dart';
import '../services/share/share_types.dart';
import 'artwork_navigation.dart';
import '../config/config.dart';
import 'institution_navigation.dart';
import 'user_profile_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

class ShareDeepLinkNavigation {
  static Future<void> open(
    BuildContext context,
    ShareDeepLinkTarget target, {
    bool ensureShell = true,
    bool fromOutside = false,
  }) async {
    if (!AppConfig.allowsDestination(target)) {
      return;
    }
    StartupTrace.publicEntry('entity_navigation',
        entityType: target.type.name,
        route: const ShareDeepLinkCodec()
            .canonicalPathForTarget(target, includeProofTokens: false),
        caller: 'ShareDeepLinkNavigation');
    if (kDebugMode) {
      debugPrint(
          'ShareDeepLinkNavigation.open: ${target.type} id=${target.id}');
    }

    // A link from outside the app gets a sensible place beneath it. Something
    // opened inside the app stands on the page it was opened from, so Back
    // returns there. Markers always live on the map.
    final entersApp = fromOutside || !ensureShell;
    final publicEntryRoute = _publicEntryRouteName(context, target);
    final desktopScope = DesktopShellScope.of(context);

    // Prefer in-shell navigation on desktop so deep links never hide the sidebar.
    if (desktopScope != null) {
      if (kDebugMode) {
        debugPrint('ShareDeepLinkNavigation.open: using DesktopShellScope');
      }
      await _openInDesktopShell(desktopScope, context, target,
          entersApp: entersApp);
      return;
    }

    MainTabProvider? tabs;
    MapDeepLinkProvider? mapIntents;
    try {
      tabs = context.read<MainTabProvider>();
    } catch (_) {
      tabs = null;
    }
    try {
      mapIntents = context.read<MapDeepLinkProvider>();
    } catch (_) {
      mapIntents = null;
    }

    // If we were invoked from a context outside of the main shell (e.g. a
    // notification route or an auth/onboarding screen), first navigate to the
    // shell and then replay the deep link.
    if (ensureShell &&
        (tabs == null ||
            (target.type == ShareEntityType.marker && mapIntents == null))) {
      final navigator = Navigator.of(context);
      final shellEntry = ShellRoutes.internalShellEntryForTarget(target);
      final canonicalPath = const ShareDeepLinkCodec()
          .canonicalPathForTarget(target, includeProofTokens: false);
      final shellBuilder = ShellRoutes.builders[shellEntry] ??
          ShellRoutes.builders[ShellRoutes.main]!;

      navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: shellBuilder,
          settings: RouteSettings(name: canonicalPath),
        ),
        (route) => false,
      );

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final shellContext = appNavigatorKey.currentContext;
        if (shellContext == null) return;
        // Fire-and-forget replay; the caller's Future completes immediately.
        open(shellContext, target, ensureShell: false);
      });
      return;
    }

    switch (target.type) {
      case ShareEntityType.post:
        if (entersApp) tabs?.setIndex(2);
        await PostDetailScreen.openById(
          context,
          target.id,
          routeName: publicEntryRoute,
        );
        return;
      case ShareEntityType.artwork:
        await openArtwork(
          context,
          target.id,
          source: 'share_deep_link',
          routeName: publicEntryRoute,
        );
        return;
      case ShareEntityType.profile:
        if (entersApp) tabs?.setIndex(2);
        await UserProfileNavigation.open(
          context,
          userId: target.id,
          allowOwnerShortcut: !_isPublicEntryTarget(context, target),
          routeName: publicEntryRoute,
        );
        return;
      case ShareEntityType.event:
        if (entersApp) tabs?.setIndex(3);
        final route = MaterialPageRoute<void>(
          builder: (_) => EventDetailScreen(eventId: target.id),
          settings: publicEntryRoute == null
              ? null
              : RouteSettings(name: publicEntryRoute),
        );
        if (publicEntryRoute != null) {
          PublicEntryNavigation.instance.trackEntryRoute(route);
        }
        await Navigator.of(context).push(route);
        return;
      case ShareEntityType.exhibition:
        if (entersApp) tabs?.setIndex(3);
        final route = MaterialPageRoute<void>(
          builder: (_) => ExhibitionDetailScreen(
            exhibitionId: target.id,
            attendanceMarkerId: target.attendanceMarkerId,
            autoClaimPoap: target.isClaimReadyExhibition,
            claimProofToken: target.claimProofToken,
            handoffToken: target.handoffToken,
            proofSource: target.proofSource,
          ),
          settings: publicEntryRoute == null
              ? null
              : RouteSettings(name: publicEntryRoute),
        );
        if (publicEntryRoute != null) {
          PublicEntryNavigation.instance.trackEntryRoute(route);
        }
        await Navigator.of(context).push(route);
        return;
      case ShareEntityType.collection:
        if (entersApp) tabs?.setIndex(3);
        final route = MaterialPageRoute<void>(
          builder: (_) => CollectionDetailScreen(collectionId: target.id),
          settings: publicEntryRoute == null
              ? null
              : RouteSettings(name: publicEntryRoute),
        );
        if (publicEntryRoute != null) {
          PublicEntryNavigation.instance.trackEntryRoute(route);
        }
        await Navigator.of(context).push(route);
        return;
      case ShareEntityType.marker:
        tabs?.setIndex(0);

        // Prefer opening markers inside the already-mounted MapScreen so the shell
        // (tabs) remains visible.
        mapIntents?.openMarker(markerId: target.id);
        return;
      case ShareEntityType.nft:
        await openArtwork(context, target.id,
            source: 'share_deep_link',
            publicEntityType: ShareEntityType.nft,
            routeName: publicEntryRoute);
        return;
      case ShareEntityType.institution:
        if (entersApp) tabs?.setIndex(3);
        await _openInstitution(
          context,
          target.id,
          routeName: publicEntryRoute,
        );
        return;
    }
  }

  /// /en/institutions/{id} and /sl/institucije/{id} name the institution
  /// record, never an account, so the id always opens the institution screen
  /// (InstitutionNavigation adds the desktop sub-screen chrome when needed).
  static Future<void> _openInstitution(
    BuildContext context,
    String institutionId, {
    String? routeName,
  }) {
    return InstitutionNavigation.open(
      context,
      institutionId: institutionId,
      recordOnly: true,
      routeName: routeName,
    );
  }

  static String? _publicEntryRouteName(
    BuildContext context,
    ShareDeepLinkTarget target,
  ) {
    if (!kIsWeb) return null;
    try {
      final entry = context.read<PublicEntityTakeoverProvider?>()?.target;
      return canonicalPublicEntryRouteName(
        isWeb: kIsWeb,
        seededTarget: entry,
        requestedTarget: target,
        browserUri: PublicEntryNavigation.instance.browserUri,
      );
    } catch (_) {
      return null;
    }
  }

  /// A canonical public URL (e.g. /en/profiles/{id}) is served as the public
  /// profile and must hand over to the same public view, even when the visitor
  /// is signed in as that profile's owner. Ordinary in-app profile links keep
  /// the owner shortcut.
  static bool _isPublicEntryTarget(
    BuildContext context,
    ShareDeepLinkTarget target,
  ) {
    try {
      return context
              .read<PublicEntityTakeoverProvider>()
              .returnRouteFor(target.type, target.id) !=
          null;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _openInDesktopShell(
    DesktopShellScope scope,
    BuildContext context,
    ShareDeepLinkTarget target, {
    required bool entersApp,
  }) async {
    void beneath(String route) {
      if (entersApp) scope.navigateToRoute(route);
    }

    final l10n = AppLocalizations.of(context);
    String titleFor(String fallback, String? localized) =>
        localized ?? fallback;
    switch (target.type) {
      case ShareEntityType.post:
        beneath('/community');
        scope.pushScreen(
          DesktopSubScreen(
            title: titleFor('Post', l10n?.commonPost),
            child: PostDetailScreen(postId: target.id),
          ),
        );
        return;
      case ShareEntityType.artwork:
        // Artwork navigation already supports DesktopShellScope.
        await openArtwork(
          context,
          target.id,
          source: 'share_deep_link',
          routeName: _publicEntryRouteName(context, target),
        );
        return;
      case ShareEntityType.profile:
        beneath('/community');
        await UserProfileNavigation.open(
          context,
          userId: target.id,
          allowOwnerShortcut: !_isPublicEntryTarget(context, target),
          routeName: _publicEntryRouteName(context, target),
        );
        return;
      case ShareEntityType.event:
        beneath('/home');
        scope.pushScreen(
          DesktopSubScreen(
            title: titleFor('Event', l10n?.commonEvent),
            child: EventDetailScreen(eventId: target.id),
          ),
        );
        return;
      case ShareEntityType.exhibition:
        beneath('/home');
        scope.pushScreen(
          DesktopSubScreen(
            title: titleFor('Exhibition', l10n?.commonExhibition),
            child: ExhibitionDetailScreen(
              exhibitionId: target.id,
              attendanceMarkerId: target.attendanceMarkerId,
              autoClaimPoap: target.isClaimReadyExhibition,
              claimProofToken: target.claimProofToken,
              handoffToken: target.handoffToken,
              proofSource: target.proofSource,
            ),
          ),
        );
        return;
      case ShareEntityType.collection:
        beneath('/home');
        scope.pushScreen(
          DesktopSubScreen(
            title: titleFor('Collection', l10n?.commonCollection),
            child: CollectionDetailScreen(collectionId: target.id),
          ),
        );
        return;
      case ShareEntityType.marker:
        MapNavigation.open(context, initialMarkerId: target.id);
        return;
      case ShareEntityType.nft:
        await openArtwork(context, target.id,
            source: 'share_deep_link', publicEntityType: ShareEntityType.nft);
        return;
      case ShareEntityType.institution:
        beneath('/home');
        await _openInstitution(
          context,
          target.id,
          routeName: _publicEntryRouteName(context, target),
        );
        return;
    }
  }
}
