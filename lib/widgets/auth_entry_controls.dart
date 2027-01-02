import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class AuthEmailSignInAlternatives {
  const AuthEmailSignInAlternatives({
    required this.googleEnabled,
    required this.walletEnabled,
  });

  factory AuthEmailSignInAlternatives.fromConfig() {
    return AuthEmailSignInAlternatives(
      googleEnabled: AppConfig.enableGoogleAuth,
      walletEnabled: AppConfig.allowsDestination(AppDestination.wallet) &&
          AppConfig.enableWalletConnect,
    );
  }

  final bool googleEnabled;
  final bool walletEnabled;

  String refusedEmailSignInMessage(AppLocalizations l10n) {
    if (googleEnabled && walletEnabled) {
      return l10n.authEmailSignInMismatchWithWallet;
    }
    if (googleEnabled) return l10n.authEmailSignInMismatchWithGoogle;
    if (walletEnabled) return l10n.authEmailSignInMismatchWithWalletOnly;
    return l10n.authEmailSignInMismatch;
  }
}

/// R64 for the pages that set their own text button theme: a text that does
/// something is blue and underlined; off, it is secondary without a line.
/// [color] is for words that stand on a picture or a gradient, where blue
/// cannot be read; they keep the line.
ButtonStyle authTextActionStyle(
  BuildContext context, {
  required TextStyle? text,
  Color? color,
}) {
  final colors = KubusFamilyColors.of(context);
  return ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? (color ?? colors.secondary)
          : (color ?? colors.active),
    ),
    textStyle: WidgetStateProperty.resolveWith((states) {
      final off = states.contains(WidgetState.disabled);
      return text?.copyWith(
        decoration: off ? TextDecoration.none : TextDecoration.underline,
      );
    }),
  );
}

class AuthEntryControls extends StatelessWidget {
  const AuthEntryControls({super.key, this.compact});

  /// Icons without their words; below desktop when not said.
  final bool? compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final compact = this.compact ?? !KubusGrid.of(context).isDesktop;
    final themeProvider = context.watch<ThemeProvider?>();
    final localeProvider = context.watch<LocaleProvider?>();
    // A host that cannot change either has no controls to offer.
    if (themeProvider == null || localeProvider == null) {
      return const SizedBox.shrink();
    }
    final controls = <Widget>[
      PopupMenuButton<String>(
        tooltip: l10n.settingsLanguageTitle,
        onSelected: (value) {
          unawaited(localeProvider.setLanguageCode(value));
        },
        itemBuilder: (context) => [
          PopupMenuItem<String>(
            value: 'sl',
            child: _PopupMenuRow(
              label: l10n.languageSlovenian,
              selected: localeProvider.languageCode == 'sl',
            ),
          ),
          PopupMenuItem<String>(
            value: 'en',
            child: _PopupMenuRow(
              label: l10n.languageEnglish,
              selected: localeProvider.languageCode == 'en',
            ),
          ),
        ],
        child: _AuthEntryControlChip(
          glyph: KubusGlyph.globe,
          // The language on the page, however it was chosen.
          label: Localizations.localeOf(context).languageCode.toUpperCase(),
          compact: compact,
        ),
      ),
      PopupMenuButton<ThemeMode>(
        tooltip: l10n.settingsThemeModeTitle,
        onSelected: (mode) {
          unawaited(themeProvider.setThemeMode(mode));
        },
        itemBuilder: (context) => [
          PopupMenuItem<ThemeMode>(
            value: ThemeMode.system,
            child: _PopupMenuRow(
              label: l10n.settingsThemeModeSystem,
              selected: themeProvider.themeMode == ThemeMode.system,
            ),
          ),
          PopupMenuItem<ThemeMode>(
            value: ThemeMode.light,
            child: _PopupMenuRow(
              label: l10n.settingsThemeModeLight,
              selected: themeProvider.themeMode == ThemeMode.light,
            ),
          ),
          PopupMenuItem<ThemeMode>(
            value: ThemeMode.dark,
            child: _PopupMenuRow(
              label: l10n.settingsThemeModeDark,
              selected: themeProvider.themeMode == ThemeMode.dark,
            ),
          ),
        ],
        child: _AuthEntryControlChip(
          glyph: KubusGlyph.dark,
          label: _themeLabel(l10n, themeProvider.themeMode),
          compact: compact,
        ),
      ),
    ];

    return compact
        ? Row(mainAxisSize: MainAxisSize.min, children: controls)
        : Wrap(spacing: KubusSpace.s8, children: controls);
  }

  static String _themeLabel(AppLocalizations l10n, ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return l10n.settingsThemeModeLight;
      case ThemeMode.dark:
        return l10n.settingsThemeModeDark;
      case ThemeMode.system:
        return l10n.settingsThemeModeSystem;
    }
  }
}

class _AuthEntryControlChip extends StatelessWidget {
  const _AuthEntryControlChip({
    required this.glyph,
    required this.label,
    required this.compact,
  });

  final KubusGlyph glyph;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);

    // Flat: the words and drawings stand on the page. Without words the target
    // is a page head's own, which puts the drawing on the page's edge.
    final target = compact ? 48.0 : 44.0;
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: target, minHeight: target),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            KubusIcon(glyph, size: 24, color: colors.ink),
            if (!compact) ...[
              const SizedBox(width: KubusSpace.s8),
              Text(label, style: KubusFamilyType.of(context).body),
            ],
          ],
        ),
      ),
    );
  }
}

class _PopupMenuRow extends StatelessWidget {
  const _PopupMenuRow({
    required this.label,
    required this.selected,
  });

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        SizedBox.square(
          dimension: 24,
          child: selected
              ? KubusIcon(KubusGlyph.check, size: 24, color: scheme.primary)
              : null,
        ),
        const SizedBox(width: KubusSpacing.sm),
        Text(label),
      ],
    );
  }
}
