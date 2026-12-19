import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/navigation_provider.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/map_performance_debug.dart';
import '../detail/shared_section_widgets.dart';
import '../detail/shared_settings_widgets.dart';
import '../platform_aware_widgets.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

class SettingsDeveloperSection extends StatelessWidget {
  const SettingsDeveloperSection({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final textTheme = Theme.of(context).textTheme;
    final tint = roles.surface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        SharedSectionHeader(
          title: l10n.settingsDeveloperToolsSectionTitle,
          padding: EdgeInsets.zero,
        ),
        const SizedBox(height: 16),
        Container(
          margin: const EdgeInsets.only(bottom: KubusSpacing.sm),
          child: Container(
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(KubusRadius.surface),
              border: Border.all(color: roles.rule, width: KubusSizes.hairline),
            ),
            child: SharedSettingsRowTile(
              title: 'Map performance debug',
              // These diagnostics labels intentionally remain literals in this
              // compile-time debug-only section.
              subtitle: 'Log map timers/subscriptions/fetches (debug-only)',
              icon: Icons.speed,
              trailing: ValueListenableBuilder<bool>(
                valueListenable: MapPerformanceDebug.enabled,
                builder: (context, enabled, _) => Switch(
                  value: enabled,
                  onChanged: MapPerformanceDebug.setEnabled,
                ),
              ),
              onTap: MapPerformanceDebug.toggle,
              tileKey: const Key('settings_map_perf_debug_toggle'),
              showChevron: false,
              showLeadingIcon: false,
              backgroundColor: tint,
              borderColor: Colors.transparent,
              titleStyle: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: roles.foreground,
              ),
              subtitleStyle: textTheme.bodySmall?.copyWith(
                color: roles.foregroundMuted,
                height: 1.35,
              ),
            ),
          ),
        ),
        SharedSettingsDestinationTile(
          title: l10n.settingsDeveloperClearQuickActionsTitle,
          subtitle: l10n.settingsDeveloperClearQuickActionsSubtitle,
          icon: Icons.clear_all,
          onTap: () async {
            final navigationProvider =
                Provider.of<NavigationProvider>(context, listen: false);
            await navigationProvider.clearVisitData();
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showKubusSnackBar(
              SnackBar(
                content: Text(l10n.settingsDeveloperQuickActionsClearedToast),
              ),
            );
          },
        ),
        const PlatformDebugWidget(),
      ],
    );
  }
}
