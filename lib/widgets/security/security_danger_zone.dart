import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import 'security_method_row.dart';
import 'security_state_pill.dart';
import '../../utils/kubus_color_roles.dart';

class SecurityDangerZone extends StatelessWidget {
  const SecurityDangerZone({
    super.key,
    required this.rows,
  });

  final List<SecurityMethodRow> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final danger = KubusColorRoles.of(context).destructive;
    final l10n = AppLocalizations.of(context)!;
    return Container(
      key: const ValueKey('security-danger-zone'),
      padding: const EdgeInsets.all(KubusSpacing.md),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.10),
        borderRadius: KubusRadius.circular(KubusRadius.md),
        border: Border.all(color: danger.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: danger, size: 20),
              const SizedBox(width: KubusSpacing.sm),
              // The pill goes under the heading where both do not fit.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: KubusSpacing.sm,
                  runSpacing: KubusSpacing.xs,
                  children: [
                    Text(
                      l10n.settingsDangerZoneSectionTitle,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: danger,
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                    SecurityStatePill(
                      status: SecurityHubStatus.destructive,
                      label: l10n.securityHubConfirmRequired,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: KubusSpacing.sm),
          ...rows.expand(
            (row) => [
              row,
              const SizedBox(height: KubusSpacing.sm),
            ],
          ),
        ],
      ),
    );
  }
}
