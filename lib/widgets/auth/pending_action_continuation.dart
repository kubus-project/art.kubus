import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/pending_action_intent.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../services/pending_action_executor.dart';
import '../../utils/activation_copy.dart';
import '../../utils/kubus_family_tokens.dart';
import '../glass_components.dart';
import '../kubus_snackbar.dart';

/// Watches for a restored [PendingActionIntent] and offers it back to the
/// visitor as an explicit confirmation.
///
/// Mounted once, above the navigator, so mobile and desktop share one
/// implementation and the confirmation follows the visitor to whichever entity
/// they were returned to. It never performs the action on its own — the
/// visitor has to press the confirm button, and the action then runs exactly
/// once.
class PendingActionContinuationHost extends StatefulWidget {
  const PendingActionContinuationHost({
    super.key,
    required this.child,
    this.navigatorKey,
  });

  final Widget child;

  /// The app's navigator.
  ///
  /// This host is mounted in `MaterialApp.builder`, which sits *above* the
  /// Navigator, so its own context has no Navigator ancestor and cannot open a
  /// route-based sheet. The key gives us a context below the Navigator without
  /// having to duplicate this host into every screen.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Time allowed for the post-auth navigation to settle before the
  /// confirmation is presented, so the sheet opens over the restored entity
  /// rather than over the route transition.
  static const Duration settleDelay = Duration(milliseconds: 450);

  /// How many times a sheet that was removed from under the visitor is offered
  /// again before the host stops, leaving the action pending rather than
  /// discarded.
  static const int maxInterruptedOffers = 3;

  @override
  State<PendingActionContinuationHost> createState() =>
      _PendingActionContinuationHostState();
}

