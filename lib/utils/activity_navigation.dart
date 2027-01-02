import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../config/config.dart';
import '../core/mobile_shell_registry.dart';
import '../core/place_navigation.dart';
import '../core/shell_entry_screen.dart';
import '../screens/art/artwork_detail_route.dart';
import '../screens/collab/invites_inbox_screen.dart';
import '../screens/community/messages_screen.dart';
import '../screens/desktop/desktop_shell.dart';
import '../screens/desktop/web3/desktop_connect_wallet_screen.dart';
import '../screens/events/event_detail_screen.dart';
import '../screens/events/exhibition_detail_screen.dart';
import '../screens/events/exhibition_list_screen.dart';
import '../screens/web3/dao/governance_hub.dart';
import '../screens/web3/wallet/connectwallet_screen.dart';
import '../screens/web3/wallet/wallet_backup_protection_screen.dart';
import '../features/map/shared/map_screen_shared_helpers.dart';
import '../models/recent_activity.dart';
import '../screens/node/kubus_node_screen.dart';
import '../providers/profile_provider.dart';
import '../providers/map_deep_link_provider.dart';
import '../screens/community/post_detail_screen.dart';
import '../screens/activity/saved_items_screen.dart';
import '../screens/web3/wallet/wallet_home.dart';
import '../screens/web3/achievements/achievements_page.dart';
import '../screens/support_center_screen.dart';
import '../screens/web3/marketplace/marketplace.dart';
import '../services/map_data_controller.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';
import '../screens/spatial/prepared_scan_screen.dart';
import 'artwork_navigation.dart';
import 'share_deep_link_navigation.dart';
import 'user_profile_navigation.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../widgets/map/dialogs/street_art_claims_dialog.dart';

class ActivityNavigation {
  ActivityNavigation._();

  static Future<bool> open(BuildContext context, RecentActivity activity) =>
      openDestination(context, AppDestination.resolve(activity));

