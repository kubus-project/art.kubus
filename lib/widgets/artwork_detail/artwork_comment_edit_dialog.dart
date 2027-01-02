import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_account_watch.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/common/kubus_inputs_while_busy.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/material.dart';
import '../common/kubus_problem_line.dart';

/// The question before a comment goes, under a post and under a work alike.
Future<bool?> showCommentDeleteConfirmation({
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
            style: kubusDestructiveStyle(dialogContext),
            child: Text(l10n.commonDelete),
          ),
        ],
      );
    },
  );
}

/// What a comment says now and what it said first.
Future<void> showCommentHistoryDialog({
  required BuildContext context,
  required String current,
  required String original,
  ValueChanged<ModalRoute<dynamic>?>? onRouteOpened,
}) {
  final l10n = AppLocalizations.of(context)!;
  final label = KubusTypography.inter(fontWeight: FontWeight.w700);
  Widget words(String text) => KubusFamilyBrandText(text,
      style: KubusTypography.inter(), selectable: true);
  return showKubusDialog<void>(
    context: context,
    builder: (dialogContext) {
      onRouteOpened?.call(ModalRoute.of(dialogContext));
      return KubusAlertDialog(
        title: Text(l10n.commentHistoryTitle),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.commentHistoryCurrentLabel, style: label),
              const SizedBox(height: 8),
              words(current),
              const SizedBox(height: 16),
              Text(l10n.commentHistoryOriginalLabel, style: label),
              const SizedBox(height: 8),
              words(original),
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

/// The window in which a person rewrites their comment; [onSave] sends it.
Future<void> showCommentEditDialog({
  required BuildContext context,
  required String content,
  required Future<void> Function(String content) onSave,
  required bool Function() sessionStillHeld,
  ValueChanged<ModalRoute<dynamic>?>? onRouteOpened,
}) async {
  // The page's own: it still speaks when this window was left while it saved.
  final messenger = ScaffoldMessenger.of(context);
  await showKubusDialog<void>(
    context: context,
    builder: (dialogContext) {
      onRouteOpened?.call(ModalRoute.of(dialogContext));
      return _CommentEditWindow(
        content: content,
        onSave: onSave,
        messenger: messenger,
        sessionStillHeld: sessionStillHeld,
      );
    },
  );
}

class _CommentEditWindow extends StatefulWidget {
  const _CommentEditWindow({
    required this.content,
    required this.onSave,
    required this.messenger,
    required this.sessionStillHeld,
  });

  final String content;
  final Future<void> Function(String content) onSave;
  final ScaffoldMessengerState messenger;
  final bool Function() sessionStillHeld;

  @override
  State<_CommentEditWindow> createState() => _CommentEditWindowState();
}

class _CommentEditWindowState extends State<_CommentEditWindow> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.content);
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
      await widget.onSave(next);
      if (!sessionStillHeld()) return;
      if (mounted && (route?.isActive ?? false)) closeKubusRoute(context);
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commentUpdatedToast)),
      );
    } catch (error) {
      if (error is CommentWriteCancelled || !sessionStillHeld()) return;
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
            KubusProblemLine(_failureMessage!),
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
