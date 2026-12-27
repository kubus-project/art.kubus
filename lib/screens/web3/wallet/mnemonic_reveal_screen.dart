import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import '../../../services/secret_clipboard.dart';
import 'package:provider/provider.dart';

import '../../../providers/security_gate_provider.dart';
import '../../../providers/wallet_provider.dart';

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
      place: KubusPlace.home,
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
/// - [WalletProvider.readCachedMnemonic] to load the phrase,
/// - masked-by-default state,
/// - copy-to-clipboard only once the phrase is loaded,
/// - [WalletProvider.markMnemonicBackedUp] on confirmation,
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
  String? _mnemonic;
  bool _masked = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _unlockAndLoadMnemonic();
    });
  }

  Future<void> _unlockAndLoadMnemonic() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final gate = Provider.of<SecurityGateProvider>(context, listen: false);
    final wallet = Provider.of<WalletProvider>(context, listen: false);

    final settled = await _verified(gate);
    if (!mounted) return;
    if (!settled) {
      setState(() {
        _isLoading = false;
        _error = l10n.lockAuthenticationFailedToast;
      });
      return;
    }

    final mnemonic = await wallet.readCachedMnemonic().catchError((_) => null);
    if (!mounted) return;
    if (mnemonic != null) {
      setState(() {
        _mnemonic = mnemonic;
        _isLoading = false;
        _masked = true;
      });
      return;
    }

    setState(() {
      _isLoading = false;
      _error = l10n.lockAuthenticationFailedToast;
    });
  }

  Future<void> _copyToClipboard() async {
    final mnemonic = _mnemonic?.trim();
    if (mnemonic == null || mnemonic.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_masked && !await _verifyReveal()) return;
      if (!mounted) return;
      await copySecret(mnemonic, expireOnWeb: true);
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mnemonicRevealCopiedToast)),
      );
    } catch (error) {
      if (!mounted) return;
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
    final gate = Provider.of<SecurityGateProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final settled = await _verified(gate);
    if (!mounted) return false;
    if (!settled) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.lockAuthenticationFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    }
    return settled;
  }

  Future<void> _revealMnemonic() async {
    if (await _verifyReveal() && mounted) setState(() => _masked = false);
  }

  Future<void> _markBackupComplete() async {
    if (_mnemonic == null || _masked) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final wallet = Provider.of<WalletProvider>(context, listen: false);
    await wallet.markMnemonicBackedUp();
    if (!mounted) return;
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
    final words = _mnemonic?.split(RegExp(r'\s+')) ?? <String>[];

    if (_isLoading) {
      return widget.embedded
          ? const Padding(
              padding: EdgeInsets.all(KubusSpace.s21),
              child: Center(child: AppLoading()),
            )
          : const AppLoading();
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
              Text('${index + 1}.', style: type.smallStrong),
              const SizedBox(width: KubusSpace.s8),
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
        // Two columns on a phone, three where the form has a desktop width.
        final columns = maxWidth >= 480 ? 3 : 2;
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
          onPressed: _revealMnemonic,
          label: l10n.mnemonicRevealShowButton,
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

    final loadedColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Text(l10n.mnemonicRevealPrivacyWarning, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        actionsRow,
        const SizedBox(height: KubusSpace.s21),
        widget.embedded
            ? wordGrid
            : Expanded(child: SingleChildScrollView(child: wordGrid)),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          onPressed: _masked ? null : _markBackupComplete,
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
        Text(l10n.mnemonicRevealBiometricUnavailable, style: type.body),
        const SizedBox(height: KubusSpace.s13),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s13),
            child: KubusProblemLine(_error!),
          ),
        KubusButton(
          onPressed: _unlockAndLoadMnemonic,
          label: l10n.commonUnlock,
          isFullWidth: true,
          form: true,
        ),
        const SizedBox(height: KubusSpace.s8),
        KubusFlatLink(
          onPressed: _handleClose,
          label: l10n.commonCancel,
        ),
      ],
    );

    return _mnemonic != null ? loadedColumn : errorColumn;
  }
}
