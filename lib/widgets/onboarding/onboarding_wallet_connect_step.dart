import 'dart:async';

import 'package:art_kubus/config/api_keys.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_wallet_link_service.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/wallet_session_sync_dependencies.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/security/secure_screen.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../inline_loading.dart';
import '../kubus_snackbar.dart';
import '../../utils/wallet_utils.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/auth/two_factor_required.dart';
import '../security/recent_sign_in_sheet.dart';

enum OnboardingWalletConnectAction {
  create,
  import,
  connect,
}

/// Link transaction phases shown in the WalletConnect status timeline.
enum OnboardingWalletLinkPhase {
  ready,
  creatingWallet,
  walletReady,
  linking,
  linked,
  failed,
}

/// Snapshot of the authenticated account taken before any wallet operation,
/// used both for the strict bind and to roll back local state on failure.
class _AccountLinkSnapshot {
  const _AccountLinkSnapshot({
    required this.userId,
    required this.token,
    required this.sessionEpoch,
    required this.prefsStrings,
    required this.prefsBools,
  });

  final String userId;
  final String token;
  final int sessionEpoch;
  final Map<String, String?> prefsStrings;
  final Map<String, bool?> prefsBools;
}

class OnboardingWalletConnectStep extends StatefulWidget {
  const OnboardingWalletConnectStep({
    super.key,
    required this.onWalletLinked,
    this.linkService,
  });

  final Future<bool> Function(AccountWalletLinkResult result) onWalletLinked;

  /// Test seam: overrides the strict account-link transaction transport.
  final AccountWalletLinkService? linkService;

  @override
  State<OnboardingWalletConnectStep> createState() =>
      _OnboardingWalletConnectStepState();
}

