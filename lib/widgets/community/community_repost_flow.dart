import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../community/community_post_media.dart';
import '../../community/community_post_text_limits.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/community_interactions_provider.dart';
import '../../providers/community_session.dart';
import '../../providers/profile_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/share/share_types.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_account_watch.dart';
import '../common/kubus_problem_line.dart';
import '../common/kubus_send_hold.dart';
import '../community/community_composer_character_counter.dart';
import '../community/community_composer_controls.dart';
import '../community/community_composer_layout.dart';
import '../community/community_post_media_carousel.dart';
import '../profile_identity_summary.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_sheet.dart';

enum CommunityRepostChoice { quick, withComment, undo }

/// Shared repost entry flow for feeds, groups and the post detail page.
/// The caller supplies the existing post actions; this owns the one choice
/// sheet and its dispatch. With [onUndo] the viewer's own repost offers only
/// to take it back. A guest is asked for an account before any choice, never
/// told afterwards that it failed.
Future<CommunityRepostChoice?> showCommunityRepostFlow(
  BuildContext context, {
  required CommunityPost post,
  required FutureOr<void> Function() onQuickRepost,
  required FutureOr<void> Function() onWriteRepost,
  FutureOr<void> Function()? onUndo,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final signedIn = await const ContextualAuthGate().ensureAuthenticated(
    context,
    actionLabel: l10n.communityRepostButtonLabel,
    returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
      context,
      ShareEntityType.post,
      post.id,
      '/p/${Uri.encodeComponent(post.id)}',
    ),
    sourceScreen: 'repost',
  );
  if (!signedIn || !context.mounted) return null;
  final undoOnly = onUndo != null &&
      post.postType == 'repost' &&
      context.read<ProfileProvider>().isCurrentAccountActor(
            accountId: post.authorUserId,
            wallet: post.authorWallet,
          );
  final choice = await showKubusSheet<CommunityRepostChoice>(
    context: context,
    title: l10n.communityRepostButtonLabel,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: undoOnly
          ? [
              KubusOptionRow(
                label: l10n.communityUnrepostAction,
                destructive: true,
                onTap: () =>
                    Navigator.of(sheetContext).pop(CommunityRepostChoice.undo),
              ),
            ]
          : [
              KubusOptionRow(
                label: l10n.communityQuickRepostAction,
                onTap: () =>
                    Navigator.of(sheetContext).pop(CommunityRepostChoice.quick),
              ),
              KubusOptionRow(
                label: l10n.communityRepostWithCommentAction,
                onTap: () => Navigator.of(sheetContext)
                    .pop(CommunityRepostChoice.withComment),
              ),
            ],
    ),
  );
  if (!context.mounted) return choice;
  switch (choice) {
    case CommunityRepostChoice.quick:
      await onQuickRepost();
      break;
    case CommunityRepostChoice.withComment:
      await onWriteRepost();
      break;
    case CommunityRepostChoice.undo:
      await onUndo?.call();
      break;
    case null:
      break;
  }
  return choice;
}

