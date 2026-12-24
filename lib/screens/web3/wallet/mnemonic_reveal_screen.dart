import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../providers/security_gate_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../widgets/navigation/kubus_island.dart';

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
    return Scaffold(
      appBar: AppBar(
        // Hosted in the desktop shell's own stack (onShellExit set): Back pops
        // that stack instead of an outer route.
        automaticallyImplyLeading: onShellExit == null,
        leading: onShellExit == null || KubusIslandScope.railHasBackOf(context)
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: l10n.commonBack,
                onPressed: () => onShellExit!(false),
              ),
        title: Text(l10n.mnemonicRevealTitle),
      ),
      body: Padding(
        padding: const EdgeInsets.all(KubusSpacing.md),
        child: MnemonicRevealContent(
          onCompleted: () => onShellExit != null
              ? onShellExit!(true)
              : Navigator.of(context).maybePop(true),
          onClose: () => onShellExit != null
              ? onShellExit!(false)
              : Navigator.of(context).maybePop(),
        ),
      ),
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

    final settled = await gate.requireSensitiveActionVerification();
    if (!mounted) return;
    if (!settled) {
      setState(() {
        _isLoading = false;
        _error = l10n.lockAuthenticationFailedToast;
      });
      return;
    }

    final mnemonic = await wallet.readCachedMnemonic();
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
      await Clipboard.setData(ClipboardData(text: mnemonic));
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mnemonicRevealCopiedToast)),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.mnemonicRevealCopyUnavailableToast),
        ),
        tone: KubusSnackBarTone.error,
      );
    }
  }

  Future<void> _revealMnemonic() async {
    final gate = Provider.of<SecurityGateProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final settled = await gate.requireSensitiveActionVerification();
    if (!mounted) return;
    if (!settled) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.lockAuthenticationFailedToast)),
        tone: KubusSnackBarTone.error,
      );
      return;
    }

    setState(() => _masked = false);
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
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    final words = _mnemonic?.split(RegExp(r'\s+')) ?? <String>[];

    if (_isLoading) {
      return widget.embedded
          ? const Padding(
              padding: EdgeInsets.all(KubusSpacing.lg),
              child: Center(child: AppLoading()),
            )
          : const AppLoading();
    }

    // Responsive, non-clipping word grid. Each word lives in a chip with a
    // stable minimum height and vertically centred number/word so neither the
    // masked dots nor the revealed words are ever truncated. We size columns by
    // the available width (2 on comfortable dialog/desktop widths, 1 when
    // narrow) using a Wrap instead of a fixed-aspect GridView so tall words
    // expand the row rather than clipping it.
    const double wordChipSpacing = KubusSpacing.sm;
    const double wordChipMinHeight = 46;
    const double twoColumnBreakpoint = 360;

    Widget buildWordChip(int index, double width) {
      return SizedBox(
        width: width,
        child: FrostedContainer(
          padding: const EdgeInsets.symmetric(
            horizontal: KubusSpacing.sm + KubusSpacing.xs,
            vertical: KubusSpacing.xs,
          ),
          backgroundColor: scheme.primary.withValues(alpha: 0.10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: wordChipMinHeight),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '${index + 1}. ',
                  style: KubusTypography.textTheme.bodyMedium,
                ),
                Expanded(
                  child: Text(
                    // Masked state shows fixed-width dots; revealed words wrap
                    // (never ellipsised) so the full phrase is always readable.
                    _masked ? '•••••' : words[index],
                    softWrap: true,
                    style: KubusTypography.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final wordGrid = LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        final columns = maxWidth >= twoColumnBreakpoint ? 2 : 1;
        final itemWidth = columns == 1
            ? maxWidth
            : (maxWidth - wordChipSpacing * (columns - 1)) / columns;
        return Wrap(
          spacing: wordChipSpacing,
          runSpacing: wordChipSpacing,
          children: <Widget>[
            for (var index = 0; index < words.length; index++)
              buildWordChip(index, itemWidth),
          ],
        );
      },
    );

    final warningHeader = FrostedContainer(
      backgroundColor: scheme.primary.withValues(alpha: 0.12),
      child: Row(
        children: [
          Icon(
            Icons.shield_outlined,
            size: KubusSizes.sidebarActionIcon,
            color: scheme.primary,
          ),
          const SizedBox(width: KubusSpacing.sm),
          Expanded(
            child: Text(
              l10n.mnemonicRevealPrivacyWarning,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );

    final cardChildren = <Widget>[
      warningHeader,
      const SizedBox(height: KubusSpacing.sm + KubusSpacing.xs),
      // Embedded (onboarding dialog) is already inside a SingleChildScrollView,
      // so the grid shrink-wraps. Full-screen gets its own scroll view inside
      // the expanded card so long phrases never clip.
      widget.embedded
          ? wordGrid
          : Expanded(child: SingleChildScrollView(child: wordGrid)),
    ];

    final phraseCard = LiquidGlassCard(
      padding: const EdgeInsets.all(KubusSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max,
        children: cardChildren,
      ),
    );

    // Wrap (not Row) so the three actions reflow onto a second line on narrow /
    // mobile widths instead of overflowing horizontally.
    final actionsRow = Wrap(
      spacing: KubusSpacing.sm + KubusSpacing.xs,
      runSpacing: KubusSpacing.sm,
      children: [
        KubusButton(
          onPressed: _revealMnemonic,
          label: l10n.mnemonicRevealShowButton,
          icon: Icons.visibility,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
        ),
        KubusOutlineButton(
          onPressed: _copyToClipboard,
          label: l10n.commonCopy,
          icon: Icons.copy,
        ),
        KubusOutlineButton(
          onPressed: _handleClose,
          label: l10n.commonClose,
        ),
      ],
    );

    final confirmButton = KubusButton(
      onPressed: _masked ? null : _markBackupComplete,
      label: l10n.walletBackupConfirmAction,
      icon: Icons.verified_user_outlined,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      isFullWidth: true,
    );

    final loadedColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max,
      children: [
        widget.embedded ? phraseCard : Expanded(child: phraseCard),
        const SizedBox(height: KubusSpacing.sm + KubusSpacing.xs),
        actionsRow,
        const SizedBox(height: KubusSpacing.sm),
        confirmButton,
      ],
    );

    final errorColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FrostedContainer(
          child: Row(
            children: [
              Icon(
                Icons.info_outline,
                size: KubusSizes.sidebarActionIcon,
                color: roles.warningAction,
              ),
              const SizedBox(width: KubusSpacing.sm),
              Expanded(
                child: Text(
                  l10n.mnemonicRevealBiometricUnavailable,
                  style: KubusTypography.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: KubusSpacing.sm + KubusSpacing.xs),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpacing.sm),
            child: Text(
              _error!,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.error),
            ),
          ),
        KubusButton(
          onPressed: _unlockAndLoadMnemonic,
          label: l10n.commonUnlock,
          icon: Icons.lock_open,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          isFullWidth: true,
        ),
        const SizedBox(height: KubusSpacing.sm),
        KubusOutlineButton(
          onPressed: _handleClose,
          label: l10n.commonCancel,
          isFullWidth: true,
        ),
      ],
    );

    return _mnemonic != null ? loadedColumn : errorColumn;
  }
}
