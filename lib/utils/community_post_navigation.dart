import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../community/community_interactions.dart';
import '../l10n/app_localizations.dart';
import '../models/community_group.dart';
import '../models/community_subject.dart';
import '../providers/community_interactions_provider.dart';
import '../services/community_post_save_controller.dart';
import '../services/contextual_auth_gate.dart';
import '../services/backend_api_service.dart';
import '../services/share/share_service.dart';
import '../services/share/share_types.dart';
import '../screens/community/community_screen.dart';
import '../screens/community/group_feed_screen.dart';
import '../screens/community/post_detail_screen.dart';
import '../screens/desktop/community/desktop_community_screen.dart';
import '../screens/desktop/desktop_shell_scope.dart';
import '../utils/community_screen_utils.dart';
import '../utils/community_subject_navigation.dart';
import '../utils/map_navigation.dart';
import '../utils/user_profile_navigation.dart';
import '../utils/kubus_date_format.dart';
import '../widgets/community/community_likes_sheet.dart';
import '../widgets/community/community_post_media_carousel.dart';
import '../widgets/kubus_snackbar.dart';

/// Navigation and actions shared by the Feed, profile post rows and post detail metadata.
class CommunityPostNavigation {
  CommunityPostNavigation._();

  static void openPost(
    BuildContext context,
    CommunityPost post, {
    CommunityPostMediaSelection? media,
  }) {
    PostDetailScreen.open(
      context,
      post,
      initialMediaIndex: media?.index ?? 0,
      initialMediaUrl: media?.url,
    );
  }

  static void openAction(
    BuildContext context,
    CommunityPost post,
    PostDetailInitialAction action,
  ) {
    PostDetailScreen.openAction(context, post, action: action);
  }

  /// Likes the post, or takes the like back, where it stands. Without an
  /// account it asks for one first and the like follows; the visitor then
  /// comes back to [returnRoute], or to the post.
  static Future<void> like(
    BuildContext context,
    CommunityPost post, {
    String? returnRoute,
    String sourceScreen = 'profile',
    VoidCallback? onAuthJourneyStarted,
  }) async {
    final interactions = context.read<CommunityInteractionsProvider?>();
    if (interactions == null) {
      openAction(context, post, PostDetailInitialAction.like);
      return;
    }
    if (interactions.isPostLikeUnderWay(post.id)) return;
    final l10n = AppLocalizations.of(context)!;
    final signedIn = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonLikes.toLowerCase(),
      returnRoute: returnRoute ?? '/p/${Uri.encodeComponent(post.id)}',
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: sourceScreen,
      onAuthJourneyStarted: onAuthJourneyStarted,
    );
    if (!signedIn ||
        !context.mounted ||
        interactions.isPostLikeUnderWay(post.id)) {
      return;
    }
    final session = interactions.session;
    var words = post.isLiked
        ? l10n.postDetailLikeRemovedToast
        : l10n.postDetailPostLikedToast;
    try {
      await interactions.togglePostLike(post);
    } catch (_) {
      words = l10n.communityToggleLikeFailedToast;
    }
    if (!context.mounted || interactions.session != session) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(words), duration: const Duration(seconds: 2)));
  }

  /// Saves the post, or takes it out of Saved, where it stands.
  static Future<void> bookmark(
    BuildContext context,
    CommunityPost post, {
    String sourceScreen = 'profile',
  }) async {
    final interactions = context.read<CommunityInteractionsProvider?>();
    if (interactions == null) {
      openAction(context, post, PostDetailInitialAction.bookmark);
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final signedIn = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonSave.toLowerCase(),
      returnRoute: '/p/${Uri.encodeComponent(post.id)}',
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.post,
      targetId: post.id,
      sourceScreen: sourceScreen,
    );
    if (!signedIn || !context.mounted) return;
    final session = interactions.session;
    String words;
    KubusSnackBarTone? tone;
    try {
      final saved = await CommunityPostSaveController.toggle(context, post);
      if (!context.mounted ||
          interactions.session != session ||
          post.isBookmarked != saved) {
        return;
      }
      words = saved
          ? l10n.communityBookmarkAddedToast
          : l10n.communityBookmarkRemovedToast;
    } catch (_) {
      words = l10n.communityBookmarkUpdateFailedToast;
      tone = KubusSnackBarTone.error;
    }
    if (!context.mounted || interactions.session != session) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(words), duration: const Duration(seconds: 2)),
      tone: tone,
    );
  }

  static void comment(BuildContext context, CommunityPost post) =>
      openAction(context, post, PostDetailInitialAction.comment);

  static void repost(BuildContext context, CommunityPost post) =>
      openAction(context, post, PostDetailInitialAction.repost);

  static void share(BuildContext context, CommunityPost post) =>
      ShareService().showShareSheet(
        context,
        target: ShareTarget.post(postId: post.id, title: post.content),
        sourceScreen: 'profile',
      );

  static void openSubject(
    BuildContext context,
    CommunitySubjectPreview preview,
  ) {
    unawaited(CommunitySubjectNavigation.open(
      context,
      subject: preview.ref,
      titleOverride: preview.title,
    ));
  }

  static void openTag(BuildContext context, String tag) {
    final cleaned = tag.replaceAll('#', '').trim();
    if (cleaned.isEmpty) return;
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(
        DesktopCommunityScreen(initialSearchQuery: '#$cleaned'),
      );
      return;
    }
    unawaited(Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommunityScreen(initialSearchQuery: '#$cleaned'),
      ),
    ));
  }

  static void openMention(BuildContext context, String mention) {
    final userId = mention.trim().replaceFirst(RegExp(r'^@'), '');
    if (userId.isEmpty) return;
    unawaited(UserProfileNavigation.open(context, userId: userId));
  }

  static void openLocation(BuildContext context, CommunityLocation location) {
    final target = communityLocationToLatLng(location);
    if (target == null) return;
    MapNavigation.open(context, center: target, zoom: 15);
  }

  static void showLikes(
    BuildContext context,
    String postId, {
    Future<List<CommunityLikeUser>> Function()? loader,
    bool allowFabricatedFallback = false,
  }) {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final interactions =
        loader == null ? context.read<CommunityInteractionsProvider>() : null;
    unawaited(showCommunityLikesSheet(
      context: context,
      title: l10n.communityPostLikesTitle,
      loader: loader ?? () => interactions!.loadPostLikes(postId),
      formatTimeAgo: (likedAt) => KubusDateFormat.relative(l10n, likedAt),
      unnamedUserLabel: l10n.commonUnnamed,
      allowFabricatedFallback: allowFabricatedFallback,
    ));
  }

  static void reposts(
    BuildContext context,
    CommunityPost post,
  ) {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    unawaited(showCommunityRepostsSheet(
      context: context,
      loader: () => BackendApiService().getPostReposts(postId: post.id),
      formatTimeAgo: (repostedAt) => KubusDateFormat.relative(l10n, repostedAt),
    ));
  }

  static void openGroup(BuildContext context, CommunityGroupReference group) {
    final summary = communityGroupSummaryFromReference(group);
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.pushScreen(GroupFeedScreen.inShell(context, summary));
      return;
    }
    unawaited(Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => GroupFeedScreen(group: summary),
      ),
    ));
  }
}
