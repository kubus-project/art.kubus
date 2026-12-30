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
  static const Color successLight = Color(0xFF267344);
  static const Color successDark = Color(0xFF70C58B);
  static const Color warningLight = Color(0xFF805700);
  static const Color warningDark = Color(0xFFFFC45B);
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
  static const Color glassLight = Color(0x99FFFFFF); // 60% White
  static const Color glassDark = Color(0xCC1A1A1A); // 80% Dark Grey
  static const Color glassBorderLight = Color(0x40FFFFFF);
  static const Color glassBorderDark = Color(0x40000000);

  // --- Secondary / Accents ---
  @Deprecated('Use a semantic ColorScheme or KubusColorRoles role.')
  static const Color secondary = Color(0xCC1F5FD0);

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

  /// Success/verified indicator tone for content that always renders on a
  /// dark backdrop (onboarding gradients, wallet flows) regardless of theme.
  static const Color successOnDark = Color(0xFF81C784); // Green 300

  static const Color warning = Color(0xFFFFA000); // Amber 700
  static const Color warningDark = Color(0xFFFFB300); // Amber 600

  // --- Neutrals (Backgrounds & Surfaces) ---
  static const Color backgroundLight = KubusProductPalette.groundLight;
  static const Color backgroundDark = KubusProductPalette.groundDark;

  static const Color surfaceLight = KubusProductPalette.surfaceLight;
  static const Color surfaceDark = KubusProductPalette.surfaceDark;

  /// Slightly elevated dark surface (matches the dark theme's
  /// secondaryContainer); used by always-dark surfaces like AR fallbacks.
  static const Color surfaceDarkElevated =
      KubusProductPalette.surfaceRaisedDark;

  static const Color outlineLight = KubusProductPalette.ruleLight;
  static const Color outlineDark = KubusProductPalette.ruleDark;

  // --- Text Colors ---
  static const Color textPrimaryLight = KubusProductPalette.foregroundLight;
  static const Color textPrimaryDark = KubusProductPalette.foregroundDark;

  static const Color textSecondaryLight =
      KubusProductPalette.foregroundMutedLight;
  static const Color textSecondaryDark =
      KubusProductPalette.foregroundMutedDark;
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

  /// 0.0
  static const double none = 0.0;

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

  /// 48.0 - Hero or large separation
  static const double xxl = 48.0;
}

class KubusRadius {
  KubusRadius._();

  /// 4.0 - Small inner elements
  static const double xs = 4.0;

  /// 8.0 - Buttons, Inputs
  static const double sm = 8.0;

  /// 12.0 - Cards, Dialogs standard
  static const double md = 12.0;

  /// 16.0 - Large Containers, bottom sheets
  static const double lg = 16.0;

  /// 24.0 - Pills, large rounded edges
  static const double xl = 24.0;

  /// PRODUCT control geometry: restrained corners for buttons and inputs.
  static const double control = 4.0;

  /// PRODUCT content surface geometry.
  static const double surface = 8.0;

  /// PRODUCT dialog and sheet geometry.
  static const double sheet = 12.0;

  /// Use only for controls whose shape is semantically pill-like.
  static const double pill = 999.0;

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

  /// Hit area of an icon-only action ([KubusIconActionButton]) in a composer
  /// or toolbar row.
  static const double iconActionSize = 48.0;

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

  /// Minimum height for status/meta chips so short labels never collapse
  /// into a cramped box.
  static const double chipMinHeight = 26.0;

  /// Icon size inside status/meta chips.
  static const double chipIcon = 14.0;

  /// Icon container in wallet action cards and transaction badges.
  static const double walletActionIconBox = 40.0;

  /// Icon size inside [walletActionIconBox].
  static const double walletActionIcon = 20.0;

  /// Minimum height for a compact wallet action card (desktop rails/grids).
  static const double walletActionCardMinHeightCompact = 104.0;

  /// Minimum height for a touch-density wallet action card.
  static const double walletActionCardMinHeight = 144.0;

  /// Max width for a monospace hash/address value before it middle-truncates.
  static const double addressValueMaxWidth = 220.0;

