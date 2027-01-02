import 'package:flutter/material.dart';

/// Product-family structural palette. Spatial and category colours remain in
/// their existing map/data token families and are not derived from this set.
class KubusProductPalette {
  KubusProductPalette._();

  static const Color offsetBlockLight = Color(0xFFC9CEC7);
  static const Color offsetBlockDark = Color(0xFF3A4447);

  /// The top of a work's cube in light, and its shaded side in dark, as drawn.
  static const Color cubeTopLight = Color(0xFFDFE2DC);
  static const Color cubeSideDark = Color(0xFF6D7A7E);

  static const Color groundLight = surfaceLight;
  static const Color groundDark = surfaceDark;
  static const Color surfaceLight = Color(0xFFF4F5F2);
  static const Color surfaceDark = Color(0xFF11181B);
  static const Color surfaceRaisedLight = Color(0xFFFFFFFF);
  static const Color surfaceRaisedDark = Color(0xFF1A2327);
  static const Color surfaceOverlayLight = Color(0xE6F4F5F2);
  static const Color surfaceOverlayDark = Color(0xE611181B);
  static const Color foregroundLight = Color(0xFF11181B);
  static const Color foregroundDark = Color(0xFFEAECE7);
  static const Color foregroundMutedLight = Color(0xFF465357);
  static const Color foregroundMutedDark = Color(0xFFA3AFB3);
  static const Color foregroundSubtleLight = Color(0xFF667276);
  static const Color foregroundSubtleDark = Color(0xFF849196);
  static const Color ruleLight = Color(0xFFB9C2C1);
  static const Color ruleDark = Color(0xFF344147);
  static const Color ruleStrongLight = Color(0xFF899597);
  static const Color ruleStrongDark = Color(0xFF536168);
  static const Color appMemberLight = Color(0xFF92278F);
  static const Color appMemberDark = Color(0xFFC77DD0);
  static const Color mediaPlaceholderLight = Color(0xFF9AA69E);
  static const Color mediaPlaceholderDark = Color(0xFF4F5A55);

  // --- Family design v5, read through `KubusFamilyColors` ---

  /// The second photo tone, for neighbouring pictures and the lit side of a
  /// photo cube.
  static const Color mediaPlaceholderAltLight = Color(0xFFB9C2BB);
  static const Color mediaPlaceholderAltDark = Color(0xFF66726C);

  /// The quiet ground of a card that groups a record (a draft, a linked work).
  static const Color panelLight = Color(0xFFECEEE9);
  static const Color panelDark = Color(0xFF1A2225);

  /// An island icon that is not the current place.
  static const Color islandRestLight = Color(0xFF9AA3A6);
  static const Color islandRestDark = Color(0xFF5C676B);

  /// The other members' colours; `appMember*` above is this product's own.
  static const Color kubusMemberLight = Color(0xFF12897B);
  static const Color kubusMemberDark = Color(0xFF4ECDC4);
  static const Color artMemberLight = Color(0xFFED1C24);
  static const Color artMemberDark = Color(0xFFFF6B6B);
  static const Color nodeMemberLight = Color(0xFF0A579A);
  static const Color nodeMemberDark = Color(0xFF3F83FF);
  static const Color sentinelMemberLight = Color(0xFFB07800);
  static const Color sentinelMemberDark = Color(0xFFFFC233);

  /// Selection, links, focus and unread indicators across the family.
  static const Color activeLight = Color(0xFF1F5FD0);
  static const Color activeDark = Color(0xFF3F83FF);
  static const Color secondaryLight = activeLight;
  static const Color secondaryDark = activeDark;
  static const Color destructiveLight = Color(0xFFB3261E);
  static const Color destructiveDark = Color(0xFFFF6B6B);
  static const Color focusLight = activeLight;
  static const Color focusDark = activeDark;
}

/// Central source of truth for all kubus design tokens.
/// This file defines the palette, spacing, radii, and typography to be used across the app.

class KubusColors {
  // Private constructor to prevent instantiation
  KubusColors._();

