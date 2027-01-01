import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../models/profile_identity_data.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/artwork_cover_fallback.dart';
import '../common/programme_cover_fallback.dart';
import '../common/kubus_dropdown.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_whole_words.dart';
import '../identity/kubus_identity_avatar.dart';

import '../../utils/media_url_resolver.dart';
import '../common/kubus_kind_square.dart';
import '../inline_loading.dart';

// One family step per gallery column makes the stagger deliberate stair geometry.
const double _homeGalleryStairStep = KubusSpace.s34;
const double _homeSquareGlyphSize = 24;
const double _homeUnreadDotSize = 8;
// Centers the 8 px dot on the upper-right corner of the 24 px glyph square.
const double _homeUnreadDotOffset =
    (_homeSquareGlyphSize - _homeUnreadDotSize) / 2;
// Flush joins use zero where a composed Home block should meet its neighbor.
const double homeNoSpacing = 0;

class HomeSquare extends StatelessWidget {
  const HomeSquare(this.icon, this.label, this.press,
      {super.key, this.unread = 0});
  final KubusGlyph icon;
  final String label;
  final VoidCallback press;
  final int unread;
  @override
  Widget build(BuildContext context) {
    final full = unread > 0
        ? [label, AppLocalizations.of(context)!.homeBoardUnread(unread)]
            .join(', ')
        : label;
    return KubusPressable(
        label: full,
        tooltip: full,
        onPressed: press,
        child: SizedBox.square(
            dimension: 48,
            child: Stack(alignment: Alignment.center, children: [
              KubusIcon(icon, size: _homeSquareGlyphSize),
              if (unread > 0)
                Positioned(
                    right: _homeUnreadDotOffset,
                    top: _homeUnreadDotOffset,
                    child: ColoredBox(
                        color: KubusFamilyColors.of(context).active,
                        child: const SizedBox.square(
                            dimension: _homeUnreadDotSize))),
            ])));
  }
}

class HomeLink extends StatelessWidget {
  const HomeLink(this.label, this.press,
      {super.key,
      this.ink = false,
      this.icon,
      this.start = false,
      this.reference = false,
      this.destructive = false,
      this.fullWidth = false,
      this.minimumHeight = 44,
      this.semanticLabel});
  final KubusGlyph? icon;

  /// A link whose action removes something.
  final bool destructive;
  final bool fullWidth;
  final double minimumHeight;
  final String label;
  final VoidCallback press;
  final bool ink;

  /// A link at the right end of a heading keeps its words on the right rail.
  /// A link that closes a panel stands on the panel's left edge: with [start]
  /// its words begin where the 44 px target begins.
  final bool start;

  /// A link that names somebody or a source instead of doing something: it is
  /// set in the page's text, not in bold.
  final bool reference;

  /// The spoken name, where [label] alone does not say what it acts on.
  final String? semanticLabel;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final removes =
        destructive ? KubusColorRoles.of(context).destructive : null;
    Widget child = ConstrainedBox(
        // With an icon the target is 44 px wide with the icon and its gap, so
        // a short word is not pushed away from its icon.
        constraints: BoxConstraints(
            minHeight: minimumHeight,
            minWidth: icon == null ? 44 : 44 - 20 - KubusSpace.s8),
        child: Align(
            widthFactor: 1,
            heightFactor: 1,
            alignment: ink
                ? Alignment.center
                : start
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
            // The brand word keeps its own letters inside a link too.
            child: _linkWords(
                label,
                ink
                    ? type.control.copyWith(color: colors.ground)
                    : (reference
                            ? type.body.copyWith(
                                color: colors.active,
                                fontWeight: FontWeight.w400)
                            : type.link)
                        .copyWith(
                            color: removes,
                            decoration: TextDecoration.underline,
                            decorationColor: removes ?? colors.active))));
    if (icon != null) {
      child = Row(mainAxisSize: MainAxisSize.min, children: [
        KubusIcon(icon!, size: 20, color: colors.active),
        const SizedBox(width: KubusSpace.s8),
        Flexible(child: child)
      ]);
    }
    if (ink) {
      child = ColoredBox(
          color: colors.ink,
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
              child: child));
    }
    if (fullWidth) child = SizedBox(width: double.infinity, child: child);
    return KubusPressable(
        label: semanticLabel ?? label, onPressed: press, child: child);
  }
}

Widget _linkWords(String label, TextStyle style) => label.contains('kubus')
    ? KubusFamilyBrandText(label, style: style)
    : Text(label, style: style);

