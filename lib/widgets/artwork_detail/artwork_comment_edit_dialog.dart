import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork_comment.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_account_watch.dart';
import 'package:art_kubus/widgets/common/kubus_inputs_while_busy.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/material.dart';

Future<bool?> showArtworkCommentDeleteConfirmation({
  required BuildContext context,
  ValueChanged<ModalRoute<dynamic>?>? onRouteOpened,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showKubusDialog<bool>(
    context: context,
    builder: (dialogContext) {
      onRouteOpened?.call(ModalRoute.of(dialogContext));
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
  );
}

Future<void> showArtworkCommentEditDialog({
  required BuildContext context,
  required String artworkId,
  required ArtworkComment comment,
  required ArtworkProvider provider,
  required bool Function() sessionStillHeld,
  ValueChanged<ModalRoute<dynamic>?>? onRouteOpened,
}) async {
  // The page's own: it still speaks when this window was left while it saved.
  final messenger = ScaffoldMessenger.of(context);
  await showKubusDialog<void>(
    context: context,
    builder: (dialogContext) {
      onRouteOpened?.call(ModalRoute.of(dialogContext));
      return _ArtworkCommentEditWindow(
        artworkId: artworkId,
        comment: comment,
        provider: provider,
        messenger: messenger,
        sessionStillHeld: sessionStillHeld,
      );
    },
  );
}

class _ArtworkCommentEditWindow extends StatefulWidget {
  const _ArtworkCommentEditWindow({
    required this.artworkId,
    required this.comment,
    required this.provider,
    required this.messenger,
    required this.sessionStillHeld,
  });

  final String artworkId;
  final ArtworkComment comment;
  final ArtworkProvider provider;
  final ScaffoldMessengerState messenger;
  final bool Function() sessionStillHeld;

  @override
  State<_ArtworkCommentEditWindow> createState() =>
      _ArtworkCommentEditWindowState();
}

class _ArtworkCommentEditWindowState extends State<_ArtworkCommentEditWindow> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.comment.content);
  bool _saving = false;
  String? _failureMessage;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final next = _controller.text.trim();
    final sessionStillHeld = widget.sessionStillHeld;
    if (_saving || next.isEmpty || !sessionStillHeld()) return;
    final messenger = widget.messenger;
    final l10n = AppLocalizations.of(context)!;
    final route = ModalRoute.of(context);

    setState(() {
      _saving = true;
      _failureMessage = null;
    });
    try {
      await widget.provider.editArtworkComment(
        artworkId: widget.artworkId,
        commentId: widget.comment.id,
        content: next,
      );
      if (!sessionStillHeld()) return;
      if (mounted && (route?.isActive ?? false)) closeKubusRoute(context);
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commentUpdatedToast)),
      );
    } catch (error) {
      if (!sessionStillHeld()) return;
      if (mounted && (route?.isActive ?? false)) {
        setState(() {
          _failureMessage = error is ArtworkCommentEditAlreadyInFlightException
              ? l10n.commentEditStillSaving
              : l10n.commentEditFailedToast;
        });
      } else {
        // The window was left while it saved.
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.commentEditFailedToast)),
          tone: KubusSnackBarTone.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final canSave = !_saving && _controller.text.trim().isNotEmpty;
    return KubusAlertDialog(
      title: Text(l10n.commentEditTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusInputsWhileBusy(
            busy: _saving,
            child: Semantics(
              label: l10n.commentEditTitle,
              child: TextField(
                controller: _controller,
                maxLines: null,
                autofocus: true,
                decoration: InputDecoration(
                  helperText: _controller.text.trim().isEmpty
                      ? l10n.workWriteComment
                      : null,
                  helperStyle: KubusFamilyType.of(context).small,
                ),
              ),
            ),
          ),
          if (_failureMessage != null) ...[
            const SizedBox(height: KubusSpace.s13),
            CreatorProblem(_failureMessage!),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: canSave ? _save : null,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
