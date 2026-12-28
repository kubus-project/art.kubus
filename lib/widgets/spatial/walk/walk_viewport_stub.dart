import 'package:flutter/widgets.dart';

import 'walk_viewport.dart';

bool get walkViewportSupported => false;

Widget buildWalkViewport(WalkViewportRequest request) =>
    const SizedBox.shrink();