class HomeMessage extends StatelessWidget {
  const HomeMessage(this.text,
      {super.key, this.retry, this.action, this.retryInk});
  final String text;
  final VoidCallback? retry;
  final HomeLink? action;
  final bool? retryInk;
  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: KubusSpace.s13,
          children: [
            if (text == AppLocalizations.of(context)!.commonLoading)
              // On a line of the text that takes its place.
              Stack(alignment: AlignmentDirectional.centerStart, children: [
                ExcludeSemantics(
                    child: Text('', style: KubusFamilyType.of(context).body)),
                InlineLoading.square(semanticLabel: text),
              ])
            else
              KubusFamilyBrandText(text,
                  style: KubusFamilyType.of(context).body),
            if (action != null) action!,
            if (retry != null)
              HomeLink(AppLocalizations.of(context)!.commonRetry, retry!,
                  ink: retryInk ?? HomeRetryStyle.retryInkOf(context),
                  start: true),
          ]);
}

/// A desktop home lead owns the page's ink action. Failed reads elsewhere
/// keep their Retry controls as text links while phone Home stays unchanged.
class HomeRetryStyle extends InheritedWidget {
  const HomeRetryStyle({
    super.key,
    required this.retryInk,
    required super.child,
  });

  final bool retryInk;

  static bool retryInkOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeRetryStyle>()?.retryInk ??
      true;

  @override
  bool updateShouldNotify(HomeRetryStyle oldWidget) =>
      retryInk != oldWidget.retryInk;
}

/// Keep the 44 px action box within the heading and the air above it.
class HomeHeading extends StatelessWidget {
  const HomeHeading(this.title, {super.key, this.action, this.press})
      : panel = false,
        keepsLine = false,
        trailing = null;
  const HomeHeading.panel(this.title,
      {super.key, this.trailing, this.press, this.keepsLine = false})
      : panel = true,
        action = null;

  /// The head beside this one has a control: without one of its own this head
  /// is as tall as that one, so that both words stand on one line.
  final bool keepsLine;
  final String title;
  final String? action;
  final VoidCallback? press;
  final bool panel;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final link = press == null
        ? null
        : HomeLink(
            action ?? AppLocalizations.of(context)!.mapFilterAll, press!);
    final linkWidth = link == null ? 0.0 : _homeLinkWidth(context, link.label);

    Widget fittedHeading(double width) {
      final base = type.subheading;
      final fontSize = base.fontSize ?? 21;
      final widest = kubusWidestWord(context, title, base);
      final factor = widest > width && widest > 0
          ? ((width - 1) / widest).clamp(0.0, 1.0)
          : 1.0;
      final fittedSize = math.max(15, fontSize * factor).toDouble();
      return Semantics(
        header: true,
        child: KubusFamilyBrandText(
          title,
          style: fittedSize < fontSize
              ? base.copyWith(fontSize: fittedSize)
              : base,
        ),
      );
    }

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final trailingWidth = trailing == null
          ? 0.0
          : _homeTrailingWidth(context, trailing!, width);
      final controlCount = (link == null ? 0 : 1) + (trailing == null ? 0 : 1);
      final controlsWidth =
          linkWidth + trailingWidth + (controlCount > 1 ? KubusSpace.s13 : 0);
      final titleRoom =
          (width - controlsWidth - (controlCount > 0 ? KubusSpace.s13 : 0))
              .clamp(0.0, width);
      Widget controls() {
        final parts = <Widget>[
          if (trailing != null) SizedBox(width: trailingWidth, child: trailing),
          if (link != null) link,
        ];
        if (parts.isEmpty) return const SizedBox.shrink();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < parts.length; index++) ...[
              if (index > 0) const SizedBox(width: KubusSpace.s13),
              parts[index],
            ],
          ],
        );
      }

      final minimumStyle = type.subheading.copyWith(fontSize: 15);
      final wordBreaksBesideControl = controlCount > 0 &&
          kubusWidestWord(context, title, minimumStyle) > titleRoom;
      if (wordBreaksBesideControl) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            fittedHeading(width),
            const SizedBox(height: KubusSpace.s8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: controls(),
            ),
          ],
        );
      }
      return Row(
        crossAxisAlignment:
            panel ? CrossAxisAlignment.baseline : CrossAxisAlignment.center,
        textBaseline: panel ? TextBaseline.alphabetic : null,
        children: [
          Expanded(child: fittedHeading(titleRoom)),
          if (controlCount > 0) ...[
            const SizedBox(width: KubusSpace.s13),
            controls(),
          ] else if (keepsLine)
            ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text('\u200B', style: type.link),
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// The head of a panel without a link. It is as tall as a head with one, so
/// that two panels side by side begin on one line and their contents too.
class HomePanelHead extends StatelessWidget {
  const HomePanelHead(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: KubusSpace.s8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            heightFactor: 1,
            child: HomeHeading(title),
          ),
        ),
      );
}

