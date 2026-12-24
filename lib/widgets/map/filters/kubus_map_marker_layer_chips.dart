import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../utils/kubus_family_tokens.dart';

import '../../common/kubus_icon.dart';
import '../../common/kubus_pressable.dart';

class MapFilterCheck extends StatelessWidget {
  const MapFilterCheck(
      {super.key,
      required this.label,
      required this.active,
      required this.tap,
      this.leading});
  final String label;
  final bool active;
  final VoidCallback tap;
  final Widget? leading;
  @override
  Widget build(BuildContext context) {
    final c = KubusFamilyColors.of(context);
    final t = KubusFamilyType.of(context);
    return Semantics(
        checked: active,
        child: KubusPressable(
            label: label,
            onPressed: tap,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(children: [
                  if (leading != null)
                    SizedBox(
                        width: 67,
                        child: Align(
                            alignment: Alignment.centerLeft, child: leading)),
                  Expanded(
                      child: Text(label,
                          style: active
                              ? t.control
                              : t.body.copyWith(height: 21 / 17))),
                  Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                          color: active ? c.ink : null,
                          border: Border.all(
                              width: 2, color: active ? c.ink : c.secondary)),
                      child: active
                          ? KubusIcon(KubusGlyph.check,
                              color: c.ground, size: 20)
                          : null)
                ]))));
  }
}

/// What a marker's kind is called, in Filters and in the Near list.
String mapMarkerKindLabel(AppLocalizations l10n, ArtMarkerType type) =>
    switch (type) {
      ArtMarkerType.artwork => l10n.mapMarkerLayerArtwork,
      ArtMarkerType.streetArt => l10n.analyticsMetricPublicStreetArtAddedLabel,
      ArtMarkerType.institution => l10n.mapFilterInstitution,
      ArtMarkerType.event => l10n.mapMarkerLayerEvent,
      ArtMarkerType.exhibition => l10n.mapMarkerSubjectTypeExhibition,
      ArtMarkerType.residency => l10n.mapMarkerLayerResidency,
      ArtMarkerType.drop => l10n.mapFilterDrop,
      ArtMarkerType.experience => l10n.mapFilterArExperience,
      ArtMarkerType.other => l10n.mapMarkerLayerOther,
    };

class KubusMapMarkerLayerChips extends StatelessWidget {
  final AppLocalizations l10n;
  final Map<ArtMarkerType, bool> visibility;

  /// Called when a chip is tapped.
  ///
  /// [nextSelected] is the new value after toggling.
  final void Function(ArtMarkerType type, bool nextSelected) onToggle;

  const KubusMapMarkerLayerChips(
      {super.key,
      required this.l10n,
      required this.visibility,
      required this.onToggle});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).brightness.name;
    return Column(children: [
      for (final type in ArtMarkerType.values)
        MapFilterCheck(
            key: ValueKey('map_filter_${type.name}'),
            label: mapMarkerKindLabel(l10n, type),
            active: visibility[type] ?? true,
            tap: () => onToggle(type, !(visibility[type] ?? true)),
            // Each drawing (assets/map_filters) has its ink centred, so it
            // stands on the word's line.
            leading: SvgPicture.asset(
                'assets/map_filters/${type.name}_$theme.svg',
                width: 54,
                height: 48,
                excludeFromSemantics: true))
    ]);
  }
}
