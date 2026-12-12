import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../config/config.dart';
import '../features/map/shared/map_screen_shared_helpers.dart';
import '../models/recent_activity.dart';
import '../screens/node/kubus_node_screen.dart';
import '../providers/profile_provider.dart';
import '../screens/community/post_detail_screen.dart';
import '../screens/activity/saved_items_screen.dart';
import '../screens/web3/wallet/wallet_home.dart';
import '../screens/web3/achievements/achievements_page.dart';
import '../screens/web3/marketplace/marketplace.dart';
import '../services/map_data_controller.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';
import 'artwork_navigation.dart';
import 'share_deep_link_navigation.dart';
import 'user_profile_navigation.dart';
import '../screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../widgets/map/dialogs/street_art_claims_dialog.dart';

class ActivityNavigation {
  ActivityNavigation._();

  static Future<bool> open(
    BuildContext context,
    RecentActivity activity,
  ) async {
    final destination = AppDestination.resolve(activity);
    if (!AppConfig.allowsDestination(destination)) return false;
    // IMPORTANT:
    // Use the caller's BuildContext for DesktopShellScope lookups.
    // `NavigatorState.context` points at the Navigator widget above the shell,
    // which cannot see DesktopShellScope and would cause fullscreen pushes.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final metadata = Map<String, dynamic>.from(activity.metadata);
    final address = AppDestination.address(activity);
    final id = address != null && address.pathSegments.length >= 2
        ? address.pathSegments[1]
        : null;
    final query = address?.queryParameters ?? const <String, String>{};
    switch (destination) {
      case AppDestination.node:
        final shell = DesktopShellScope.of(context);
        if (shell != null) {
          shell.navigateToRoute('/kubus-node');
        } else {
          await navigator
              .push(MaterialPageRoute(builder: (_) => const KubusNodeScreen()));
        }
        return true;
      case AppDestination.wallet:
        await _openWallet(context, navigator);
        return true;
      case AppDestination.marketplace:
        await _openMarketplace(context, navigator);
        return true;
      case AppDestination.marker:
        if (id != null) {
          await _openMarker(context, id);
          if (context.mounted &&
              (query['open']?.trim().toLowerCase() == 'claims' ||
                  query['claims'] == '1')) {
            await _openStreetArtClaims(context, id);
          }
          return true;
        }
      case AppDestination.post:
      case AppDestination.comment:
        final postId = destination == AppDestination.comment
            ? _extractPostId(metadata) ?? query['postId'] ?? query['post_id']
            : id ?? _extractPostId(metadata);
        if (postId != null) {
          await _openPost(context, navigator, postId);
          return true;
        }
      case AppDestination.mintedArtwork:
      case AppDestination.artwork:
        final artworkId = id ?? _extractArtworkId(metadata);
        if (artworkId != null) {
          await _openArtwork(context, navigator, artworkId);
          return true;
        }
      case AppDestination.profile:
        final user = id ?? _extractUserId(metadata);
        if (user != null) {
          await _openUserProfile(context, navigator, user);
          return true;
        }
      case AppDestination.saved:
        await _openCollections(context, navigator);
        return true;
      case AppDestination.achievement:
        await _openAchievements(context, navigator);
        return true;
      default:
        break;
    }

    // Older entries may have an entity ID but no action URL.
    if (!context.mounted) return false;
    if (_extractUserId(metadata) case final user?) {
      await _openUserProfile(context, navigator, user);
      return true;
    }
    if (_extractPostId(metadata) case final post?) {
      await _openPost(context, navigator, post);
      return true;
    }
    if (_extractArtworkId(metadata) case final artwork?) {
      await _openArtwork(context, navigator, artwork);
      return true;
    }
    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.activityNavigationUnableToOpenToast)),
    );
    return false;
  }

  static Future<void> _openMarker(
    BuildContext context,
    String markerId,
  ) async {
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

  static Future<void> _openPost(
    BuildContext context,
    NavigatorState navigator,
    String postId,
  ) async {
    final l10n = AppLocalizations.of(context);

    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(
          title: l10n?.commonPost ?? 'Post',
          child: PostDetailScreen(postId: postId),
        ),
      );
      return;
    }

    await navigator.push(
        MaterialPageRoute(builder: (_) => PostDetailScreen(postId: postId)));
  }

  static Future<void> _openArtwork(
    BuildContext context,
    NavigatorState navigator,
    String artworkId,
  ) async {
    await openArtwork(context, artworkId, source: 'activity');
  }

  static Future<void> _openUserProfile(
    BuildContext context,
    NavigatorState navigator,
    String userId,
  ) async {
    await UserProfileNavigation.open(context, userId: userId);
  }

  static Future<void> _openWallet(
    BuildContext context,
    NavigatorState navigator,
  ) async {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.navigateToRoute('/wallet');
      return;
    }

    await navigator.push(MaterialPageRoute(builder: (_) => const WalletHome()));
  }

  static Future<void> _openCollections(
    BuildContext context,
    NavigatorState navigator,
  ) async {
    final l10n = AppLocalizations.of(context);
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(
          title: l10n?.commonDetails ?? 'Details',
          child: const SavedItemsScreen(),
        ),
      );
      return;
    }

    await navigator
        .push(MaterialPageRoute(builder: (_) => const SavedItemsScreen()));
  }

  static Future<void> _openAchievements(
    BuildContext context,
    NavigatorState navigator,
  ) async {
    final l10n = AppLocalizations.of(context);
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushScreen(
        DesktopSubScreen(
          title: l10n?.userProfileAchievementsTitle ?? 'Achievements',
          child: const AchievementsPage(),
        ),
      );
      return;
    }

    await navigator
        .push(MaterialPageRoute(builder: (_) => const AchievementsPage()));
  }

  static Future<void> _openMarketplace(
    BuildContext context,
    NavigatorState navigator,
  ) async {
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.navigateToRoute('/marketplace');
      return;
    }

    await navigator
        .push(MaterialPageRoute(builder: (_) => const Marketplace()));
  }

  static String? _extractPostId(Map<String, dynamic> metadata) {
    return _firstNonEmpty([
      metadata['postId'],
      metadata['post_id'],
      metadata['postID'],
      metadata['parentPostId'],
      metadata['targetPostId'],
      metadata['commentPostId'],
      metadata['targetId'] != null && _string(metadata['targetType']) == 'post'
          ? metadata['targetId']
          : null,
      metadata['target_id'] != null &&
              _string(metadata['target_type']) == 'post'
          ? metadata['target_id']
          : null,
    ]);
  }

  static String? _extractArtworkId(Map<String, dynamic> metadata) {
    return _firstNonEmpty([
      metadata['artworkId'],
      metadata['artwork_id'],
      metadata['targetId'] != null &&
              _string(metadata['targetType']) == 'artwork'
          ? metadata['targetId']
          : null,
      metadata['target_id'] != null &&
              _string(metadata['target_type']) == 'artwork'
          ? metadata['target_id']
          : null,
    ]);
  }

  static String? _extractUserId(Map<String, dynamic> metadata) {
    final sender = metadata['sender'];
    if (sender is Map) {
      final senderId = _firstNonEmpty([
        sender['walletAddress'],
        sender['wallet_address'],
        sender['wallet'],
        sender['id'],
      ]);
      if (senderId != null) {
        return senderId;
      }
    }
    return _firstNonEmpty([
      metadata['userId'],
      metadata['user_id'],
      metadata['walletAddress'],
      metadata['wallet_address'],
      metadata['targetWallet'],
      metadata['followerWallet'],
      metadata['target_wallet'],
    ]);
  }

  static String? _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final str = _string(value);
      if (str != null && str.isNotEmpty) {
        return str;
      }
    }
    return null;
  }

  static String? _string(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    if (str.isEmpty) return null;
    return str;
  }
}
