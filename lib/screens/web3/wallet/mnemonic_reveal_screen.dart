import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/security/secure_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../services/secret_clipboard.dart';
import '../../../widgets/common/kubus_whole_words.dart';

/// Full-screen recovery phrase reveal used from wallet settings/security.
///
/// The sensitive phrase UI itself lives in [MnemonicRevealContent] so it can be
/// reused inside the onboarding flow (embedded in a Kubus dialog/sheet) without
/// pushing a separate route.
class MnemonicRevealScreen extends StatelessWidget {
  const MnemonicRevealScreen({super.key, this.onShellExit});

  /// Set when the screen is hosted inside the desktop shell instead of its own
  /// route. Finishing or closing then calls this (with whether the backup was
  /// confirmed) rather than popping a route that does not exist.
  final void Function(bool completed)? onShellExit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusPage(
      title: l10n.mnemonicRevealPageTitle,
      place: KubusPlace.wallet,
      island: false,
      onBack: () => onShellExit != null
          ? onShellExit!(false)
          : Navigator.of(context).maybePop(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: MnemonicRevealContent(
                embedded: true,
                onCompleted: () => onShellExit != null
                    ? onShellExit!(true)
                    : Navigator.of(context).maybePop(true),
                onClose: () => onShellExit != null
                    ? onShellExit!(false)
                    : Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Reusable sensitive recovery-phrase reveal surface.
///
/// Preserves all wallet security behaviour:
/// - [SecurityGateProvider.requireSensitiveActionVerification] before load and
///   before reveal,
/// - [WalletProvider.readStoredRecoveryPhrase] to load the phrase together with
///   its wallet, which is always named; a phrase known to be another account's
///   is shown only after that was said,
/// - masked-by-default state,
/// - copy-to-clipboard only once the phrase is loaded,
/// - [WalletProvider.markMnemonicBackedUp] for that same wallet on confirmation,
/// - snackbar/error feedback.
///
/// Set [embedded] to true when hosting inside an onboarding dialog/sheet so the
/// layout is shrink-wrapped (safe inside a scroll view) and completion is routed
/// through [onCompleted]/[onClose] instead of popping a route.
class MnemonicRevealContent extends StatefulWidget {
  const MnemonicRevealContent({
    super.key,
    this.embedded = false,
    this.onCompleted,
    this.onClose,
  });

  final bool embedded;

  /// Invoked after the recovery phrase has been marked backed up.
  final VoidCallback? onCompleted;

  /// Invoked when the user dismisses the reveal without completing.
  final VoidCallback? onClose;

  @override
  State<MnemonicRevealContent> createState() => _MnemonicRevealContentState();
}

class _MnemonicRevealContentState extends State<MnemonicRevealContent> {
  bool _isLoading = true;
  StoredRecoveryPhrase? _stored;
  bool _otherWalletAccepted = false;
  bool _masked = true;

  /// Whether these words were on screen. Hidden again, they can still be
  /// confirmed as backed up.
  bool _wasShown = false;
  String? _error;
  late final String _accountKey;
  int _requestEpoch = 0;
  bool _accountChanged = false;

  @override
  void initState() {
    super.initState();
    _accountKey = AccountIdentity.accountKey;
    AccountIdentity.addListener(_identityChanged);
    AccountIdentity.addSessionStartListener(_identityChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _unlockAndLoadMnemonic();
    });
  }

  @override
  void dispose() {
    _requestEpoch++;
    AccountIdentity.removeListener(_identityChanged);
    AccountIdentity.removeSessionStartListener(_identityChanged);
    super.dispose();
  }

  void _identityChanged() {
    if (!mounted || AccountIdentity.accountKey == _accountKey) return;
    _requestEpoch++;
    AccountIdentity.removeListener(_identityChanged);
    AccountIdentity.removeSessionStartListener(_identityChanged);
    setState(() {
      _accountChanged = true;
      _isLoading = false;
      _stored = null;
      _otherWalletAccepted = false;
      _masked = true;
      _wasShown = false;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_accountChanged) return;
      _handleClose();
    });
  }

  bool _requestIsCurrent(int requestEpoch) =>
      mounted &&
      !_accountChanged &&
      requestEpoch == _requestEpoch &&
      AccountIdentity.accountKey == _accountKey;

  Future<void> _unlockAndLoadMnemonic() async {
    if (_accountChanged || AccountIdentity.accountKey != _accountKey) return;
    final requestEpoch = ++_requestEpoch;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _isLoading = true;
      _error = null;
      _stored = null;
      _otherWalletAccepted = false;
      _masked = true;
      _wasShown = false;
    });

    final gate = Provider.of<SecurityGateProvider>(context, listen: false);
    final wallet = Provider.of<WalletProvider>(context, listen: false);

    final settled = await _verified(gate);
    if (!_requestIsCurrent(requestEpoch)) return;
    if (!settled) {
      setState(() {
        _isLoading = false;
        _error = l10n.lockAuthenticationFailedToast;
      });
      return;
    }

    StoredRecoveryPhrase? stored;
    try {
      stored = await wallet.readStoredRecoveryPhrase();
    } catch (_) {
      // Said below: no phrase was found.
    }
    if (!_requestIsCurrent(requestEpoch)) return;
    setState(() {
      _isLoading = false;
      _stored = stored;
      _error = stored == null
          ? l10n.mnemonicRevealNotFound
          : stored.walletAddress.trim().isEmpty
              ? l10n.walletRecoveryPhraseWalletUnknown
              : null;
    });
  }