double _homeLinkWidth(BuildContext context, String label) {
  final painter = TextPainter(
    text: TextSpan(text: label, style: KubusFamilyType.of(context).link),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = math.max(44.0, painter.width).ceilToDouble();
  painter.dispose();
  return width;
}

double _homeTrailingWidth(
  BuildContext context,
  Widget trailing,
  double sectionWidth,
) {
  if (trailing is SizedBox) {
    final explicitWidth = trailing.width;
    if (explicitWidth != null) {
      return math.min(sectionWidth, explicitWidth).toDouble();
    }
    final child = trailing.child;
    if (child != null) return _homeTrailingWidth(context, child, sectionWidth);
  }
  if (trailing is Text) {
    return _homeTextWidth(context, trailing.data ?? '',
        DefaultTextStyle.of(context).style.merge(trailing.style), sectionWidth);
  }
  if (trailing is KubusDropdown) {
    String? selectedLabel;
    final items = trailing.items;
    final selectedBuilder = trailing.selectedItemBuilder;
    if (selectedBuilder != null) {
      final value = trailing.value;
      final index = items.indexWhere((item) => item.value == value);
      final selectedItems = selectedBuilder(context);
      if (index >= 0 && index < selectedItems.length) {
        final selected = selectedItems[index];
        if (selected is HomeChoiceLabel) selectedLabel = selected.label;
      }
    }
    if (selectedLabel == null) {
      final value = trailing.value;
      for (final item in items) {
        if (item.value == value && item.child is Text) {
          selectedLabel = (item.child as Text).data;
          break;
        }
      }
    }
    if (selectedLabel != null) {
      final textWidth = _homeTextWidth(
        context,
        selectedLabel,
        KubusFamilyType.of(context).link,
        sectionWidth,
      );
      return math
          .min(
            sectionWidth,
            math.max(44.0, textWidth + KubusSpace.s8 + 16),
          )
          .toDouble();
    }
  }
  return sectionWidth;
}

double _homeTextWidth(
  BuildContext context,
  String label,
  TextStyle style,
  double sectionWidth,
) {
  final painter = TextPainter(
    text: TextSpan(text: label, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout(maxWidth: sectionWidth);
  final width =
      math.min(sectionWidth, painter.maxIntrinsicWidth).ceilToDouble();
  painter.dispose();
  return width;
}

class HomePhoto extends StatelessWidget {
  const HomePhoto(this.url,
      {super.key,
      this.programme,
      this.recordId,
      this.artwork = false,
      this.glyph,
      this.drawing});
  final String? url;

  /// What a record with a drawing of its own shows without a picture.
  final Widget? drawing;

  /// What stands on the empty square of a thing that has no picture and no
  /// drawing of its own, such as a group.
  final KubusGlyph? glyph;

  /// A work: without a picture it shows the drawing of its own page.
  final bool artwork;
  final ProgrammeCoverKind? programme;
  final String? recordId;
  @override
  Widget build(BuildContext context) {
    final src = MediaUrlResolver.resolveDisplayUrl(url);
    final blank = drawing ??
        (programme != null
            ? ProgrammeCoverFallback(kind: programme!, recordId: recordId)
            : artwork
                ? LayoutBuilder(
                    builder: (_, box) => ArtworkCoverFallback(
                        recordId: recordId,
                        small: box.biggest.shortestSide <= 72))
                : ColoredBox(
                    color: KubusFamilyColors.of(context).offset,
                    child: glyph == null
                        ? null
                        : Center(child: KubusIcon(glyph!, size: 24)),
                  ));
    if (src == null || src.isEmpty) return blank;
    return LayoutBuilder(builder: (context, box) {
      // Only a width: both sides together would squash the photograph. Half as
      // wide again as the box is high keeps a 3:2 landscape sharp when cropped.
      final ratio = MediaQuery.devicePixelRatioOf(context);
      final drawn = math.max(box.hasBoundedWidth ? box.maxWidth : 0.0,
          box.hasBoundedHeight ? box.maxHeight * 1.5 : 0.0);
      final cacheWidth = (drawn * ratio).ceil();
      return Image.network(
        src,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth > 0 ? cacheWidth : null,
        excludeFromSemantics: true,
        frameBuilder: (_, child, frame, __) => frame == null ? blank : child,
        errorBuilder: (_, __, ___) => blank,
      );
    });
  }

  /// Nothing to show at all: no address and no drawing of its own.
  bool get isBlank =>
      url == null && programme == null && !artwork && drawing == null;
}

/// Home portrait for an account or institution without treating a missing
/// avatar URL as an empty media square or fetching by an unrelated wallet.
class HomeIdentityPortrait extends StatelessWidget {
  const HomeIdentityPortrait({
    super.key,
    required this.subjectId,
    this.wallet = '',
    required this.displayName,
    this.avatarUrl,
    this.isArtist = false,
    this.isInstitution = false,
    this.isVerified = false,
    this.radius = 27.5,
  });

  final String? subjectId;
  final String wallet;
  final String displayName;
  final String? avatarUrl;
  final bool isArtist;
  final bool isInstitution;
  final bool isVerified;
  final double radius;

  factory HomeIdentityPortrait.fromIdentity(
    ProfileIdentityData identity, {
    Key? key,
    double radius = 27.5,
  }) =>
      HomeIdentityPortrait(
        key: key,
        subjectId: identity.navigationIdentifier,
        wallet: identity.walletSeed,
        displayName: identity.label,
        avatarUrl: identity.avatarUrl,
        isArtist: identity.isArtist,
        isInstitution: identity.isInstitution,
        isVerified: identity.isVerified,
        radius: radius,
      );

  HomeIdentityPortrait withRadius(double value) => HomeIdentityPortrait(
        subjectId: subjectId,
        wallet: wallet,
        displayName: displayName,
        avatarUrl: avatarUrl,
        isArtist: isArtist,
        isInstitution: isInstitution,
        isVerified: isVerified,
        radius: value,
      );

  @override
  Widget build(BuildContext context) => KubusIdentityAvatar(
        subjectId: subjectId,
        wallet: wallet,
        displayName: displayName,
        avatarUrl: avatarUrl,
        isArtist: isArtist,
        isInstitution: isInstitution,
        isVerified: isVerified,
        radius: radius,
        fetchMissingAvatar: false,
        resolveCachedRoles: false,
        enableProfileNavigation: false,
        showStatusIndicator: false,
      );
}

class HomeEntry {
  const HomeEntry(this.title, this.press,
      {this.id,
      this.detail,
      this.photo,
      this.glyph,
      this.trailing,
      this.coverImageUrl,
      this.inert = false});

  /// Shown but leading nowhere: there is no record to open.
  final bool inert;
  final String? id;
  final String title;
  final String? detail;
  final Widget? photo;
  final KubusGlyph? glyph;
  final VoidCallback press;
  final String? trailing;
  final String? coverImageUrl;
  String get label => [
        title,
        if (detail != null) detail,
        if (trailing != null) trailing
      ].join(', ');
}

/// An entry that only says something is read out as words. It is no button,
/// not even one that is switched off.
Widget _homeEntryTarget(
  HomeEntry entry, {
  required Key key,
  required Widget child,
  double focusGap = KubusPressable.defaultFocusGap,
}) =>
    entry.inert
        ? Semantics(
            key: key,
            container: true,
            label: entry.label,
            excludeSemantics: true,
            child: child,
          )
        : KubusPressable(
            key: key,
            label: entry.label,
            onPressed: entry.press,
            focusGap: focusGap,
            child: child,
          );

class HomeRow extends StatelessWidget {
  const HomeRow(
    this.entry, {
    super.key,
    this.arrow = false,
    this.height = 56,
    this.inset = false,
    this.leastAir = 0,
    this.trailingControl,
  }) : programme = null;

  /// The entry keeps its complete spoken date. The visual date sits beside
  /// the title, leaving the full column below it for the venue and time.
  const HomeRow.programme(
    this.entry, {
    super.key,
    required this.programme,
    this.arrow = false,
    this.height = 76,
    this.trailingControl,
  })  : inset = false,
        leastAir = 0;

  /// [line] is the whole date on one line, for large letters.
  final ({
    String caption,
    String day,
    String? year,
    String line,
    String detail
  })? programme;
  final HomeEntry entry;
  final bool arrow;
  final double height;
  final Widget? trailingControl;

  /// Keeps the room of a leading drawing when there is none. Without it the
  /// words start on the line of the heading above.
  final bool inset;

  /// The air over and under a title on two lines that never gives way, for a
  /// row that stands against a border.
  final double leastAir;

  Widget _row({
    required Widget child,
    double focusGap = KubusPressable.defaultFocusGap,
  }) =>
      _homeEntryTarget(
        entry,
        key: ValueKey<String>('entry:${entry.id ?? entry.title}'),
        focusGap: focusGap,
        child: child,
      );

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, rowBox) {
        final type = KubusFamilyType.of(context);
        final compact = kubusLargeText(context);
        final schedule = programme;
        if (schedule != null) {
          final hasDate = schedule.day.isNotEmpty;
          return _row(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        if (!compact && hasDate) ...[
                          SizedBox(
                            width: MediaQuery.textScalerOf(context)
                                .scale(KubusSpace.s55),
                            child: Column(children: [
                              Text(schedule.caption, style: type.smallStrong),
                              Text(schedule.day, style: type.numeral),
                              if (schedule.year case final year?)
                                Text(year, style: type.small),
                            ]),
                          ),
                          const SizedBox(width: KubusSpace.s13),
                        ],
                        Expanded(
                            child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (compact && hasDate)
                              Text(schedule.line, style: type.smallStrong),
                            KubusFamilyBrandText(entry.title,
                                style: type.rowTitle),
                            if (schedule.detail.isNotEmpty)
                              Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: EdgeInsets.only(
                                          top: KubusKindSquare.topBeside(
                                              context, type.small)),
                                      child: ColoredBox(
                                        color: KubusColorRoles.of(context)
                                            .statCoral,
                                        child: const SizedBox.square(
                                            dimension: KubusSpace.s13),
                                      ),
                                    ),
                                    const SizedBox(width: KubusSpace.s8),
                                    Expanded(
                                        child: KubusFamilyBrandText(
                                      schedule.detail,
                                      style: type.small,
                                    )),
                                  ]),
                          ],
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(width: KubusSpace.s13),
                  if (entry.photo != null)
                    SizedBox.square(
                        dimension: KubusSpace.s55, child: entry.photo)
                  else if (arrow)
                    const KubusIcon(KubusGlyph.chevron,
                        size: 16, quarterTurns: 3),
                  if (trailingControl != null) ...[
                    const SizedBox(width: KubusSpace.s13),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: rowBox.maxWidth * .4,
                        minHeight: 44,
                      ),
                      child: trailingControl!,
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        final titleStyle = type.body.copyWith(height: 21 / 17);
        // A title on two lines keeps the row's height, so that lists beside
        // each other stay in step: the air over and under it gives way first.
        final air = compact
            ? KubusSpace.s8
            : ((height - 2 * KubusSpace.s21) / 2)
                .clamp(leastAir, KubusSpace.s8);
        final label = KubusFamilyBrandText(entry.title, style: titleStyle);
        // Beside the title the note ends on the row's right edge, also wrapped.
        final note = KubusFamilyBrandText(entry.detail ?? '',
            style: type.small,
            textAlign: compact ? TextAlign.start : TextAlign.end);
        final flush = !inset && entry.photo == null && entry.glyph == null;
        // A short title leaves the note its room, so the note breaks only when
        // the two do not fit beside each other.
        final besideTitle = rowBox.maxWidth -
            (flush ? 0 : KubusSpace.s13) -
            (entry.photo != null
                ? 55
                : entry.glyph != null
                    ? 24
                    : 0) -
            _homeTextWidth(context, entry.title, titleStyle, rowBox.maxWidth) -
            KubusSpace.s21 -
            (arrow ? KubusSpace.s13 + 16 : 0) -
            (trailingControl != null
                ? KubusSpace.s13 + rowBox.maxWidth * .4
                : 0);
        return _row(
            // The frame reaches out past words that stand on the edge.
            focusGap: flush ? KubusSpace.s13 : KubusPressable.defaultFocusGap,
            child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height),
                child: Row(children: [
                  if (entry.photo != null)
                    SizedBox.square(dimension: 55, child: entry.photo)
                  else if (entry.glyph != null)
                    KubusIcon(entry.glyph!, size: 24),
                  if (!flush) const SizedBox(width: KubusSpace.s13),
                  Expanded(
                      child: Padding(
                          padding: EdgeInsets.symmetric(vertical: air),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                label,
                                if (compact && entry.detail != null) note
                              ]))),
                  if (!compact && entry.detail != null) ...[
                    const SizedBox(width: KubusSpace.s13),
                    ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth:
                                math.max(rowBox.maxWidth * .38, besideTitle)),
                        child: note)
                  ],
                  if (arrow) ...[
                    const SizedBox(width: KubusSpace.s13),
                    const KubusIcon(KubusGlyph.chevron,
                        size: 16, quarterTurns: 3)
                  ],
                  if (trailingControl != null) ...[
                    const SizedBox(width: KubusSpace.s13),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: rowBox.maxWidth * .4,
                        minHeight: 44,
                      ),
                      child: trailingControl!,
                    ),
                  ],
                ])));
      });
}

