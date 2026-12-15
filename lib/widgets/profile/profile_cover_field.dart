import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../utils/kubus_color_roles.dart';
import '../common/kubus_atmosphere.dart';

/// Local, decorative fallback only. Never written to the profile or sent as
/// media. The institution role wins if both roles are active.
class ProfileCoverField extends StatelessWidget {
  const ProfileCoverField({
    super.key,
    this.subjectId,
    required this.isArtist,
    required this.isInstitution,
  });

  final String? subjectId;
  final bool isArtist;
  final bool isInstitution;

  /// FNV-1a over the exact UTF-8 bytes of the stable public id. Split the
  /// prime into a shift and a small product to stay exact on the web.
  static int variantFor(String? id) {
    if (id == null || id.isEmpty) return 1;
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(id)) {
      hash ^= byte;
      hash = ((hash << 24) + hash * 0x193).toUnsigned(32);
    }
    return hash % 3 + 1;
  }

  static Color accentFor(
    KubusColorRoles roles, {
    required bool isArtist,
    required bool isInstitution,
  }) {
    if (isInstitution) return roles.institutionBadgeAccent;
    if (isArtist) return roles.artistBadgeAccent;
    return roles.active;
  }

  static IconData glyphFor({
    required bool isArtist,
    required bool isInstitution,
  }) {
    if (isInstitution) return Icons.account_balance_outlined;
    if (isArtist) return Icons.palette_outlined;
    return Icons.explore_outlined;
  }

  /// Glyph opacity: quieter than the generic ghost glyph, because this field
  /// spans a whole hero and the identity plate sits on it.
  static double glyphOpacity(Brightness b) =>
      b == Brightness.dark ? 0.075 : 0.06;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final brightness = Theme.of(context).brightness;
    if (isInstitution || isArtist) {
      final role = isInstitution ? 'institution' : 'artist';
      final variant = variantFor(subjectId);
      final palette = brightness == Brightness.dark ? 'dark' : 'light';
      final asset = 'assets/profile_covers/$role-$variant-$palette.svg';
      return ColoredBox(
        key: const ValueKey<String>('profile_cover_field'),
        color: roles.surface,
        child: SvgPicture.asset(
          asset,
          key: ValueKey<String>(asset),
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      );
    }
    final accent =
        accentFor(roles, isArtist: isArtist, isInstitution: isInstitution);
    // A quiet identity field, not a placeholder and not a shader demo: the
    // raised surface, one atmospheric wash of the role colour from the top
    // right, a directional tonal depth toward the avatar corner, and the
    // role symbol oversized and cropped off the bottom-right edge. No texture.
    return DecoratedBox(
      key: const ValueKey<String>('profile_cover_field'),
      decoration: BoxDecoration(color: roles.surfaceRaised),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topRight,
                radius: 1.3,
                colors: [
                  accent.withValues(
                    alpha: KubusAtmosphere.accentFieldAlpha(brightness) * 0.8,
                  ),
                  accent.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(
                    alpha: brightness == Brightness.dark ? 0.14 : 0.04,
                  ),
                ],
              ),
            ),
          ),
          KubusGhostGlyph(
            icon: glyphFor(isArtist: isArtist, isInstitution: isInstitution),
            color: accent,
            alignment: Alignment.bottomRight,
            placement: KubusGhostGlyphPlacement.hero,
            extent: 220,
            opacity: glyphOpacity(brightness),
          ),
        ],
      ),
    );
  }
}
