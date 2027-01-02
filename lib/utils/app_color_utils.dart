import 'package:flutter/material.dart';

import '../models/art_marker.dart';
import 'kubus_color_roles.dart';
import 'design_tokens.dart';
import 'custom_icons.dart';

/// Semantic color palette for UI elements throughout the app.
/// These provide visual variety while maintaining design consistency.
class AppColorUtils {
  // Semantic accent colors for varied UI elements
  static const Color tealAccent = Color(0xFF4ECDC4);
  static const Color coralAccent = KubusColors.errorDark; // 0xFFFF6B6B
  static const Color greenAccent = KubusColors.successDark; // 0xFF4CAF50
  static const Color amberAccent = KubusColors.warningDark; // 0xFFFFB300
  static const Color purpleAccent = Color(0xFF9575CD);

  static Color shiftLightness(Color color, double delta) {
    final hsl = HSLColor.fromColor(color);
    final next = (hsl.lightness + delta).clamp(0.0, 1.0).toDouble();
    return hsl.withLightness(next).toColor();
  }

  /// Get contrasting text color for a background
  static Color contrastText(Color background) {
    return background.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;
  }

  /// WCAG-optimal foreground for a solid [background] fill.
  ///
  /// Picks pure white or pure black — whichever has the higher contrast
  /// ratio against [background]. Unlike [contrastText] (a 0.5-luminance
  /// heuristic for decorative text), this maximizes measured contrast and is
  /// the canonical resolver for on-accent/on-fill roles (theme `on*` pairs,
  /// accent-filled buttons). Guarantees >= 4.5:1 for every color in
  /// `ThemeProvider.availableAccentColors` (enforced by
  /// `test/utils/theme_scheme_contrast_test.dart`).
  static Color onColor(Color background) {
    final luminance = background.computeLuminance();
    final whiteContrast = 1.05 / (luminance + 0.05);
    final blackContrast = (luminance + 0.05) / 0.05;
    return whiteContrast >= blackContrast ? Colors.white : Colors.black;
  }

  // --------------------------------------------------------------------------
  // Map Marker Subject Colors - centralized color definitions for marker types
  // --------------------------------------------------------------------------

  /// Dedicated color for Exhibition markers (theme-aware when roles are provided).
  static const Color exhibitionColor = KubusColors.exhibitionDark;

  /// Dedicated color for Event markers (fallback)
  static const Color eventColor = KubusColors.accentOrangeDark;

  /// Dedicated color for Street Art markers (fallback)
  static const Color streetArtColor = KubusColors.warningDark;

  /// Dedicated color for Institution markers (fallback)
  static const Color institutionColor = KubusColors.successDark;

  /// Get color for a map marker based on its type and metadata.
  /// This is the single source of truth for marker colors across desktop/mobile.
  static Color markerSubjectColor({
    required String markerType,
    Map<String, dynamic>? metadata,
    required ColorScheme scheme,
    KubusColorRoles? roles,
  }) {
    final resolvedRoles = roles;
    final exhibitionAccent = resolvedRoles?.exhibition ?? exhibitionColor;
    final eventAccent = resolvedRoles?.event ?? eventColor;
    final streetArtAccent = resolvedRoles?.statAmber ?? streetArtColor;
    final institutionAccent = resolvedRoles?.statGreen ?? institutionColor;
    final artworkAccent = resolvedRoles?.statTeal ?? KubusColors.accentTealDark;
    final residencyAccent = resolvedRoles?.statAmber ?? KubusColors.warningDark;
    final dropAccent =
        resolvedRoles?.lockedFeature ?? KubusColors.accentOrangeDark;
    final experienceAccent = scheme.primary;

    switch (ArtMarker.parseMarkerType(markerType, metadata)) {
      case ArtMarkerType.artwork:
        return artworkAccent;
      case ArtMarkerType.streetArt:
        return streetArtAccent;
      case ArtMarkerType.institution:
        return institutionAccent;
      case ArtMarkerType.event:
        return eventAccent;
      case ArtMarkerType.exhibition:
        return exhibitionAccent;
      case ArtMarkerType.residency:
        return residencyAccent;
      case ArtMarkerType.drop:
        return dropAccent;
      case ArtMarkerType.experience:
        return experienceAccent;
      case ArtMarkerType.other:
        return scheme.outline;
    }
  }

  /// Get icon specifically for exhibition markers
  static const IconData exhibitionIcon = CustomIcons.wallArt;

  /// Get icon specifically for street/public art markers
  static const IconData streetArtIcon = CustomIcons.fragrance;
}