class HomeGrid extends StatelessWidget {
  const HomeGrid(this.children,
      {super.key,
      this.count = 3,
      this.gap = KubusSpace.s13,
      this.minimum = 86,
      this.rowGap = KubusSpace.s21});
  final List<Widget> children;
  final int count;
  final double gap, minimum, rowGap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final fit = ((box.maxWidth + gap) /
                (MediaQuery.textScalerOf(context).scale(minimum) + gap))
            .floor()
            .clamp(1, count);
        // Four that do not fit one row stand two and two, never three and one.
        final n = count == 4 && children.length == 4 && fit == 3 ? 2 : fit;
        final width = (box.maxWidth - (n - 1) * gap) / n;
        return Wrap(spacing: gap, runSpacing: rowGap, children: [
          for (final child in children) SizedBox(width: width, child: child)
        ]);
      });
}

class HomeGallery extends StatefulWidget {
  const HomeGallery(this.title, this.items,
      {super.key, this.more, this.compact = false});
  final String title;
  final List<HomeEntry> items;
  final VoidCallback? more;
  final bool compact;
  @override
  State<HomeGallery> createState() => _HomeGalleryState();
}

class _HomeGalleryState extends State<HomeGallery> {
  bool all = false;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final wide = KubusGrid.of(context).isDesktop;
    final galleryGap = wide ? KubusSpace.s21 : KubusSpace.s13;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // With or without "All" the heading has the link's height, so lists
      // beside each other start on one line.
      ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.compact ? 44 : 0),
          child: Row(children: [
            Expanded(
                child: HomeHeading(widget.title,
                    press: widget.items.length > 3
                        ? () => setState(() => all = !all)
                        : widget.more,
                    action:
                        all ? AppLocalizations.of(context)!.commonClose : null))
          ])),
      const SizedBox(height: KubusSpace.s8),
      if (widget.compact)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, item)
              in widget.items.take(all ? widget.items.length : 3).indexed) ...[
            if (i > 0) SizedBox(height: galleryGap),
            HomeRow(
              HomeEntry(item.title, item.press,
                  id: item.id,
                  detail: item.detail,
                  photo: item.photo is HomeIdentityPortrait
                      ? HomeIdentityGalleryPhoto(
                          portrait: (item.photo! as HomeIdentityPortrait)
                              .withRadius(20),
                          coverImageUrl: item.coverImageUrl,
                          portraitRadius: 20,
                        )
                      : item.photo is HomePhoto &&
                              (item.photo! as HomePhoto).isBlank
                          ? null
                          : item.photo,
                  glyph: item.glyph),
              height: 55,
            ),
          ]
        ])
      else
        HomeGrid(gap: galleryGap, rowGap: galleryGap, [
          for (final item in widget.items.take(all ? widget.items.length : 3))
            KubusPressable(
                key: ValueKey<String>('gallery:${item.id ?? item.title}'),
                label: item.label,
                onPressed: item.press,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AspectRatio(
                          aspectRatio: 1,
                          child: item.photo is HomeIdentityPortrait
                              ? HomeIdentityGalleryPhoto(
                                  portrait:
                                      (item.photo! as HomeIdentityPortrait)
                                          .withRadius(38),
                                  coverImageUrl: item.coverImageUrl,
                                )
                              : item.photo ?? const HomePhoto(null)),
                      const SizedBox(height: KubusSpace.s8),
                      // Every title of the row keeps its size: a long word
                      // in a narrow column is parted with a hyphen.
                      LayoutBuilder(
                          builder: (context, box) => KubusFamilyBrandText(
                              kubusHyphenated(context, item.title,
                                  type.smallStrong, box.maxWidth),
                              semanticsLabel: item.title,
                              style: type.smallStrong)),
                      if (item.detail case final detail?)
                        // A handle is one word: it is cut, never broken.
                        KubusFamilyBrandText(detail,
                            style: type.small,
                            maxLines: detail.startsWith('@') ? 1 : null,
                            overflow: detail.startsWith('@')
                                ? TextOverflow.ellipsis
                                : null)
                    ]))
        ]),
    ]);
  }
}