  // --- Brand Colors (Primary) ---
  /// Legacy alias for the family active role. Prefer `KubusColorRoles.active`.
  @Deprecated('Use KubusColorRoles.active or KubusProductPalette.activeLight.')
  static const Color primary = KubusProductPalette.activeLight;

  /// Legacy cyan retained for map/data accents until their dedicated token
  /// family is migrated in a map-scoped pass.
  @Deprecated('Use a dedicated map/data color in a map-scoped migration.')
  static const Color primaryVariantLight = Color(0xFF0097A7);
  @Deprecated('Use a dedicated map/data color in a map-scoped migration.')
  static const Color primaryVariantDark = Color(0xFF00ACC1);

  // --- Glass & Overlay ---
// 60% White
// 80% Dark Grey
  static const Color glassBorderLight = Color(0x40FFFFFF);
  static const Color glassBorderDark = Color(0x40000000);

  // --- Secondary / Accents ---

  // --- Extended Accents (Centralized; avoid per-widget Color literals) ---
  static const Color accentOrangeDark = Color(0xFFFF9800);
  static const Color accentOrangeLight = Color(0xFFFB8C00);
  static const Color accentTealDark = Color(0xFF4ECDC4);
  static const Color accentTealLight = Color(0xFF00897B);
  static const Color achievementGoldDark = Color(0xFFFFD700);
  static const Color achievementGoldLight = Color(0xFFFFC107);
  // Exhibitions are violet (owner, 2026-12-11): the former gold sat too close
  // to the street-art amber. Achievements keep achievementGold.
  static const Color exhibitionDark = Color(0xFFB39DDB);
  static const Color exhibitionLight = Color(0xFF673AB7);
  static const Color accentBlue = Color(0xFF2979FF);

  // --- Semantic Colors ---
  static const Color error = Color(0xFFE53935); // Red 600
  static const Color errorDark = Color(0xFFFF6B6B); // Coral Red

  static const Color success = Color(0xFF43A047); // Green 600
  static const Color successDark = Color(0xFF4CAF50); // Green 500

// Green 300

  static const Color warning = Color(0xFFFFA000); // Amber 700
  static const Color warningDark = Color(0xFFFFB300); // Amber 600

  // --- Neutrals (Backgrounds & Surfaces) ---
  static const Color backgroundLight = KubusProductPalette.groundLight;
  static const Color backgroundDark = KubusProductPalette.groundDark;

  static const Color surfaceLight = KubusProductPalette.surfaceLight;
  static const Color surfaceDark = KubusProductPalette.surfaceDark;

  // --- Text Colors ---
  static const Color textPrimaryLight = KubusProductPalette.foregroundLight;
  static const Color textPrimaryDark = KubusProductPalette.foregroundDark;
}

