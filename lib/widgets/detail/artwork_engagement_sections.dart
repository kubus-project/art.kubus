import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/record_page_memory.dart';
import '../../models/artwork.dart';
import '../../models/artwork_comment.dart';
import '../../models/pending_action_intent.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/share/share_types.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_date_format.dart';
import '../identity/kubus_identity_avatar.dart';
import '../collaboration_panel.dart';
import '../glass_components.dart';
import '../inline_loading.dart';
import '../kubus_snackbar.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_account_watch.dart';
import '../creator/flat/creator_fields.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_sheet.dart';
import '../common/kubus_square_button.dart';
import '../common/kubus_tap_area.dart';

enum ArtworkCommentsLayoutMode { fill, compact }

class ArtworkCommentsPanelController {
  VoidCallback? _openAndScrollToTop;

  void _attach(VoidCallback callback) {
    _openAndScrollToTop = callback;
  }

  void _detach(VoidCallback callback) {
    if (_openAndScrollToTop == callback) {
      _openAndScrollToTop = null;
    }
  }

  void openAndScrollToTop() {
    _openAndScrollToTop?.call();
  }
}

class ArtworkCollaboratorsExpandableCard extends StatefulWidget {
  final Artwork artwork;
  final bool initiallyExpanded;

  const ArtworkCollaboratorsExpandableCard({
    super.key,
    required this.artwork,
    this.initiallyExpanded = false,
  });

  @override
  State<ArtworkCollaboratorsExpandableCard> createState() =>
      _ArtworkCollaboratorsExpandableCardState();
}

class _ArtworkCollaboratorsExpandableCardState
    extends State<ArtworkCollaboratorsExpandableCard> {
  late bool _expanded;
  String? _successfulEmptyScope;
  String? _activeScope;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  void didUpdateWidget(covariant ArtworkCollaboratorsExpandableCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artwork.id != widget.artwork.id) {
      _expanded = widget.initiallyExpanded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>();
    final canManage = profile.isCurrentAccount(widget.artwork.walletAddress);
    final scope = _scopeKey(
      widget.artwork.id,
      widget.artwork.walletAddress,
      AccountIdentity.accountKey,
      canManage,
    );
    if (_activeScope != scope) {
      _activeScope = scope;
      _successfulEmptyScope = null;
    }
    if (_successfulEmptyScope == scope) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;

    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    // A ruled section on the panel's ground, not a card.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.offset, width: 2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                button: true,
                expanded: _expanded,
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _expanded = !_expanded;
                    });
                  },
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minHeight: KubusSpace.s55),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.collectionSettingsCollaboration,
                            style: type.subheading,
                          ),
                        ),
                        KubusIcon(KubusGlyph.chevron,
                            quarterTurns: _expanded ? 2 : 0),
                      ],
                    ),
                  ),
                ),
              ),
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 220),
                crossFadeState: _expanded
                    ? CrossFadeState.showFirst
                    : CrossFadeState.showSecond,
                firstChild: Padding(
                  padding: const EdgeInsets.only(bottom: KubusSpace.s13),
                  child: CollaborationPanel(
                    key: ValueKey<String>('collaborators:$scope'),
                    entityType: 'artworks',
                    entityId: widget.artwork.id,
                    myRole: canManage ? 'owner' : null,
                    embedded: true,
                    onSuccessfulEmpty: () {
                      if (!mounted) return;
                      final currentCanManage = context
                          .read<ProfileProvider>()
                          .isCurrentAccount(widget.artwork.walletAddress);
                      final currentScope = _scopeKey(
                        widget.artwork.id,
                        widget.artwork.walletAddress,
                        AccountIdentity.accountKey,
                        currentCanManage,
                      );
                      if (currentScope == scope) {
                        setState(() => _successfulEmptyScope = scope);
                      }
                    },
                  ),
                ),
                secondChild: const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        const SizedBox(height: KubusSpacing.md),
      ],
    );
  }

  static String _scopeKey(
    String artworkId,
    String? ownerWallet,
    String accountKey,
    bool canManage,
  ) {
    final normalizedOwner = ownerWallet?.trim().toLowerCase() ?? '';
    return '$artworkId|$normalizedOwner|$accountKey|$canManage';
  }
}

