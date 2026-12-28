import 'package:flutter/foundation.dart';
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
    this.onKept,
    this.holdsPop = true,
    this.holdsRoute = true,
  });

  /// There is input that leaving would lose.
  final bool dirty;
  final bool busy;

  /// What is said while [busy]; the creators' "still publishing" without one.
  final String? busyMessage;
  final Widget child;

  /// False while Back only takes a step inside the page. The guard then lets
  /// system Back be handled there, and still asks before the page is left.
  final bool holdsPop;

  /// False for a panel in a place that keeps it: going to another place loses
  /// nothing and its holder answers Back. Only what would replace the whole
  /// layout (a narrower window, the browser's Forward) still minds it.
  final bool holdsRoute;

  /// The person left, by either a clean Back or a confirmed one. The caller
  /// drops its draft here.
  final VoidCallback? onLeft;

  /// The person was asked and stayed.
  final VoidCallback? onKept;

  /// Where the person was going when the page refused. Set by the caller just
  /// before it asks; taken by the guard that asks, and called only after a
  /// successful leave.
  static VoidCallback? afterLeave;

  /// The page stands in the route itself: go on to [afterLeave], pop nothing.
  static bool afterKeepsRoute = false;

  static final Set<_CreatorUnsavedGuardState> _mounted =
      <_CreatorUnsavedGuardState>{};

  /// Whether a guard on [route] would refuse to let it go.
  static bool blocks(ModalRoute<Object?>? route) =>
      route != null &&
      _mounted.any(
        (guard) =>
            guard.widget.holdsRoute &&
            guard._route == route &&
            (guard.widget.dirty || guard.widget.busy),
      );

  /// Whether the desktop layout must stay: a creator has had something to
  /// lose and its page, or what its save put in its place, is not yet left.
  static bool get isHolding => _guardHolds || (_latched && _shellPages);

  static bool get _guardHolds =>
      _mounted.any((guard) => !guard._leaving && guard._held);

  /// The shell has pages over its place. A save may replace the creator with
  /// the saved item's page there, so the hold lasts until they are gone.
  static void reportShellPages(bool any) {
    if (any == _shellPages) return;
    _shellPages = any;
    _track();
  }

  static bool _shellPages = false;
  static bool _latched = false;

  /// [isHolding], for those who must rebuild when it changes.
  static ValueListenable<bool> get holding => _holding;
  static final ValueNotifier<bool> _holding = ValueNotifier<bool>(false);
  static bool _tracking = false;

  /// Told after the frame: the guards report while the tree is being built.
  static void _track() {
    if (_tracking) return;
    _tracking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tracking = false;
      if (_guardHolds) {
        _latched = true;
      } else if (!_shellPages) {
        _latched = false;
      }
      _holding.value = isHolding;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Whether a guard's question is on the screen.
  static bool get isAsking => _mounted.any((guard) => guard._asking);

  /// The leave question itself, for input that no route holds, such as a
  /// composer lying over its page. [body] says what would be lost, where that
  /// is not the typed input.
  ///
  /// [onShown] gets the question's own route, for a caller that has to take it
  /// back.
  static Future<bool> askToLeave(
    BuildContext context, {
    String? body,
    ValueChanged<ModalRoute<Object?>?>? onShown,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final destructive = KubusColorRoles.of(context).destructive;
    final leave = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) {
        onShown?.call(ModalRoute.of(dialogContext));
        return KubusAlertDialog(
          title: Text(l10n.creatorLeaveTitle),
          content: Text(body ?? l10n.creatorLeaveBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.creatorKeepEditing),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: destructive),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.creatorLeave),
            ),
          ],
        );
      },
    );
    return leave == true;
  }

  /// Asks before the browser's own Back or Forward replaces every page, which
  /// no [PopScope] hears about. Null when nothing would be lost; otherwise
  /// whether the person leaves.
  ///
  /// With [route], only the creators standing on that route are asked: for a
  /// page that is about to clear itself.
  static Future<bool>? confirmLeave([ModalRoute<Object?>? route]) {
    final held = _mounted
        .where(
          (guard) =>
              !guard._leaving &&
              (route == null || guard._route == route) &&
              (guard.widget.dirty || guard.widget.busy),
        )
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

  /// Once true it stays: a saved page or a cleared field is still the page the
  /// person is on.
  bool _held = false;
  ModalRoute<Object?>? _route;
  ModalRoute<Object?>? _question;

  @override
  void initState() {
    super.initState();
    _held = widget.dirty || widget.busy;
    CreatorUnsavedGuard._mounted.add(this);
    CreatorUnsavedGuard._track();
  }

  @override
  void didUpdateWidget(CreatorUnsavedGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _held = _held || widget.dirty || widget.busy;
    CreatorUnsavedGuard._track();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    CreatorUnsavedGuard._mounted.remove(this);
    CreatorUnsavedGuard._track();
    final question = _question;
    if (question != null) {
      // What it asks about is gone (another account came in, for one), so the
      // question goes too; nobody is left for its answer.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (question.isActive) question.navigator?.removeRoute(question);
      });
    }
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
    final leave = await CreatorUnsavedGuard.askToLeave(
      context,
      onShown: (route) => _question = route,
    );
    _question = null;
    _asking = false;
    return leave;
  }

  Future<void> _refused() async {
    // Another page's guard refused: this one has nothing to ask about, and
    // leaves the remembered place for the one that does.
    if (!widget.busy && !widget.dirty) return;
    final after = CreatorUnsavedGuard.afterLeave;
    final keepsRoute = after != null && CreatorUnsavedGuard.afterKeepsRoute;
    CreatorUnsavedGuard.afterLeave = null;
    if (!await _ask()) {
      // False too while an earlier question is still open: not an answer.
      if (mounted && !_asking) widget.onKept?.call();
      return;
    }
    if (!mounted) return;
    CreatorUnsavedGuard._latched = false;
    setState(() => _leaving = true);
    // The next frame lets the pop through.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final onLeft = widget.onLeft;
      final left = !keepsRoute && await Navigator.of(context).maybePop();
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
        canPop: !widget.holdsRoute ||
            !widget.holdsPop ||
            (!widget.busy && (_leaving || !widget.dirty)),
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) {
            // A confirmed leave reports through the post-frame callback.
            if (!_leaving) widget.onLeft?.call();
            return;
          }
          if (widget.holdsRoute && widget.holdsPop) _refused();
        },
        child: widget.child,
      );
}
