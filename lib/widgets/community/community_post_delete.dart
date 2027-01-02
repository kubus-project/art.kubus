import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../community/community_interactions.dart';
import '../../providers/app_refresh_provider.dart';
import '../../providers/community_art_discovery_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../../services/backend_api_service.dart';
import '../../utils/design_tokens.dart';
import '../glass_components.dart';
import '../inline_loading.dart';
import '../kubus_snackbar.dart';
import '../common/kubus_problem_line.dart';

/// Why a post deletion did not complete. Drives the localized, actionable
/// message shown inside the confirmation dialog.
enum CommunityPostDeleteFailure {
  sessionExpired,
  notAllowed,
  conflict,
  network,
  server,
}

/// Maps a thrown error to a [CommunityPostDeleteFailure].
///
/// A 404 is not a failure: the post is already gone, which is exactly what the
/// owner asked for. Callers treat it as a completed deletion.
@visibleForTesting
CommunityPostDeleteFailure? classifyCommunityPostDeleteError(Object error) {
  if (error is BackendApiRequestException) {
    final status = error.statusCode;
    if (status == 404) return null;
    if (status == 401) return CommunityPostDeleteFailure.sessionExpired;
    if (status == 403) return CommunityPostDeleteFailure.notAllowed;
    if (status == 409) return CommunityPostDeleteFailure.conflict;
    return CommunityPostDeleteFailure.server;
  }
  if (error is TimeoutException) return CommunityPostDeleteFailure.network;
  final text = error.toString();
  if (text.contains('SocketException') ||
      text.contains('ClientException') ||
      text.contains('Failed host lookup') ||
      text.contains('XMLHttpRequest')) {
    return CommunityPostDeleteFailure.network;
  }
  return CommunityPostDeleteFailure.server;
}

String _failureMessage(
  AppLocalizations l10n,
  CommunityPostDeleteFailure failure,
) {
  switch (failure) {
    case CommunityPostDeleteFailure.sessionExpired:
      return l10n.communityPostDeleteSessionExpired;
    case CommunityPostDeleteFailure.notAllowed:
      return l10n.communityPostDeleteNotAllowed;
    case CommunityPostDeleteFailure.conflict:
      return l10n.communityPostDeleteConflict;
    case CommunityPostDeleteFailure.network:
      return l10n.communityPostDeleteNetwork;
    case CommunityPostDeleteFailure.server:
      return l10n.postDetailDeletePostFailedToast;
  }
}

/// Post ids whose deletion request is currently in flight, across every
/// Community surface (feed, desktop feed, group feed, post detail).
final Set<String> _deleteInFlight = <String>{};

/// Reposts whose removal is asked about or under way, one per person and post.
final _repostsLeaving = <(CommunitySession, int, String)>{};

/// Asks, then takes the viewer's own repost away and says how it went. The
/// shared lists lose the row even when the page is gone by then; [onRemoved]
/// is the page's own list.
Future<void> confirmAndRemoveCommunityRepost({
  required BuildContext context,
  required CommunityPost post,
  String? groupId,
  VoidCallback? onRemoved,
}) async {
  final interactions = context.read<CommunityInteractionsProvider>();
  final fence = CommunitySessionFence(interactions);
  final key = (interactions, fence.session, post.id);
  if (!_repostsLeaving.add(key)) return;
  final discovery = context.read<CommunityArtDiscoveryProvider>();
  final hub = context.read<CommunityHubProvider>();
  final appRefresh = context.read<AppRefreshProvider?>();
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context)!;
  void say(String text) =>
      messenger.showKubusSnackBar(SnackBar(content: Text(text)));
  try {
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.communityUnrepostTitle),
        content: Text(l10n.communityUnrepostConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: kubusDestructiveStyle(dialogContext),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.communityUnrepostAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted || !fence.isCurrent) return;
    await interactions.deleteRepost(post);
    if (!fence.isCurrent) return;
    final group = groupId ?? post.groupId;
    discovery.removePost(post.id);
    if (group != null) hub.removeGroupPost(group, post.id);
    hub.removeArtFeedPost(post.id);
    appRefresh?.triggerCommunity();
    if (!context.mounted) return;
    onRemoved?.call();
    say(l10n.communityRepostRemovedToast);
  } catch (e) {
    if (!context.mounted || !fence.isCurrent || e is CommunitySessionChanged) {
      return;
    }
    if (kDebugMode) debugPrint('remove repost failed: $e');
    say(l10n.communityUnrepostFailedToast);
  } finally {
    _repostsLeaving.remove(key);
  }
}