/// Keeps an authored cover visible while giving the actual person or venue a
/// legible, centered portrait with its role mark attached to that portrait.
class HomeIdentityGalleryPhoto extends StatelessWidget {
  const HomeIdentityGalleryPhoto({
    super.key,
    required this.portrait,
    this.coverImageUrl,
    this.portraitRadius,
  });
  final HomeIdentityPortrait portrait;
  final String? coverImageUrl;
  final double? portraitRadius;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        if (MediaUrlResolver.resolveDisplayUrl(coverImageUrl) == null) {
          return Center(
              child: portrait.withRadius(box.biggest.shortestSide / 2));
        }
        final radius =
            portraitRadius ?? (box.maxWidth * .30).clamp(34.0, 40.0).toDouble();
        return Stack(fit: StackFit.expand, children: [
          HomePhoto(coverImageUrl),
          Center(child: portrait.withRadius(radius)),
        ]);
      });
}

class HomeNumber {
  const HomeNumber(this.value, this.label, {this.press});
  final String value, label;
  final VoidCallback? press;
}

class HomeNumbers extends StatelessWidget {
  const HomeNumbers(this.items, {super.key, this.platform = false});
  final List<HomeNumber> items;
  final bool platform;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final wide = KubusGrid.of(context).isDesktop;
    return HomeGrid(
        count: platform ? 2 : 4,
        gap: platform
            ? homeNoSpacing
            : wide
                ? KubusSpace.s21
                : KubusSpace.s13,
        minimum: 76,
        rowGap: KubusSpace.s13,
        [
          for (final n in items)
            Builder(builder: (_) {
              final body = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.value,
                        style: wide && !platform
                            ? type.numeralLarge
                            : type.numeral),
                    Text(n.label, style: type.small),
                  ]);
              return n.press == null
                  ? body
                  : KubusPressable(
                      label: [n.value, n.label].join(' '),
                      onPressed: n.press,
                      child: body);
            })
        ]);
  }
}

