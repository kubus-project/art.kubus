import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/media_url_resolver.dart';
import '../../common/kubus_cached_image.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_offset_block.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_kind_square.dart';
import 'marker_info_detail_view.dart';

enum DetailPanelKind {
  artwork,
  exhibition,
  event,

  /// Generic marker information, used when a marker's linked entity is absent,
  /// orphaned, or unreachable.
  markerInfo,
}

enum PanelPresentation {
  bottomSheet,
  sidePanel,
}

/// The flat side panel over the map: one plate on the offset block.
class KubusDetailPanel extends StatefulWidget {
  const KubusDetailPanel({
    super.key,
    required this.kind,
    required this.presentation,
    required this.header,
    required this.sections,
    this.margin = EdgeInsets.zero,
    this.expandContent = true,
  });

  final DetailPanelKind kind;
  final PanelPresentation presentation;
  final Widget header;
  final List<Widget> sections;

  final EdgeInsetsGeometry margin;
  final bool expandContent;

  /// Below this height the picture scrolls with the text instead of standing
  /// over it.
  static const double _pinnedHeaderFrom = 420;

  /// Below this height the primary action would leave the screen, so it stands
  /// at the panel's foot.
  static const double _pinnedPrimaryBelow = 680;

  @override
  State<KubusDetailPanel> createState() => _KubusDetailPanelState();
}

class _KubusDetailPanelState extends State<KubusDetailPanel> {
  /// Carries what stands in the panel across its arrangements, so that a
  /// half-written comment, its focus and what was opened survive a change of
  /// height (a tablet keyboard).
  final GlobalKey _restKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final KubusDetailPanel(:margin, :expandContent, :header, :sections) =
        widget;
    final colors = KubusFamilyColors.of(context);
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: sections,
    );
    return Padding(
      padding: margin,
      child: KubusOffsetBlock(
        child: Material(
          color: colors.ground,
          child: !expandContent
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [header, body])
              : LayoutBuilder(builder: (context, box) {
                  final content =
                      sections.whereType<MapDetailContent>().firstOrNull;
                  final atFoot = content != null &&
                      box.maxHeight < KubusDetailPanel._pinnedPrimaryBelow;
                  final rest = _PrimaryAtFoot(
                      key: _restKey, atFoot: atFoot, child: body);
                  final scrolled = box.maxHeight <
                          KubusDetailPanel._pinnedHeaderFrom
                      ? SingleChildScrollView(
                          primary: false,
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // The picture gives way to the words.
                                ConstrainedBox(
                                    constraints: BoxConstraints(
                                        maxHeight:
                                            math.max(96, box.maxHeight * 0.4)),
                                    child: header),
                                rest,
                              ]))
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                              header,
                              Expanded(
                                  child: SingleChildScrollView(
                                      primary: false, child: rest)),
                            ]);
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: scrolled),
                        if (atFoot)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(KubusSpace.s21,
                                KubusSpace.s8, KubusSpace.s21, KubusSpace.s13),
                            child: _PanelPrimary(
                                label: content.primaryLabel,
                                onPressed: content.onPrimary),
                          ),
                      ]);
                }),
        ),
      ),
    );
  }
}

/// Says that the panel shows the primary action itself.
class _PrimaryAtFoot extends InheritedWidget {
  const _PrimaryAtFoot({super.key, required this.atFoot, required super.child});

  final bool atFoot;

  @override
  bool updateShouldNotify(_PrimaryAtFoot oldWidget) =>
      atFoot != oldWidget.atFoot;
}

/// The primary action inside the text, unless the panel holds it at its foot.
class _InlinePrimary extends StatelessWidget {
  const _InlinePrimary({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final atFoot =
        context.dependOnInheritedWidgetOfExactType<_PrimaryAtFoot>()?.atFoot ??
            false;
    if (atFoot) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: KubusSpace.s13),
      _PanelPrimary(label: label, onPressed: onPressed),
    ]);
  }
}

/// The one ink action.
class _PanelPrimary extends StatelessWidget {
  const _PanelPrimary({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return KubusPressable(
      label: label,
      onPressed: onPressed,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(
            horizontal: KubusSpace.s13, vertical: KubusSpace.s8),
        alignment: Alignment.center,
        color: colors.ink,
        child: Text(label,
            textAlign: TextAlign.center,
            style: KubusFamilyType.of(context)
                .control
                .copyWith(color: colors.ground)),
      ),
    );
  }
}

