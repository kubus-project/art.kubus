import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/attestation_provider.dart';
import '../attestation_badge_panel.dart';

class ProfileBadgesVerificationSection extends StatelessWidget {
  const ProfileBadgesVerificationSection({
    super.key,
    this.compact = false,
    this.padding,
    this.title,
  });

  final bool compact;
  final EdgeInsetsGeometry? padding;
  final String? title;

  static bool isVisible(AttestationProvider provider) =>
      !provider.isLoading &&
      (provider.totalCount > 0 || provider.lastError != null);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<AttestationProvider>(
      builder: (context, provider, _) {
        if (!isVisible(provider)) return const SizedBox.shrink();
        final child = AttestationBadgePanel(
          title: title ?? l10n.profileBadgesVerificationTitle,
          compact: compact,
          profileSection: true,
        );
        final resolvedPadding = padding;
        if (resolvedPadding == null) return child;
        return Padding(
          padding: resolvedPadding,
          child: child,
        );
      },
    );
  }
}
