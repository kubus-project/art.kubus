import 'package:flutter/material.dart';

import '../../../widgets/navigation/kubus_island.dart';
import '../../web3/institution/institution_hub.dart';

export '../../web3/institution/institution_hub.dart'
    show institutionDashboardMetrics;

/// The desktop shell's way to the Institution Hub. The page is the same one as
/// on a phone; it lays itself out for the width it has.
class DesktopInstitutionHubScreen extends StatelessWidget
    implements KubusIslandAware {
  const DesktopInstitutionHubScreen({super.key});

  @override
  Widget build(BuildContext context) => const InstitutionHub();
}
