import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_whole_words.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_reading_order.dart';
import '../common/kubus_square_title.dart';

/// One of the four sections of the phone Feed.
class CommunityFeedSection {
  const CommunityFeedSection({
    required this.label,
    required this.index,
  });

  final String label;

  /// The tab the section shows.
  final int index;
}

/// The phone Feed's head, drawn as the approved Feed board: the slanted
/// "Feed." title on the ramp at the top left, the actions over the ramp's low
/// end at the top right, the four sections stacked under the actions, and the
/// composer entry under the title.
///
/// Wide enough rooms keep the board's two columns. When large text or a
/// narrow screen leaves too little room beside the sections, the same parts
/// stack in the same order instead of overlapping.
///
/// The head is given [actionReach] more room on the right than its column, for
/// the last action's target.
class CommunityFeedHeader extends StatefulWidget {
  const CommunityFeedHeader({
    super.key,
    required this.title,
    required this.sections,
    required this.selectedIndex,
    required this.onSelectSection,
    required this.actions,
    required this.composerLabel,
    required this.onComposer,
    this.search,
    this.composerAvatar,
  });

  /// How far the actions reach past the column's right edge: the last one's
  /// 24 px icon stands 12 px inside its 48 px target, so its edge lands on the
  /// column's edge.
  static const double actionReach = 12;

  final String title;
  final List<CommunityFeedSection> sections;
  final int selectedIndex;
  final ValueChanged<int> onSelectSection;

  /// The icon actions (search, notifications, inbox, new post), in order.
  final List<Widget> actions;
  final String composerLabel;
  final VoidCallback onComposer;

  /// The search field, shown under the head while search is open.
  final Widget? search;

  /// The signed-in person's 34 px avatar beside the composer line; a guest
  /// has none, and the composer is a framed field instead.
  final Widget? composerAvatar;

  @override
  State<CommunityFeedHeader> createState() => _CommunityFeedHeaderState();
}

class _CommunityFeedHeaderState extends State<CommunityFeedHeader> {
  static const double _gap = 12;
  static const double _controlHeight = 48;
  static const double _actionHeight = 48;

  /// The narrowest left column (title and composer) the two-column head keeps.
  /// The title shrinks to the room down to the base's smallest squares (6 px);
  /// "Objave." (the widest title) needs 144 px for those. A narrower column
  /// would set the plain fallback title, so the parts stack instead (Slovene
  /// at 360 px and 1.8x text).
  static const double _minLeftColumn = 150;

  /// Measured widths by label set, text scale, language and the section
  /// style's font. The head rebuilds on every tab animation tick, and the
  /// measure lays out four paragraphs. The cache belongs to this head, not to
  /// the class, so a font that loads later or a test that loads another font
  /// never reads a width measured before.
  final Map<String, double> _measured = <String, double>{};

