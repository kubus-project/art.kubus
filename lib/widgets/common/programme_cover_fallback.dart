import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../utils/family_picture_variant.dart';
import '../../utils/kubus_color_roles.dart';

enum ProgrammeCoverKind { event, exhibition }

/// Decorative, local drawings only. Never saved as programme media.
class ProgrammeCoverFallback extends StatelessWidget {
  const ProgrammeCoverFallback({
    super.key,
    required this.kind,
    this.recordId,
    this.wide = false,
  });

  final ProgrammeCoverKind kind;
  final String? recordId;
  final bool wide;

  String drawingFor(Size size, Brightness brightness) {
    final theme = brightness == Brightness.dark ? 'dark' : 'light';
    final variant = familyPictureVariant(recordId);
    final cut = size.shortestSide <= 64
        ? 'small'
        : size.aspectRatio > 1.4
            ? '$variant-cover'
            : wide || size.aspectRatio < .9
                ? '$variant-gallery'
                : '$variant-avatar';
    return 'assets/programme_covers/${kind.name}-$cut-$theme.svg';
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return ColoredBox(
      color: KubusColorRoles.of(context).surface,
      child: LayoutBuilder(builder: (context, constraints) {
        final asset = drawingFor(constraints.biggest, brightness);
        return SvgPicture.asset(asset,
            key: ValueKey(asset),
            excludeFromSemantics: true,
            fit: BoxFit.contain);
      }),
    );
  }
}