class HomeChoices extends StatelessWidget {
  const HomeChoices(
    this.labels,
    this.index,
    this.change, {
    super.key,
    this.fillRow = false,
    this.choiceKeyPrefix,
    this.gap = KubusSpace.s8,
    this.minimumHeight = 44,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> change;

  /// One row that fills the width when the words fit; otherwise they wrap.
  final bool fillRow;
  final String? choiceKeyPrefix;
  final double gap;
  final double minimumHeight;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();

    Widget choice(int i, {bool filled = false}) => KubusPressable(
          key: choiceKeyPrefix == null
              ? null
              : ValueKey<String>('$choiceKeyPrefix-$i'),
          label: labels[i],
          selected: i == index,
          onPressed: () => change(i),
          child: HomeChoiceLabel(
            labels[i],
            selected: i == index,
            minimumHeight: minimumHeight,
            horizontalPadding: filled ? 0 : KubusSpace.s13,
          ),
        );

    Widget wrapped() => Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (var i = 0; i < labels.length; i++) choice(i)],
        );
    if (!fillRow) return wrapped();

    return LayoutBuilder(builder: (context, constraints) {
      final style = KubusFamilyType.of(context).control;
      final words = [
        for (final label in labels)
          (TextPainter(
            text: TextSpan(text: label, style: style),
            textDirection: Directionality.of(context),
            locale: Localizations.maybeLocaleOf(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout())
      ];
      final widths = [for (final word in words) word.width.ceilToDouble()];
      for (final word in words) {
        word.dispose();
      }
      // The room left over goes to both sides of every word alike, so a long
      // word never touches the edge of its box while a short one floats.
      final room = constraints.maxWidth -
          gap * (labels.length - 1) -
          widths.fold(0.0, (sum, width) => sum + width);
      final side = room / (labels.length * 2);
      if (!side.isFinite || side < KubusSpace.s8) return wrapped();
      return Row(children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) SizedBox(width: gap),
          SizedBox(width: widths[i] + side * 2, child: choice(i, filled: true)),
        ],
      ]);
    });
  }
}