/// Shows the shared delete-post confirmation and performs the deletion.
///
/// One contract for every Community surface:
/// * the server decides: [CommunityInteractionsProvider.deleteCommunityPost]
///   is the only deletion call, and a 404 counts as already deleted;
/// * a pending state disables both actions and blocks dismissal, and a second
///   request for the same post is ignored while one is in flight;
/// * on success the dialog closes first, then [onDeleted] runs for the caller's
///   local UI. [onDeleted] is isolated: an exception while updating local
///   lists can never turn a deletion the server completed into a failure;
/// * on failure the dialog stays open with an actionable message and working
///   Cancel/Delete controls, so the user is never trapped.
///
/// Returns true when the post is gone.
Future<bool> confirmAndDeleteCommunityPost({
  required BuildContext context,
  required CommunityPost post,
  required VoidCallback onDeleted,
}) async {
  if (_deleteInFlight.contains(post.id)) return false;
  final l10n = AppLocalizations.of(context)!;
  final interactions = context.read<CommunityInteractionsProvider>();
  final fence = CommunitySessionFence(interactions);
  final requestKey = '${fence.session}:${post.id}';
  CommunityArtDiscoveryProvider? discovery;
  try {
    discovery = context.read<CommunityArtDiscoveryProvider>();
  } catch (_) {
    discovery = null;
  }
  final messenger = ScaffoldMessenger.maybeOf(context);

  final deleted = await showKubusDialog<bool>(
    context: context,
    builder: (dialogContext) => _DeletePostDialog(
      postId: requestKey,
      isSessionCurrent: () => fence.isCurrent,
      perform: () {
        fence.throwIfStale();
        return interactions.deleteCommunityPost(post);
      },
    ),
  );
  if (deleted != true || !fence.isCurrent) return false;

  // A deleted post must leave the Art discovery feed too, and stay out of it.
  discovery?.removePost(post.id);
  try {
    onDeleted();
  } catch (e) {
    if (kDebugMode) {
      debugPrint('confirmAndDeleteCommunityPost: local cleanup failed: $e');
    }
  }
  messenger?.showKubusSnackBar(
    SnackBar(content: Text(l10n.postDetailPostDeletedToast)),
  );
  return true;
}

class _DeletePostDialog extends StatefulWidget {
  const _DeletePostDialog({
    required this.postId,
    required this.isSessionCurrent,
    required this.perform,
  });

  final String postId;
  final bool Function() isSessionCurrent;
  final Future<void> Function() perform;

  @override
  State<_DeletePostDialog> createState() => _DeletePostDialogState();
}

class _DeletePostDialogState extends State<_DeletePostDialog> {
  bool _pending = false;
  CommunityPostDeleteFailure? _failure;

  Future<void> _delete() async {
    if (_pending || _deleteInFlight.contains(widget.postId)) return;
    if (!widget.isSessionCurrent()) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _pending = true;
      _failure = null;
    });
    _deleteInFlight.add(widget.postId);
    try {
      await widget.perform();
      if (!mounted || !_stillOpen) return;
      if (!widget.isSessionCurrent()) {
        Navigator.of(context).pop(false);
        return;
      }
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted || !_stillOpen) return;
      if (!widget.isSessionCurrent()) {
        Navigator.of(context).pop(false);
        return;
      }
      if (e is CommunitySessionChanged) {
        Navigator.of(context).pop(false);
        return;
      }
      if (kDebugMode) debugPrint('delete post failed: $e');
      final failure = classifyCommunityPostDeleteError(e);
      if (failure == null) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _pending = false;
        _failure = failure;
      });
    } finally {
      _deleteInFlight.remove(widget.postId);
    }
  }

  /// The dialog may already be leaving (its account went).
  bool get _stillOpen => ModalRoute.of(context)?.isActive ?? false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final failure = _failure;

    return PopScope(
      canPop: !_pending,
      child: KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.postDetailDeletePostTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.postDetailDeletePostBody),
            if (failure != null) ...[
              const SizedBox(height: KubusSpacing.md),
              KubusProblemLine(_failureMessage(l10n, failure)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _pending ? null : () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            style: kubusDestructiveStyle(context),
            onPressed: _pending ? null : _delete,
            child: _pending
                ? const SizedBox.square(
                    dimension: 20,
                    child: InlineLoading(tileSize: 4),
                  )
                : Text(l10n.commonDelete),
          ),
        ],
      ),
    );
  }
}