class _PendingActionContinuationHostState
    extends State<PendingActionContinuationHost> {
  bool _presenting = false;
  int _interruptedOffers = 0;
  PendingActionIntent? _viewedIntent;

  @override
  Widget build(BuildContext context) {
    // `watch` here is intentional: the host has no UI of its own, it just needs
    // to be rebuilt when an intent becomes ready so it can present the sheet.
    final provider = context.watch<PendingActionProvider>();
    if (!provider.isAwaitingConfirmation) {
      _interruptedOffers = 0;
    }
    if (provider.isAwaitingConfirmation &&
        !_presenting &&
        _interruptedOffers <
            PendingActionContinuationHost.maxInterruptedOffers) {
      _presenting = true;
      unawaited(_present(provider));
    }
    return widget.child;
  }

  Future<void> _present(PendingActionProvider provider) async {
    await Future<void>.delayed(PendingActionContinuationHost.settleDelay);
    if (!mounted || !provider.isAwaitingConfirmation) {
      _presenting = false;
      return;
    }

    final intent = provider.pending;
    if (intent == null || !provider.isForSignedInAccount) {
      _presenting = false;
      return;
    }

    final sheetContext = widget.navigatorKey?.currentContext ?? context;
    if (!sheetContext.mounted || Navigator.maybeOf(sheetContext) == null) {
      // No navigator to host the sheet (e.g. during a route swap). Leave the
      // intent pending so the next frame can offer it.
      _presenting = false;
      return;
    }

    // A re-offer after an interruption is the same view, not a second one.
    if (!intent.isSameCapture(_viewedIntent)) {
      _viewedIntent = intent;
      provider.markConfirmationViewed();
    }

    // Captured before the await so no BuildContext is used across a gap.
    final l10n = AppLocalizations.of(sheetContext)!;
    final messenger = ScaffoldMessenger.of(sheetContext);
    final artworkProvider = context.read<ArtworkProvider>();
    final savedItemsProvider = context.read<SavedItemsProvider>();

    final decision = await _showConfirmation(sheetContext, intent: intent);
    if (!mounted) {
      _presenting = false;
      return;
    }

    if (decision == _ConfirmationDecision.interrupted) {
      // The route the sheet sat on was replaced while the visitor was still
      // reading it, e.g. post-authentication navigation finishing late. They
      // neither confirmed nor declined, so the action must survive and be
      // offered again over the screen that replaced it.
      _presenting = false;
      _interruptedOffers += 1;
      if (_interruptedOffers <
          PendingActionContinuationHost.maxInterruptedOffers) {
        setState(() {});
      }
      return;
    }

    if (decision == _ConfirmationDecision.superseded) {
      _presenting = false;
      if (mounted) setState(() {});
      return;
    }

    if (decision == _ConfirmationDecision.declined) {
      // Cancelling keeps the visitor exactly where they are, with public
      // browsing untouched.
      await provider.decline(expectedIntent: intent);
      _presenting = false;
      if (mounted && provider.isAwaitingConfirmation) setState(() {});
      return;
    }

    final result = await provider.confirm(
      expectedIntent: intent,
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    _presenting = false;
    if (!mounted) return;
    if (provider.isAwaitingConfirmation) setState(() {});

    final feedback = _feedbackFor(l10n, intent, result);
    if (feedback == null) return;
    messenger.showKubusSnackBar(
      SnackBar(content: Text(feedback)),
      tone: result.didSucceed
          ? KubusSnackBarTone.neutral
          : KubusSnackBarTone.error,
    );
  }

  String? _feedbackFor(
    AppLocalizations l10n,
    PendingActionIntent intent,
    PendingActionExecutionResult result,
  ) {
    return switch (result.outcome) {
      PendingActionOutcome.completed =>
        ActivationCopy.successToast(l10n, intent),
      PendingActionOutcome.entryRestored ||
      PendingActionOutcome.cancelled =>
        null,
      PendingActionOutcome.targetUnavailable =>
        l10n.activationActionTargetUnavailableToast,
      PendingActionOutcome.unauthorized =>
        l10n.activationActionUnauthorizedToast,
      PendingActionOutcome.failed => l10n.activationActionFailedToast,
    };
  }
}

/// How the confirmation sheet ended.
enum _ConfirmationDecision {
  confirmed,
  declined,

  /// Another action took its place while the question stood open.
  superseded,

  /// The question's route was removed (a route replacement) rather than closed by
  /// the visitor, so no decision was made.
  interrupted,
}

Future<_ConfirmationDecision> _showConfirmation(
  BuildContext context, {
  required PendingActionIntent intent,
}) async {
  // `PopScope` hears every pop (buttons, the barrier, back, and any
  // programmatic `Navigator.pop`) and none of the route removals that replace
  // the screen underneath, which is what tells the two kinds of `null` result
  // apart. Post-authentication navigation replaces routes; it never pops them.
  var closedByVisitor = false;
  final result = await showKubusDialog<_ConfirmationDecision>(
    context: context,
    useRootNavigator: false,
    tapBesideCloses: true,
    builder: (_) => PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) closedByVisitor = true;
      },
      child: _PendingActionQuestion(intent: intent),
    ),
  );
  if (result != null) return result;
  return closedByVisitor
      ? _ConfirmationDecision.declined
      : _ConfirmationDecision.interrupted;
}

class _PendingActionQuestion extends StatelessWidget {
  const _PendingActionQuestion({required this.intent});

  final PendingActionIntent intent;

  @override
  Widget build(BuildContext context) {
    // A question closes itself when its action is no longer the one waiting.
    // While it closes after an answer it is not the current route any more.
    final waiting = context.select<PendingActionProvider, bool>(
      (provider) =>
          provider.isAwaitingConfirmation &&
          intent.isSameCapture(provider.pending),
    );
    if (!waiting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        Navigator.of(context).pop(_ConfirmationDecision.superseded);
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final label = (intent.targetLabel ?? '').trim();
    return KubusAlertDialog(
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.activationConfirmHeading, style: type.small),
          const SizedBox(height: KubusSpace.s8),
          Text(ActivationCopy.confirmationQuestion(l10n, intent)),
        ],
      ),
      content: label.isEmpty
          ? null
          : Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(_ConfirmationDecision.declined),
          child: Text(l10n.activationGateNotNow),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop(_ConfirmationDecision.confirmed),
          child: Text(ActivationCopy.confirmationCta(l10n, intent)),
        ),
      ],
    );
  }
}