/// The same choice face for inline tabs and the current value of a menu.
/// The enclosing control owns selection, focus and the tap target.
class HomeChoiceLabel extends StatelessWidget {
  const HomeChoiceLabel(
    this.label, {
    super.key,
    required this.selected,
    this.disclosure = false,
    this.minimumHeight = 44,
    this.horizontalPadding = KubusSpace.s13,
  });

  final String label;
  final bool selected, disclosure;
  final double minimumHeight, horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    if (disclosure) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Flexible(child: Text(label, style: KubusFamilyType.of(context).link)),
          const SizedBox(width: KubusSpace.s8),
          KubusIcon(KubusGlyph.chevron, size: 16, color: colors.active),
        ]),
      );
    }
    final ink = selected ? colors.ground : colors.ink;
    final text = Text(
      label,
      style: KubusFamilyType.of(context).control.copyWith(color: ink),
    );
    return ColoredBox(
      color: selected ? colors.ink : colors.ground,
      child: Container(
        constraints: BoxConstraints(minWidth: 44, minHeight: minimumHeight),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: text,
        ),
      ),
    );
  }
}

class HomeNear extends StatelessWidget {
  const HomeNear(this.items,
      {super.key, this.all = false, this.falls = false, this.below});
  final List<HomeEntry> items;