/// The shades of the badge drawings, as the approved drawing sets them. Read
/// through [KubusBadgePalette], which knows which of them belong together.
abstract final class KubusBadgeColors {
  static const Color discoveryLight = Color(0xFF00897B);
  static const Color discoveryDark = Color(0xFF4ECDC4);
  static const Color streetArtLight = Color(0xFFFFA000);
  static const Color streetArtDark = Color(0xFFFFB300);
  static const Color arLight = Color(0xFF1F5FD0);
  static const Color arDark = Color(0xFF3F83FF);
  static const Color communityLight = Color(0xFF92278F);
  static const Color communityDark = Color(0xFFC77DD0);
  static const Color eventsLight = Color(0xFFE53935);
  static const Color eventsDark = Color(0xFFFF6B6B);
  static const Color otherLight = Color(0xFF5F6D71);
  static const Color otherDark = Color(0xFF87949A);
  static const Color offsetLight = Color(0xFFC9CEC7);
  static const Color offsetDark = Color(0xFF3A4447);
  static const Color goldLight = Color(0xFFFFC107);
  static const Color goldDark = Color(0xFFFFD700);
  static const Color inkLight = Color(0xFF11181B);
  static const Color inkTopLight = Color(0xFF465357);
  static const Color inkSideLight = Color(0xFF090C0E);
  static const Color inkDark = Color(0xFF1D272A);
  static const Color inkTopDark = Color(0xFF3A4447);
  static const Color inkSideDark = Color(0xFF11181B);
  static const Color greyLight = Color(0xFF5F6D71);
  static const Color greyTopLight = Color(0xFF87949A);
  static const Color greyDark = Color(0xFF5A6468);
  static const Color greyTopDark = Color(0xFF7F8B8F);
  static const Color greySide = Color(0xFF465357);
  static const Color stoneLight = Color(0xFFD9DDD6);
  static const Color stoneTopLight = Color(0xFFFFFFFF);
  static const Color stoneSideLight = Color(0xFFA9B3B3);
  static const Color stoneDark = Color(0xFFC3CAC6);
  static const Color stoneTopDark = Color(0xFFEAECE7);
  static const Color stoneSideDark = Color(0xFF87949A);
  static const Color lineLight = Color(0xFF39494D);
  static const Color lineDark = Color(0xFFC9CEC7);
  static const Color plasterLight = Color(0xFFECEEE9);
  static const Color plasterTopLight = Color(0xFFFBFCFA);
  static const Color plasterSideLight = Color(0xFFDCDFD9);
  static const Color plasterDark = Color(0xFF2A3539);
  static const Color plasterTopDark = Color(0xFF354246);
  static const Color plasterSideDark = Color(0xFF1F292C);
  static const Color plasterGreyLight = Color(0xFFDCDFD9);
  static const Color plasterGreyTopLight = Color(0xFFECEEE9);
  static const Color plasterGreySideLight = Color(0xFFCDD2CB);
  static const Color plasterGreyDark = Color(0xFF354246);
  static const Color plasterGreyTopDark = Color(0xFF40505A);
  static const Color plasterGreySideDark = Color(0xFF2A3539);
  static const Color plasterLineLight = Color(0xFF8A969A);
  static const Color plasterLineDark = Color(0xFF6F7D82);
}

class KubusSpacing {
  KubusSpacing._();

  /// 2.0 - Tiny offsets
  static const double xxs = 2.0;

  /// 4.0 - Tight grouping
  static const double xs = 4.0;

  /// 8.0 - Standard inner spacing
  static const double sm = 8.0;

  /// 16.0 - Standard padding/margin
  static const double md = 16.0;

  /// 24.0 - Section separation
  static const double lg = 24.0;

  /// 32.0 - Major separation
  static const double xl = 32.0;
}

class KubusRadius {
  KubusRadius._();

  // The family draws in squares: controls, pictures, cards and sheets have
  // square corners (family contract, tokens). The names stay for their callers.
  static const double xs = 0;
  static const double sm = 0;
  static const double md = 0;
  static const double lg = 0;
  static const double xl = 0;
  static const double control = 0;
  static const double surface = 0;
  static const double pill = 0;

  /// Returns a circular border radius for a given value
  static BorderRadius circular(double radius) => BorderRadius.circular(radius);
}

/// Shared layout constants that need to stay consistent across screens.
class KubusLayout {
  KubusLayout._();

  /// Room the floating island takes at the bottom of a phone screen: 21 under
  /// it, its own 56 and 13 of air above it, without the device inset.
  ///
  /// Keeps bottom-anchored UI (FABs, draggable sheets, overlays) clear of the
  /// island. Redrawn screens use `KubusPage` or `KubusIslandMetrics`, which know
  /// the inset too.
  static const double mainBottomNavBarHeight = 90.0;
}

/// Shared component sizing tokens.
///
/// Use these instead of hardcoding magic numbers in widgets.
class KubusSizes {
  KubusSizes._();

  /// Compact icon container used in action sidebars.
  static const double sidebarActionIconBox = 40.0;

  /// Icon size inside [sidebarActionIconBox].
  static const double sidebarActionIcon = 20.0;

  /// Trailing chevron icon size used in list tiles.
  static const double trailingChevron = 16.0;

