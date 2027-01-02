import 'package:flutter/material.dart';

import '../utils/kubus_color_roles.dart';

/// Flat PRODUCT ground used by app shells and ordinary page backgrounds.
class KubusProductBackground extends StatelessWidget {
  const KubusProductBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: KubusColorRoles.of(context).ground,
      child: child,
    );
  }
}
