import 'dart:async';

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:provider/provider.dart';

import '../config/config.dart';
import '../core/dialog_cover_observer.dart';
import '../l10n/app_localizations.dart';
import '../providers/security_gate_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/pin_hashing.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/wallet_utils.dart';
import 'common/kubus_flat_link.dart';
import 'common/kubus_problem_line.dart';
import 'forms/kubus_form.dart';
import 'kubus_button.dart';
import 'security/two_step_messages.dart';

class SecurityGateOverlay extends StatefulWidget {
  const SecurityGateOverlay({super.key, required this.child, this.routes});

  final Widget child;

  /// The pages of the navigator below. Without it the lock never steps aside.
  final DialogCoverObserver? routes;

  @override
  State<SecurityGateOverlay> createState() => _SecurityGateOverlayState();
}

class _SecurityGateOverlayState extends State<SecurityGateOverlay> {
  @override
  void initState() {
    super.initState();
    context
        .read<SecurityGateProvider>()
        .setSignInPageObserverAttached(widget.routes != null);
    widget.routes?.revision.addListener(_pageChanged);
  }

  @override
  void didUpdateWidget(SecurityGateOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routes == widget.routes) return;
    oldWidget.routes?.revision.removeListener(_pageChanged);
    context
        .read<SecurityGateProvider>()
        .setSignInPageObserverAttached(widget.routes != null);
    widget.routes?.revision.addListener(_pageChanged);
    _pageChanged();
  }

  @override
  void dispose() {
    widget.routes?.revision.removeListener(_pageChanged);
    super.dispose();
  }

  void _pageChanged() {
    if (!mounted) return;
    context.read<SecurityGateProvider>().onSignInPageStackChanged(
          widget.routes?.hasSignInPage ?? false,
        );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SecurityGateProvider>(
      builder: (context, gate, child) {
        // While locked or still deciding, the app underneath is covered: it
        // is excluded from semantics and focus and receives no pointers.
        // Only a sign-in page opened from the lock stands above it; any other
        // page that comes to the top is covered again.
        final signingIn = gate.isLocked &&
            gate.isSigningInFromLock &&
            (widget.routes?.topIsSignInPage ?? false);
        final covering =
            (gate.isLocked || gate.isLockDecisionPending) && !signingIn;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => gate.onUserInteraction(),
          child: Stack(
            children: [
              // Always wrapped (excluding toggles) so the child's element tree
              // is stable when the decision completes.
              ExcludeSemantics(
                excluding: covering,
                child: ExcludeFocus(
                  excluding: covering,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !covering,
                  // No cross-fade: the ground is opaque from the first frame.
                  child: !covering
                      ? const SizedBox.shrink(
                          key: ValueKey('security_unlocked'))
                      : gate.isLocked
                          // The PIN field draws its cursor handles in an
                          // overlay, and the navigator's lies below the lock.
                          ? Overlay.wrap(
                              key: const ValueKey('security_locked'),
                              child: const _SecurityLockOverlay(),
                            )
                          : _LockDecisionCover(
                              key: const ValueKey('security_deciding'),
                              color: KubusFamilyColors.of(context).ground,
                            ),
                ),
              ),
            ],
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Opaque cover shown only while the lock decision is pending. It carries no
/// PIN field and no buttons; it just hides and absorbs input.
class _LockDecisionCover extends StatelessWidget {
  const _LockDecisionCover({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      child: ColoredBox(
        color: color,
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _SecurityLockOverlay extends StatefulWidget {
  const _SecurityLockOverlay();

  @override
  State<_SecurityLockOverlay> createState() => _SecurityLockOverlayState();
}

class _SecurityLockOverlayState extends State<_SecurityLockOverlay> {
  /// Focus walks round the lock and never leaves it.
  final FocusScopeNode _lockScope = FocusScopeNode(
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  final TextEditingController _pinController = TextEditingController();
  Timer? _lockoutTimer;
  int _lockoutRemainingSeconds = 0;
  bool _autoBiometricAttempted = false;
  String? _error;

  /// The question before signing out deletes a phrase that may not be saved.
  /// It is drawn in here: the lock lies above the navigator, where no dialog
  /// opens, and shows no phrase itself.
  CachedMnemonicDeletionRisk? _phraseAtRisk;
  bool _deletionAsked = false;
  bool _checkingPhrase = false;

  Future<void> _logOut(SecurityGateProvider gate) async {
    if (_checkingPhrase) return;
    _checkingPhrase = true;
    final risk =
        await context.read<WalletProvider>().getCachedMnemonicDeletionRisk();
    _checkingPhrase = false;
    if (!mounted || gate.isBusy) return;
    if (!AppConfig.web3Enabled || !risk.mayBeLost) return gate.logout();
    setState(() {
      _phraseAtRisk = risk;
      _deletionAsked = false;
    });
  }

  List<Widget> _phraseQuestion(SecurityGateProvider gate) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final address = WalletUtils.shortAddress(_phraseAtRisk!.walletAddress);
    return [
      Text(
        _deletionAsked
            ? l10n.walletPhraseLossConfirmTitle
            : l10n.walletPhraseLossWarningTitle,
        style: type.heading,
      ),
      const SizedBox(height: KubusSpace.s13),
      Text(
        _deletionAsked
            ? l10n.walletPhraseLossConfirmBody
            : address.isEmpty
                ? l10n.walletPhraseLossUnknownBody
                : l10n.walletPhraseLossWarningBody(address),
        style: type.body,
      ),
      if (!_deletionAsked) ...[
        const SizedBox(height: KubusSpace.s13),
        Text(l10n.walletPhraseLossUnlockFirst, style: type.body),
      ],
      const SizedBox(height: KubusSpace.s21),
      KubusButton(
        onPressed: () => setState(() => _phraseAtRisk = null),
        label: _deletionAsked ? l10n.commonCancel : l10n.commonUnlock,
        isFullWidth: true,
        form: true,
      ),
      const SizedBox(height: KubusSpace.s13),
      KubusFlatLink(
        onPressed: gate.isBusy
            ? null
            : _deletionAsked
                ? () => unawaited(gate.logout())
                : () => setState(() => _deletionAsked = true),
        label: _deletionAsked
            ? l10n.walletPhraseLossDeleteAction
            : l10n.walletPhraseLossContinueAction,
        color: KubusColorRoles.of(context).destructive,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _refreshLockout();
    _startLockoutTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeAutoPromptBiometrics();
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _lockScope.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _startLockoutTimer() {
    _lockoutTimer?.cancel();
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _refreshLockout();
    });
  }

  Future<void> _refreshLockout() async {
    final gate = context.read<SecurityGateProvider>();
    if (gate.isLoggingOut) return;
    final wallet = context.read<WalletProvider>();
    if (wallet.hasPendingPinLockoutRead) return;
    final remaining = await wallet.getPinLockoutRemainingSeconds();
    if (!mounted) return;
    if (gate.isLoggingOut) return;
    if (remaining == _lockoutRemainingSeconds) return;
    setState(() => _lockoutRemainingSeconds = remaining);
  }

  Future<bool> _canShowBiometrics(SecurityGateProvider gate) async {
    if (!gate.biometricsEnabled || !gate.useBiometricsOnUnlock) return false;
    final wallet = context.read<WalletProvider>();
    return await wallet.canUseBiometrics();
  }

  Future<void> _maybeAutoPromptBiometrics() async {
    if (_autoBiometricAttempted) return;
    final gate = context.read<SecurityGateProvider>();
    // Asked once: not again for somebody who comes back from the sign-in page.
    if (gate.isLoggingOut || gate.requiresSignIn || gate.isSigningInFromLock) {
      return;
    }
    if (!gate.beginAutomaticBiometricPrompt()) return;
    _autoBiometricAttempted = true;
    final show = await _canShowBiometrics(gate);
    if (!mounted) return;
    if (!show) return;

    final l10n = AppLocalizations.of(context)!;
    final outcome = await gate.unlockWithBiometrics(
      localizedReason: _reasonMessageForBiometric(gate, l10n),
    );
    if (!mounted) return;
    if (outcome == BiometricAuthOutcome.success) {
      if (gate.requiresSignIn) unawaited(gate.unlockWithSignIn());
      return;
    }
    if (outcome == BiometricAuthOutcome.cancelled) return;

    setState(() {
      _error = _biometricErrorMessage(outcome, l10n);
    });
  }

  String _reasonMessageForBiometric(
      SecurityGateProvider gate, AppLocalizations l10n) {
    if (gate.lockReason == SecurityLockReason.tokenExpired) {
      return l10n.authReauthDialogMessage;
    }
    return l10n.lockBiometricUnlockReason;
  }

  String _biometricErrorMessage(
      BiometricAuthOutcome outcome, AppLocalizations l10n) {
    if (outcome == BiometricAuthOutcome.notAvailable) {
      return l10n.settingsBiometricUnavailableToast;
    }
    if (outcome == BiometricAuthOutcome.lockedOut ||
        outcome == BiometricAuthOutcome.permanentlyLockedOut) {
      return l10n.settingsBiometricFailedToast;
    }
    return l10n.settingsBiometricFailedToast;
  }

  Future<void> _handleBiometric() async {
    final gate = context.read<SecurityGateProvider>();
    final l10n = AppLocalizations.of(context)!;
    setState(() => _error = null);
    final outcome = await gate.unlockWithBiometrics(
      localizedReason: _reasonMessageForBiometric(gate, l10n),
    );
    if (!mounted) return;
    if (outcome == BiometricAuthOutcome.success) {
      if (gate.requiresSignIn) unawaited(gate.unlockWithSignIn());
      return;
    }
    if (outcome == BiometricAuthOutcome.cancelled) return;
    setState(() => _error = _biometricErrorMessage(outcome, l10n));
  }

  Future<void> _handlePin() async {
    final l10n = AppLocalizations.of(context)!;
    final gate = context.read<SecurityGateProvider>();
    final pin = _pinController.text.trim();
    if (pin.isEmpty) return;

    setState(() => _error = null);

    if (_lockoutRemainingSeconds > 0) {
      setState(() => _error = pinLockedMessage(l10n, _lockoutRemainingSeconds));
      return;
    }

    final result = await gate.unlockWithPin(pin);
    if (!mounted) return;
    if (result.isSuccess) {
      if (gate.requiresSignIn) unawaited(gate.unlockWithSignIn());
      return;
    }

    if (result.outcome == PinVerifyOutcome.lockedOut) {
      await _refreshLockout();
      if (!mounted) return;
      setState(() => _error = pinLockedMessage(l10n, _lockoutRemainingSeconds));
      return;
    }

    if (result.outcome == PinVerifyOutcome.incorrect) {
      final attempts = (result.maxAttempts > 0)
          ? l10n.securityPinAttemptsRemaining(
              result.remainingAttempts, result.maxAttempts)
          : l10n.mnemonicRevealIncorrectPinError;
      setState(() => _error = attempts);
      return;
    }

    setState(() => _error = l10n.lockAuthenticationFailedToast);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final gate = context.watch<SecurityGateProvider>();
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);

    final title = gate.lockReason == SecurityLockReason.tokenExpired
        ? l10n.authReauthDialogTitle
        : l10n.lockAppLockedTitle;
    final message = gate.lockReason == SecurityLockReason.tokenExpired
        ? l10n.authReauthDialogMessage
        : l10n.lockAppLockedDescription;
    final showSignIn = gate.lockReason == SecurityLockReason.tokenExpired;
    final showCancel = gate.lockReason == SecurityLockReason.sensitiveAction;

    return Material(
      key: const Key('security_lock_ground'),
      color: colors.ground,
      child: FocusScope(
        key: const Key('security_lock_focus_scope'),
        node: _lockScope,
        autofocus: true,
        child: FocusTraversalGroup(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.all(KubusSpace.s21),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: AppConfig.web3Enabled && _phraseAtRisk != null
                          ? _phraseQuestion(gate)
                          : [
                              Text(title, style: type.heading),
                              const SizedBox(height: KubusSpace.s13),
                              Text(message, style: type.body),
                              if (_error != null) ...[
                                const SizedBox(height: KubusSpace.s21),
                                KubusProblemLine(_error!),
                              ],
                              const SizedBox(height: KubusSpace.s21),
                              FutureBuilder<bool>(
                                future: _canShowBiometrics(gate),
                                builder: (context, snapshot) {
                                  if (snapshot.data != true) {
                                    return const SizedBox.shrink();
                                  }
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Align(
                                              alignment: AlignmentDirectional
                                                  .centerStart,
                                              child: KubusFlatLink(
                                                label: l10n
                                                    .settingsBiometricTileTitle,
                                                onPressed: gate.isBusy
                                                    ? null
                                                    : _handleBiometric,
                                              ),
                                            ),
                                          ),
                                          if (gate.isBusy)
                                            const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: InlineLoading(tileSize: 4),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: KubusSpace.s13),
                                    ],
                                  );
                                },
                              ),
                              FutureBuilder<bool>(
                                future: context
                                    .read<WalletProvider>()
                                    .hasPinOrThrow(),
                                builder: (context, snapshot) {
                                  // A store that cannot be read must not hide the PIN
                                  // entry. Let the unlock attempt report the failure.
                                  final hasPin = snapshot.hasError ||
                                      snapshot.data == true;
                                  if (!hasPin) return const SizedBox.shrink();
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        l10n.commonPinLabel,
                                        style: type.smallStrong,
                                      ),
                                      const SizedBox(height: KubusSpace.s8),
                                      TextField(
                                        controller: _pinController,
                                        keyboardType: TextInputType.number,
                                        obscureText: true,
                                        enabled: !gate.isBusy,
                                        style: kubusFlatFieldTextStyle(context),
                                        decoration: kubusFlatFieldDecoration(
                                          context,
                                        ),
                                        onSubmitted: (_) => _handlePin(),
                                      ),
                                      const SizedBox(height: KubusSpace.s13),
                                      KubusButton(
                                        onPressed:
                                            gate.isBusy ? null : _handlePin,
                                        isLoading: gate.isBusy,
                                        label: l10n.commonUnlock,
                                        isFullWidth: true,
                                        form: true,
                                      ),
                                      const SizedBox(height: KubusSpace.s13),
                                    ],
                                  );
                                },
                              ),
                              Wrap(
                                spacing: KubusSpace.s13,
                                runSpacing: KubusSpace.s8,
                                children: [
                                  if (showCancel)
                                    KubusFlatLink(
                                      onPressed: gate.isBusy
                                          ? null
                                          : () => gate.cancel(),
                                      label: l10n.commonCancel,
                                    ),
                                  if (showSignIn)
                                    KubusFlatLink(
                                      onPressed: gate.isBusy
                                          ? null
                                          : () => gate.unlockWithSignIn(),
                                      label: l10n.commonSignIn,
                                    ),
                                  KubusFlatLink(
                                    onPressed: gate.isBusy
                                        ? null
                                        : () => unawaited(_logOut(gate)),
                                    label: l10n.settingsLogoutButton,
                                  ),
                                ],
                              ),
                            ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
