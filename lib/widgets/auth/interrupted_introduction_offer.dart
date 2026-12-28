import 'dart:async';

import 'package:art_kubus/core/dialog_cover_observer.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/account_identity.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/deferred_onboarding_provider.dart';
import '../../providers/pending_action_provider.dart';
import '../common/kubus_icon.dart';
import '../settings_confirmation.dart';

/// Offers an introduction that was left half way, once, over the page the app
/// opened on. Never forced: "Later" ends it, and the profile page stays the way
/// to do the rest.
class InterruptedIntroductionHost extends StatefulWidget {
  const InterruptedIntroductionHost({
    super.key,
    required this.child,
    required this.navigatorKey,
    required this.routeObserver,
  });

  final Widget child;

  /// This host stands above the Navigator, as [PendingActionContinuationHost]
  /// does, and opens its question below it.
  final GlobalKey<NavigatorState> navigatorKey;
  final DialogCoverObserver routeObserver;

  /// The time the first page is given to stand before the question covers it.
  static const Duration settleDelay = Duration(milliseconds: 900);

  /// A question whose page was replaced while it stood was not answered. It is
  /// asked again this many times in one start, then at the next one.
  static const int maxAsks = 3;

  @override
  State<InterruptedIntroductionHost> createState() =>
      _InterruptedIntroductionHostState();
}

class _InterruptedIntroductionHostState
    extends State<InterruptedIntroductionHost> {
  bool _asking = false;
  bool _waitingForRoute = false;
  bool _questionCancelled = false;
  bool _routeCheckPending = false;
  int _asks = 0;
  Timer? _settleTimer;
  InterruptedIntroductionOffer? _waitingOffer;
  DeferredOnboardingProvider? _waitingProvider;
  Route<dynamic>? _questionRoute;

  @override
  void initState() {
    super.initState();
    widget.routeObserver.revision.addListener(_onRouteChanged);
    AccountIdentity.addListener(_onAccountChanged);
  }

  @override
  void didUpdateWidget(covariant InterruptedIntroductionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeObserver != widget.routeObserver) {
      oldWidget.routeObserver.revision.removeListener(_onRouteChanged);
      widget.routeObserver.revision.addListener(_onRouteChanged);
    }
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    widget.routeObserver.revision.removeListener(_onRouteChanged);
    AccountIdentity.removeListener(_onAccountChanged);
    _removeQuestionRoute();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offer = context.select<DeferredOnboardingProvider,
        InterruptedIntroductionOffer?>((p) => p.interruptedIntroductionOffer);
    // One question at a time: what the person pressed comes first.
    final pressed = context
        .select<PendingActionProvider, bool>((p) => p.isAwaitingConfirmation);
    if (_waitingForRoute &&
        (offer == null ||
            !identical(offer, _waitingOffer) ||
            pressed ||
            offer.accountKey != AccountIdentity.accountKey)) {
      _stopWaiting();
    }
    if (offer != null &&
        offer.accountKey == AccountIdentity.accountKey &&
        !pressed &&
        !_asking &&
        _asks < InterruptedIntroductionHost.maxAsks) {
      _asking = true;
      _waitingProvider = context.read<DeferredOnboardingProvider>();
      _waitingOffer = offer;
      _questionCancelled = false;
      _settleTimer = Timer(InterruptedIntroductionHost.settleDelay, () {
        _settleTimer = null;
        _tryToAsk();
      });
    }
    return widget.child;
  }

  bool _stillOwnsOffer(
    DeferredOnboardingProvider provider,
    InterruptedIntroductionOffer offer,
  ) =>
      mounted &&
      identical(provider.interruptedIntroductionOffer, offer) &&
      offer.accountKey == AccountIdentity.accountKey;

  void _tryToAsk() {
    final provider = _waitingProvider;
    final offer = _waitingOffer;
    if (provider == null || offer == null) {
      _stopWaiting();
      return;
    }
    if (!_stillOwnsOffer(provider, offer)) {
      _stopWaiting();
      return;
    }
    if (context.read<PendingActionProvider>().isAwaitingConfirmation) {
      _stopWaiting();
      return;
    }
    if (!widget.routeObserver.topIsResumeOfferPage) {
      _waitingForRoute = true;
      return;
    }
    _waitingForRoute = false;
    unawaited(_ask(provider, offer));
  }

  void _onRouteChanged() {
    if (!mounted || !_waitingForRoute || _routeCheckPending) return;
    // The navigator reports while it is locked; a question can only be pushed
    // once it has finished.
    _routeCheckPending = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _routeCheckPending = false;
        if (mounted && _waitingForRoute) _tryToAsk();
      })
      ..ensureVisualUpdate();
  }

  void _onAccountChanged() {
    if (!mounted) return;
    final offer = _waitingOffer;
    if (offer == null || offer.accountKey == AccountIdentity.accountKey) return;
    _questionCancelled = true;
    _settleTimer?.cancel();
    _settleTimer = null;
    _stopWaiting();
    _removeQuestionRoute();
  }

  void _stopWaiting() {
    _waitingForRoute = false;
    _waitingOffer = null;
    _waitingProvider = null;
    _settleTimer?.cancel();
    _settleTimer = null;
    if (_questionRoute == null) _asking = false;
  }

  void _removeQuestionRoute() {
    final route = _questionRoute;
    _questionRoute = null;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  Future<void> _ask(DeferredOnboardingProvider provider,
      InterruptedIntroductionOffer offer) async {
    if (!_stillOwnsOffer(provider, offer) ||
        context.read<PendingActionProvider>().isAwaitingConfirmation ||
        !widget.routeObserver.topIsResumeOfferPage) {
      _asking = false;
      _tryToAsk();
      return;
    }
    final below = widget.navigatorKey.currentContext;
    if (below == null || !below.mounted) {
      _asking = false;
      return;
    }
    _asks++;
    var answered = false;
    final go = await showSettingsConfirmation<bool>(below, (dialogContext) {
      _questionRoute = ModalRoute.of(dialogContext);
      final l10n = AppLocalizations.of(dialogContext)!;
      return PopScope(
        onPopInvokedWithResult: (didPop, _) {
          if (didPop && !_questionCancelled) answered = true;
        },
        child: SettingsConfirmation(
          title: l10n.introOfferTitle,
          body: l10n.introOfferBody,
          confirm: l10n.commonContinue,
          cancel: l10n.introProfileLater,
          destructive: false,
          icon: KubusGlyph.profile,
          onConfirm: () => Navigator.of(dialogContext).pop(true),
        ),
      );
    });
    _questionRoute = null;
    if (!mounted || _questionCancelled || !_stillOwnsOffer(provider, offer)) {
      _asking = false;
      return;
    }
    if (go == true && below.mounted) {
      provider.startInterruptedIntroductionOffer(below);
    } else if (answered) {
      provider.dismissInterruptedIntroductionOffer();
    }
    setState(() => _asking = false);
  }
}
