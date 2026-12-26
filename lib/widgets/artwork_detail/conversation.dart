part of 'artwork_detail_page.dart';

extension _Conversation on _ArtworkDetailState {
  void _toggleTalk(ArtworkProvider provider, {bool scroll = false}) {
    _update(() => _showComments = !_showComments);
    if (!_showComments) {
      _commentsScrollGeneration++;
      return;
    }
    if (scroll) {
      unawaited(_openCommentsAndScroll(provider));
    } else if (!provider.isLoading('load_comments_${widget.artworkId}')) {
      unawaited(provider.loadComments(widget.artworkId));
    }
  }

  Future<bool> _auth(String label) async {
    final session = _capturePageSession();
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: label,
      returnRoute: _publicReturnRoute(context),
      returnArguments: _returnArguments,
    );
    return authenticated && _pageSessionStillHolds(session);
  }

  Future<void> _write(Artwork a, [ArtworkComment? reply]) async {
    if (_sending) return;
    final l = AppLocalizations.of(context)!;
    final session = _capturePageSession();
    if (!await _auth(l.commonComments) ||
        !mounted ||
        !_pageSessionStillHolds(session) ||
        a.id != widget.artworkId) {
      return;
    }
    _update(() {
      _postedId = null;
      _writing = true;
      if (reply != null) {
        _replyToCommentId = reply.id;
        _replyToAuthorName = reply.userName;
        _commentController.text = '@${reply.userName} ';
        _commentController.selection =
            TextSelection.collapsed(offset: _commentController.text.length);
      }
    });
    if (KubusGrid.of(context).isDesktop) {
      await _showEntry();
      return;
    }
    final provider = context.read<ArtworkProvider>();
    await showAccountModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: KubusFamilyColors.of(context).ground,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        builder: (sheet) {
          _editorSheet = ModalRoute.of<void>(sheet);
          _ownedSurfaces.trackRoute(_editorSheet);
          return StatefulBuilder(builder: (sheet, refresh) {
            if (!mounted || !_pageSessionStillHolds(session)) {
              return const SizedBox.shrink();
            }
            _refreshEditor = refresh;
            return Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(sheet).bottom),
                child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(KubusSpace.s21),
                        child: _editor(a, provider))));
          });
        });
    _refreshEditor = null;
    _editorSheet = null;
    if (mounted && _pageSessionStillHolds(session)) {
      _update(() => _writing = false);
    }
  }

  void _changeEditor(VoidCallback change) {
    _update(change);
    if (_editorSheet?.isCurrent == true) _refreshEditor?.call(() {});
  }

  void _cancelDraft() {
    _closeEditor();
    _update(_clearDraft);
  }

  void _closeEditor() {
    final sheet = _editorSheet;
    if (sheet != null && sheet.isCurrent) sheet.navigator?.pop();
  }

  Widget _editor(Artwork artwork, ArtworkProvider provider) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return _stack([
      if (_replyToAuthorName != null)
        Row(children: [
          Expanded(
              child:
                  Text(l.workReplying(_replyToAuthorName!), style: type.small)),
          _action(
              context,
              'cancel-reply',
              KubusGlyph.close,
              l.workCancelReply,
              _sending
                  ? null
                  : () => _changeEditor(() {
                        final prefix = '@${_replyToAuthorName!} ';
                        if (_commentController.text.startsWith(prefix)) {
                          _commentController.text =
                              _commentController.text.substring(prefix.length);
                        }
                        _replyToCommentId = null;
                        _replyToAuthorName = null;
                      }))
        ]),
      if (_submitFailure != null)
        Semantics(
            liveRegion: true, child: Text(_submitFailure!, style: type.small)),
      TextField(
          controller: _commentController,
          enabled: !_sending,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(hintText: l.workPrompt)),
      Wrap(spacing: 13, children: [
        TextButton(
            onPressed: _sending ? null : _cancelDraft,
            child: Text(l.commonCancel)),
        TextButton(
            onPressed:
                _sending ? null : () => _submitComment(artwork, provider),
            child: Text(l.workPostComment))
      ])
    ]);
  }

  Future<void> _showEntry() async {
    final session = _capturePageSession();
    await WidgetsBinding.instance.endOfFrame;
    if (!_pageSessionStillHolds(session)) return;
    final entry = _postedKey.currentContext ?? _composerKey.currentContext;
    if (entry != null && entry.mounted) {
      await Scrollable.ensureVisible(entry, alignment: .5);
    }
  }

  void _clearDraft() {
    _replyToCommentId = null;
    _replyToAuthorName = null;
    _writing = false;
    _submitFailure = null;
    _commentController.clear();
  }

  Widget _conversation(Artwork artwork, ArtworkProvider provider, bool signed) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final comments = provider.getComments(artwork.id);
    final loading = provider.isLoading('load_comments_${artwork.id}');
    final failed = provider.commentLoadError(artwork.id) != null;
    final toggle =
        _showComments ? l.artworkDetailHideComments : l.commonComments;
    void refresh() {
      if (!_showComments) _update(() => _showComments = !_showComments);
      unawaited(provider.loadComments(artwork.id, force: true));
    }

    return _stack(key: _commentsSectionKey, [
      KubusSquareTitle(
          key: const Key('art-detail-comments-heading'),
          title: l.workTalk,
          headingLevel: 2,
          slant: KubusSlant.falling,
          overLowEnd: Row(mainAxisSize: MainAxisSize.min, children: [
            _action(context, 'refresh', KubusGlyph.refresh, l.commonRefresh,
                loading ? null : refresh),
            const SizedBox(width: 8),
            _action(context, 'disclosure', KubusGlyph.chevron, toggle,
                () => _toggleTalk(provider),
                selected: _showComments, turns: _showComments ? 2 : 0)
          ]),
          underHighEnd: artwork.reportedCommentsCount == null
              ? null
              : Text(l.commonCommentsCount(artwork.commentsCount),
                  style: type.smallStrong, key: const Key('work-total'))),
      if (_showComments) ...[
        if (loading)
          const InlineLoading()
        else if (failed) ...[
          Text(l.communityCommentsLoadFailed, style: type.body),
          _action(context, 'retry-thread', KubusGlyph.refresh, l.commonRetry,
              refresh,
              text: l.commonRetry)
        ] else if (comments.isEmpty) ...[
          Text(l.postDetailNoCommentsTitle,
              key: const Key('work-empty'), style: type.rowTitle),
          const SizedBox(height: 8),
          Text(l.workPrompt, key: const Key('work-invite'), style: type.small),
          const SizedBox(height: 13)
        ],
        for (final comment in comments)
          ..._buildCommentTree(
              artwork: artwork, comment: comment, provider: provider, depth: 0),
        if (!loading)
          KeyedSubtree(
              key: _composerKey,
              child: !signed
                  ? _action(context, 'join', KubusGlyph.signin, l.workJoin,
                      () => _write(artwork), text: l.workJoin)
                  : !_writing || !KubusGrid.of(context).isDesktop
                      ? SizedBox(
                          width: double.infinity,
                          child: _action(context, 'compose', KubusGlyph.comment,
                              l.workAddComment, () => _write(artwork),
                              text: l.workPrompt,
                              outline: true,
                              height: 55,
                              compose: true))
                      : _editor(artwork, provider))
      ]
    ]);
  }

  Widget _buildCommentItem(
      {required Artwork artwork,
      required ArtworkComment comment,
      required ArtworkProvider provider,
      required int depth}) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final mine =
        context.read<ProfileProvider>().isCurrentAccount(comment.userId);
    final liked = comment.isLikedByCurrentUser;
    final days = DateTime.now().difference(comment.createdAt).inDays;
    final time = days > 0 && days < 31
        ? l10n.commonDaysAgo(days)
        : DateFormat.yMMMd(l10n.localeName)
            .add_Hm()
            .format(comment.createdAt.toLocal());
    return Padding(
        key: _postedId == comment.id ? _postedKey : null,
        padding: EdgeInsets.only(left: depth > 0 ? 21 : 0, bottom: 21),
        child: Row(
            key: ValueKey('work-root-${comment.id}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox.square(
                  key: ValueKey('work-person-${comment.id}'),
                  dimension: 44,
                  child: Center(
                      child: KubusIdentityAvatar(
                          avatarUrl: comment.userAvatarUrl,
                          wallet: comment.userId,
                          radius: 17,
                          enableProfileNavigation: true))),
              const SizedBox(width: 13),
              Expanded(
                  child: _stack([
                Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      KubusFamilyBrandText(comment.userName,
                          key: ValueKey('work-author-${comment.id}'),
                          style:
                              type.body.copyWith(fontWeight: FontWeight.w800)),
                      Text(time, style: type.small),
                      if (comment.isEdited)
                        Text(l10n.commonEditedTag, style: type.small),
                      if (mine)
                        _action(
                            context,
                            'more-${comment.id}',
                            KubusGlyph.more,
                            l10n.commonMore,
                            () => _showCommentOptions(
                                comment: comment, provider: provider))
                    ]),
                KubusFamilyBrandText(comment.content,
                    key: ValueKey('work-message-${comment.id}'),
                    style: type.body),
                const SizedBox(height: 8),
                Wrap(spacing: 13, children: [
                  _action(
                      context,
                      'like-${comment.id}',
                      KubusGlyph.like,
                      liked
                          ? l10n.commentUnlikeTooltip
                          : l10n.commentLikeTooltip, () async {
                    if (await _auth(l10n.workSignInForLike) && mounted) {
                      await provider.toggleCommentLike(artwork.id, comment.id);
                    }
                  },
                      active: liked,
                      text: comment.likesCount > 0
                          ? comment.likesCount.toString()
                          : null,
                      width: comment.likesCount < 10 ? 48 : null,
                      height: 48),
                  _action(
                      context,
                      'reply-${comment.id}',
                      KubusGlyph.reply,
                      l10n.workReplyTo(comment.userName),
                      () => _write(artwork, comment),
                      text: l10n.commonReply,
                      height: 48),
                  if (comment.isEdited && comment.originalContent != null)
                    _action(context, 'history-${comment.id}', KubusGlyph.time,
                        l10n.commentHistoryTitle, () {
                      showKubusDialog<void>(
                        context: context,
                        builder: (dialogContext) {
                          _ownedSurfaces
                              .trackRoute(ModalRoute.of(dialogContext));
                          return KubusAlertDialog(
                            title: Text(l10n.commentHistoryTitle),
                            content: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.commentHistoryCurrentLabel,
                                    style: DetailTypography.cardTitle(context),
                                  ),
                                  const SizedBox(height: DetailSpacing.sm),
                                  SelectableText(
                                    comment.content,
                                    style: DetailTypography.body(context),
                                  ),
                                  const SizedBox(height: DetailSpacing.lg),
                                  Text(
                                    l10n.commentHistoryOriginalLabel,
                                    style: DetailTypography.cardTitle(context),
                                  ),
                                  const SizedBox(height: DetailSpacing.sm),
                                  SelectableText(
                                    comment.originalContent ?? '',
                                    style: DetailTypography.body(context),
                                  ),
                                ],
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                child: Text(l10n.commonClose),
                              ),
                            ],
                          );
                        },
                      );
                    })
                ])
              ]))
            ]));
  }

  List<Widget> _buildCommentTree({
    required Artwork artwork,
    required ArtworkComment comment,
    required ArtworkProvider provider,
    required int depth,
  }) {
    final widgets = <Widget>[
      _buildCommentItem(
        artwork: artwork,
        comment: comment,
        provider: provider,
        depth: depth,
      ),
    ];

    for (final r in comment.replies) {
      widgets.addAll(
        _buildCommentTree(
          artwork: artwork,
          comment: r,
          provider: provider,
          depth: depth + 1,
        ),
      );
    }

    return widgets;
  }

  Future<void> _showCommentOptions({
    required ArtworkComment comment,
    required ArtworkProvider provider,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    await showSubjectOptionsSheet(
      context: context,
      onRouteOpened: _ownedSurfaces.trackRoute,
      title: comment.userName,
      subtitle: l10n.commonComments,
      actions: [
        SubjectOptionsAction(
          id: 'edit',
          icon: Icons.edit_outlined,
          label: l10n.commonEdit,
          onSelected: () => _editComment(comment: comment, provider: provider),
        ),
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: l10n.commonDelete,
          isDestructive: true,
          onSelected: () =>
              _deleteComment(comment: comment, provider: provider),
        ),
      ],
    );
  }

  Future<void> _editComment({
    required ArtworkComment comment,
    required ArtworkProvider provider,
  }) async {
    final session = _capturePageSession();
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: comment.content);
    ModalRoute<dynamic>? editor;
    bool saving = false;

    await showKubusDialog<void>(
      context: context,
      barrierDismissible: !saving,
      builder: (dialogContext) {
        editor = ModalRoute.of(dialogContext);
        _ownedSurfaces.trackRoute(editor);
        var failed = false;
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
                          if (next.isEmpty ||
                              !_pageSessionStillHolds(session) ||
                              !context
                                  .read<ProfileProvider>()
                                  .isCurrentAccount(comment.userId)) {
                            return;
                          }
                          setDialogState(() {
                            saving = true;
                            failed = false;
                          });
                          try {
                            await provider.editArtworkComment(
                              artworkId: widget.artworkId,
                              commentId: comment.id,
                              content: next,
                            );
                            if (!mounted || !_pageSessionStillHolds(session)) {
                              return;
                            }
                            if (dialogContext.mounted) {
                              closeKubusRoute(dialogContext);
                            }
                            messenger.showKubusSnackBar(
                              SnackBar(content: Text(l10n.commentUpdatedToast)),
                            );
                          } catch (_) {
                            if (!mounted || !_pageSessionStillHolds(session)) {
                              return;
                            }
                            if (editor?.isActive ?? false) {
                              setDialogState(() => failed = true);
                            } else {
                              // The dialog was closed while it saved.
                              messenger.showKubusSnackBar(
                                SnackBar(
                                    content: Text(l10n.commentEditFailedToast)),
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

    await editor?.completed;
    controller.dispose();
  }

  Future<void> _deleteComment({
    required ArtworkComment comment,
    required ArtworkProvider provider,
  }) async {
    final session = _capturePageSession();
    if (_deleteDialogOpenCommentIds.contains(comment.id) ||
        _deleteInFlightCommentIds.contains(comment.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);

    _deleteDialogOpenCommentIds.add(comment.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) {
        _ownedSurfaces.trackRoute(ModalRoute.of(dialogContext));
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

    if (confirmed != true ||
        !mounted ||
        !_pageSessionStillHolds(session) ||
        !context.read<ProfileProvider>().isCurrentAccount(comment.userId)) {
      return;
    }
    if (_deleteInFlightCommentIds.contains(comment.id)) return;
    _deleteInFlightCommentIds.add(comment.id);
    try {
      await provider.deleteArtworkComment(
        artworkId: widget.artworkId,
        commentId: comment.id,
      );
      if (!mounted || !_pageSessionStillHolds(session)) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commentDeletedToast)),
      );
    } catch (_) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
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

  void _submitComment(Artwork artwork, ArtworkProvider provider) async {
    final session = _capturePageSession();
    final content = _commentController.text.trim();
    if (_sending || content.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonComments.toLowerCase(),
      returnRoute: _publicReturnRoute(context),
      returnArguments: _returnArguments,
    );
    if (!authenticated ||
        !mounted ||
        _sending ||
        !_pageSessionStillHolds(session)) {
      return;
    }

    final parentId = _replyToCommentId;

    Iterable<ArtworkComment> flatten(List<ArtworkComment> rows) sync* {
      for (final row in rows) {
        yield row;
        yield* flatten(row.replies);
      }
    }

    final before =
        flatten(provider.getComments(artwork.id)).map((row) => row.id).toSet();
    _changeEditor(() {
      _sending = true;
      _submitFailure = null;
    });
    try {
      await provider.addComment(
        artworkId: artwork.id,
        content: content,
        parentCommentId: parentId,
      );

      if (!mounted || !_pageSessionStillHolds(session)) return;
      final profile = context.read<ProfileProvider>();
      _postedId = flatten(provider.getComments(artwork.id))
          .where((row) =>
              !before.contains(row.id) &&
              row.parentCommentId == parentId &&
              row.content.trim() == content &&
              profile.isCurrentAccount(row.userId))
          .firstOrNull
          ?.id;
      _closeEditor();
      _update(_clearDraft);
      unawaited(_showEntry());

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            l10n.workPosted,
            style: KubusTypography.inter(),
          ),
          backgroundColor: Theme.of(context).colorScheme.primary,
          duration: const Duration(seconds: 2),
        ),
      );
    } on BackendApiRequestException catch (e) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
      final authRequired = e.statusCode == 401 || e.statusCode == 403;
      String? backendMessage;
      if (!authRequired) {
        try {
          final raw = (e.body ?? '').trim();
          if (raw.isNotEmpty) {
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) {
              final msg = (decoded['error'] ?? decoded['message'] ?? '')
                  .toString()
                  .trim();
              if (msg.isNotEmpty) {
                backendMessage =
                    msg.length > 140 ? '${msg.substring(0, 140)}\u2026' : msg;
              }
            }
          }
        } catch (_) {
          // Ignore body parse failures and fall back to a generic message.
        }
      }

      backendMessage = backendMessage
          ?.replaceAll('\u00C3\u00A2\u00E2\u201A\u00AC\u00C2\u00A6', '\u2026')
          .replaceAll(
            '\u00C3\u0192\u00C2\u00A2\u00C3\u00A2\u20AC\u0161\u00C2\u00AC\u00C3\u201A\u00C2\u00A6',
            '\u2026',
          );

      final fallbackMessage = authRequired
          ? l10n.communityCommentAuthRequiredToast
          : (backendMessage ??
              '${l10n.commonSomethingWentWrong} (${e.statusCode})');
      if (authRequired) {
        _closeEditor();
      } else if (_editorSheet?.isCurrent == true) {
        _submitFailure = fallbackMessage;
        return;
      }
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(fallbackMessage, style: KubusTypography.inter()),
          action: authRequired
              ? SnackBarAction(
                  label: l10n.commonSignIn,
                  onPressed: () {
                    navigator.pushNamed(
                      '/sign-in',
                      arguments: {
                        'redirectRoute': _publicReturnRoute(context),
                        'redirectArguments': {
                          'artworkId': artwork.id,
                          if (widget.attendanceMarkerId != null)
                            'attendanceMarkerId': widget.attendanceMarkerId
                        },
                      },
                    );
                  },
                )
              : null,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
      final raw = e.toString();
      final looksLikeNetwork = raw.contains('XMLHttpRequest error') ||
          raw.contains('ClientException') ||
          raw.contains('Failed to fetch') ||
          raw.contains('fetch failed') ||
          raw.contains('Failed host lookup') ||
          raw.contains('Connection refused') ||
          raw.contains('NetworkError') ||
          raw.contains('CORS');
      if (_editorSheet?.isCurrent == true) {
        _submitFailure = looksLikeNetwork
            ? l10n.commonNetworkErrorToast
            : l10n.commonSomethingWentWrong;
        return;
      }
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            looksLikeNetwork
                ? l10n.commonNetworkErrorToast
                : l10n.commonSomethingWentWrong,
            style: KubusTypography.inter(),
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } finally {
      if (mounted && _pageSessionStillHolds(session)) {
        _changeEditor(() => _sending = false);
      }
    }
  }
}