  static Future<bool> openDestination(
      BuildContext context, ResolvedDestination destination) async {
    if (!AppConfig.allowsDestination(destination)) return false;
    final id = destination.id;
    final kind = destination.kind;
    final navigator = Navigator.of(context);
    final shell = DesktopShellScope.of(context);
    if (id != null) {
      switch (kind) {
        case AppDestination.marker:
          await _openMarker(context, id);
          if (context.mounted && destination.openClaims) {
            await _openStreetArtClaims(context, id);
          }
          return true;
        case AppDestination.artwork:
        case AppDestination.mintedArtwork:
          await openArtwork(context, id, source: 'activity');
          return true;
        case AppDestination.profile:
          await UserProfileNavigation.open(context, userId: id);
          return true;
        case AppDestination.collection:
        case AppDestination.institution:
        case AppDestination.collectible:
          await ShareDeepLinkNavigation.open(context, destination.entity!);
          return true;
        default:
          break;
      }
    }
    if (!context.mounted) return false;
    // The page draws its own head, so no shell strip is put over it.
    if (kind == AppDestination.preparedScan && id != null) {
      final page = screenFor(context, destination)!;
      if (shell != null) {
        shell.pushScreen(page);
      } else {
        await navigator.push(MaterialPageRoute(builder: (_) => page));
      }
      return true;
    }
    final desktopRoute = switch (kind) {
      AppDestination.node => '/kubus-node',
      AppDestination.wallet || AppDestination.web3 => '/wallet',
      AppDestination.marketplace => '/marketplace',
      AppDestination.governance => '/governance',
      _ => null,
    };
    if (shell != null && desktopRoute != null) {
      shell.navigateToRoute(desktopRoute);
      return true;
    }
    final screen = screenFor(context, destination);
    if (screen == null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context)!
              .activityNavigationUnableToOpenToast)));
      return false;
    }
    if (shell != null && screen is! ShellEntryScreen) {
      // Reuse DesktopShell's existing utility hosts, including the live
      // Saved clear-all action and embedded invitation inbox.
      if (screen is SavedItemsScreen) {
        shell.pushScreen(const SavedItemsScreen(embedded: true));
        return true;
      }
      if (screen is InvitesInboxScreen) {
        shell.pushScreen(const InvitesInboxScreen(embedded: true));
        return true;
      }
      // These draw their own head: a second one over it is one too many.
      if (screen is MessagesScreen ||
          screen is SupportCenterScreen ||
          screen is AchievementsPage ||
          screen is ConnectWallet ||
          screen is DesktopConnectWalletScreen ||
          screen is WalletBackupProtectionScreen) {
        shell.pushScreen(screen);
        return true;
      }
      final l = AppLocalizations.of(context)!;
      final title = switch (kind) {
        AppDestination.post => l.commonPost,
        AppDestination.connectWallet ||
        AppDestination.importWallet =>
          l.connectWalletChooseTitle,
        AppDestination.collectible => l.web3FeatureMarketplaceTitle,
        AppDestination.web3 => l.walletHomeTitle,
        _ => l.commonDetails,
      };
      shell.pushScreen(DesktopSubScreen(title: title, child: screen));
    } else {
      await navigator.push(MaterialPageRoute(builder: (_) => screen));
    }
    return true;
  }

  /// Also used by the named-route builder after it handles public entry.
  /// Missing IDs open the matching list, never a sender or a different entity.
  static Widget? screenFor(
      BuildContext context, ResolvedDestination destination) {
    final id = destination.id;
    final kind = destination.kind;
    final walletStep = kind == AppDestination.importWallet
        ? 1
        : destination.uri.queryParameters['step'] == 'external'
            ? 3
            : 0;
    // Each wallet page stands behind a switch the compiler knows: the store
    // version is built without them.
    return switch (kind) {
      AppDestination.ordinary => null,
      AppDestination.node => const KubusNodeScreen(),
      AppDestination.connectWallet ||
      AppDestination.importWallet =>
        !AppConfig.web3Enabled
            ? null
            : DesktopBreakpoints.isDesktop(context)
                ? DesktopConnectWalletScreen(initialStep: walletStep)
                : ConnectWallet(initialStep: walletStep),
      AppDestination.wallet =>
        AppConfig.web3Enabled ? const WalletHome() : null,
      AppDestination.walletBackup =>
        AppConfig.web3Enabled ? const WalletBackupProtectionScreen() : null,
      AppDestination.marketplace ||
      AppDestination.collectible =>
        AppConfig.web3Enabled ? const Marketplace() : null,
      AppDestination.governance =>
        AppConfig.web3Enabled ? const GovernanceHub() : null,
      AppDestination.web3 => AppConfig.web3Enabled ? const WalletHome() : null,
      AppDestination.messages => MessagesScreen(initialConversationId: id),
      AppDestination.invites => const InvitesInboxScreen(),
      AppDestination.saved ||
      AppDestination.collection =>
        const SavedItemsScreen(),
      AppDestination.achievement => const AchievementsPage(),
      AppDestination.help => SupportCenterScreen(
          initialSection: SupportSection.values
                  .asNameMap()[destination.uri.queryParameters['section']] ??
              SupportSection.faq,
        ),
      AppDestination.preparedScan when id != null =>
        PreparedScanScreen(artworkId: id),
      AppDestination.marker => const ShellEntryScreen.map(),
      AppDestination.post when id != null => PostDetailScreen(postId: id),
      AppDestination.post ||
      AppDestination.profile =>
        const ShellEntryScreen.community(),
      AppDestination.event when id != null => EventDetailScreen(eventId: id),
      AppDestination.exhibition when id != null => ExhibitionDetailScreen(
          exhibitionId: id, attendanceMarkerId: destination.attendanceMarkerId),
      AppDestination.exhibition => const ExhibitionListScreen(canCreate: false),
      AppDestination.artwork when id != null => buildArtworkDetailRoute(context,
          artworkId: id, attendanceMarkerId: destination.attendanceMarkerId),
      AppDestination.artwork ||
      AppDestination.mintedArtwork ||
      AppDestination.institution ||
      AppDestination.preparedScan ||
      AppDestination.event =>
        const ShellEntryScreen(mobileTabIndex: 3, desktopInitialIndex: 0),
    };
  }

  static Future<void> _openMarker(
    BuildContext context,
    String markerId,
  ) async {
    final phone = MobileShellRegistry.instance.context;
    if (phone != null &&
        phone.mounted &&
        Navigator.of(phone) == Navigator.of(context)) {
      final mapIntents = context.read<MapDeepLinkProvider?>();
      if (mapIntents != null) {
        await openShellTab(
          context,
          0,
          onActivated: () => mapIntents.openMarker(markerId: markerId),
        );
        return;
      }
    }
    await ShareDeepLinkNavigation.open(
      context,
      ShareDeepLinkTarget(type: ShareEntityType.marker, id: markerId),
      ensureShell: true,
    );
  }

  static Future<void> _openStreetArtClaims(
    BuildContext context,
    String markerId,
  ) async {
    if (!AppConfig.isFeatureEnabled('streetArtClaims')) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final marker = await MapDataController().getArtMarkerById(markerId);
    if (!context.mounted) {
      return;
    }

    if (marker == null ||
        !KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker)) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonNotAvailable)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    final isMarkerOwner = KubusMarkerOverlayHelpers.markerOwnedByCurrentUser(
      marker: marker,
      profile: context.read<ProfileProvider>(),
    );

    await StreetArtClaimsDialog.show(
      context: context,
      marker: marker,
      isMarkerOwner: isMarkerOwner,
      canUseDaoReviewActions: false,
    );
  }
}
