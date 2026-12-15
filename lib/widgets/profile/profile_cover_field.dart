import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/user.dart';
import '../../models/user_profile.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_atmosphere.dart';

enum _Role { artist, institution, personal }

/// The only cover selection policy for owner, visitor and venue layouts.
/// These IDs are display seeds only, never account or authorization keys.
@immutable
class ProfileCover {
  ProfileCover({
    required String? subjectId,
    required bool isArtist,
    required bool isInstitution,
    String? imageUrl,
  })  : subjectId = _firstId([subjectId]),
        _role = isInstitution
            ? _Role.institution
            : isArtist
                ? _Role.artist
                : _Role.personal,
        imageUrl = MediaUrlResolver.resolveDisplayUrl(imageUrl);

  /// Owner badges and covers both honor the active verification state.
  factory ProfileCover.owner(
    UserProfile? profile, {
    required bool isArtist,
    required bool isInstitution,
  }) =>
      ProfileCover(
        subjectId: profile?.accountId ?? profile?.id,
        isArtist: isArtist,
        isInstitution: isInstitution,
        imageUrl: profile?.coverImage,
      );

  factory ProfileCover.visitor(User profile) => ProfileCover(
        subjectId: _firstId([profile.userId, profile.profileId, profile.id]),
        isArtist: profile.isArtist,
        isInstitution: profile.isInstitution,
        imageUrl: profile.coverImageUrl,
      );

  final String? subjectId;
  final String? imageUrl;
  final _Role _role;

  static String? _firstId(List<String?> candidates) {
    for (final candidate in candidates) {
      final id = candidate?.trim();
      if (id != null && id.isNotEmpty) return id;
    }
    return null;
  }

  bool get hasImage => imageUrl?.isNotEmpty == true;
  bool get hasDrawing => _role != _Role.personal;
  bool get hasMedia => hasImage || hasDrawing;

  String? drawingFor(Brightness brightness) {
    if (!hasDrawing) return null;
    final palette = brightness == Brightness.dark ? 'dark' : 'light';
    return 'assets/profile_covers/${_role.name}-${variantFor(subjectId)}-$palette.svg';
  }

  Color accentFor(KubusColorRoles roles) => switch (_role) {
        _Role.institution => roles.institutionBadgeAccent,
        _Role.artist => roles.artistBadgeAccent,
        _Role.personal => roles.active,
      };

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
}

/// Decorative fallback only. Never written to the profile or sent as media.
class ProfileCoverField extends StatelessWidget {
  const ProfileCoverField({super.key, required this.cover});

  final ProfileCover cover;

  /// Glyph opacity: quieter than the generic ghost glyph, because this field
  /// spans a whole hero and the identity plate sits on it.
  static double glyphOpacity(Brightness b) =>
      b == Brightness.dark ? 0.075 : 0.06;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final brightness = Theme.of(context).brightness;
    final asset = cover.drawingFor(brightness);
    if (asset != null) {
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
    final accent = cover.accentFor(roles);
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
            icon: Icons.explore_outlined,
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