  /// Every entry, not only the first four.
  final bool all;

  /// Under a falling word the stair falls with it.
  final bool falls;

  /// A line of its own under an entry, outside the entry's target.
  final Widget Function(int index)? below;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    if (items.isEmpty) {
      return HomeMessage(
          AppLocalizations.of(context)!.mapDiscoveryPathIdleSubtitle);
    }
    final wide = KubusGrid.of(context).isDesktop;
    final count = wide ? 4 : 2;
    final spacing = wide ? KubusSpace.s21 : KubusSpace.s13;
    // The four desktop columns climb, each phone pair descends.
    int stairLevel(int index) {
      final column = index % count;
      return wide != falls ? count - 1 - column : column;
    }

    Widget entry(int i, HomeEntry item) => _homeEntryTarget(item,
        key: ValueKey<String>('near:${item.id ?? item.title}'),
        child: Padding(
            key: ValueKey<String>('near-stair:${item.id ?? item.title}'),
            padding:
                EdgeInsets.only(top: _homeGalleryStairStep * stairLevel(i)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (item.photo == null ||
                  (item.photo is HomePhoto &&
                      (item.photo! as HomePhoto).isBlank))
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  KubusFamilyBrandText(item.title, style: type.rowTitle),
                  if (item.detail != null)
                    KubusFamilyBrandText(item.detail!, style: type.small),
                ])
              else ...[
                AspectRatio(
                    aspectRatio: 209 / 260,
                    child: item.photo ?? const HomePhoto(null)),
                const SizedBox(height: KubusSpace.s8),
                KubusFamilyBrandText(item.title, style: type.rowTitle),
                if (item.detail != null)
                  KubusFamilyBrandText(item.detail!, style: type.small)
              ]
            ])));

    return HomeGrid(count: count, gap: spacing, minimum: 110, [
      for (final (i, item) in (all ? items : items.take(4).toList()).indexed)
        below == null
            ? entry(i, item)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [entry(i, item), below!(i)])
    ]);
  }
}

/// Keeps known nearby rows visible while naming an incomplete artwork read.
class HomeNearbyResults extends StatelessWidget {
  const HomeNearbyResults({
    super.key,
    required this.items,
    required this.failed,
    required this.retry,
  });

  final List<HomeEntry> items;
  final bool failed;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => HomeReadResults(
        content: items.isNotEmpty ? HomeNear(items) : null,
        failed: failed,
        retry: retry,
      );
}

/// Keeps answered results visible beside the one sentence for a failed read.
class HomeReadResults extends StatelessWidget {
  const HomeReadResults({
    super.key,
    required this.content,
    required this.failed,
    required this.retry,
  });

  final Widget? content;
  final bool failed;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: KubusSpace.s21,
        children: [
          if (content != null) content!,
          if (failed)
            HomeMessage(
              AppLocalizations.of(context)!.commonDidNotLoad,
              retry: retry,
            ),
        ],
      );
}
