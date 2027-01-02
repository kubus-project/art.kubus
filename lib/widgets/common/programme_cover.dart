import 'package:flutter/material.dart';

import '../navigation/kubus_island.dart';

class ProgrammeCoverGeometry {
  const ProgrammeCoverGeometry._();

  /// Room of the upright rail over this page; 0 where the phone island is.
  static double railInsetOf(BuildContext context) =>
      KubusIslandScope.maybeOf(context)?.uprightInset ??
      KubusIslandMetrics.uprightInsetOrZero(MediaQuery.sizeOf(context).width);
}
