import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// Tokens of the family design (contract section 4).
///
/// New and redrawn screens read these. The older `KubusSpacing`,
/// `KubusColorRoles` and `KubusTextStyles` names keep their values until the
/// screens that use them are redrawn.

/// Colours of the family design, one set per theme.
@immutable
class KubusFamilyColors {
  const KubusFamilyColors._({
    required this.ground,
    required this.ink,
    required this.secondary,
    required this.active,
    required this.offset,
    required this.panel,
    required this.photo,
    required this.photoAlt,
    required this.islandRest,
    required this.shellRule,
    required this.kubusMember,
    required this.artMember,
    required this.nodeMember,
    required this.appMember,
    required this.sentinelMember,
  });

  /// The screen itself, and text or icons standing on [ink].
  final Color ground;

  /// Text, icons, filled controls and the island's ground.
  final Color ink;

  /// Supporting text and controls at rest.
  final Color secondary;

  /// Links, the on state of a control, the focus ring and the unread square.
  final Color active;

  /// The solid block under floating things and the top of a cube. Nothing else.
  final Color offset;

  /// The quiet ground of a card that groups one record.
  final Color panel;

  /// Stands in for a picture that is loading or missing.
  final Color photo;
  final Color photoAlt;

  /// An island icon that is not the current place; it stands on [ink].
  final Color islandRest;

  /// The two shell rules of the websites. App content has no rules.
  final Color shellRule;

  /// A member colour appears only on that member's squares, never on text,
  /// buttons, badges or grounds.
  final Color kubusMember;
  final Color artMember;
  final Color nodeMember;
  final Color appMember;
  final Color sentinelMember;

  /// The square that closes a title on this product's screens.
  Color get stop => appMember;

  static const KubusFamilyColors light = KubusFamilyColors._(
    ground: KubusProductPalette.surfaceLight,
    ink: KubusProductPalette.foregroundLight,
    secondary: KubusProductPalette.foregroundMutedLight,
    active: KubusProductPalette.activeLight,
    offset: KubusProductPalette.offsetBlockLight,
    panel: KubusProductPalette.panelLight,
    photo: KubusProductPalette.mediaPlaceholderLight,
    photoAlt: KubusProductPalette.mediaPlaceholderAltLight,
    islandRest: KubusProductPalette.islandRestLight,
    shellRule: KubusProductPalette.ruleLight,
    kubusMember: KubusProductPalette.kubusMemberLight,
    artMember: KubusProductPalette.artMemberLight,
    nodeMember: KubusProductPalette.nodeMemberLight,
    appMember: KubusProductPalette.appMemberLight,
    sentinelMember: KubusProductPalette.sentinelMemberLight,
  );

  static const KubusFamilyColors dark = KubusFamilyColors._(
    ground: KubusProductPalette.surfaceDark,
    ink: KubusProductPalette.foregroundDark,
    secondary: KubusProductPalette.foregroundMutedDark,
    active: KubusProductPalette.activeDark,
    offset: KubusProductPalette.offsetBlockDark,
    panel: KubusProductPalette.panelDark,
    photo: KubusProductPalette.mediaPlaceholderDark,
    photoAlt: KubusProductPalette.mediaPlaceholderAltDark,
    islandRest: KubusProductPalette.islandRestDark,
    shellRule: KubusProductPalette.ruleDark,
    kubusMember: KubusProductPalette.kubusMemberDark,
    artMember: KubusProductPalette.artMemberDark,
    nodeMember: KubusProductPalette.nodeMemberDark,
    appMember: KubusProductPalette.appMemberDark,
    sentinelMember: KubusProductPalette.sentinelMemberDark,
  );

  static KubusFamilyColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// The other theme's colours, for a member square standing on [ink]: the
  /// island is dark in the light theme and light in the dark one.
  static KubusFamilyColors onInk(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? light : dark;
}

/// The one spacing scale: 8, 13, 21, 34, 55, 89, 144.
abstract final class KubusSpace {
  static const double s8 = 8;
  static const double s13 = 13;
  static const double s21 = 21;
  static const double s34 = 34;
  static const double s55 = 55;
  static const double s89 = 89;
  static const double s144 = 144;
}

/// The page grid, decided from the width of the whole page.
///
/// Phone to 760: gutter 21, four columns, gap 13. Tablet to 1023: gutter 40,
/// six columns, gap 21. Desktop from 1024: gutter 40, twelve columns, gap 21.
@immutable
class KubusGrid {
  const KubusGrid._(this.width, this.columns, this.gutter, this.gap);

  factory KubusGrid.forWidth(double width) {
    if (width >= desktopFrom) {
      return KubusGrid._(math.min(width, widest), 12, 40, 21);
    }
    if (width >= tabletFrom) return KubusGrid._(width, 6, 40, 21);
    return KubusGrid._(width, 4, 21, 13);
  }

  factory KubusGrid.of(BuildContext context) =>
      KubusGrid.forWidth(MediaQuery.sizeOf(context).width);