/// The record's picture, or its default drawing, with Close on it.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.closeTooltip,
    required this.onClose,
    this.imageUrl,
    this.imageVersion,
    this.height = 220,
    this.fallback,
  });

  final String closeTooltip;
  final VoidCallback onClose;
  final String? imageUrl;
  final String? imageVersion;
  final double height;

  /// What stands where there is no picture.
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1.0;
    final cacheWidth = (920 * dpr).clamp(256.0, 1600.0).round();
    final cacheHeight = (height * dpr).clamp(96.0, 1440.0).round();
    final resolved = MediaUrlResolver.resolveDisplayUrl(
      imageUrl,
      maxWidth: cacheWidth,
    );
    final empty = fallback ?? ColoredBox(color: colors.photo);

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (resolved != null && resolved.isNotEmpty)
            KubusCachedImage(
              imageUrl: resolved,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.low,
              cacheWidth: cacheWidth,
              cacheHeight: cacheHeight,
              maxDisplayWidth: cacheWidth,
              cacheVersion: imageVersion,
              errorBuilder: (_, __, ___) => empty,
            )
          else
            empty,
          Positioned(
            top: KubusSpace.s8,
            right: KubusSpace.s8,
            child: KubusPressable(
              label: closeTooltip,
              tooltip: closeTooltip,
              onPressed: onClose,
              child: ColoredBox(
                color: colors.ground,
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: KubusIcon(KubusGlyph.close,
                        size: 18, color: colors.ink),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One fact of a record: an icon and its words.
class DetailMetaRow extends StatelessWidget {
  const DetailMetaRow({
    super.key,
    required this.icon,
    required this.label,
  });

  final KubusGlyph icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: KubusIcon(icon, size: 16, color: colors.secondary),
          ),
          const SizedBox(width: KubusSpace.s8),
          Expanded(
            child: Text(label, style: KubusFamilyType.of(context).small),
          ),
        ],
      ),
    );
  }
}

/// The words and actions under the picture, the same for a work, an
/// exhibition and an event: kind, name, maker, actions, facts, description.
class MapDetailContent extends StatelessWidget {
  const MapDetailContent({
    super.key,
    required this.kindColor,
    required this.kind,
    required this.title,
    required this.primaryLabel,
    required this.onPrimary,
    this.byline,
    this.facts = const <(KubusGlyph, String)>[],
    this.actions = const <MarkerInfoDetailAction>[],
    this.description,
    this.descriptionMaxLines = 8,
    this.children = const <Widget>[],
  });

  /// The category colour, shown as a 13 px square and nowhere else.
  final Color kindColor;
  final String kind;
  final String title;
  final Widget? byline;
  final List<(KubusGlyph, String)> facts;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final List<MarkerInfoDetailAction> actions;
  final String? description;
  final int descriptionMaxLines;

  /// Credits, rewards, collaborators and comments, which bring their own look.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final text = description?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.all(KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(
                    top: KubusKindSquare.topBeside(context, type.smallStrong)),
                child: ColoredBox(
                    color: kindColor,
                    child: const SizedBox.square(dimension: 13)),
              ),
              const SizedBox(width: KubusSpace.s8),
              Expanded(
                child: Text(kind,
                    style: type.smallStrong.copyWith(color: colors.secondary)),
              ),
            ],
          ),
          const SizedBox(height: KubusSpace.s8),
          Semantics(
            header: true,
            child: Text(title,
                style: type.subheading.copyWith(fontSize: 21, height: 25 / 21)),
          ),
          if (byline != null) ...[
            const SizedBox(height: KubusSpace.s8),
            byline!,
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s13),
            // Four or more stand in even thirds, so no row is left ragged.
            LayoutBuilder(
              builder: (context, box) => Wrap(
                spacing: KubusSpace.s8,
                runSpacing: KubusSpace.s8,
                children: [
                  for (final action in actions)
                    actions.length < 4
                        ? MapPanelActionButton(action: action)
                        : SizedBox(
                            width: ((box.maxWidth - 2 * KubusSpace.s8) / 3)
                                .floorToDouble(),
                            child: MapPanelActionButton(action: action),
                          ),
                ],
              ),
            ),
          ],
          if (facts.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s13),
            for (final (icon, label) in facts)
              DetailMetaRow(icon: icon, label: label),
          ],
          _InlinePrimary(label: primaryLabel, onPressed: onPrimary),
          if (text.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s21),
            Text(text,
                style: type.body,
                maxLines: descriptionMaxLines,
                overflow: TextOverflow.ellipsis),
          ],
          if (children.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s21),
            ...children,
          ],
        ],
      ),
    );
  }
}
