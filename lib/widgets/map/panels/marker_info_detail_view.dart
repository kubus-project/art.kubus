import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/map/detail/marker_info_detail_presentation.dart';
import '../../../features/map/shared/map_marker_overlay_presentation.dart';
import '../../../features/map/shared/map_marker_selection_resolver.dart';
import '../../../features/map/shared/map_screen_shared_helpers.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../providers/profile_provider.dart';
import '../../../services/share/share_types.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/media_url_resolver.dart';
import '../../common/kubus_cached_image.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_offset_block.dart';
import '../../common/kubus_pressable.dart';
import '../../common/marker_attribution_section.dart';
import '../../home/home_parts.dart';
import '../../report_record.dart';
import '../map_record_drawing.dart';
import '../../common/kubus_stock_icon.dart';
import '../../common/kubus_kind_square.dart';

/// One secondary action on the generic marker-detail surface.
@immutable
class MarkerInfoDetailAction {
  const MarkerInfoDetailAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
    this.isActive = false,
    this.activeColor,
    this.semanticsLabel,
    this.glyph,
    this.isToggle = false,
  });

  /// Whether pressing it switches something on or off ([isActive] says which).
  final bool isToggle;

  final IconData icon;

  /// The family drawing, used instead of [icon] where the set has one.
  final KubusGlyph? glyph;
  final String label;
  final VoidCallback onTap;
  final String? tooltip;
  final bool isActive;
  final Color? activeColor;
  final String? semanticsLabel;
}

/// Body sections of the generic marker-detail surface.
///
/// Shared verbatim by [MarkerInfoDetailPanel] (desktop side panel) and
/// `MarkerInfoDetailScreen` (mobile full detail) so there is exactly one marker
/// detail implementation, not a second one competing with the event/exhibition
/// detail surfaces.
class MarkerInfoDetailSections extends StatelessWidget {
  const MarkerInfoDetailSections({
    super.key,
    required this.detail,
    required this.actions,
    this.artwork,
    this.padding = const EdgeInsets.all(KubusSpacing.lg),
    this.kindColor,
  });

  /// The category colour of the 13 px square beside the kind, family style.
  final Color? kindColor;

  final MarkerInfoDetail detail;
  final List<MarkerInfoDetailAction> actions;
  final Artwork? artwork;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final familyColors = KubusFamilyColors.of(context);
    final familyType = KubusFamilyType.of(context);
    final marker = detail.marker;

    // An unknown value is no fact (R59/10).
    final facts = <(KubusGlyph, String)>[
      for (final (glyph, value) in [
        (KubusGlyph.time, detail.dateRangeLabel),
        (KubusGlyph.map, detail.locationLabel),
        (KubusGlyph.tag, detail.categoryLabel),
        (KubusGlyph.locate, detail.distanceLabel),
      ])
        if ((value ?? '').isNotEmpty) (glyph, value!),
    ];

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            key: const ValueKey<String>('marker_info_detail_identity'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                if (kindColor != null) ...[
                  ColoredBox(
                      color: kindColor!,
                      child: const SizedBox.square(dimension: 13)),
                  const SizedBox(width: KubusSpace.s8),
                ],
                Expanded(
                    child: Text(detail.kicker, style: familyType.smallStrong)),
              ]),
              const SizedBox(height: KubusSpace.s8),
              Text(detail.title, style: familyType.heading),
              if ((detail.subjectTypeLabel ?? '').isNotEmpty) ...[
                const SizedBox(height: KubusSpace.s8),
                Text(detail.subjectTypeLabel!, style: familyType.body),
              ],
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s21),
            Wrap(
              spacing: KubusSpace.s8,
              runSpacing: KubusSpace.s8,
              children: [
                for (final action in actions)
                  MapPanelActionButton(action: action),
              ],
            ),
          ],
          if (detail.linkedSubjectUnavailable) ...[
            const SizedBox(height: KubusSpace.s21),
            _UnlinkedSubjectNotice(
              subjectTypeLabel: detail.subjectTypeLabel,
            ),
          ],
          if (facts.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s21),
            for (final (glyph, label) in facts)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s8),
                child: Row(children: [
                  KubusIcon(glyph, size: 16, color: familyColors.secondary),
                  const SizedBox(width: KubusSpace.s8),
                  Expanded(child: Text(label, style: familyType.small)),
                ]),
              ),
          ],
          const SizedBox(height: KubusSpace.s21),
          Text(
            detail.hasDescription
                ? detail.description
                : l10n.markerInfoDetailNoDescription,
            style: familyType.body.copyWith(
              color: detail.hasDescription
                  ? familyColors.ink
                  : familyColors.secondary,
              height: 1.45,
            ),
          ),
          MarkerAttributionSection.fromMarkerAndArtwork(marker, artwork),
          if (_canReport(context, marker)) ...[
            const SizedBox(height: KubusSpace.s13),
            HomeLink(
              l10n.reportContentTitle,
              () => unawaited(reportRecord(
                context,
                type: ShareEntityType.marker,
                id: marker.id,
                title: detail.title,
              )),
              key: const ValueKey<String>('marker-report'),
              start: true,
            ),
          ],
        ],
      ),
    );
  }

  /// A place that stands for itself has no page with a menu, so reporting it
  /// is offered here to everybody who did not make it.
  static bool _canReport(BuildContext context, ArtMarker marker) {
    final id = marker.id.trim();
    if (id.isEmpty || id.startsWith(kSearchTemporaryMarkerPrefix)) return false;
    final profile = context.watch<ProfileProvider?>();
    return profile != null &&
        !KubusMarkerOverlayHelpers.markerOwnedByCurrentUser(
          marker: marker,
          profile: profile,
        );
  }
}