  static const double tabletFrom = 761;
  static const double desktopFrom = 1024;

  /// How far a tool's 24 px drawing starts inside its 48 px target. What
  /// stands on an edge does so with its drawing, so the target begins this much
  /// before it (N319).
  static const double toolInset = 12;

  /// The room beside a row of tools at the page's edge, so that the last
  /// drawing ends on the gutter.
  double get toolGutter => gutter - toolInset;

  /// The columns grow no further; on a wider window the page is centred.
  static const double widest = 1440;

  /// What stands left and right of the centred page in a [window].
  static double outside(double window) => math.max(0, (window - widest) / 2);

  final double width;
  final int columns;
  final double gutter;
  final double gap;

  bool get isDesktop => columns == 12;
  bool get isPhone => columns == 4;

  /// Width of one column.
  double get column => (width - 2 * gutter - (columns - 1) * gap) / columns;

  /// Left edge of column [index], counted from 0.
  double x(int index) => gutter + index * (column + gap);

  /// Width of [count] columns with the gaps between them.
  double span(int count) => count * column + (count - 1) * gap;

  /// Where reading text starts: one third across the page from the tablet up,
  /// the gutter on a phone.
  double get readingX =>
      switch (columns) { 12 => x(4), 6 => x(2), _ => gutter };

  /// Where a screen title starts. On desktop the island takes the first column.
  double get titleX => isDesktop ? x(1) : gutter;

  /// The room a title has before it would touch the reading text (desktop) or
  /// the right gutter.
  double get titleWidth => isDesktop ? readingX - titleX : width - 2 * gutter;

  @override
  bool operator ==(Object other) => other is KubusGrid && other.width == width;

  @override
  int get hashCode => width.hashCode;
}

/// Sofia Sans and Space Mono roles with their colour. Titles in squares are
/// `KubusSquareTitle`, never a text style.
@immutable
class KubusFamilyType {
  const KubusFamilyType._(this._colors, this._wide);

  factory KubusFamilyType.of(BuildContext context) => KubusFamilyType._(
        KubusFamilyColors.of(context),
        KubusGrid.of(context).isDesktop,
      );

  final KubusFamilyColors _colors;
  final bool _wide;

  static TextStyle _sofia(
    double size,
    double line,
    FontWeight weight,
    Color color, [
    double tracking = 0,
  ]) =>
      KubusTypography.content(
        fontSize: size,
        height: line / size,
        fontWeight: weight,
        letterSpacing: tracking,
        color: color,
      ).copyWith(leadingDistribution: TextLeadingDistribution.even);

  /// The name of one work, show, place or person at the head of its page.
  TextStyle get objectTitle => _wide
      ? _sofia(63, 66, FontWeight.w800, _colors.ink, -0.5)
      : _sofia(44, 48, FontWeight.w800, _colors.ink, -0.5);

  /// A section heading that is not set in squares.
  TextStyle get heading => _wide
      ? _sofia(34, 38, FontWeight.w800, _colors.ink)
      : _sofia(24, 29, FontWeight.w800, _colors.ink);

  /// A heading one level below [heading].
  TextStyle get subheading => _wide
      ? _sofia(24, 29, FontWeight.w800, _colors.ink)
      : _sofia(21, 25, FontWeight.w800, _colors.ink);

  /// Plain profile section headings share the Events and Collections rhythm.
  TextStyle get section => _sofia(21, 26, FontWeight.w600, _colors.ink);

  TextStyle get lede => _wide
      ? _sofia(21, 30, FontWeight.w400, _colors.ink)
      : _sofia(19, 28, FontWeight.w400, _colors.ink);

  TextStyle get body => _sofia(17, 25, FontWeight.w400, _colors.ink);

  /// The name in a row, under a picture or on a card.
  TextStyle get rowTitle => _sofia(17, 21, FontWeight.w800, _colors.ink);

  /// Captions, places, times and credits. The smallest text there is.
  TextStyle get small => _sofia(15, 21, FontWeight.w400, _colors.secondary);
  TextStyle get smallStrong => _sofia(15, 21, FontWeight.w800, _colors.ink);

  /// The label of a button or a tab.
  TextStyle get control => _sofia(17, 21, FontWeight.w800, _colors.ink);

  /// A text link, always with its own words ("All 11 this week").
  TextStyle get link => _sofia(15, 21, FontWeight.w800, _colors.active);

  TextStyle get numeral => _sofia(34, 38, FontWeight.w800, _colors.ink);
  TextStyle get numeralLarge => _sofia(44, 48, FontWeight.w800, _colors.ink);

  /// Hashes, versions, coordinates and identifiers, in their exact case.
  TextStyle get machine => TextStyle(
        fontFamily: KubusTypography.structuralFamily,
        fontSize: 15,
        height: 21 / 15,
        leadingDistribution: TextLeadingDistribution.even,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        color: _colors.ink,
      );
}