  /// Small badge label size without changing typography tokens.
  ///
  /// Prefer [KubusTypography.textTheme.labelSmall] where possible; this exists
  /// for compact count badges that must stay readable.
  static const double badgeCountFontSize = 11.0;

  /// Hairline borders used on glass surfaces.
  static const double hairline = 1.0;

  // --- Token identity (wallet asset marks) ---

  /// Token mark used as a corner badge on another icon.
  static const double tokenAvatarXs = 18.0;

  /// Token avatar in dense rows, chips, and transaction meta.
  static const double tokenAvatarSm = 32.0;

  /// Token avatar in asset list rows (default).
  static const double tokenAvatarMd = 40.0;

  /// Token avatar in balance heroes.
  static const double tokenAvatarLg = 48.0;

  /// Glyph size inside a token avatar, as a share of the avatar box.
  static const double tokenGlyphRatio = 0.5;

  // --- Wallet chrome ---

  /// Common max widths for modal/dialog content.
  static const double dialogWidthMd = 420.0;

  /// Standard inline meter used in dialogs and detail sections.
  static const double meterStandard = 8.0;

  /// Height of the preview surface at the top of a spatial detail screen.
  static const double detailPreviewHeight = 320.0;

  // --- Media player chrome (Community video) ---

  /// Hit target of a media control (the 44dp touch guideline).
  static const double mediaControlTarget = 44.0;

  /// Icon inside a media control.
  static const double mediaControlIcon = 22.0;

  /// Large initial play / replay control.
  static const double mediaPlayLarge = 56.0;

  /// Icon inside [mediaPlayLarge].
  static const double mediaPlayLargeIcon = 32.0;

  /// Timeline track thickness at rest and while hovered or scrubbed.
  static const double mediaTimelineTrack = 4.0;
  static const double mediaTimelineTrackActive = 6.0;

  /// Timeline scrub handle diameter.
  static const double mediaTimelineHandle = 12.0;

  /// Vertical hit area of the timeline, so a thin track is easy to grab.
  static const double mediaTimelineHitHeight = 44.0;

  /// Width of the desktop volume track.
  static const double mediaVolumeTrackWidth = 72.0;
}

/// Canonical sizing for screen headers, app bars, and section chrome.
class KubusHeaderMetrics {
  KubusHeaderMetrics._();

  static const double screenTitle = 20.0;
  static const double screenSubtitle = 15.0;
  static const double sectionTitle = 16.0;
  static const double sectionSubtitle = 15.0;
  static const double actionIcon = 20.0;
  static const double actionHitArea = 44.0;
  static const double searchBarHeight = 48.0;
  static const double compactHeaderMinHeight = 48.0;
  static const double sectionSubtitleGap = 2.0;
  static const double appBarVerticalPadding = KubusSpacing.sm;
  static const double appBarHorizontalPadding = KubusSpacing.md;
}

/// Shared metrics for body chrome that sits below the main app bar/header.
class KubusChromeMetrics {
  KubusChromeMetrics._();

  static const double cardPadding = 20.0;
  static const double sheetTitle = 20.0;
  static const double sheetSubtitle = 15.0;
  static const double navLabel = 15.0;
  static const double navMetaLabel = 15.0;
}

class KubusTypography {
  KubusTypography._();

  /// No text in the app is set smaller (contract 4.2). The count on the
  /// island and the map's own credit are the exceptions, and set their own.
  static const double smallest = 15;

  static const String contentFamily = 'Sofia Sans';
  static const String structuralFamily = 'Space Mono';