class _OnboardingWalletConnectStepState
    extends State<OnboardingWalletConnectStep> {
  static const List<String> _snapshotStringKeys = <String>[
    'wallet_address',
    'walletAddress',
    'wallet',
    'user_id',
  ];
  static const List<String> _snapshotBoolKeys = <String>['has_wallet'];

  final TextEditingController _mnemonicController = TextEditingController();
  OnboardingWalletConnectAction? _busyAction;
  OnboardingWalletLinkPhase _phase = OnboardingWalletLinkPhase.ready;
  String? _linkedWallet;
  String? _localWallet;

  String? _error;
  bool _showMoreOptions = false;

  @override
  void dispose() {
    _mnemonicController.dispose();
    super.dispose();
  }

  Future<String?> _resolveCurrentUserId() async {
    // A replacement bearer can invalidate the profile we are trying to
    // reload. The pending check already belongs to this signed-in account.
    final account = BackendApiService().authAccountKey;
    if (AccountWalletLinkService.walletToCheck(account) != null) return account;
    return context.read<ProfileProvider>().currentUser?.accountId;
  }

  Future<_AccountLinkSnapshot?> _captureAccountSnapshot(
      AuthAttempt attempt) async {
    if (!AppConfig.web3Enabled) return null;
    final backendApi = BackendApiService();
    final userId = await _resolveCurrentUserId();
    if (!mounted || !attempt.current) return null;
    var token = (backendApi.getAuthToken() ?? '').trim();
    if (token.isEmpty) {
      try {
        await backendApi.loadAuthToken();
      } catch (_) {
        // Without a loaded token the session snapshot below is unavailable.
      }
      token = (backendApi.getAuthToken() ?? '').trim();
    }
    if ((userId ?? '').isEmpty || token.isEmpty) {
      return null;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!mounted || !attempt.current) return null;
    final prefsStrings = <String, String?>{
      for (final key in _snapshotStringKeys) key: prefs.getString(key),
    };
    final prefsBools = <String, bool?>{
      for (final key in _snapshotBoolKeys) key: prefs.getBool(key),
    };
    return _AccountLinkSnapshot(
      userId: userId!,
      token: backendApi.getAuthToken() ?? token,
      sessionEpoch: backendApi.authSessionEpoch,
      prefsStrings: prefsStrings,
      prefsBools: prefsBools,
    );
  }

  bool _ownsSnapshot(_AccountLinkSnapshot snapshot) =>
      mounted &&
      BackendApiService().authSessionEpoch == snapshot.sessionEpoch &&
      BackendApiService().getAuthToken() == snapshot.token;

  Future<void> _restoreSnapshot(
      _AccountLinkSnapshot snapshot, AuthAttempt attempt) async {
    if (!attempt.current || !_ownsSnapshot(snapshot)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final entry in snapshot.prefsStrings.entries) {
        if (!attempt.current || !_ownsSnapshot(snapshot)) return;
        final value = entry.value;
        if (value == null) {
          await prefs.remove(entry.key);
        } else {
          await prefs.setString(entry.key, value);
        }
      }
      for (final entry in snapshot.prefsBools.entries) {
        if (!attempt.current || !_ownsSnapshot(snapshot)) return;
        final value = entry.value;
        if (value == null) {
          await prefs.remove(entry.key);
        } else {
          await prefs.setBool(entry.key, value);
        }
      }
    } catch (_) {
      // A partial snapshot restore can leave account preferences stale.
    }
    // The link service owns guarded credential rollback. A UI snapshot must
    // never resurrect a token after logout or another account's sign-in.
  }

  Future<void> _runWalletAction(
    OnboardingWalletConnectAction action,
    Future<String> Function(WalletProvider walletProvider, AuthAttempt attempt)
        operation, {
    AuthAttempt? retry,
  }) async {
    final route = ModalRoute.of(context);
    bool open() => mounted && (route?.isActive ?? true);
    final attempt = retry ?? AuthAttempt(accountHeld: open);
    if (!attempt.current) return;
    if (_busyAction != null) return;
    if (!AppConfig.enableWeb3 || !AppConfig.enableWalletConnect) {
      setState(() {
        _error = AppLocalizations.of(context)!.walletSetupDisabledError;
      });
      return;
    }

    // 1. Capture the authenticated account before touching wallet state.
    final snapshot = await _captureAccountSnapshot(attempt);
    if (!mounted || !attempt.current || _busyAction != null) return;
    if (snapshot == null) {
      setState(() {
        _phase = OnboardingWalletLinkPhase.failed;
        _error = AppLocalizations.of(context)!.walletSetupSessionMissingError;
      });
      return;
    }
    if (snapshot.userId != attempt.account) return;

    // Persist the account-link guard so an app refresh recovers into this
    // step instead of falling back to sign-in.
    await OnboardingStateService.markAccountLinkStarted(
      userId: snapshot.userId,
      isCurrent: () => attempt.current,
    );
    if (!mounted || !attempt.current || _busyAction != null) return;

    final profileSnapshot = context.read<ProfileProvider>().heldProfile;
    setState(() {
      _busyAction = action;
      _phase = OnboardingWalletLinkPhase.creatingWallet;
      _error = null;
    });

    try {
      // 2. Local wallet operation only — no backend auth may happen here.
      final walletProvider = context.read<WalletProvider>();
      if (walletProvider.accountLinkPhase ==
          WalletAccountLinkPhase.inProgress) {
        throw StateError('The previous link has not settled.');
      }
      final pending = AccountWalletLinkService.walletToCheck(snapshot.userId);
      final address = pending ??
          (await operation(walletProvider, attempt).timeout(
            const Duration(seconds: 30),
          ))
              .trim();
      if (!attempt.current) return;
      if (address.isEmpty) {
        throw StateError('Wallet action did not return an address.');
      }
      if (!mounted || !attempt.current) return;
      setState(() {
        _localWallet = address;
        _phase = OnboardingWalletLinkPhase.walletReady;
      });

      // Local wallet creation must not replace account authority. A changed
      // session belongs to a different action and must never be restored here.
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted || !attempt.current) return;
        await prefs.setString('user_id', snapshot.userId);
      } catch (_) {
        // Backend account linking owns the user identity if this cache write fails.
      }

      if (!mounted || !attempt.current) return;
      setState(() {
        _phase = OnboardingWalletLinkPhase.linking;
      });

      // 4-7. Strict bind + verification through /api/profiles/me.
      final service = widget.linkService ?? AccountWalletLinkService();
      Future<AccountWalletLinkResult> link() =>
          service.linkWalletToCurrentAccount(
            deferSettlement: true,
            walletAddress: address,
            expectedUserId: snapshot.userId,
            originalAuthToken: BackendApiService().getAuthToken() ?? '',
            providers: WalletSessionSyncProvidersPayload(
              walletProvider: context.read<WalletProvider>(),
              profileProvider: context.read<ProfileProvider>(),
              chatProvider: context.read<ChatProvider>(),
            ),
          );
      final result = retry == null
          ? await attempt.run(link, open: () => mounted)
          : await attempt.retry(link, open: () => mounted);

      // 8. Verified: the original account owns the wallet.
      final api = BackendApiService();
      final body = result.bindPayload;
      final data = body['data'] is Map ? body['data'] as Map : body;
      final returned = data['token'] ?? body['token'];
      bool committed() =>
          attempt.current &&
          result.userId == snapshot.userId &&
          api.authSessionEpoch == result.committedEpoch &&
          (api.isSessionOfAccount(result.userId) ||
              (api.isSessionUnnamed &&
                  returned != null &&
                  returned == api.getAuthToken()));
      if (!mounted || !committed()) return;
      await _finishLink(result, committed);
    } catch (error) {
      if (error is AccountWalletLinkSupersededException) {
        // The account changed mid-link. The session that replaced it owns the
        // local state now: no rollback and no failure copy for this attempt.
        // Leave the linking phase so the step is not stuck on a spinner.
        if (mounted) {
          setState(() {
            _phase = OnboardingWalletLinkPhase.walletReady;
          });
        }
        return;
      }
      if (error is LocalSecurityCleanupPendingException) {
        if (mounted && attempt.current) {
          setState(() {
            _phase = OnboardingWalletLinkPhase.failed;
            _error = AppLocalizations.of(context)!
                .settingsPinRecoveryPhraseRetainedToast;
          });
        }
        return;
      }
      // Roll back wallet/session pollution and stay on this step. The guard
      // stays active so a refresh recovers into WalletConnect, never sign-in.
      await _restoreSnapshot(snapshot, attempt);
      // Too long since the sign-in. The wallet made here is kept and linked
      // after a new sign-in; no second wallet is ever made.
      if (isRecentSignInRequired(error) && mounted) {
        // AuthAttempt accepts only a renewal of this account and family.
        // Preference rollback above still requires the exact old credential.
        if (!attempt.current) return;
        if (retry != null) {
          setState(() {
            _phase = OnboardingWalletLinkPhase.failed;
            _error = AppLocalizations.of(context)!.reauthSheetFailed;
          });
          return;
        }
        final wallet = _localWallet;
        final confirmed = await showRecentSignInSheet(context,
            offerWallet: false, attempt: attempt);
        if (!mounted || !attempt.sameSession) return;
        setState(() {
          _busyAction = null;
          _phase = OnboardingWalletLinkPhase.walletReady;
          // Left without signing in: nothing failed, the step is ready again.
          _error = null;
        });
        if (confirmed && wallet != null) {
          try {
            await _runWalletAction(
              action,
              (_, __) async => wallet,
              retry: attempt,
            );
          } finally {
            attempt.discardProof();
          }
        } else {
          attempt.discardProof();
        }
        return;
      }
      if (!attempt.current) return;
      if (profileSnapshot != null && mounted && _ownsSnapshot(snapshot)) {
        try {
          final profile = context.read<ProfileProvider>();
          await attempt
              .run(() => profile.loadAuthenticatedProfile())
              .timeout(const Duration(seconds: 5));
        } catch (_) {
          // The successful link can still finish without a refreshed profile.
        }
      }
      if (!mounted || !attempt.current) return;
      setState(() {
        _phase = OnboardingWalletLinkPhase.failed;
        _error = _messageForError(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busyAction = null;
        });
      } else {
        _busyAction = null;
      }
    }
  }

  String _messageForError(Object error) {
    final l10n = AppLocalizations.of(context)!;
    if (error is WalletRecoveryPhraseWalletMismatchException) {
      return l10n.walletRecoveryPhraseBelongsToWallet(
        WalletUtils.shortAddress(error.walletAddress),
      );
    }
    if (error is WalletRecoveryPhraseStorageException) {
      return l10n.walletRecoveryPhraseSecureStorageFailed;
    }
    if (error is UnsavedRecoveryPhraseException) {
      return l10n.walletSetupUnsavedPhraseError;
    }
    return error is WalletReloadRequired
        ? l10n.walletReloadRequired
        : l10n.walletSetupGenericLinkError;
  }

  Future<void> _finishLink(
      AccountWalletLinkResult result, bool Function() current) async {
    var completed = false;
    try {
      await OnboardingStateService.clearAccountLinkGuard(isCurrent: current);
      if (!mounted || !current()) return;
      completed = await widget.onWalletLinked(result);
      if (completed) AccountWalletLinkService.settle(result);
    } catch (_) {
      // The server link remains valid. Never roll it back or bind again.
    }
    if (!mounted || !current()) return;
    if (!completed) {
      setState(() {
        _phase = OnboardingWalletLinkPhase.failed;
        _error = AppLocalizations.of(context)!.introWalletFailed;
      });
      return;
    }
    setState(() {
      _linkedWallet = result.walletAddress;
      _phase = OnboardingWalletLinkPhase.linked;
      _error = null;
    });
    if (!WalletUtils.equals(_localWallet, result.walletAddress)) {
      ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.walletSetupDifferentWallet),
      ));
    }
  }

  Future<void> _createWallet() {
    return _runWalletAction(
      OnboardingWalletConnectAction.create,
      (walletProvider, attempt) => walletProvider.createOrResumeAccountWallet(
        attempt.account,
        attempt: attempt,
      ),
    );
  }

  Future<void> _importWallet() {
    final mnemonic =
        _mnemonicController.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (mnemonic.isEmpty) {
      setState(() {
        _error =
            AppLocalizations.of(context)!.walletSetupEnterRecoveryPhraseInline;
        _showMoreOptions = true;
      });
      return Future<void>.value();
    }
    return _runWalletAction(
      OnboardingWalletConnectAction.import,
      (walletProvider, _) =>
          walletProvider.importWalletForAccountLink(mnemonic),
    );
  }

  Future<void> _connectExternalWallet() {
    return _runWalletAction(
      OnboardingWalletConnectAction.connect,
      (walletProvider, _) =>
          walletProvider.connectExternalWalletForAccountLink(context),
    );
  }

  String _truncateWallet(String wallet) {
    final normalized = wallet.trim();
    if (normalized.length <= 14) return normalized;
    return '${normalized.substring(0, 6)}…${normalized.substring(normalized.length - 6)}';
  }

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final profileProvider = context.watch<ProfileProvider>();
    final currentUser = profileProvider.heldProfile;

    // Trust the hydrated profile wallet only when it belongs to the same
    // account that is signed in here — never local wallet state alone.
    final profileUserId = currentUser?.accountId ?? '';
    final profileWallet = (currentUser?.walletAddress ?? '').trim();
    final verifiedWallet = (_linkedWallet ?? '').trim().isNotEmpty
        ? _linkedWallet!.trim()
        : ((_phase == OnboardingWalletLinkPhase.ready &&
                profileWallet.isNotEmpty &&
                profileUserId.isNotEmpty &&
                profileProvider.hasHydratedProfile)
            ? profileWallet
            : '');
    final checking = AccountWalletLinkService.walletToCheck(
            BackendApiService().authAccountKey) !=
        null;
    final isLinked = !checking && verifiedWallet.isNotEmpty;

    final accountLabel = (currentUser?.displayName ?? '').trim().isNotEmpty
        ? currentUser!.displayName.trim()
        : ((currentUser?.username ?? '').trim().isNotEmpty
            ? currentUser!.username.trim()
            : profileUserId);
    final resolvedAccountLabel = accountLabel.isEmpty
        ? l10n.walletSetupStatusAuthenticatedAccount
        : accountLabel;

    final busy = _busyAction != null;
    final canConnectExternalWallet = AppConfig.enableWeb3 &&
        AppConfig.enableWalletConnect &&
        (kIsWeb || ApiKeys.hasWalletConnectProjectId);
    final showStatus = _phase != OnboardingWalletLinkPhase.ready ||
        isLinked ||
        (_error ?? '').isNotEmpty;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.walletSetupSignedInAs(resolvedAccountLabel),
          style: type.smallStrong,
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusFamilyBrandText(
          l10n.walletSetupTitle,
          style: type.heading,
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(
          l10n.walletSetupSubtitle,
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s34),
        KubusButton(
          onPressed: busy || isLinked ? null : () => unawaited(_createWallet()),
          isLoading: _busyAction == OnboardingWalletConnectAction.create,
          isSuccess: isLinked,
          label: checking ? l10n.commonRetry : l10n.walletSetupCreateAction,
          isFullWidth: true,
          form: true,
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(
          l10n.walletSetupAccountNote,
          style: type.body,
        ),
        if (!isLinked && !checking) ...[
          const SizedBox(height: KubusSpace.s21),
          KubusFlatLink(
            onPressed: busy
                ? null
                : () {
                    setState(() {
                      _showMoreOptions = !_showMoreOptions;
                      if (!_showMoreOptions) _error = null;
                    });
                  },
            label: l10n.walletSetupAlreadyHaveWallet,
          ),
          // Conditional child (not a cross-fade) so the folded options leave
          // the tree entirely; AnimatedSize keeps the reveal smooth.
          AnimatedSize(
            duration: _reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            // Protect the recovery phrase while the import step is open.
            child: !_showMoreOptions
                ? const SizedBox(width: double.infinity)
                : SecureScreen(
                    active: true,
                    child: Padding(
                      padding: const EdgeInsets.only(top: KubusSpace.s13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          KubusFieldLabel(
                            label: l10n.walletSetupRecoveryPhraseLabel,
                            enabled: !busy,
                          ),
                          const SizedBox(height: KubusSpace.s8),
                          Text(l10n.walletSetupImportBody, style: type.body),
                          const SizedBox(height: KubusSpace.s8),
                          TextField(
                            key: const Key(
                              'onboarding_wallet_recovery_phrase',
                            ),
                            controller: _mnemonicController,
                            autocorrect: false,
                            enableSuggestions: false,
                            enableIMEPersonalizedLearning: false,
                            minLines: 2,
                            maxLines: 4,
                            enabled: !busy,
                            style: kubusFlatFieldTextStyle(context),
                            decoration: kubusFlatFieldDecoration(context),
                          ),
                          const SizedBox(height: KubusSpace.s13),
                          KubusOptionRow(
                            onTap:
                                busy ? null : () => unawaited(_importWallet()),
                            label: l10n.walletSetupImportAction,
                          ),
                          if (_busyAction ==
                              OnboardingWalletConnectAction.import)
                            const InlineLoading(tileSize: 4),
                          if (canConnectExternalWallet) ...[
                            const SizedBox(height: KubusSpace.s8),
                            KubusOptionRow(
                              onTap: busy
                                  ? null
                                  : () => unawaited(_connectExternalWallet()),
                              label: l10n.walletSetupConnectAction,
                            ),
                            if (_busyAction ==
                                OnboardingWalletConnectAction.connect)
                              const InlineLoading(tileSize: 4),
                          ],
                        ],
                      ),
                    ),
                  ),
          ),
        ],
        // Status appears only once something is happening — progressive
        // disclosure keeps the resting state calm.
        AnimatedSize(
          duration:
              _reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: showStatus
              ? Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s21),
                  child: _WalletConnectStatusPanel(
                    phase:
                        isLinked && _phase != OnboardingWalletLinkPhase.failed
                            ? OnboardingWalletLinkPhase.linked
                            : _phase,
                    localWallet: (_localWallet ?? '').isEmpty
                        ? null
                        : _truncateWallet(_localWallet!),
                    linkedWallet:
                        isLinked ? _truncateWallet(verifiedWallet) : null,
                    error: _error,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );

    return Material(
      color: colors.ground,
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: KubusSpace.s21,
              ),
              child: Column(
                children: [
                  content,
                  SizedBox(
                    height:
                        MediaQuery.viewInsetsOf(context).bottom > 0 ? 120 : 0,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _TimelineState { pending, active, done, failed }

class _WalletConnectStatusPanel extends StatelessWidget {
  const _WalletConnectStatusPanel({
    required this.phase,
    required this.localWallet,
    required this.linkedWallet,
    required this.error,
  });

  final OnboardingWalletLinkPhase phase;
  final String? localWallet;
  final String? linkedWallet;
  final String? error;

  _TimelineState get _localWalletState {
    switch (phase) {
      case OnboardingWalletLinkPhase.ready:
        return _TimelineState.pending;
      case OnboardingWalletLinkPhase.creatingWallet:
        return _TimelineState.active;
      case OnboardingWalletLinkPhase.failed:
        return localWallet == null
            ? _TimelineState.failed
            : _TimelineState.done;
      case OnboardingWalletLinkPhase.walletReady:
      case OnboardingWalletLinkPhase.linking:
      case OnboardingWalletLinkPhase.linked:
        return _TimelineState.done;
    }
  }

  _TimelineState get _accountLinkState {
    switch (phase) {
      case OnboardingWalletLinkPhase.ready:
      case OnboardingWalletLinkPhase.creatingWallet:
      case OnboardingWalletLinkPhase.walletReady:
        return _TimelineState.pending;
      case OnboardingWalletLinkPhase.linking:
        return _TimelineState.active;
      case OnboardingWalletLinkPhase.linked:
        return _TimelineState.done;
      case OnboardingWalletLinkPhase.failed:
        return localWallet == null
            ? _TimelineState.pending
            : _TimelineState.failed;
    }
  }

  _TimelineState get _verificationState {
    switch (phase) {
      case OnboardingWalletLinkPhase.linking:
        return _TimelineState.active;
      case OnboardingWalletLinkPhase.linked:
        return _TimelineState.done;
      case OnboardingWalletLinkPhase.failed:
        return localWallet == null
            ? _TimelineState.pending
            : _TimelineState.failed;
      case OnboardingWalletLinkPhase.ready:
      case OnboardingWalletLinkPhase.creatingWallet:
      case OnboardingWalletLinkPhase.walletReady:
        return _TimelineState.pending;
    }
  }

  String _statusHeadline(AppLocalizations l10n) {
    switch (phase) {
      case OnboardingWalletLinkPhase.ready:
        return l10n.walletSetupPhaseReady;
      case OnboardingWalletLinkPhase.creatingWallet:
        return l10n.walletSetupPhaseCreating;
      case OnboardingWalletLinkPhase.walletReady:
        return l10n.walletSetupPhaseWalletReady;
      case OnboardingWalletLinkPhase.linking:
        return l10n.walletSetupPhaseLinking;
      case OnboardingWalletLinkPhase.linked:
        return l10n.walletSetupPhaseLinked;
      case OnboardingWalletLinkPhase.failed:
        return l10n.walletSetupPhaseFailed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TimelineRow(
          label: l10n.walletSetupStatusLocalWallet,
          detail: localWallet,
          state: _localWalletState,
        ),
        const SizedBox(height: KubusSpace.s8),
        _TimelineRow(
          label: l10n.walletSetupStatusAccountLink,
          detail: null,
          state: _accountLinkState,
        ),
        const SizedBox(height: KubusSpace.s8),
        _TimelineRow(
          label: l10n.walletSetupStatusVerification,
          detail: linkedWallet == null
              ? null
              : l10n.walletSetupStatusVerifiedLinked(linkedWallet!),
          state: phase == OnboardingWalletLinkPhase.linked
              ? _TimelineState.done
              : _verificationState,
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(
          _statusHeadline(l10n),
          style: type.smallStrong.copyWith(
            color: phase == OnboardingWalletLinkPhase.failed
                ? KubusColorRoles.of(context).error
                : KubusFamilyColors.of(context).ink,
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: KubusSpace.s8),
          KubusProblemLine(error!),
        ],
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.label,
    required this.detail,
    required this.state,
  });

  final String label;
  final String? detail;
  final _TimelineState state;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    Widget marker;
    switch (state) {
      case _TimelineState.pending:
        marker = Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            border: Border.all(color: colors.secondary),
          ),
        );
        break;
      case _TimelineState.active:
        marker = const SizedBox(
          width: 16,
          height: 16,
          child: InlineLoading(tileSize: 4),
        );
        break;
      case _TimelineState.done:
        marker = Text('✓', style: type.control.copyWith(color: colors.ink));
        break;
      case _TimelineState.failed:
        marker = Text(
          '!',
          style: type.control.copyWith(
            color: KubusColorRoles.of(context).error,
          ),
        );
        break;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: marker,
        ),
        const SizedBox(width: KubusSpace.s13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: type.smallStrong,
              ),
              if ((detail ?? '').isNotEmpty)
                Text(
                  detail!,
                  style: type.body,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
