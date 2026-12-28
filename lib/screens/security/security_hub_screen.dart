import 'package:flutter/material.dart';

import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/security/security_hub_view.dart';

class SecurityHubScreen extends StatelessWidget implements KubusIslandAware {
  const SecurityHubScreen({
    super.key,
    required this.mode,
    this.initialSection = SecuritySection.account,
    this.onBackupStateChanged,
  });

  final SecurityHubMode mode;
  final SecuritySection initialSection;
  final Future<void> Function()? onBackupStateChanged;

  @override
  Widget build(BuildContext context) {
    return SecurityHubView(
      mode: mode,
      initialSection: initialSection,
      onBackupStateChanged: onBackupStateChanged,
      onRequiredSetupComplete: () {
        Navigator.of(context).pop(true);
      },
    );
  }
}