  Future<void> _copyToClipboard() async {
    final mnemonic = _stored?.phrase;
    final requestEpoch = _requestEpoch;
    if (mnemonic == null || !_requestIsCurrent(requestEpoch)) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_masked && !await _verifyReveal()) return;
      if (!_requestIsCurrent(requestEpoch)) return;
      await copySecret(mnemonic, expireOnWeb: true);
      if (!_requestIsCurrent(requestEpoch)) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mnemonicRevealCopiedToast)),
      );
    } catch (error) {
      if (!_requestIsCurrent(requestEpoch)) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(error is SecretNotCopied
              ? l10n.twoStepClipboardUnavailable
              : l10n.mnemonicRevealCopyUnavailableToast),
        ),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<bool> _verified(SecurityGateProvider gate) async {
    try {
      return await gate.requireSensitiveActionVerification();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _verifyReveal() async {
    if (_accountChanged || AccountIdentity.accountKey != _accountKey) {
      return false;
    }
    final requestEpoch = _requestEpoch;
    final gate = Provider.of<SecurityGateProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final settled = await _verified(gate);
    if (!_requestIsCurrent(requestEpoch)) return false;
    if (!settled) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.lockAuthenticationFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
    return settled;
  }

  Future<void> _revealMnemonic() async {
    final requestEpoch = _requestEpoch;
    if (await _verifyReveal() && _requestIsCurrent(requestEpoch)) {
      setState(() {
        _masked = false;
        _wasShown = true;
      });
    }
  }

  Future<void> _markBackupComplete() async {
    final stored = _stored;
    final requestEpoch = _requestEpoch;
    if (stored == null || !_wasShown || !_requestIsCurrent(requestEpoch)) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final wallet = Provider.of<WalletProvider>(context, listen: false);
    try {
      final marked = await wallet.markMnemonicBackedUp(
        walletAddress:
            stored.walletAddress.isEmpty ? null : stored.walletAddress,
        sessionStillValid: () => _requestIsCurrent(requestEpoch),
      );
      if (!marked) {
        if (!_requestIsCurrent(requestEpoch)) return;
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.walletBackupNotSavedToast)),
          tone: KubusSnackBarTone.error,
        );
        return;
      }
    } catch (_) {
      if (!_requestIsCurrent(requestEpoch)) return;
      // The phrase on this device is no longer the one shown, or cannot be
      // read: nothing is marked as saved.
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.walletBackupNotSavedToast)),
        tone: KubusSnackBarTone.error,
      );
      return;
    }
    if (!_requestIsCurrent(requestEpoch)) return;
    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.walletBackupMarkedCompleteToast)),
    );
    _handleCompleted();
  }

  void _handleCompleted() {
    if (widget.onCompleted != null) {
      widget.onCompleted!.call();
    }
  }

  void _handleClose() {
    if (widget.onClose != null) {
      widget.onClose!.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final stored = _stored;
    final walletAddress = WalletUtils.shortAddress(stored?.walletAddress ?? '');
    final otherWallet = stored != null && stored.ofAnotherAccount;
    final otherWalletNeedsAcceptance = otherWallet && !_otherWalletAccepted;
    final words = stored?.phrase.split(RegExp(r'\s+')) ?? <String>[];

    if (_accountChanged) {
      return SecureScreen(
        active: true,
        child: widget.embedded
            ? KubusFlatLink(
                onPressed: _handleClose,
                label: l10n.commonClose,
              )
            : const SizedBox.shrink(),
      );
    }

    if (_isLoading) {
      // Recovery phrase content stays protected through every reveal state.
      return SecureScreen(
        active: true,
        child: widget.embedded
            ? const Padding(
                padding: EdgeInsets.all(KubusSpace.s21),
                child: Center(child: AppLoading()),
              )
            : const AppLoading(),
      );
    }

    // Keep every word in the same plain numbered grid: two columns on a phone,
    // three on desktop. Wrap lets a translated or scaled word grow vertically.
    const double wordGap = KubusSpace.s13;
    const double rowGap = KubusSpace.s8;
    const double wordMinHeight = 44;

    Widget buildWord(int index, double width) {
      return SizedBox(
        width: width,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: wordMinHeight),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Room for two digits, so that the words of a column start on
              // one line.
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(KubusSpace.s21) +
                    KubusSpace.s8,
                child: Text('${index + 1}.', style: type.smallStrong),
              ),
              Expanded(
                child: Text(
                  // Masked state shows fixed-width dots; revealed words wrap
                  // (never ellipsised) so the full phrase is always readable.
                  _masked ? '•••••' : words[index],
                  softWrap: true,
                  style: type.control,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final wordGrid = LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        // Two columns on a phone, three where the form has a desktop width,
        // fewer when large letters would break a word. The widest word of the
        // list decides, never the phrase itself, so that hidden words and
        // shown ones stand alike.
        final wordRoom =
            MediaQuery.textScalerOf(context).scale(KubusSpace.s21) +
                KubusSpace.s8 +
                kubusWidestWord(context, 'mushroom', type.control) +
                1;
        final columns = ((maxWidth + wordGap) / (wordRoom + wordGap))
            .floor()
            .clamp(1, maxWidth >= 480 ? 3 : 2);
        final itemWidth =
            ((maxWidth - wordGap * (columns - 1)) / columns).floorToDouble();
        // Shown words are read out; hidden ones are nowhere.
        return ExcludeSemantics(
          excluding: _masked,
          child: Wrap(
            spacing: wordGap,
            runSpacing: rowGap,
            children: <Widget>[
              for (var index = 0; index < words.length; index++)
                buildWord(index, itemWidth),
            ],
          ),
        );
      },
    );

    // Keep the Show, copy, close and confirmation controls in place. The
    // confirmation remains disabled until the words have been shown.
    final actionsRow = Wrap(
      spacing: KubusSpace.s13,
      runSpacing: KubusSpace.s8,
      children: [
        KubusFlatLink(
          onPressed:
              _masked ? _revealMnemonic : () => setState(() => _masked = true),
          label: _masked
              ? l10n.mnemonicRevealShowButton
              : l10n.mnemonicRevealHideButton,
        ),
        KubusFlatLink(
          onPressed: _copyToClipboard,
          label: l10n.commonCopy,
        ),
        KubusFlatLink(
          onPressed: _handleClose,
          label: l10n.commonClose,
        ),
      ],
    );

    final walletUnknown = (stored?.walletAddress ?? '').trim().isEmpty;
    final loadedColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (otherWallet) ...[
          Text(l10n.walletRecoveryPhraseOtherWalletTitle, style: type.body),
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.walletRecoveryPhraseOtherWalletNotice(walletAddress),
            style: type.body,
          ),
        ] else ...[
          Text(l10n.mnemonicRevealPrivacyWarning, style: type.body),
          if (walletUnknown) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(l10n.walletRecoveryPhraseWalletUnknown, style: type.body),
          ],
        ],
        if (!otherWallet && walletAddress.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(l10n.mnemonicRevealForWallet(walletAddress), style: type.body),
        ],
        const SizedBox(height: KubusSpace.s21),
        actionsRow,
        const SizedBox(height: KubusSpace.s21),
        widget.embedded
            ? wordGrid
            : Expanded(child: SingleChildScrollView(child: wordGrid)),
        const SizedBox(height: KubusSpace.s21),
        if (walletUnknown)
          KubusButton(
            onPressed: _unlockAndLoadMnemonic,
            label: l10n.commonRetry,
            isFullWidth: true,
            form: true,
          )
        else
          KubusButton(
            onPressed: _wasShown ? _markBackupComplete : null,
            label: l10n.walletBackupConfirmAction,
            isFullWidth: true,
            form: true,
          ),
      ],
    );

    final errorColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (otherWalletNeedsAcceptance) ...[
          Text(l10n.walletRecoveryPhraseOtherWalletTitle, style: type.body),
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.walletRecoveryPhraseOtherWalletNotice(walletAddress),
            style: type.body,
          ),
          const SizedBox(height: KubusSpace.s13),
          KubusButton(
            onPressed: () => setState(() => _otherWalletAccepted = true),
            label: l10n.commonContinue,
            isFullWidth: true,
            form: true,
          ),
        ] else ...[
          if (_error == l10n.lockAuthenticationFailedToast) ...[
            Text(l10n.mnemonicRevealBiometricUnavailable, style: type.body),
            const SizedBox(height: KubusSpace.s13),
          ],
          if (_error != null) ...[
            KubusProblemLine(_error!),
            const SizedBox(height: KubusSpace.s13),
          ],
          KubusButton(
            onPressed: _unlockAndLoadMnemonic,
            label: _error == l10n.mnemonicRevealNotFound ||
                    _error == l10n.walletRecoveryPhraseWalletUnknown
                ? l10n.commonRetry
                : l10n.commonUnlock,
            isFullWidth: true,
            form: true,
          ),
        ],
        const SizedBox(height: KubusSpace.s8),
        KubusFlatLink(
          onPressed: _handleClose,
          label: l10n.commonCancel,
        ),
      ],
    );

    return SecureScreen(
      active: true,
      child: stored != null && !otherWalletNeedsAcceptance
          ? loadedColumn
          : errorColumn,
    );
  }
}
