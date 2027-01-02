import 'package:flutter/material.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../home/home_parts.dart' show HomeLink;
import '../secure_account_banner_card.dart';
import '../wallet_backup_banner_card.dart';

/// Builder that receives the visibility-resolution callback the section
/// wires into each notice widget.
typedef ProfileAccountNoticeBuilder = Widget Function(
  ValueChanged<bool> onVisibilityResolved,
);

/// Groups account and security notices in the page's Account part instead of
/// stacking banners ahead of cultural content. The part is already headed
/// "Account", so the notices carry no heading of their own.
///
/// Severity rules:
/// - critical notices (wallet backup required) always render inline and
///   expanded — they are never hidden or collapsed;
/// - advisory notices (add email/password) render inline when they are the
///   only notice, but collapse behind a compact "Account suggestions"
///   disclosure while a critical notice is present;
/// - when nothing fires, the section renders nothing at all (no reserved
///   space).
class ProfileAccountHealthSection extends StatefulWidget {
  const ProfileAccountHealthSection({
    super.key,
    this.criticalBuilder,
    this.advisoryBuilder,
    this.bottomSpacing = 0,
  });

  /// Overrides for tests; production defaults are the wallet-backup
  /// (critical) and secure-account (advisory) banner cards.
  final ProfileAccountNoticeBuilder? criticalBuilder;
  final ProfileAccountNoticeBuilder? advisoryBuilder;
  final double bottomSpacing;

  @override
  State<ProfileAccountHealthSection> createState() =>
      _ProfileAccountHealthSectionState();
}

class _ProfileAccountHealthSectionState
    extends State<ProfileAccountHealthSection> {
  bool _criticalVisible = false;
  bool _advisoryVisible = false;
  bool _advisoryExpanded = false;

  void _resolveCritical(bool visible) {
    if (!mounted || _criticalVisible == visible) return;
    setState(() => _criticalVisible = visible);
  }

  void _resolveAdvisory(bool visible) {
    if (!mounted || _advisoryVisible == visible) return;
    setState(() => _advisoryVisible = visible);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final critical = widget.criticalBuilder?.call(_resolveCritical) ??
        (AppConfig.web3Enabled
            ? WalletBackupBannerCard(onVisibilityResolved: _resolveCritical)
            : const SizedBox.shrink());
    final advisory = widget.advisoryBuilder?.call(_resolveAdvisory) ??
        SecureAccountBannerCard(onVisibilityResolved: _resolveAdvisory);

    final anyVisible = _criticalVisible || _advisoryVisible;
    final collapseAdvisory = _criticalVisible && _advisoryVisible;
    final advisoryOffstage = collapseAdvisory && !_advisoryExpanded;

    final section = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Both notices stay mounted so their async visibility can resolve;
        // hidden ones render SizedBox.shrink on their own.
        critical,
        if (collapseAdvisory)
          Semantics(
            expanded: _advisoryExpanded,
            child: HomeLink(
              l10n.profileAccountHealthAdvisoryLabel,
              () => setState(() => _advisoryExpanded = !_advisoryExpanded),
              start: true,
            ),
          ),
        if (collapseAdvisory && _advisoryExpanded)
          const SizedBox(height: KubusSpace.s8),
        Offstage(offstage: advisoryOffstage, child: advisory),
      ],
    );

    if (!anyVisible || widget.bottomSpacing <= 0) return section;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        section,
        SizedBox(height: widget.bottomSpacing),
      ],
    );
  }
}