class ArtworkCommentsExpandableCard extends StatefulWidget {
  final Artwork artwork;
  final bool isSignedIn;
  final bool initiallyExpanded;
  final ArtworkCommentsLayoutMode layoutMode;
  final BoxConstraints compactListConstraints;
  final ArtworkCommentsPanelController? controller;
  final VoidCallback? onClose;
  final double sideGutter;
  final Map<String, dynamic>? signInArguments;

  const ArtworkCommentsExpandableCard({
    super.key,
    required this.artwork,
    required this.isSignedIn,
    this.initiallyExpanded = true,
    this.layoutMode = ArtworkCommentsLayoutMode.compact,
    this.compactListConstraints = const BoxConstraints(
      minHeight: 120,
      maxHeight: 280,
    ),
    this.controller,
    this.onClose,
    this.sideGutter = KubusSpace.s21,
    this.signInArguments,
  });

  @override
  State<ArtworkCommentsExpandableCard> createState() =>
      _ArtworkCommentsExpandableCardState();
}

class _ArtworkCommentsExpandableCardState
    extends State<ArtworkCommentsExpandableCard> {
  late final TextEditingController _commentController;
  late final FocusNode _commentFocusNode;
  late final ScrollController _commentsScrollController;

  /// The comment being written here. It outlives this card, whose window closes
  /// on a tap beside it and whose panel moves on to the next work.
  RecordPageMemory _memoryOf(String artworkId) =>
      RecordPageMemory.of(ShareEntityType.artwork, 'comments/$artworkId');

  void _rememberWords() => _memoryOf(widget.artwork.id).write(
        text: _commentController.text,
        replyToCommentId: _replyToCommentId,
        replyToAuthorName: _replyToAuthorName,
      );

  void _takeRememberedWords() {
    final draft = _memoryOf(widget.artwork.id).draft;
    _commentController.text = draft?.text ?? '';
    _replyToCommentId = draft?.replyToCommentId;
    _replyToAuthorName = draft?.replyToAuthorName;
  }

  String? _replyToCommentId;
  String? _replyToAuthorName;
  PendingActionProvider? _pendingActions;
  PendingActionIntent? _restoredCommentIntent;
  String? _loadedArtworkId;
  late bool _expanded;
  final Set<String> _deleteDialogOpenCommentIds = <String>{};
  final Set<String> _deleteInFlightCommentIds = <String>{};

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _commentController = TextEditingController();
    _commentFocusNode = FocusNode();
    _commentsScrollController = ScrollController();
    widget.controller?._attach(_openAndScrollToTop);
    _takeRememberedWords();
    _ensureCommentsLoaded(force: true);
  }

  @override
  void didUpdateWidget(covariant ArtworkCommentsExpandableCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(_openAndScrollToTop);
      widget.controller?._attach(_openAndScrollToTop);
    }

    if (oldWidget.artwork.id != widget.artwork.id) {
      _takeRememberedWords();
      _restoredCommentIntent = null;
      _expanded = widget.initiallyExpanded;
      _ensureCommentsLoaded(force: true);
      _restoreKeptCommentDraft();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    PendingActionProvider? next;
    try {
      next = context.read<PendingActionProvider>();
    } catch (_) {}
    if (!identical(next, _pendingActions)) {
      _pendingActions?.removeListener(_restoreKeptCommentDraft);
      _pendingActions = next;
      _pendingActions?.addListener(_restoreKeptCommentDraft);
    }
    _restoreKeptCommentDraft();
  }

  void _restoreKeptCommentDraft() {
    if (!mounted || _restoredCommentIntent != null) return;
    final intent = _pendingActions?.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.artwork,
      targetId: widget.artwork.id,
    );
    if (intent == null) return;
    _restoredCommentIntent = intent;
    // A composer that stayed open under the sign-in still holds its words.
    // They stand; the kept comment is only tied to them, so that sending or
    // leaving settles it.
    if (_commentController.text.trim().isNotEmpty) return;
    _commentController.text = intent.draftText ?? '';
    _replyToCommentId = intent.replyToCommentId;
    _replyToAuthorName = intent.replyToAuthorName;
    _rememberWords();
    setState(() {});
  }

  @override
  void dispose() {
    _pendingActions?.removeListener(_restoreKeptCommentDraft);
    widget.controller?._detach(_openAndScrollToTop);
    final restored = _restoredCommentIntent;
    if (restored != null) {
      unawaited(_pendingActions?.leaveRestoredCommentDraft(
        restored,
        _commentController.text,
        replyToCommentId: _replyToCommentId,
        replyToAuthorName: _replyToAuthorName,
      ));
    }
    _commentController.dispose();
    _commentFocusNode.dispose();
    _commentsScrollController.dispose();
    super.dispose();
  }

  bool _commentsQueued = false;

  void _ensureCommentsLoaded({bool force = false}) {
    final artworkId = widget.artwork.id.trim();
    if (artworkId.isEmpty) return;
    if (!force && _loadedArtworkId == artworkId) return;
    _loadedArtworkId = artworkId;
    // Reading tells its listeners at once, which is not allowed while this
    // frame is still being built. Until then the card already says it reads.
    _commentsQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loadedArtworkId != artworkId) return;
      setState(() => _commentsQueued = false);
      unawaited(
        context.read<ArtworkProvider>().loadComments(artworkId, force: force),
      );
    });
  }

  void _openAndScrollToTop() {
    if (!mounted) return;
    if (!_expanded) {
      setState(() {
        _expanded = true;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_commentsScrollController.hasClients) {
        _commentsScrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final onClose = widget.onClose;
    // The 44 px target around a 20 px drawing leaves 12 px on each side.
    final rightGutter = onClose == null || widget.sideGutter <= 12
        ? widget.sideGutter
        : widget.sideGutter - 12;
    final provider = context.watch<ArtworkProvider>();
    final comments = provider.getComments(widget.artwork.id);
    final isLoading = _commentsQueued ||
        provider.isLoading('load_comments_${widget.artwork.id}');
    final loadError = provider.commentLoadError(widget.artwork.id);

    return ColoredBox(
      key: const ValueKey<String>('map-comments-ground'),
      color: colors.ground,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              widget.sideGutter,
              KubusSpace.s21,
              rightGutter,
              KubusSpace.s13,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.artwork.reportedCommentsCount == null
                        ? l10n.commonComments
                        : '${l10n.commonComments} (${widget.artwork.commentsCount})',
                    style: type.subheading,
                  ),
                ),
                if (onClose == null)
                  IconButton(
                    iconSize: 20,
                    visualDensity: VisualDensity.compact,
                    tooltip:
                        _expanded ? l10n.commonCollapse : l10n.commonExpand,
                    onPressed: () {
                      setState(() {
                        _expanded = !_expanded;
                      });
                    },
                    icon: KubusIcon(KubusGlyph.chevron,
                        quarterTurns: _expanded ? 2 : 0),
                  ),
                IconButton(
                  iconSize: 20,
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n.commonRefresh,
                  onPressed: () => _ensureCommentsLoaded(force: true),
                  icon: const KubusIcon(KubusGlyph.refresh),
                ),
                if (onClose != null)
                  KubusPressable(
                    label: l10n.commonClose,
                    tooltip: l10n.commonClose,
                    onPressed: onClose,
                    child: const SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: KubusIcon(KubusGlyph.close, size: 20),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onClose != null || _expanded) ...[
            const SizedBox(height: KubusSpace.s8),
            if (widget.layoutMode == ArtworkCommentsLayoutMode.fill)
              Expanded(
                child: _buildCommentsBody(
                  comments: comments,
                  isLoading: isLoading,
                  loadError: loadError,
                ),
              )
            else
              Padding(
                padding: EdgeInsets.fromLTRB(
                  widget.sideGutter,
                  KubusSpace.s13,
                  widget.sideGutter,
                  KubusSpace.s21,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConstrainedBox(
                      constraints: widget.compactListConstraints,
                      child: _buildCommentsBody(
                        comments: comments,
                        isLoading: isLoading,
                        loadError: loadError,
                      ),
                    ),
                    const SizedBox(height: KubusSpace.s13),
                    _buildCommentComposer(provider),
                  ],
                ),
              ),
            if (widget.layoutMode == ArtworkCommentsLayoutMode.fill) ...[
              const SizedBox(height: KubusSpace.s8),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  widget.sideGutter,
                  KubusSpace.s8,
                  widget.sideGutter,
                  KubusSpace.s21,
                ),
                child: _buildCommentComposer(provider),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildCommentsBody({
    required List<ArtworkComment> comments,
    required bool isLoading,
    required String? loadError,
  }) {
    if (isLoading) {
      return const Center(child: InlineLoading());
    }
    if (loadError != null) {
      return _buildCommentsError(
        AppLocalizations.of(context)!.communityCommentsLoadFailed,
        onRetry: () => _ensureCommentsLoaded(force: true),
      );
    }
    if (comments.isEmpty) {
      return _buildCommentsEmpty();
    }

    return ListView(
      controller: _commentsScrollController,
      primary: false,
      padding: EdgeInsets.zero,
      children: [
        for (final comment in comments) ...[
          ..._buildCommentTreeWidgets(
            comment: comment,
            provider: context.read<ArtworkProvider>(),
            depth: 0,
          ),
        ],
      ],
    );
  }

  Widget _buildCommentsEmpty() {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.postDetailNoCommentsTitle,
            style: type.subheading,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: KubusSpace.s13),
          Text(
            l10n.postDetailNoCommentsDescription,
            style: type.body,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildCommentsError(String message, {required VoidCallback onRetry}) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(KubusSpace.s13),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              style: type.body.copyWith(color: colors.ink),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: KubusSpace.s13),
            TextButton(
              onPressed: onRetry,
              child: Text(l10n.commonRetry),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildCommentTreeWidgets({
    required ArtworkComment comment,
    required ArtworkProvider provider,
    required int depth,
  }) {
    final widgets = <Widget>[
      _buildCommentTile(comment: comment, provider: provider, depth: depth),
      const SizedBox(height: KubusSpace.s13),
    ];

    for (final reply in comment.replies) {
      widgets.addAll(
        _buildCommentTreeWidgets(
          comment: reply,
          provider: provider,
          depth: depth + 1,
        ),
      );
    }

    return widgets;
  }

  Widget _buildCommentTile({
    required ArtworkComment comment,
    required ArtworkProvider provider,
    required int depth,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final scheme = Theme.of(context).colorScheme;
    final canModify =
        context.read<ProfileProvider>().isCurrentAccount(comment.userId);

    Future<void> showHistory() async {
      if (!comment.isEdited || comment.originalContent == null) return;
      await showKubusDialog<void>(
        context: context,
        builder: (dialogContext) {
          return KubusAlertDialog(
            title: Text(l10n.commentHistoryTitle),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.commentHistoryCurrentLabel,
                    style: KubusTextStyles.sectionTitle,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    comment.content,
                    style: KubusTextStyles.detailBody,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.commentHistoryOriginalLabel,
                    style: KubusTextStyles.sectionTitle,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    comment.originalContent ?? '',
                    style: KubusTextStyles.detailBody,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.commonClose),
              ),
            ],
          );
        },
      );
    }

    Future<void> promptEdit() async {
      final messenger = ScaffoldMessenger.of(context);
      final controller = TextEditingController(text: comment.content);
      final accountStillHeld = kubusAccountHeld(context);
      bool saving = false;
      ModalRoute<dynamic>? editor;
      await showKubusDialog<void>(
        context: context,
        barrierDismissible: !saving,
        builder: (dialogContext) {
          var failed = false;
          editor = ModalRoute.of(dialogContext);
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return KubusAlertDialog(
                title: Text(l10n.commentEditTitle),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: controller,
                      maxLines: null,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: l10n.postDetailWriteCommentHint,
                      ),
                    ),
                    // Said here: a notice would be behind the dialog.
                    if (failed) ...[
                      const SizedBox(height: KubusSpace.s13),
                      CreatorProblem(l10n.commentEditFailedToast),
                    ],
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed:
                        saving ? null : () => Navigator.of(dialogContext).pop(),
                    child: Text(l10n.commonCancel),
                  ),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final next = controller.text.trim();
                            if (next.isEmpty) return;
                            if (!accountStillHeld()) {
                              closeKubusRoute(dialogContext);
                              return;
                            }
                            setDialogState(() {
                              saving = true;
                              failed = false;
                            });
                            try {
                              await provider.editArtworkComment(
                                artworkId: widget.artwork.id,
                                commentId: comment.id,
                                content: next,
                              );
                              if (!mounted || !accountStillHeld()) return;
                              if (dialogContext.mounted &&
                                  (editor?.isActive ?? false)) {
                                closeKubusRoute(dialogContext);
                              }
                              messenger.showKubusSnackBar(
                                SnackBar(
                                  content: Text(l10n.commentUpdatedToast),
                                ),
                              );
                            } catch (_) {
                              if (!mounted || !accountStillHeld()) return;
                              if (editor?.isActive ?? false) {
                                setDialogState(() => failed = true);
                              } else {
                                // The dialog was closed while it saved.
                                messenger.showKubusSnackBar(
                                  SnackBar(
                                    content: Text(l10n.commentEditFailedToast),
                                  ),
                                  tone: KubusSnackBarTone.error,
                                );
                              }
                            } finally {
                              if (dialogContext.mounted) {
                                setDialogState(() => saving = false);
                              }
                            }
                          },
                    child: Text(l10n.commonSave),
                  ),
                ],
              );
            },
          );
        },
      );
      // The field still stands while the dialog leaves.
      await editor?.completed;
      controller.dispose();
    }

    Future<void> promptDelete() async {
      if (_deleteDialogOpenCommentIds.contains(comment.id) ||
          _deleteInFlightCommentIds.contains(comment.id)) {
        return;
      }

      final messenger = ScaffoldMessenger.of(context);
      final accountStillHeld = kubusAccountHeld(context);
      _deleteDialogOpenCommentIds.add(comment.id);
      final confirmed = await showKubusDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return KubusAlertDialog(
            size: KubusDialogSize.compact,
            title: Text(l10n.commentDeleteConfirmTitle),
            content: Text(l10n.commentDeleteConfirmMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: KubusColorRoles.of(context).destructive,
                  foregroundColor: KubusColorRoles.of(context).onDestructive,
                ),
                child: Text(l10n.commonDelete),
              ),
            ],
          );
        },
      ).whenComplete(() {
        _deleteDialogOpenCommentIds.remove(comment.id);
      });
      if (confirmed != true || !accountStillHeld()) return;
      if (_deleteInFlightCommentIds.contains(comment.id)) return;

      _deleteInFlightCommentIds.add(comment.id);
      try {
        await provider.deleteArtworkComment(
          artworkId: widget.artwork.id,
          commentId: comment.id,
        );
        if (!mounted || !accountStillHeld()) return;
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.commentDeletedToast)),
        );
      } catch (_) {
        if (!mounted || !accountStillHeld()) return;
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.commentDeleteFailedToast),
            backgroundColor: scheme.errorContainer,
          ),
        );
      } finally {
        _deleteInFlightCommentIds.remove(comment.id);
      }
    }

    final isReply = depth > 0;
    return Padding(
      padding: EdgeInsets.only(
        left: depth * KubusSpace.s34,
        top: KubusSpace.s8,
        bottom: KubusSpace.s8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusIdentityAvatar(
            avatarUrl: comment.userAvatarUrl,
            wallet: comment.userId,
            radius: isReply ? 14 : 18,
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // A long name keeps its line; the time then stands under it.
                    Expanded(
                      child: Wrap(
                        spacing: KubusSpace.s8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            comment.userName,
                            style: type.rowTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            [
                              KubusDateFormat.relative(l10n, comment.createdAt),
                              if (comment.isEdited) l10n.commonEditedTag,
                            ].join('  ·  '),
                            style: type.small,
                          ),
                        ],
                      ),
                    ),
                    if (canModify)
                      IconButton(
                        tooltip: l10n.commonMore,
                        icon: const KubusIcon(KubusGlyph.more),
                        style: IconButton.styleFrom(
                          shape: const RoundedRectangleBorder(),
                        ),
                        onPressed: () async {
                          final value = await showKubusSheet<String>(
                            context: context,
                            title: comment.userName,
                            tapBesideCloses: true,
                            builder: (sheetContext) => Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                KubusOptionRow(
                                  label: l10n.commonEdit,
                                  onTap: () =>
                                      Navigator.of(sheetContext).pop('edit'),
                                ),
                                KubusOptionRow(
                                  label: l10n.commonDelete,
                                  destructive: true,
                                  onTap: () =>
                                      Navigator.of(sheetContext).pop('delete'),
                                ),
                              ],
                            ),
                          );
                          if (!context.mounted) return;
                          if (value == 'edit') await promptEdit();
                          if (value == 'delete') await promptDelete();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: KubusSpace.s8),
                KubusTapArea(
                  behavior: HitTestBehavior.opaque,
                  onTap: (comment.isEdited && comment.originalContent != null)
                      ? showHistory
                      : null,
                  child: Text(comment.content, style: type.body),
                ),
                const SizedBox(height: KubusSpace.s8),
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _toggleCommentLike(provider, comment.id),
                      icon: KubusIcon(
                        KubusGlyph.heart(comment.isLikedByCurrentUser),
                        size: 16,
                        color: comment.isLikedByCurrentUser
                            ? colors.active
                            : colors.secondary,
                      ),
                      tooltip: l10n.commonLikes,
                      visualDensity: VisualDensity.compact,
                    ),
                    if (comment.likesCount > 0)
                      Text(comment.likesCount.toString(), style: type.small),
                    const SizedBox(width: KubusSpace.s13),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _replyToCommentId = comment.id;
                          _replyToAuthorName = comment.userName;
                        });
                        _commentController.text = '@${comment.userName} ';
                        _commentController.selection =
                            TextSelection.fromPosition(
                          TextPosition(offset: _commentController.text.length),
                        );
                        _rememberWords();
                        FocusScope.of(context).requestFocus(_commentFocusNode);
                      },
                      child: Text(l10n.commonReply, style: type.link),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentComposer(ArtworkProvider provider) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final isSubmitting = provider.isLoading('comment_${widget.artwork.id}');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_replyToAuthorName != null)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.postDetailReplyingToLabel(_replyToAuthorName!),
                    style: type.body.copyWith(color: colors.secondary),
                  ),
                ),
                IconButton(
                  tooltip: l10n.commonClose,
                  onPressed: () {
                    setState(() {
                      _replyToAuthorName = null;
                      _replyToCommentId = null;
                    });
                    _commentController.clear();
                    _rememberWords();
                  },
                  icon: const KubusIcon(KubusGlyph.close),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _commentController,
                focusNode: _commentFocusNode,
                onChanged: (_) => _rememberWords(),
                minLines: 1,
                maxLines: 4,
                style: type.body,
                decoration: InputDecoration(
                  hintText: l10n.artworkCommentAddHint,
                  hintStyle: type.body.copyWith(color: colors.secondary),
                  filled: false,
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                ),
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            KubusSquareButton(
              label: l10n.commonSend,
              icon: KubusGlyph.send,
              onPressed: () => _submitComment(provider, widget.isSignedIn),
              isLoading: isSubmitting,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _submitComment(ArtworkProvider provider, bool isSignedIn) async {
    final content = _commentController.text.trim();
    if (content.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;
    // The map's panel may show another work before this one has answered.
    final artworkId = widget.artwork.id;

    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionType: PendingActionType.comment,
      actionLabel: l10n.commonComments.toLowerCase(),
      returnRoute: '/a/${Uri.encodeComponent(artworkId)}',
      targetType: PendingActionTargetType.artwork,
      targetId: artworkId,
      draftText: content,
      replyToCommentId: _replyToCommentId,
      replyToAuthorName: _replyToAuthorName,
      sourceScreen: 'artwork_engagement',
    );
    if (!authenticated || !mounted) return;
    final accountStillHeld = kubusAccountHeld(context);

    final parentId = _replyToCommentId;
    final keptIntent = _restoredCommentIntent;
    // Taken now: a late answer must not touch the words of another account.
    final kept = _memoryOf(artworkId);

    try {
      await provider.addComment(
        artworkId: artworkId,
        content: content,
        parentCommentId: parentId,
      );
      final restoredIntent = widget.artwork.id == artworkId
          ? _restoredCommentIntent ?? keptIntent
          : keptIntent;
      if (restoredIntent != null) {
        await _pendingActions?.completeRestoredCommentDraft(restoredIntent);
        if (_restoredCommentIntent == restoredIntent) {
          _restoredCommentIntent = null;
        }
      }
      // Sent, so no longer kept, even if the card has closed meanwhile.
      if (kept.draft?.text.trim() == content &&
          kept.draft?.replyToCommentId == parentId) {
        kept.clear();
      }
      if (!mounted || !accountStillHeld()) return;
      // Words written meanwhile, here or on the next work, are not the sent
      // ones and stay.
      if (widget.artwork.id == artworkId &&
          _replyToCommentId == parentId &&
          _commentController.text.trim() == content) {
        _commentController.clear();
        setState(() {
          _replyToCommentId = null;
          _replyToAuthorName = null;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_commentsScrollController.hasClients) {
            _commentsScrollController.animateTo(
              _commentsScrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });
      }
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.artworkCommentAddedToast,
            style: KubusTypography.inter(),
          ),
          backgroundColor: Theme.of(context).colorScheme.primary,
          duration: const Duration(seconds: 2),
        ),
      );
    } on BackendApiRequestException catch (e) {
      if (!mounted || !accountStillHeld()) return;
      final authRequired = e.statusCode == 401 || e.statusCode == 403;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            authRequired
                ? l10n.communityCommentAuthRequiredToast
                : l10n.postDetailAddCommentFailedToast,
            style: KubusTypography.inter(),
          ),
          action: authRequired
              ? SnackBarAction(
                  label: l10n.commonSignIn,
                  onPressed: () {
                    navigator.pushNamed(
                      '/sign-in',
                      arguments: widget.signInArguments ??
                          {
                            'redirectRoute': '/artwork',
                            'redirectArguments': {
                              'artworkId': artworkId,
                            },
                          },
                    );
                  },
                )
              : null,
        ),
      );
    } catch (_) {
      if (!mounted || !accountStillHeld()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.commonSomethingWentWrong,
            style: KubusTypography.inter(),
          ),
        ),
      );
    }
  }

  Future<void> _toggleCommentLike(
    ArtworkProvider provider,
    String commentId,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonLikes.toLowerCase(),
      returnRoute: '/a/${Uri.encodeComponent(widget.artwork.id)}',
    );
    if (!authenticated || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final accountStillHeld = kubusSameAccount(context);
    try {
      await provider.toggleCommentLike(widget.artwork.id, commentId);
    } catch (_) {
      if (!mounted || !accountStillHeld()) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.postDetailUpdateCommentLikeFailedToast)),
      );
    }
  }
}