  static TextStyle content({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      TextStyle(
        fontFamily: contentFamily,
        fontSize: fontSize,
        fontWeight: fontWeight,
        // Flutter maps fontWeight to Sofia's wght axis. Pinning a second
        // variation here would override later copyWith(fontWeight: ...) calls.
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  static TextStyle structural({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
  }) =>
      TextStyle(
        fontFamily: structuralFamily,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
      );

  static TextStyle machine({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
  }) =>
      structural(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      );

  /// Compatibility helper for former Inter call sites; renders Sofia Sans.
  ///
  /// Prefer [KubusTypography.textTheme] (and [KubusTextStyles]) for most UI,
  /// but keep this helper to avoid breaking older screens.
  @Deprecated('Use KubusTypography.content or a KubusTextStyles role.')
  static TextStyle inter({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return content(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextTheme get textTheme {
    // Important: build a color-agnostic text theme so it can inherit the active
    // ThemeData text colors (fixes dark-mode regressions where GoogleFonts
    // defaults to light theme colors).
    // Sofia Sans is set without tracking. Left out, Flutter fills in its own
    // theme's letter spacing, and fields and menus read wider than the page.
    TextStyle untracked(
            {required double fontSize, required FontWeight fontWeight}) =>
        content(fontSize: fontSize, fontWeight: fontWeight, letterSpacing: 0);
    return TextTheme(
      displayLarge: untracked(
        fontWeight: FontWeight.bold,
        fontSize: 32,
      ),
      displayMedium: untracked(
        fontWeight: FontWeight.bold,
        fontSize: 28,
      ),
      displaySmall: untracked(
        fontWeight: FontWeight.bold,
        fontSize: 24,
      ),
      headlineMedium: untracked(
        fontWeight: FontWeight.w700,
        fontSize: 20,
      ),
      headlineSmall: untracked(
        fontWeight: FontWeight.w600,
        fontSize: 18,
      ),
      titleLarge: untracked(
        fontWeight: FontWeight.w600,
        fontSize: 18,
      ),
      titleMedium: untracked(
        fontWeight: FontWeight.w600,
        fontSize: 16,
      ),
      titleSmall: untracked(
        fontWeight: FontWeight.w600,
        fontSize: smallest,
      ),
      bodyLarge: untracked(
        fontWeight: FontWeight.w400,
        fontSize: 16,
      ),
      bodyMedium: untracked(
        fontWeight: FontWeight.w400,
        fontSize: smallest,
      ),
      bodySmall: untracked(
        fontWeight: FontWeight.w400,
        fontSize: smallest,
      ),
      labelLarge: untracked(
        fontWeight: FontWeight.w600,
        fontSize: smallest,
      ),
      labelMedium: untracked(
        fontWeight: FontWeight.w500,
        fontSize: smallest,
      ),
      labelSmall: untracked(
        fontWeight: FontWeight.w500,
        fontSize: smallest,
      ),
    );
  }
}

/// App-specific semantic text styles built on top of [KubusTypography].
///
/// Prefer these for UI elements that need consistent weights/sizing without
/// sprinkling `copyWith(fontWeight: ...)` across the codebase.
class KubusTextStyles {
  KubusTextStyles._();

  /// A title shrinks by up to a tenth between 320 and 180 px of room.
  static TextStyle responsiveTitleStyle(
    TextStyle base, {
    required double availableWidth,
  }) {
    final fontSize = base.fontSize;
    if (fontSize == null || !(availableWidth < 320)) return base;
    final progress = ((availableWidth - 180) / 140).clamp(0.0, 1.0);
    return base.copyWith(fontSize: fontSize * (0.9 + 0.1 * progress));
  }

  static int responsiveTitleLines(
    double availableWidth, {
    required int maxLines,
  }) {
    if (!availableWidth.isFinite || availableWidth >= 220) {
      return maxLines;
    }
    return maxLines < 2 ? 2 : maxLines;
  }

  static TextStyle get actionLabel => KubusTypography.textTheme.labelLarge!;
  static TextStyle get structuralLabel =>
      KubusTypography.structural(fontSize: 15, fontWeight: FontWeight.w400);
  static TextStyle get metadataRegister =>
      KubusTypography.structural(fontSize: 15, fontWeight: FontWeight.w400);
  static TextStyle get machineValue =>
      KubusTypography.machine(fontSize: 15, fontWeight: FontWeight.w400);

  static TextStyle get screenTitle =>
      KubusTypography.textTheme.headlineMedium!.copyWith(
        fontSize: KubusHeaderMetrics.screenTitle,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get screenSubtitle =>
      KubusTypography.textTheme.bodyMedium!.copyWith(
        fontSize: KubusHeaderMetrics.screenSubtitle,
        fontWeight: FontWeight.w500,
        height: 1.45,
      );

  /// A list head on the family's flat surfaces (the phone Feed): Sofia Sans
  /// 17/600, the size of body text at the weight of a control (contract 4.2).
  static TextStyle get flatListHead => KubusTypography.content(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 1.3,
      );

  /// A section head on the family's flat surfaces, over a list whose entries
  /// carry [flatListHead]: the phone h3, Sofia Sans 21/800 (contract 4.2).
  static TextStyle get flatSectionHead => KubusTypography.content(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        height: 1.2,
      );

  static TextStyle get sectionTitle =>
      KubusTypography.textTheme.titleMedium!.copyWith(
        fontSize: KubusHeaderMetrics.sectionTitle,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get sectionSubtitle =>
      KubusTypography.textTheme.bodyMedium!.copyWith(
        fontSize: KubusHeaderMetrics.sectionSubtitle,
        fontWeight: FontWeight.w400,
        height: 1.35,
      );

  static TextStyle get actionTileTitle => KubusTypography.textTheme.labelLarge!;

  static TextStyle get badgeCount => KubusTypography.content(
        fontSize: KubusSizes.badgeCountFontSize,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get compactBadge => KubusTypography.content(
        fontSize: KubusTypography.smallest,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get sheetTitle =>
      KubusTypography.textTheme.headlineMedium!.copyWith(
        fontSize: KubusChromeMetrics.sheetTitle,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get sheetSubtitle =>
      KubusTypography.textTheme.bodyMedium!.copyWith(
        fontSize: KubusChromeMetrics.sheetSubtitle,
        fontWeight: FontWeight.w400,
        height: 1.45,
      );

  static TextStyle get navLabel =>
      KubusTypography.textTheme.bodyMedium!.copyWith(
        fontSize: KubusChromeMetrics.navLabel,
        fontWeight: FontWeight.w500,
      );

  static TextStyle get navMetaLabel =>
      KubusTypography.textTheme.labelMedium!.copyWith(
        fontSize: KubusChromeMetrics.navMetaLabel,
        fontWeight: FontWeight.w500,
      );

  static TextStyle get detailSectionTitle =>
      sectionTitle.copyWith(fontWeight: FontWeight.w700);

  static TextStyle get detailCardTitle => KubusTypography.textTheme.bodyMedium!
      .copyWith(fontSize: 15, fontWeight: FontWeight.w600);

  static TextStyle get detailBody => KubusTypography.textTheme.bodyMedium!
      .copyWith(height: 1.5, fontWeight: FontWeight.w400);

  static TextStyle get detailCaption =>
      screenSubtitle.copyWith(fontWeight: FontWeight.w400);

  static TextStyle get detailLabel => KubusTypography.textTheme.labelMedium!
      .copyWith(fontWeight: FontWeight.w500);

  static TextStyle get detailButton => KubusTypography.textTheme.labelLarge!
      .copyWith(fontWeight: FontWeight.w600);
}

class KubusGradients {
  KubusGradients._();

  // --- Animated Gradient Color Stops ---
  // These are designed for smooth interpolation via AnimatedContainer or TweenSequence

  /// Light mode animated gradient - subtle white with a deep-blue tint
  @Deprecated('Use KubusProductBackground for ordinary PRODUCT pages.')
  static const List<Color> animatedLightColors = [
    Color(0xFFF9FBFF), // Cool white
    Color(0xFFF1F7FF), // Very light blue
    Color(0xFFE3EFFF), // Light blue wash
    Color(0xFFF7FAFF), // Soft white
  ];

  /// Shimmer overlay gradient for glass effects
  static const LinearGradient glassShimmer = LinearGradient(
    colors: [Color(0x00FFFFFF), Color(0x15FFFFFF), Color(0x00FFFFFF)],
    stops: [0.0, 0.5, 1.0],
    begin: Alignment(-1.5, -1.5),
    end: Alignment(1.5, 1.5),
  );
}

/// Constants for glass/blur effects throughout the app
class KubusGlassEffects {
  KubusGlassEffects._();

  /// Blur of every glass surface
  static const double blurSigmaLight = 6.0;

  /// Glass panel opacity in dark mode
  static const double glassOpacityDark = 0.60;

  /// Glass panel opacity in light mode
  static const double glassOpacityLight = 0.72;

  /// Backdrop dimming for modals
  static const double backdropDimming = 0.4;

  /// Blur-disabled glass should stay intentionally opaque to preserve legibility.
  static const double fallbackOpaqueOpacity = 0.85;

  /// Shared border opacity roles for tokenized glass shells.
  static const double glassBorderOpacityStrong = 0.30;
  static const double glassBorderOpacityMedium = 0.22;
  static const double glassBorderOpacitySubtle = 0.18;

  /// Shared shadow roles for glass surfaces.
  static const double shadowOpacityDark = 0.16;
  static const double shadowOpacityLight = 0.10;

  /// Accent blend amount used to preserve intent in blur-disabled mode while
  /// keeping the resulting surface opaque and theme-aligned.
  static const double fallbackTintBlend = 0.14;
}

/// Semantic border roles for the kubus design system.
///
/// The app previously had ~546 ad-hoc `Border.all`/`BorderSide` call sites
/// each choosing its own color/alpha. All container borders collapse onto
/// these roles:
///
/// * [hairline] — default container/divider border (theme outline).
/// * [glass]    — border on glass surfaces (matches [GlassSurface] tokens).
/// * [focus]    — focused input / keyboard-focused interactive element.
/// * [active]   — selected/active state emphasis.
/// * [accentTint] — soft contextual-accent border for chips/cards.
class KubusBorders {
  KubusBorders._();

  /// Width of the square outlines used by the home slice.
  static const double outlineWidth = 2;

  static Border outline(Color color, {double width = outlineWidth}) =>
      Border.all(color: color, width: width);

  /// Width used by [focus] and [active] emphasis borders.
  static const double emphasisWidth = 1.25;

  static BorderSide hairlineSide(BuildContext context) => BorderSide(
        color: Theme.of(context).colorScheme.outline,
        width: KubusSizes.hairline,
      );

  static BorderSide focusSide(BuildContext context, {Color? accent}) =>
      BorderSide(
        color: (accent ?? Theme.of(context).colorScheme.primary).withValues(
          alpha: 0.70,
        ),
        width: emphasisWidth,
      );

  static BorderSide activeSide(BuildContext context, {Color? accent}) =>
      BorderSide(
        color: (accent ?? Theme.of(context).colorScheme.primary).withValues(
          alpha: 0.85,
        ),
        width: emphasisWidth,
      );

  /// Soft accent-tinted border for chips/cards that carry a contextual
  /// accent (e.g. wallet action cards). Replaces the widespread
  /// `Border.all(color: X.withValues(alpha: 0.2..0.35))` pattern.
  static BorderSide accentTintSide(Color accent) => BorderSide(
        color: accent.withValues(alpha: 0.30),
        width: KubusSizes.hairline,
      );

  static Border accentTint(Color accent) =>
      Border.fromBorderSide(accentTintSide(accent));
}

@immutable
class KubusGlassSurfaceProfile {
  const KubusGlassSurfaceProfile({
    required this.tintAlphaDark,
    required this.tintAlphaLight,
  });

  final double tintAlphaDark;
  final double tintAlphaLight;
}

class KubusGlassSurfaceTokens {
  KubusGlassSurfaceTokens._();

  static const panel = KubusGlassSurfaceProfile(
    tintAlphaDark: 0.18,
    tintAlphaLight: 0.14,
  );

  static const card = KubusGlassSurfaceProfile(
    tintAlphaDark: 0.22,
    tintAlphaLight: 0.18,
  );

  static const button = KubusGlassSurfaceProfile(
    tintAlphaDark: 0.20,
    tintAlphaLight: 0.16,
  );
}
