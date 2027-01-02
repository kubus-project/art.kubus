import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/platform_provider.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/design_tokens.dart';
import 'common/kubus_stock_icon.dart';

/// Shows platform capabilities for debugging
class PlatformDebugWidget extends StatelessWidget {
  const PlatformDebugWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<PlatformProvider>(
      builder: (context, platformProvider, child) {
        return ExpansionTile(
          title: Text(
            'Platform Debug Info',
            style: KubusTextStyles.sectionTitle,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(KubusSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Platform: ${platformProvider.currentPlatform}'),
                  Text('Mobile: ${platformProvider.isMobile}'),
                  Text('Desktop: ${platformProvider.isDesktop}'),
                  Text('Web: ${platformProvider.isWeb}'),
                  const SizedBox(height: 16),
                  Text(
                    'Capabilities:',
                    style: KubusTextStyles.sectionTitle,
                  ),
                  ...platformProvider.capabilities.entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(left: KubusSpacing.md),
                      child: Builder(
                        builder: (context) {
                          final roles = KubusColorRoles.of(context);
                          return Row(
                            children: [
                              KubusStockIcon(
                                entry.value ? Icons.check : Icons.close,
                                color: entry.value
                                    ? roles.positiveAction
                                    : roles.negativeAction,
                                size: KubusHeaderMetrics.actionIcon - 4,
                              ),
                              const SizedBox(width: KubusSpacing.sm),
                              Text(entry.key.toString().split('.').last),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
