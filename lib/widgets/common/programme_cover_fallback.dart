import 'package:flutter/material.dart';

import '../../utils/app_color_utils.dart';
import '../../utils/kubus_color_roles.dart';

enum ProgrammeCoverKind { event, exhibition }

/// Quiet Kubus geometry for public programme records that have no eligible
/// media. It is intentionally not an illustration or a substitute artwork.
class ProgrammeCoverFallback extends StatelessWidget {
  const ProgrammeCoverFallback({
    super.key,
    required this.kind,
    this.wide = false,
  });

  final ProgrammeCoverKind kind;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final accent =
        kind == ProgrammeCoverKind.event ? roles.active : roles.secondary;
    final mark = kind == ProgrammeCoverKind.event
        ? Icons.event_available_outlined
        : AppColorUtils.exhibitionIcon;
    final size = wide ? 76.0 : 48.0;
    return ColoredBox(
      color: roles.surfaceRaised,
      child: Center(
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: _tile(accent.withValues(alpha: .82), wide ? 30 : 19),
              ),
              Positioned(
                right: 0,
                top: wide ? 18 : 12,
                child: _tile(roles.ruleStrong, wide ? 30 : 19),
              ),
              Positioned(
                left: wide ? 18 : 12,
                bottom: 0,
                child: _tile(accent.withValues(alpha: .42), wide ? 30 : 19),
              ),
              Center(
                child: Icon(
                  mark,
                  size: wide ? 34 : 24,
                  color: roles.foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(Color color, double size) => SizedBox.square(
        dimension: size,
        child: ColoredBox(color: color),
      );
}
