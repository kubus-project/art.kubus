import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../glass_components.dart';
import '../../kubus_snackbar.dart';

/// Asks before typed input or a chosen file is lost (R56.4).
///
/// Every way out that respects `PopScope` comes here: system Back, the page's
/// Back and close, the shell's Back, the rail and the phone island. While
/// [busy] (a save is running) the page cannot be left at all.
class CreatorUnsavedGuard extends StatefulWidget {
  const CreatorUnsavedGuard({
    super.key,
    required this.dirty,
    required this.child,
    this.busy = false,
    this.busyMessage,
    this.onLeft,
  });

  /// There is input that leaving would lose.
  final bool dirty;
  final bool busy;

  /// What is said while [busy]; the creators' "still publishing" without one.
  final String? busyMessage;
  final Widget child;

  /// The person left, by either a clean Back or a confirmed one. The caller
  /// drops its draft here.
  final VoidCallback? onLeft;

  /// Where the person was going when the page refused. Set by the caller just
  /// before it asks; taken by the guard that asks, and called only after a
  /// successful leave.
  static VoidCallback? afterLeave;

  static final Set<_CreatorUnsavedGuardState> _mounted =
      <_CreatorUnsavedGuardState>{};

  /// Whether a guard on [route] would refuse to let it go.
  static bool blocks(ModalRoute<Object?>? route) =>
      route != null &&
      _mounted.any((guard) =>
          guard._route == route && (guard.widget.dirty || guard.widget.busy));

  /// Whether a guard's question is on the screen.
  static bool get isAsking => _mounted.any((guard) => guard._asking);

  /// The leave question itself, for input that no route holds, such as a
  /// composer lying over its page. [body] says what would be lost, where that
  /// is not the typed input.
  static Future<bool> askToLeave(BuildContext context, {String? body}) async {
    final l10n = AppLocalizations.of(context)!;
    final leave = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        title: Text(l10n.creatorLeaveTitle),
        content: Text(body ?? l10n.creatorLeaveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.creatorKeepEditing),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: KubusColorRoles.of(context).destructive,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.creatorLeave),
          ),
        ],
      ),
    );
    return leave == true;
  }

  /// Asks before the browser's own Back or Forward replaces every page, which
  /// no [PopScope] hears about. Null when nothing would be lost; otherwise
  /// whether the person leaves.
  static Future<bool>? confirmLeave() {
    final held = _mounted
        .where((guard) =>
            !guard._leaving && (guard.widget.dirty || guard.widget.busy))
        .toList();
    return held.isEmpty ? null : _confirmAll(held);
  }

  static Future<bool> _confirmAll(List<_CreatorUnsavedGuardState> held) async {
    for (final guard in held) {
      if (guard.mounted && !await guard._ask()) return false;
    }
    for (final guard in held) {
      if (guard.mounted) guard.widget.onLeft?.call();
    }
    return true;
  }

  @override
  State<CreatorUnsavedGuard> createState() => _CreatorUnsavedGuardState();
}

class _CreatorUnsavedGuardState extends State<CreatorUnsavedGuard> {
  bool _leaving = false;
  bool _asking = false;
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    CreatorUnsavedGuard._mounted.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    CreatorUnsavedGuard._mounted.remove(this);
    super.dispose();
  }

  /// Whether the person agrees to lose what stands here. While something is
  /// being saved the answer is no, with the reason in words.
  Future<bool> _ask() async {
    final l10n = AppLocalizations.of(context)!;
    if (widget.busy) {
      ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(
        SnackBar(content: Text(widget.busyMessage ?? l10n.creatorStillSaving)),
      );
      return false;
    }
    if (_asking) return false;
    _asking = true;
    final leave = await CreatorUnsavedGuard.askToLeave(context);
    _asking = false;
    return leave;
  }

  Future<void> _refused() async {
    // Another page's guard refused: this one has nothing to ask about, and
    // leaves the remembered place for the one that does.
    if (!widget.busy && !widget.dirty) return;
    final after = CreatorUnsavedGuard.afterLeave;
    CreatorUnsavedGuard.afterLeave = null;
    if (!await _ask() || !mounted) return;
    setState(() => _leaving = true);
    // The next frame lets the pop through.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final onLeft = widget.onLeft;
      final left = await Navigator.of(context).maybePop();
      if (left) {
        onLeft?.call();
        after?.call();
        return;
      }
      // Nothing to pop: the creator stands in the route's own page, so going
      // on to the chosen place is the leaving.
      if (after != null) {
        onLeft?.call();
        after();
      }
      if (mounted) setState(() => _leaving = false);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !widget.busy && (_leaving || !widget.dirty),
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) {
            // A confirmed leave reports through the post-frame callback.
            if (!_leaving) widget.onLeft?.call();
            return;
          }
          _refused();
        },
        child: widget.child,
      );
}