class _UnlinkedSubjectNotice extends StatelessWidget {
  const _UnlinkedSubjectNotice({required this.subjectTypeLabel});

  final String? subjectTypeLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final familyColors = KubusFamilyColors.of(context);
    final label = (subjectTypeLabel ?? '').trim();
    final message = label.isEmpty
        ? l10n.markerInfoDetailUnlinkedNotice
        : l10n.markerInfoDetailUnlinkedTypedNotice(label.toLowerCase());

    // A 13 px square and words: a state, not a box.
    return Row(
      key: const ValueKey<String>('marker_info_detail_unlinked_notice'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(
              top: KubusKindSquare.topBeside(
                  context, KubusFamilyType.of(context).small)),
          child: ColoredBox(
            color: KubusColorRoles.of(context).warningAction,
            child: const SizedBox.square(dimension: KubusSpace.s13),
          ),
        ),
        const SizedBox(width: KubusSpace.s8),
        Expanded(
          child: Text(
            message,
            style: KubusFamilyType.of(context).small.copyWith(
                  color: familyColors.secondary,
                  height: 1.35,
                ),
          ),
        ),
      ],
    );
  }
}

/// Desktop side-panel shell for the generic marker-detail surface.
///
/// A square family panel that docks marker information into the map's detail
/// area without a glass layer or rounded chrome.
class MarkerInfoDetailPanel extends StatelessWidget {
  const MarkerInfoDetailPanel({
    super.key,
    required this.detail,
    required this.accentColor,
    required this.closeAccentColor,
    required this.onClose,
    this.actions = const <MarkerInfoDetailAction>[],
    this.artwork,
    this.margin = const EdgeInsets.only(left: 24),
  });

  final MarkerInfoDetail detail;
  final Color accentColor;
  final Color closeAccentColor;
  final VoidCallback onClose;
  final List<MarkerInfoDetailAction> actions;
  final Artwork? artwork;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final imageUrl = MediaUrlResolver.resolveDisplayUrl(detail.coverUrl);
    return Padding(
      padding: margin,
      child: KubusOffsetBlock(
        child: Container(
          key: const ValueKey<String>('marker_info_detail_panel'),
          decoration: BoxDecoration(
            color: colors.ground,
            border: KubusBorders.outline(colors.offset),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 164,
                child: Stack(fit: StackFit.expand, children: [
                  if (imageUrl != null && imageUrl.isNotEmpty)
                    KubusCachedImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.cover,
                      cacheVersion: KubusCachedImage.versionTokenFromDate(
                        detail.coverUpdatedAt,
                      ),
                    )
                  else
                    MapRecordDrawing(
                      type: detail.marker.type,
                      exhibition: detail.linkedKind ==
                          MapMarkerOverlayLinkedSubjectKind.exhibition,
                      recordId: detail.marker.subjectId ?? detail.marker.id,
                    ),
                  Positioned(
                    top: KubusSpace.s8,
                    right: KubusSpace.s8,
                    child: KubusPressable(
                      label: l10n.commonClose,
                      tooltip: l10n.commonClose,
                      onPressed: onClose,
                      child: ColoredBox(
                        color: colors.ground,
                        child: SizedBox.square(
                          dimension: 48,
                          child: KubusStockIcon(Icons.close,
                              color: closeAccentColor),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: MarkerInfoDetailSections(
                    detail: detail,
                    actions: actions,
                    artwork: artwork,
                    kindColor: accentColor,
                    padding: const EdgeInsets.all(KubusSpace.s21),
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

/// One secondary action of a map panel: flat, square and 48 px. An action
/// that is on is drawn in the active colour with its border.
class MapPanelActionButton extends StatelessWidget {
  const MapPanelActionButton({super.key, required this.action});

  final MarkerInfoDetailAction action;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final color = action.isActive ? colors.active : colors.ink;
    return KubusPressable(
      label: action.semanticsLabel ?? action.tooltip ?? action.label,
      tooltip: action.tooltip ?? action.label,
      selected: action.isToggle ? action.isActive : null,
      onPressed: action.onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
        decoration: BoxDecoration(
          border: KubusBorders.outline(
              action.isActive ? colors.active : colors.offset),
        ),
        child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (action.glyph != null)
                KubusIcon(action.glyph!, size: 20, color: color)
              else
                KubusStockIcon(action.icon, size: 20, color: color),
              if (action.label.isNotEmpty) ...[
                const SizedBox(width: KubusSpace.s8),
                Flexible(
                  child: Text(action.label,
                      style: type.control.copyWith(color: color)),
                ),
              ],
            ]),
      ),
    );
  }
}