/// One family form for quote reposts from every Community surface.
///
/// The caller keeps its own success effects in [onSent]. An optional
/// [prepareToSend] preserves callers that first need to refresh account data.
Future<void> showCommunityWriteRepost(
  BuildContext context, {
  required CommunityPost post,
  required FutureOr<void> Function(CommunityPost repost, String? content)
      onSent,
  Future<bool> Function()? prepareToSend,
}) async {
  final interactions = context.read<CommunityInteractionsProvider>();
  final controller = TextEditingController();
  final l10n = AppLocalizations.of(context)!;
  var submitting = false;
  String? failure;
  var canRetry = true;

  Future<void> requestLeaveRepost(BuildContext leaveContext) async {
    if (submitting) return;
    if (controller.text.trim().isNotEmpty) {
      final discard = await confirmCommunityComposerLeave(leaveContext);
      if (!discard || !leaveContext.mounted) return;
    }
    if (leaveContext.mounted) closeKubusRoute(leaveContext);
  }

  await showKubusSheet<void>(
    context: context,
    title: l10n.postDetailRepostTitle,
    isDismissible: false,
    showCloseButton: false,
    titleContent: Builder(
      builder: (sheetContext) => CommunityComposerHeaderBar(
        title: Text(l10n.postDetailRepostTitle),
        padding: EdgeInsets.zero,
        trailing: TextButton(
          onPressed: submitting
              ? null
              : () => unawaited(requestLeaveRepost(sheetContext)),
          child: Text(l10n.commonCancel),
        ),
      ),
    ),
    builder: (sheetContext) => KubusDisposedWithSheet(
      onDispose: controller.dispose,
      child: StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> submitRepost() async {
            if (submitting) return;
            final fence = CommunitySessionFence(interactions);
            final content = controller.text.trim();
            if (communityPostExceedsLimit(content)) {
              setSheetState(() {
                canRetry = false;
                failure = l10n.communityComposerCharacterLimitExceeded(
                    kCommunityPostMaxCharacters);
              });
              return;
            }
            setSheetState(() {
              submitting = true;
              failure = null;
              canRetry = true;
            });

            late final CommunityPost createdRepost;
            try {
              if (prepareToSend != null) {
                final ready = await prepareToSend();
                if (!context.mounted) return;
                if (!fence.isCurrent) {
                  if (sheetContext.mounted && kubusRouteIsOpen(sheetContext)) {
                    setSheetState(() => submitting = false);
                  }
                  return;
                }
                if (!ready) {
                  setSheetState(() {
                    submitting = false;
                    failure = l10n.commonDidNotLoad;
                  });
                  return;
                }
              }
              createdRepost = await interactions.createRepost(
                originalPost: post,
                content: content.isEmpty ? null : content,
              );
            } catch (error) {
              if (!fence.isCurrent || error is CommunitySessionChanged) {
                if (sheetContext.mounted && kubusRouteIsOpen(sheetContext)) {
                  setSheetState(() => submitting = false);
                }
                return;
              }
              if (kDebugMode) {
                debugPrint('Community: quote repost failed: $error');
              }
              if (sheetContext.mounted && kubusRouteIsOpen(sheetContext)) {
                setSheetState(() {
                  submitting = false;
                  failure = l10n.communityComposerSendFailedInline;
                });
              }
              return;
            }

            if (!context.mounted) return;
            if (!fence.isCurrent) {
              if (sheetContext.mounted && kubusRouteIsOpen(sheetContext)) {
                setSheetState(() => submitting = false);
              }
              return;
            }
            if (!sheetContext.mounted || !kubusRouteIsOpen(sheetContext)) {
              return;
            }
            closeKubusRoute(sheetContext);
            await onSent(createdRepost, content.isEmpty ? null : content);
          }

          return KubusSendHold(
            busy: submitting,
            builder: (context, held) => PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, result) {
                if (!didPop && !held) {
                  unawaited(requestLeaveRepost(context));
                }
              },
              child: CommunityComposerFormBody(
                textField: CommunityComposerTextField(
                  label: l10n.postDetailRepostThoughtsHint,
                  controller: controller,
                  enabled: !submitting,
                  maxLines: 3,
                  counter: failure != null && !canRetry
                      ? null
                      : CommunityComposerCharacterCounter(
                          controller: controller),
                  onChanged: (_) {
                    if (failure != null && !canRetry) {
                      setSheetState(() => failure = null);
                    }
                  },
                ),
                attachments: _CommunityWriteRepostPreview(post: post),
                failure: failure == null
                    ? null
                    : KubusProblemLine(
                        failure!,
                        retryLabel: canRetry ? l10n.commonRetry : null,
                        onRetry: submitting || !canRetry
                            ? null
                            : () => unawaited(submitRepost()),
                      ),
                action: CommunityComposerSubmitAction(
                  label: l10n.postDetailRepostButton,
                  isLoading: submitting,
                  width:
                      MediaQuery.sizeOf(context).width >= KubusGrid.desktopFrom
                          ? 208
                          : null,
                  onPressed:
                      submitting ? null : () => unawaited(submitRepost()),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _CommunityWriteRepostPreview extends StatelessWidget {
  const _CommunityWriteRepostPreview({required this.post});

  final CommunityPost post;

  @override
  Widget build(BuildContext context) {
    final quoted = post.originalPost ?? post;
    final type = KubusFamilyType.of(context);
    final compactMediaUrls = communityPostPreviewMediaUrls(quoted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.postDetailRepostingLabel,
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s13),
        ProfileIdentitySummary(
          identity: quoted.authorIdentityData,
          avatarRadius: 24,
          fetchMissingAvatar: false,
          onTap: () => openProfileIdentity(context, quoted.authorIdentityData),
          titleStyle: type.body,
          subtitleStyle: type.small,
        ),
        const SizedBox(height: KubusSpace.s8),
        KubusFamilyBrandText(
          quoted.content,
          style: type.body,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
        ),
        if (compactMediaUrls.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              height: 120,
              width: double.infinity,
              child: CommunityPostMediaCarousel(
                mediaUrls: compactMediaUrls,
                compact: true,
                squareCorners: true,
                compactAspectRatio:
                    constraints.maxWidth.isFinite && constraints.maxWidth > 0
                        ? constraints.maxWidth / 120
                        : 16 / 9,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
