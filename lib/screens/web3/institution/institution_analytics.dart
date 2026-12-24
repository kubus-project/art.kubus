import 'package:flutter/material.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';

import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_place.dart';
import 'institution_reach_screen.dart';

class InstitutionAnalytics extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const InstitutionAnalytics({super.key, this.embedded = true});

  final bool embedded;

  @override
  KubusPlace? get desktopPlace => KubusPlace.institution;

  @override
  Widget build(BuildContext context) {
    return InstitutionReachScreen(
      embedded: embedded || DesktopPagePresentation.maybeOf(context) != null,
    );
  }
}