  /// Common max widths for modal/dialog content.
  static const double dialogWidthMd = 420.0;
  static const double dialogWidthLg = 520.0;

  /// Wide variant for dialogs that genuinely carry two columns or a table.
  static const double dialogWidthXl = 720.0;

  /// Coloured state dot shown beside a status label (AR header, list rows).
  static const double statusDot = 8.0;

  /// Thin inline meter used inside dense chrome (AR guidance, list cards).
  static const double meterThin = 6.0;

  /// Standard inline meter used in dialogs and detail sections.
  static const double meterStandard = 8.0;

  /// Square thumbnail used in list rows (Spatial Library, pickers).
  static const double listThumbnail = 76.0;

  /// Compact square thumbnail used in dense pickers and linked-entity rows.
  static const double compactThumbnail = 48.0;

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

  /// Stage width below which the control strip drops the volume track and the
  /// elapsed/duration pair to a single compact line.
  static const double mediaCompactStageWidth = 360.0;
}

/// Canonical Material elevations.
///
/// Exists so surfaces stop carrying bare numbers: an "8" in one file and a
/// "6" in another read as intent when they are only drift.
class KubusElevation {
  KubusElevation._();

  /// Flat against its parent surface.
  static const double flat = 0.0;

  /// Cards and tiles that need separation without lifting off the page.
  static const double resting = 2.0;

  /// Primary actions and floating controls.
  static const double raised = 8.0;
}

/// Canonical sizing for screen headers, app bars, and section chrome.
class KubusHeaderMetrics {
  KubusHeaderMetrics._();

  static const double mobileAppBarTitle = 18.0;
  static const double screenTitle = 20.0;
  static const double screenSubtitle = 14.0;
  static const double sectionTitle = 16.0;
  static const double sectionSubtitle = 13.0;
  static const double actionIcon = 20.0;
  static const double actionHitArea = 44.0;
  static const double headerMinHeight = 56.0;
  static const double compactLogo = 36.0;
  static const double logo = 40.0;
  static const double searchBarHeight = 48.0;
  static const double compactHeaderMinHeight = 48.0;
  static const double subtitleGap = KubusSpacing.xs;
  static const double sectionSubtitleGap = 2.0;
  static const double appBarVerticalPadding = KubusSpacing.sm;
  static const double appBarHorizontalPadding = KubusSpacing.md;
  static const double appBarHorizontalPaddingLg = KubusSpacing.lg;
}

/// Shared metrics for body chrome that sits below the main app bar/header.
class KubusChromeMetrics {
  KubusChromeMetrics._();

  static const double cardPadding = 20.0;
  static const double compactCardPadding = 16.0;
  static const double statValue = 24.0;
  static const double statLabel = 13.0;
  static const double statChange = 12.0;
  static const double heroTitle = 24.0;

  /// Headline figure in a balance/metric hero — one step above [heroTitle]
  /// so a wallet total reads as the page's primary number.
  static const double heroMetricValue = 34.0;
  static const double heroSubtitle = 14.0;
  static const double heroIconBox = 56.0;
  static const double heroIcon = 28.0;
  static const double sheetTitle = 20.0;
  static const double sheetSubtitle = 14.0;
  static const double sheetHandleWidth = 40.0;
  static const double sheetHandleHeight = 4.0;
  static const double navLabel = 14.0;
  static const double navMetaLabel = 12.0;
  static const double navIcon = 24.0;
  static const double navCompactIcon = 20.0;
  static const double navBadgeDot = 8.0;
  static const double navBadgeLabel = 9.0;
  static const double railExpandedLogo = 32.0;
  static const double railCompactLogo = 28.0;
  static const double profileName = 14.0;
  static const double profileHandle = 12.0;
}

