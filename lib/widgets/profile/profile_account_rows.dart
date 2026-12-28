import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../secure_account_banner_card.dart';
import 'profile_account_health_section.dart';

/// One line of the account part: its drawing and its name under a thin line.
class ProfileAccountRow extends StatelessWidget {
  const ProfileAccountRow({
    super.key,
    required this.glyph,
    required this.label,
    required this.onPressed,
  });

  final KubusGlyph glyph;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return KubusPressable(
      label: label,
      onPressed: onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.offset, width: 2)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: KubusSpace.s55),
          child: Row(
            children: [
              KubusIcon(glyph, size: 24, color: colors.ink),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Text(
                  label,
                  style: KubusFamilyType.of(context)
                      .body
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Account" on the owner's own page, phone and desktop: what has to be done
/// about a wallet backup, then the places the account keeps.
class ProfileAccountPart extends StatelessWidget {
  const ProfileAccountPart({
    super.key,
    required this.onSaved,
    required this.onHistory,
    required this.onFigures,
    required this.onHelp,
  });

  final VoidCallback onSaved;
  final VoidCallback onHistory;
  final VoidCallback onFigures;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      key: const ValueKey<String>('profile-account-part'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.settingsGroupAccount,
            style: KubusFamilyType.of(context).section,
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        // A wallet that is not backed up keeps its full notice; adding a
        // password is one of the rows below.
        ProfileAccountHealthSection(
          advisoryBuilder: (_) => const SizedBox.shrink(),
          bottomSpacing: KubusSpace.s21,
        ),
        const SecureAccountBannerCard(asRow: true),
        ProfileAccountRow(
          glyph: KubusGlyph.save,
          label: l10n.profileMenuSavedItemsTitle,
          onPressed: onSaved,
        ),
        ProfileAccountRow(
          glyph: KubusGlyph.time,
          label: l10n.desktopProfileRecentlyViewedTitle,
          onPressed: onHistory,
        ),
        ProfileAccountRow(
          glyph: KubusGlyph.chart,
          label: l10n.profileFiguresLabel,
          onPressed: onFigures,
        ),
        ProfileAccountRow(
          glyph: KubusGlyph.help,
          label: l10n.profileMenuHelpSupportTitle,
          onPressed: onHelp,
        ),
      ],
    );
  }
}
