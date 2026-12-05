import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../config/config.dart';
import '../features/web3/web3_entry_gate.dart';
import '../features/map/shared/map_screen_shared_helpers.dart';
import '../models/recent_activity.dart';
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
    // IMPORTANT:
    // Use the caller's BuildContext for DesktopShellScope lookups.
    // `NavigatorState.context` points at the Navigator widget above the shell,
    // which cannot see DesktopShellScope and would cause fullscreen pushes.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final metadata = Map<String, dynamic>.from(activity.metadata);
    final actionUrl = activity.actionUrl ?? _string(metadata['actionUrl']);

    if (actionUrl != null &&
        actionUrl.isNotEmpty &&
        !Web3EntryGate.canOpenRoute(actionUrl)) {
      return false;
    }

    if (await _handleActionUrl(context, navigator, actionUrl, metadata)) {
      return true;
    }

    if (!context.mounted) {
      return false;
    }

    switch (activity.category) {
      case ActivityCategory.like:
      case ActivityCategory.comment:
      case ActivityCategory.share:
      case ActivityCategory.mention:
        final postId = _extractPostId(metadata);
        if (postId != null) {
          await _openPost(context, navigator, postId);
          return true;
        }
        break;
      case ActivityCategory.discovery:
      case ActivityCategory.nft:
      case ActivityCategory.ar:
        final artworkId = _extractArtworkId(metadata);
        if (artworkId != null) {
          await _openArtwork(context, navigator, artworkId);
          return true;
        }
        break;
      case ActivityCategory.reward:
        if (!Web3EntryGate.enabled) return false;
        await _openWallet(context, navigator);
        return true;
      case ActivityCategory.follow:
        final userId = _extractUserId(metadata);
        if (userId != null) {
          await _openUserProfile(context, navigator, userId);
          return true;
        }
        break;
      case ActivityCategory.save:
        await _openCollections(context, navigator);
        return true;
      case ActivityCategory.achievement:
        await _openAchievements(context, navigator);
        return true;
      case ActivityCategory.system:
        break;
    }

    final fallback = _extractUserId(metadata) ??
        _extractPostId(metadata) ??
        _extractArtworkId(metadata);
    if (fallback != null) {
      if (!context.mounted) {
        return false;
      }
      if (fallback == _extractUserId(metadata)) {
        await _openUserProfile(context, navigator, fallback);
        return true;
      }
      if (fallback == _extractPostId(metadata)) {
        await _openPost(context, navigator, fallback);
        return true;
      }
      if (fallback == _extractArtworkId(metadata)) {
        await _openArtwork(context, navigator, fallback);
        return true;
      }
    }

    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.activityNavigationUnableToOpenToast)),
    );
    return false;
  }

  static Future<bool> _handleActionUrl(
    BuildContext context,
    NavigatorState navigator,
    String? actionUrl,
    Map<String, dynamic> metadata,
  ) async {
    if (actionUrl == null || actionUrl.isEmpty) {
      return false;
    }

    final trimmed = actionUrl.trim();
    if (trimmed.isEmpty) {
      return false;
    }

    final lower = trimmed.toLowerCase();
    if (lower.startsWith('app://')) {
      return _openAppScheme(context, navigator, trimmed, metadata);
    }

    if (trimmed.startsWith('/')) {
      return _openRelativePath(context, navigator, trimmed, metadata);
    }

    // Support relative paths without a leading slash (e.g. `profile/abc`).
    return _openRelativePath(context, navigator, '/$trimmed', metadata);
  }

  static Future<bool> _openAppScheme(
    BuildContext context,
    NavigatorState navigator,
    String url,
    Map<String, dynamic> metadata,
  ) async {
    Uri? uri;
    try {
      uri = Uri.parse(url);
    } catch (_) {
      return false;
    }

    final target = uri.host.toLowerCase();
    final segments =
        uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
    final slug = segments.isNotEmpty ? segments.last : null;

    // Attempt to normalize to a relative path (e.g. app://community/posts/123 -> /community/posts/123)
    final host = uri.host;
    final basePath = host.isEmpty ? uri.path : '/$host${uri.path}';
    final normalizedPath = uri.hasQuery ? '$basePath?${uri.query}' : basePath;
    if (await _openRelativePath(context, navigator, normalizedPath, metadata)) {
      return true;
    }

    if (!context.mounted) {
      return false;
    }

    switch (target) {
      case 'posts':
      case 'post':
      case 'community':
        final postId = slug ?? _extractPostId(metadata);
        if (postId != null) {
          await _openPost(context, navigator, postId);
          return true;
        }
        break;
      case 'artwork':
      case 'artworks':
        final artworkId = slug ?? _extractArtworkId(metadata);
        if (artworkId != null) {
          await _openArtwork(context, navigator, artworkId);
          return true;
        }
        break;
      case 'user':
      case 'profile':
        final userId = slug ?? _extractUserId(metadata);
        if (userId != null) {
          await _openUserProfile(context, navigator, userId);
          return true;
        }
        break;
      case 'rewards':
      case 'wallet':
        await _openWallet(context, navigator);
        return true;
      case 'collections':
        await _openCollections(context, navigator);
        return true;
      case 'achievement':
      case 'achievements':
        await _openAchievements(context, navigator);
        return true;
      case 'trade':
      case 'marketplace':
        await _openMarketplace(context, navigator);
        return true;
    }
    return false;
  }

  static Future<bool> _openRelativePath(
    BuildContext context,
    NavigatorState navigator,
    String url,
    Map<String, dynamic> metadata,
  ) async {
    Uri? uri;
    try {
      final normalized = url.startsWith('/') ? url : '/$url';
      uri = Uri.parse(normalized);
    } catch (_) {
      return false;
    }

    final segments =
        uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
    if (segments.isEmpty) {
      return false;
    }

    final root = segments.first.toLowerCase();
    final query = uri.queryParameters;

    switch (root) {
      case 'm':
      case 'marker':
      case 'markers':
        if (segments.length >= 2) {
          final markerId = segments[1];
          final open = (query['open'] ?? '').toString().trim().toLowerCase();
          final openClaims = open == 'claims' || query['claims'] == '1';

          await _openMarker(context, markerId);
          if (!context.mounted) {
            return true;
          }
          if (openClaims) {
            await _openStreetArtClaims(context, markerId);
          }
          return true;
        }
        break;
      case 'community':
        if (segments.length >= 2) {
          final section = segments[1].toLowerCase();
          if (section == 'posts' && segments.length >= 3) {
            final postId = segments[2];
            await _openPost(context, navigator, postId);
            return true;
          }
          if (section == 'comments' && segments.length >= 3) {
            final postId =
                _extractPostId(metadata) ?? query['postId'] ?? query['post_id'];
            if (postId != null) {
              await _openPost(context, navigator, postId);
              return true;
            }
          }
          if ((section == 'profile' ||
                  section == 'profiles' ||
                  section == 'users') &&
              segments.length >= 3) {
            await _openUserProfile(context, navigator, segments[2]);
            return true;
          }
        }
        break;
      case 'posts':
      case 'post':
        if (segments.length >= 2) {
          await _openPost(context, navigator, segments[1]);
          return true;
        }
        break;
      case 'comments':
        final postId =
            _extractPostId(metadata) ?? query['postId'] ?? query['post_id'];
        if (postId != null) {
          await _openPost(context, navigator, postId);
          return true;
        }
        break;
      case 'artworks':
      case 'artwork':
        if (segments.length >= 2) {
          await _openArtwork(context, navigator, segments[1]);
          return true;
        }
        break;
      case 'profile':
      case 'profiles':
      case 'users':
      case 'user':
        if (segments.length >= 2) {
          await _openUserProfile(context, navigator, segments[1]);
          return true;
        }
        break;
      case 'wallet':
      case 'rewards':
        await _openWallet(context, navigator);
        return true;
      case 'collections':
      case 'saved':
        await _openCollections(context, navigator);
        return true;
      case 'achievement':
      case 'achievements':
        await _openAchievements(context, navigator);
        return true;
      case 'marketplace':
      case 'trade':
        await _openMarketplace(context, navigator);
        return true;
    }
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
    if (!Web3EntryGate.enabled) return;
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
    if (!Web3EntryGate.canOpenRoute('/marketplace')) return;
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
