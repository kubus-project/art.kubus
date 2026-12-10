import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';

/// Quiet Kubus geometry for public programme records that have no eligible
/// media. It is intentionally not an illustration or a substitute artwork.
class ProgrammeCoverFallback extends StatelessWidget {
  const ProgrammeCoverFallback({super.key});

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return ColoredBox(
      color: roles.surfaceRaised,
      child: Center(
        child: SizedBox(
          width: 58,
          height: 58,
          child: Stack(
            children: [
              Positioned(
                left: 3,
                top: 3,
                child: _tile(roles.foregroundSubtle.withValues(alpha: .72), 25),
              ),
              Positioned(
                right: 3,
                top: 17,
                child: _tile(roles.rule, 25),
              ),
              Positioned(
                left: 17,
                bottom: 3,
                child: _tile(roles.foregroundSubtle.withValues(alpha: .42), 25),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(Color color, double size) =>
      SizedBox.square(dimension: size, child: ColoredBox(color: color));
}
