import 'package:flutter/material.dart';

import '../../../widgets/navigation/kubus_island.dart';
import '../../web3/dao/governance_hub.dart';

/// The desktop shell's way to governance. The page is the same one as on a
/// phone; it lays itself out for the width it has.
class DesktopGovernanceHubScreen extends StatelessWidget
    implements KubusIslandAware {
  const DesktopGovernanceHubScreen({super.key});

  @override
  Widget build(BuildContext context) => const GovernanceHub();
}