class KubusTypography {
  KubusTypography._();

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
    double? letterSpacing,
  }) =>
      TextStyle(
        fontFamily: structuralFamily,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  static TextStyle machine({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      structural(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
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

  /// Display face used by map marker overlays/attribution. It is the bundled Sofia Sans (the established content face),
  /// so no font is fetched from a third party at runtime (Outfit used to be downloaded from fonts.gstatic.com).
  static TextStyle outfit({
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

  /// Compatibility helper for mono call sites; now uses Space Mono.
  @Deprecated('Use KubusTypography.structural or KubusTypography.machine.')
  static TextStyle mono({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return structural(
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
      bodyLarge: untracked(
        fontWeight: FontWeight.w400,
        fontSize: 16,
      ),
      bodyMedium: untracked(
        fontWeight: FontWeight.w400,
        fontSize: 14,
      ),
      bodySmall: untracked(
        fontWeight: FontWeight.w400,
        fontSize: 12,
      ),
      labelLarge: untracked(
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      labelMedium: untracked(
        fontWeight: FontWeight.w500,
        fontSize: 12,
      ),
      labelSmall: untracked(
        fontWeight: FontWeight.w500,
        fontSize: 10,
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

  static TextStyle _scaleForWidth(
    TextStyle base, {
    required double availableWidth,
    required double narrowWidth,
    required double wideWidth,
    required double minScale,
  }) {
    final baseFontSize = base.fontSize;
    if (baseFontSize == null) return base;
    final safeWidth = availableWidth.isFinite ? availableWidth : wideWidth;
    if (safeWidth >= wideWidth) return base;
    final progress =
        ((safeWidth - narrowWidth) / (wideWidth - narrowWidth)).clamp(0.0, 1.0);
    final scale = minScale + (1 - minScale) * progress;
    return base.copyWith(fontSize: baseFontSize * scale);
  }

  static TextStyle responsiveMobileAppBarTitle(
    BuildContext context, {
    double? availableWidth,
  }) {
    final width =
        availableWidth ?? MediaQuery.maybeOf(context)?.size.width ?? 390;
    return _scaleForWidth(
      mobileAppBarTitle,
      availableWidth: width,
      narrowWidth: 240,
      wideWidth: 390,
      minScale: 0.84,
    );
  }

  static TextStyle responsiveScreenTitle(
    BuildContext context, {
    double? availableWidth,
  }) {
    final width =
        availableWidth ?? MediaQuery.maybeOf(context)?.size.width ?? 420;
    return _scaleForWidth(
      screenTitle,
      availableWidth: width,
      narrowWidth: 260,
      wideWidth: 420,
      minScale: 0.86,
    );
  }

  static TextStyle responsiveTitleStyle(
    BuildContext context,
    TextStyle base, {
    double? availableWidth,
    bool compact = false,
  }) {
    final width =
        availableWidth ?? MediaQuery.maybeOf(context)?.size.width ?? 360;
    final fontSize = base.fontSize ?? KubusHeaderMetrics.screenTitle;
    final minScale = fontSize >= KubusChromeMetrics.heroTitle
        ? 0.78
        : compact
            ? 0.9
            : 0.86;
    return _scaleForWidth(
      base,
      availableWidth: width,
      narrowWidth: compact ? 180 : 240,
      wideWidth: compact ? 320 : 420,
      minScale: minScale,
    );
  }

  static TextStyle responsiveHeroTitle(
    BuildContext context, {
    double? availableWidth,
  }) {
    final width =
        availableWidth ?? MediaQuery.maybeOf(context)?.size.width ?? 420;
    return _scaleForWidth(
      heroTitle,
      availableWidth: width,
      narrowWidth: 220,
      wideWidth: 420,
      minScale: 0.78,
    );
  }

  static TextStyle responsiveNavLabel(
    BuildContext context, {
    double? availableWidth,
    bool compact = false,
  }) {
    final width =
        availableWidth ?? MediaQuery.maybeOf(context)?.size.width ?? 180;
    return _scaleForWidth(
      navLabel,
      availableWidth: width,
      narrowWidth: compact ? 110 : 140,
      wideWidth: compact ? 180 : 220,
      minScale: compact ? 0.84 : 0.88,
    );
  }

  static TextStyle responsiveCompactBadge(
    BuildContext context, {
    double? availableWidth,
  }) {
    final width =
        availableWidth ?? MediaQuery.maybeOf(context)?.size.width ?? 180;
    return _scaleForWidth(
      compactBadge,
      availableWidth: width,
      narrowWidth: 110,
      wideWidth: 180,
      minScale: 0.84,
    );
  }

  static int responsiveTitleLines(
    double availableWidth, {
    required int maxLines,
    required bool compact,
  }) {
    final threshold = compact ? 220.0 : 320.0;
    if (!availableWidth.isFinite || availableWidth >= threshold) {
      return maxLines;
    }
    return maxLines < 2 ? 2 : maxLines;
  }

  static TextStyle get mobileAppBarTitle =>
      screenTitle.copyWith(fontSize: KubusHeaderMetrics.mobileAppBarTitle);

  static TextStyle get display => KubusTypography.textTheme.displayLarge!;
  static TextStyle get entityTitle => KubusTypography.textTheme.headlineSmall!;
  static TextStyle get lede => KubusTypography.textTheme.bodyLarge!.copyWith(
        height: 1.5,
        fontWeight: FontWeight.w400,
      );
  static TextStyle get body => KubusTypography.textTheme.bodyMedium!;
  static TextStyle get bodySmall => KubusTypography.textTheme.bodySmall!;
  static TextStyle get caption => KubusTypography.textTheme.labelSmall!;
  static TextStyle get actionLabel => KubusTypography.textTheme.labelLarge!;
  static TextStyle get structuralLabel =>
      KubusTypography.structural(fontSize: 12, fontWeight: FontWeight.w400);
  static TextStyle get metadataRegister =>
      KubusTypography.structural(fontSize: 11, fontWeight: FontWeight.w400);
  static TextStyle get ordinal =>
      KubusTypography.structural(fontSize: 12, fontWeight: FontWeight.w700);
  static TextStyle get machineValue =>
      KubusTypography.machine(fontSize: 12, fontWeight: FontWeight.w400);
  static TextStyle get coordinate =>
      KubusTypography.machine(fontSize: 11, fontWeight: FontWeight.w400);
  static TextStyle get version =>
      KubusTypography.machine(fontSize: 11, fontWeight: FontWeight.w700);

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

  static TextStyle get actionTileSubtitle =>
      KubusTypography.textTheme.labelMedium!;

  static TextStyle get badgeCount => KubusTypography.content(
        fontSize: KubusSizes.badgeCountFontSize,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get compactBadge => KubusTypography.content(
        fontSize: KubusChromeMetrics.navBadgeLabel,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get heroTitle =>
      KubusTypography.textTheme.displaySmall!.copyWith(
        fontSize: KubusChromeMetrics.heroTitle,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get heroSubtitle =>
      KubusTypography.textTheme.bodyMedium!.copyWith(
        fontSize: KubusChromeMetrics.heroSubtitle,
        fontWeight: FontWeight.w500,
        height: 1.45,
      );

  /// Headline figure for balance/metric heroes.
  static TextStyle get heroMetric =>
      KubusTypography.textTheme.displaySmall!.copyWith(
        fontSize: KubusChromeMetrics.heroMetricValue,
        fontWeight: FontWeight.w700,
        height: 1.1,
      );

  static TextStyle get statValue =>
      KubusTypography.textTheme.displaySmall!.copyWith(
        fontSize: KubusChromeMetrics.statValue,
        fontWeight: FontWeight.w700,
      );

  static TextStyle get statLabel =>
      KubusTypography.textTheme.labelMedium!.copyWith(
        fontSize: KubusChromeMetrics.statLabel,
        fontWeight: FontWeight.w500,
      );

  static TextStyle get statChange =>
      KubusTypography.textTheme.labelMedium!.copyWith(
        fontSize: KubusChromeMetrics.statChange,
        fontWeight: FontWeight.w600,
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

  static TextStyle get profileName =>
      KubusTypography.textTheme.labelLarge!.copyWith(
        fontSize: KubusChromeMetrics.profileName,
        fontWeight: FontWeight.w600,
      );

  static TextStyle get profileHandle =>
      KubusTypography.textTheme.labelMedium!.copyWith(
        fontSize: KubusChromeMetrics.profileHandle,
        fontWeight: FontWeight.w500,
      );

  static TextStyle get detailScreenTitle => screenTitle;

  static TextStyle get detailSectionTitle =>
      sectionTitle.copyWith(fontWeight: FontWeight.w700);

  static TextStyle get detailCardTitle => KubusTypography.textTheme.bodyMedium!
      .copyWith(fontSize: 15, fontWeight: FontWeight.w600);

  static TextStyle get detailBody => KubusTypography.textTheme.bodyMedium!
      .copyWith(height: 1.5, fontWeight: FontWeight.w400);

  static TextStyle get detailCaption =>
      screenSubtitle.copyWith(fontSize: 13, fontWeight: FontWeight.w400);

  static TextStyle get detailLabel => KubusTypography.textTheme.labelMedium!
      .copyWith(fontWeight: FontWeight.w500);

  static TextStyle get detailButton => KubusTypography.textTheme.labelLarge!
      .copyWith(fontWeight: FontWeight.w600);
}

class KubusGradients {
  KubusGradients._();

  /// Builds a smooth 3-stop gradient from two endpoint colors.
  ///
  /// This is used by auth/onboarding surfaces where we want a subtle midpoint
  /// highlight without hardcoding a third color.
  @Deprecated('Use flat PRODUCT roles unless the gradient has media meaning.')
  static LinearGradient fromColors(
    Color start,
    Color end, {
    Alignment begin = Alignment.topLeft,
    Alignment finish = Alignment.bottomRight,
    double midStop = 0.7,
    double midT = 0.6,
  }) {
    final mid = Color.lerp(start, end, midT) ?? end;
    return LinearGradient(
      begin: begin,
      end: finish,
      colors: [start, mid, end],
      stops: [0.0, midStop, 1.0],
    );
  }

  @Deprecated('Use KubusColorRoles.active for PRODUCT emphasis.')
  static const LinearGradient primary = LinearGradient(
    colors: [KubusColors.primary, KubusColors.primaryVariantDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient glass(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return LinearGradient(
        colors: [
          KubusColors.surfaceDark.withValues(alpha: 0.7),
          KubusColors.surfaceDark.withValues(alpha: 0.3),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
    } else {
      return LinearGradient(
        colors: [
          KubusColors.surfaceLight.withValues(alpha: 0.8),
          KubusColors.surfaceLight.withValues(alpha: 0.4),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
    }
  }

  @Deprecated('Use KubusColorRoles.ground.')
  static const LinearGradient darkBackground = LinearGradient(
    colors: [
      Color(0xFF05070A), // Near-black
      Color(0xFF0B1D33), // Deep navy blue
    ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  @Deprecated('Use KubusColorRoles.ground for ordinary auth surfaces.')
  static const LinearGradient authDark = LinearGradient(
    colors: [Color(0xFF05070A), Color(0xFF102A43)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  @Deprecated('Use KubusColorRoles.ground.')
  static const LinearGradient lightBackground = LinearGradient(
    colors: [
      Color(0xFFFFFFFF),
      Color(
        0xFFE6F0FF,
      ), // Subtle blue-white wash (prevents flat whitinstancee look)
    ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  @Deprecated('Use KubusProductBackground for ordinary PRODUCT pages.')
  static BoxDecoration scaffoldDecoration(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(gradient: isDark ? darkBackground : lightBackground);
  }

  // --- Animated Gradient Color Stops ---
  // These are designed for smooth interpolation via AnimatedContainer or TweenSequence

  /// Dark mode animated gradient - black to deep navy with subtle motion
  @Deprecated('Use KubusProductBackground for ordinary PRODUCT pages.')
  static const List<Color> animatedDarkColors = [
    Color(0xFF05070A), // Near-black
    Color(0xFF060B12), // Black-blue
    Color(0xFF081B2E), // Deep navy
    Color(0xFF0B2A4A), // Navy highlight
  ];

  /// Light mode animated gradient - subtle white with a deep-blue tint
  @Deprecated('Use KubusProductBackground for ordinary PRODUCT pages.')
  static const List<Color> animatedLightColors = [
    Color(0xFFF9FBFF), // Cool white
    Color(0xFFF1F7FF), // Very light blue
    Color(0xFFE3EFFF), // Light blue wash
    Color(0xFFF7FAFF), // Soft white
  ];

  /// Hero/accent gradient for feature highlights
  @Deprecated('Use semantic surface and active roles; avoid decorative tint.')
  static const LinearGradient heroGradient = LinearGradient(
    colors: [
      KubusColors.primaryVariantDark,
      KubusColors.accentTealDark,
      KubusColors.accentOrangeLight,
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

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

  /// Standard blur intensity for glass panels
  static const double blurSigma = 12.0;

  /// Light blur for subtle depth
  static const double blurSigmaLight = 6.0;

  /// Heavy blur for modal overlays
  static const double blurSigmaHeavy = 20.0;

  /// Glass panel opacity in dark mode
  static const double glassOpacityDark = 0.60;

  /// Glass panel opacity in light mode
  static const double glassOpacityLight = 0.72;

  /// Border opacity for glass panels
  static const double glassBorderOpacity = 0.15;

  /// Backdrop dimming for modals
  static const double backdropDimming = 0.4;

  /// Blur-disabled glass should stay intentionally opaque to preserve legibility.
  static const double fallbackOpaqueOpacity = 0.85;

  /// Shared tint opacity when blur is enabled.
  static const double blurTintOpacityDark = 0.20;
  static const double blurTintOpacityLight = 0.14;

  /// Light-mode tint alpha for [KubusAlertDialog] panels.
  ///
  /// The shared 0.14 tint lets the dimmed page (0.4 scrim) show through the
  /// panel, which composites to about (151,154,151). Teal action labels
  /// (0,118,106) then measure 1.9:1, far below WCAG AA 4.5:1. The tint colour
  /// (surface lerp primary, 6%) has red about 229, so even a fully opaque
  /// panel only reaches about 4.6:1 on the action labels. 0.98 is the
  /// smallest value that clears 4.5:1 with margin. Dark mode keeps its own
  /// alpha and is unaffected.
  static const double dialogTintAlphaLight = 0.98;

  /// How far light-mode dialog actions deepen the primary toward black.
  ///
  /// Even on the near-opaque panel, the glass sheen darkens one corner to
  /// about (215,222,219), where teal labels (0,118,106) measure 4.0:1. Deepening
  /// primary by 20% inside light dialogs keeps the hue and clears WCAG AA
  /// (about 5.7:1). Scoped to dialogs; the app-wide primary is unchanged.
  static const double dialogActionDarkenLight = 0.2;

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

  static Border hairline(BuildContext context) =>
      Border.fromBorderSide(hairlineSide(context));

  static BorderSide glassSide(BuildContext context) => BorderSide(
        color: Theme.of(context).brightness == Brightness.dark
            ? KubusColors.glassBorderDark
            : KubusColors.glassBorderLight,
        width: KubusSizes.hairline,
      );

  static Border glass(BuildContext context) =>
      Border.fromBorderSide(glassSide(context));

  static BorderSide focusSide(BuildContext context, {Color? accent}) =>
      BorderSide(
        color: (accent ?? Theme.of(context).colorScheme.primary).withValues(
          alpha: 0.70,
        ),
        width: emphasisWidth,
      );

  static Border focus(BuildContext context, {Color? accent}) =>
      Border.fromBorderSide(focusSide(context, accent: accent));

  static BorderSide activeSide(BuildContext context, {Color? accent}) =>
      BorderSide(
        color: (accent ?? Theme.of(context).colorScheme.primary).withValues(
          alpha: 0.85,
        ),
        width: emphasisWidth,
      );

  static Border active(BuildContext context, {Color? accent}) =>
      Border.fromBorderSide(activeSide(context, accent: accent));

  /// Soft accent-tinted border for chips/cards that carry a contextual
  /// accent (e.g. wallet action cards). Replaces the widespread
  /// `Border.all(color: X.withValues(alpha: 0.2..0.35))` pattern.
  static BorderSide accentTintSide(Color accent) => BorderSide(
        color: accent.withValues(alpha: 0.30),
        width: KubusSizes.hairline,
      );

  /// Keyline of a [KubusContextIcon] tile: a 38 % accent hairline, or the
  /// solid accent when the tile is selected.
  static BorderSide contextTileSide(Color accent, {bool selected = false}) =>
      BorderSide(
        color: selected ? accent : accent.withValues(alpha: 0.38),
        width: KubusSizes.hairline,
      );

  static Border contextTile(Color accent, {bool selected = false}) =>
      Border.fromBorderSide(contextTileSide(accent, selected: selected));

  /// Width of a selected-item indicator bar (settings sidebar).
  static const double indicatorWidth = 3;

  /// Leading selection bar: the accent when [visible], transparent space
  /// otherwise so selection does not shift the layout.
  static BorderSide indicatorSide(Color accent, {required bool visible}) =>
      BorderSide(
        color: visible ? accent : Colors.transparent,
        width: indicatorWidth,
      );

  static Border accentTint(Color accent) =>
      Border.fromBorderSide(accentTintSide(accent));

  /// Border for surfaces rendered on an always-dark backdrop (onboarding,
  /// wallet flows) regardless of theme brightness. `strong` is for outlined
  /// buttons / emphasized cards; the default suits glass containers.
  static BorderSide onDarkSide({bool strong = false}) => BorderSide(
        color: Colors.white.withValues(
          alpha: strong
              ? KubusGlassEffects.glassBorderOpacityStrong
              : KubusGlassEffects.glassBorderOpacitySubtle,
        ),
        width: KubusSizes.hairline,
      );

  static Border onDark({bool strong = false}) =>
      Border.fromBorderSide(onDarkSide(strong: strong));
}

@immutable
class KubusGlassSurfaceProfile {
  const KubusGlassSurfaceProfile({
    required this.blurSigma,
    required this.tintAlphaDark,
    required this.tintAlphaLight,
    required this.shadowBlurRadius,
    required this.shadowOffset,
  });

  final double blurSigma;
  final double tintAlphaDark;
  final double tintAlphaLight;
  final double shadowBlurRadius;
  final Offset shadowOffset;
}

class KubusGlassSurfaceTokens {
  KubusGlassSurfaceTokens._();

  static const header = KubusGlassSurfaceProfile(
    blurSigma: KubusGlassEffects.blurSigmaLight,
    tintAlphaDark: 0.18,
    tintAlphaLight: 0.14,
    shadowBlurRadius: 14.0,
    shadowOffset: Offset(0, 4),
  );

  static const sidebar = KubusGlassSurfaceProfile(
    blurSigma: KubusGlassEffects.blurSigmaLight,
    tintAlphaDark: 0.16,
    tintAlphaLight: 0.12,
    shadowBlurRadius: 16.0,
    shadowOffset: Offset(0, 4),
  );

  static const panel = KubusGlassSurfaceProfile(
    blurSigma: KubusGlassEffects.blurSigmaLight,
    tintAlphaDark: 0.18,
    tintAlphaLight: 0.14,
    shadowBlurRadius: 18.0,
    shadowOffset: Offset(0, 4),
  );

  static const card = KubusGlassSurfaceProfile(
    blurSigma: KubusGlassEffects.blurSigmaLight,
    tintAlphaDark: 0.22,
    tintAlphaLight: 0.18,
    shadowBlurRadius: 14.0,
    shadowOffset: Offset(0, 3),
  );

  static const button = KubusGlassSurfaceProfile(
    blurSigma: KubusGlassEffects.blurSigmaLight,
    tintAlphaDark: 0.20,
    tintAlphaLight: 0.16,
    shadowBlurRadius: 12.0,
    shadowOffset: Offset(0, 2),
  );
}
