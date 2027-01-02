import 'package:flutter/material.dart';

import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/security/security_hub_view.dart';

class SecurityHubScreen extends StatelessWidget implements KubusIslandAware {
  const SecurityHubScreen({
    super.key,
    required this.mode,
    this.onBackupStateChanged,
  });

  final SecurityHubMode mode;
  final Future<void> Function()? onBackupStateChanged;

  @override
  Widget build(BuildContext context) {
    return SecurityHubView(
      mode: mode,
      onBackupStateChanged: onBackupStateChanged,
      onRequiredSetupComplete: () {
        Navigator.of(context).pop(true);
      },
    );
  }
}