  double _sectionsWidth(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // A label is drawn in either weight (the selected one bold), so the
    // column is as wide as the widest label in the wider of the two. The Text
    // that draws it merges the ambient text style (the theme's letter
    // spacing), so the measure does too.
    final ambient = DefaultTextStyle.of(context).style;
    final styles = [
      ambient.merge(CommunityFeedSections.style(context, active: true)),
      ambient.merge(CommunityFeedSections.style(context, active: false)),
    ];
    final cacheKey = [
      for (final section in widget.sections) section.label,
      for (final style in styles) ...[
        style.fontFamily ?? '',
        '${style.fontWeight?.value}',
        '${style.letterSpacing}',
        '${style.wordSpacing}',
      ],
      scaler.scale(17).toStringAsFixed(3),
      Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? '',
    ].join('\u0001');
    final cached = _measured[cacheKey];
    if (cached != null) return cached;
    var widest = 0.0;
    for (final section in widget.sections) {
      for (final style in styles) {
        final painter = TextPainter(
          text: TextSpan(
            text: section.label,
            style: style,
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        if (width > widest) widest = width;
      }
    }
    if (_measured.length > 32) _measured.clear();
    // Rounded up with a pixel to spare: a label laid out in exactly its own
    // measured width can wrap its last letter ("Followin / g").
    return _measured[cacheKey] = widest.ceilToDouble() + 1 + _gap * 2;
  }

  /// What the composer line needs so that no word of it breaks.
  double _composerWidth(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(15);
    final framed = widget.composerAvatar == null;
    return _measured['composer\u0001${widget.composerLabel}\u0001$scale'
        '\u0001$framed'] ??= kubusWidestWord(context, widget.composerLabel,
                CommunityFeedComposerEntry.style(context))
            .ceilToDouble() +
        1 +
        (framed ? 2 * KubusSpace.s13 : 44 + KubusSpacing.sm);
  }

  Widget _sectionColumn(BuildContext context) => CommunityFeedSections(
      sections: widget.sections,
      selectedIndex: widget.selectedIndex,
      onSelectSection: widget.onSelectSection);
  Widget _composerEntry(BuildContext context) => CommunityFeedComposerEntry(
      composerAvatar: widget.composerAvatar,
      composerLabel: widget.composerLabel,
      onComposer: widget.onComposer);

  Widget _actionsRow() => Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: widget.actions,
      );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const reach = CommunityFeedHeader.actionReach;
        final width = constraints.maxWidth - reach;
        final sectionsWidth = _sectionsWidth(context);
        final leftWidth = width - sectionsWidth - _gap;
        // The board's two columns need room for the title and the composer
        // line beside the sections; below that the parts stack.
        final twoColumns =
            leftWidth >= _minLeftColumn && leftWidth >= _composerWidth(context);
        Widget title(double maxWidth) => KubusSquareTitle(
              title: widget.title,
              slant: KubusSlant.falling,
              // The head owns the space below its title (4 px here), so do
              // not add the shared title's default 34 px content gap too.
              contentGap: 0,
              maxWidth: maxWidth,
            );

        // A tablet's column is wide enough for the composer to stand under the
        // word and the sections, over the posts it leads to. On a phone it
        // stays beside the sections: the head ends in the first third there.
        final composerUnder =
            MediaQuery.sizeOf(context).width >= KubusGrid.tabletFrom;
        final Widget body;
        if (twoColumns) {
          // Read and focused as the stacked layout is: actions, title and
          // composer, then the sections together. By position the composer
          // would fall between two sections.
          body = Stack(
            children: [
              Positioned(
                top: 0,
                right: 0,
                child: KubusReadingOrderPart(order: 0, child: _actionsRow()),
              ),
              Padding(
                padding: const EdgeInsets.only(right: reach),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      // The shared title keeps its own free space around the
                      // word (the base's geometry), so the head adds none
                      // above it: with 13 px here the Slovene head
                      // ("Objave.", the wider title) ended at 291 px on a
                      // 390x844 phone, over contract 7.6's third (281). The
                      // falling ramp still clears the 48 px actions over its
                      // low end.
                      child: KubusReadingOrderPart(
                        order: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title(leftWidth > 300 ? 300 : leftWidth),
                            if (!composerUnder) ...[
                              const SizedBox(height: KubusSpacing.xs),
                              _composerEntry(context),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: _gap),
                    Padding(
                      padding: const EdgeInsets.only(
                        top: _actionHeight + KubusSpacing.sm,
                      ),
                      child: SizedBox(
                        width: sectionsWidth,
                        child: KubusReadingOrderPart(
                          order: 2,
                          child: _sectionColumn(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        } else {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: KubusReadingOrderPart(order: 0, child: _actionsRow()),
              ),
              Padding(
                padding: const EdgeInsets.only(right: reach),
                child: KubusReadingOrderPart(
                  order: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title(width > 300 ? 300 : width),
                      const SizedBox(height: KubusSpacing.sm),
                      _composerEntry(context),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KubusSpacing.sm),
              Padding(
                padding: const EdgeInsets.only(right: reach),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: sectionsWidth,
                    child: KubusReadingOrderPart(
                      order: 2,
                      child: _sectionColumn(context),
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        return KubusReadingOrder(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              body,
              if (twoColumns && composerUnder) ...[
                const SizedBox(height: KubusSpace.s13),
                Padding(
                  padding: const EdgeInsets.only(right: reach),
                  child: KubusReadingOrderPart(
                    order: 3,
                    child: _composerEntry(context),
                  ),
                ),
              ],
              if (widget.search != null) ...[
                const SizedBox(height: KubusSpacing.sm),
                Padding(
                  padding: const EdgeInsets.only(right: reach),
                  child: KubusReadingOrderPart(
                    order: 4,
                    child: widget.search!,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// A feed row rises into place once when it first joins the timeline. Stable
/// post keys keep later rebuilds from replaying the arrival; reduced motion
/// paints the final position immediately.
class CommunityFeedArrival extends StatelessWidget {
  const CommunityFeedArrival({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(0, 8 * (1 - value)),
        child: child,
      ),
      child: child,
    );
  }
}

/// One icon action of the Feed head: 48 px hit area, a tooltip and spoken
/// label, and an optional unread mark (a 10 px mark: a 6 px active square in a
/// 2 px ring of the page ground, as the island marks unread).
class CommunityFeedActionButton extends StatelessWidget {
  const CommunityFeedActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.unreadCount = 0,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback onPressed;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return Tooltip(
      message: tooltip,
      // The button already speaks the same words.
      excludeFromSemantics: true,
      child: KubusFlatTap(
        onTap: onPressed,
        semanticLabel: tooltip,
        semanticValue: unreadCount > 0 ? '$unreadCount' : null,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              icon,
              if (unreadCount > 0)
                Positioned(
                  top: 10,
                  right: 8,
                  child: Container(
                    key: const ValueKey<String>('feed_unread_mark'),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: roles.active,
                      border: Border.all(color: roles.ground, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The two Feed heads share selection semantics, typography and touch targets.
class CommunityFeedSections extends StatelessWidget {
  const CommunityFeedSections(
      {super.key,
      required this.sections,
      required this.selectedIndex,
      required this.onSelectSection,
      this.desktop = false});
  final List<CommunityFeedSection> sections;
  final int selectedIndex;
  final ValueChanged<int> onSelectSection;
  final bool desktop;
  static TextStyle style(BuildContext context, {required bool active}) {
    final roles = KubusColorRoles.of(context);
    return KubusTypography.content(
      fontSize: 17,
      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
      height: 1.2,
      color: active ? roles.ground : roles.foregroundMuted,
    );
  }

  Widget _sectionControl(BuildContext context, CommunityFeedSection section) {
    final roles = KubusColorRoles.of(context);
    final active = section.index == selectedIndex;
    // The fill is the Material under the ink, so the press splash and the
    // focus highlight draw on top of it instead of behind an opaque box.
    return Material(
      color: active ? roles.foreground : Colors.transparent,
      child: KubusFlatTap(
        onTap: () => onSelectSection(section.index),
        semanticLabel: section.label,
        selected: active,
        splashColor:
            (active ? roles.ground : roles.foreground).withValues(alpha: 0.18),
        highlightColor:
            (active ? roles.ground : roles.foreground).withValues(alpha: 0.10),
        child: Container(
          constraints: const BoxConstraints(
              minHeight: _CommunityFeedHeaderState._controlHeight),
          padding: EdgeInsets.symmetric(
            horizontal: desktop ? 13 : _CommunityFeedHeaderState._gap,
            vertical: KubusSpacing.sm,
          ),
          alignment: desktop ? Alignment.centerLeft : Alignment.centerRight,
          child: Text(
            section.label,
            textAlign: desktop ? TextAlign.left : TextAlign.right,
            style: style(context, active: active),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final section in sections) _sectionControl(context, section),
      ],
    );
  }
}

class CommunityFeedComposerEntry extends StatelessWidget {
  const CommunityFeedComposerEntry(
      {super.key,
      this.composerAvatar,
      required this.composerLabel,
      required this.onComposer,
      this.desktop = false});
  final Widget? composerAvatar;
  final String composerLabel;
  final VoidCallback onComposer;
  final bool desktop;

  static TextStyle style(BuildContext context, {bool desktop = false}) =>
      KubusTypography.content(
        fontSize: desktop ? 17 : 15,
        fontWeight: FontWeight.w400,
        height: 1.25,
        color: KubusColorRoles.of(context).foregroundMuted,
      );

  @override
  Widget build(BuildContext context) {
    // A guest has no portrait to say "write here": the field's frame does.
    final framed = desktop || composerAvatar == null;
    return KubusFlatTap(
      onTap: onComposer,
      semanticLabel: composerLabel,
      child: Container(
        decoration: framed
            ? BoxDecoration(
                border: Border.fromBorderSide(KubusBorders.hairlineSide(context)
                    .copyWith(color: KubusFamilyColors.of(context).ink)),
              )
            : null,
        // Paint the border inside the field's inset.
        padding: framed
            ? EdgeInsets.symmetric(
                horizontal:
                    (composerAvatar == null ? KubusSpace.s13 : KubusSpace.s8) -
                        KubusSizes.hairline)
            : null,
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (composerAvatar != null) ...[
              SizedBox(
                key: const ValueKey<String>('community-feed-composer-portrait'),
                width: desktop ? 34 : 44,
                height: desktop ? 34 : 44,
                // The picture keeps its own size, so its role sign stands in
                // its corner and not in the corner of this room.
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: composerAvatar,
                ),
              ),
              SizedBox(width: desktop ? 13 : KubusSpacing.sm),
            ],
            Expanded(
              child: Text(
                composerLabel,
                style: style(context, desktop: desktop),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
