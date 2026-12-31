import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/map_marker_subject.dart';
import '../../../providers/tile_providers.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../art_map_view.dart';
import '../../authored_by_self_toggle.dart';
import '../../common/kubus_dropdown.dart';
import '../../common/kubus_icon.dart';
import '../../forms/kubus_form.dart';
import '../../map_overlay_blocker.dart';
import '../map_family_chrome.dart';
import 'marker_composer.dart';

class MarkerRefresh extends StatelessWidget {
  const MarkerRefresh(
      {super.key, required this.refreshing, required this.refresh});
  final bool refreshing;
  final VoidCallback refresh;
  @override
  Widget build(BuildContext context) => MapSquare(
      AppLocalizations.of(context)!.mapMarkerDialogRefreshSubjectsTooltip,
      KubusGlyph.refresh,
      refreshing ? null : refresh);
}

class MarkerSelect<T> extends StatelessWidget {
  const MarkerSelect(
      {super.key,
      required this.label,
      required this.values,
      required this.selected,
      required this.title,
      required this.change,
      this.subtitle});
  final String label;
  final List<T> values;
  final T? selected;
  final String Function(T) title;
  final String Function(T)? subtitle;
  final ValueChanged<T> change;
  @override
  Widget build(BuildContext context) {
    final t = KubusFamilyType.of(context);
    return MarkerFieldFrame(
        label: label,
        child: KubusDropdown<T>(
            wraps: true,
            // As high as the text fields beside it (CreatorTextBox).
            decoration: kubusFlatFieldDecoration(context).copyWith(
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: KubusSpace.s13, vertical: 11.5)),
            value: values.contains(selected) ? selected : null,
            selectedItemBuilder: (context) => [
                  for (final v in values)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: Text(title(v),
                            overflow: TextOverflow.ellipsis, style: t.body))
                ],
            items: [
              for (final v in values)
                DropdownMenuItem(
                    value: v,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title(v), style: t.body),
                          if (subtitle != null)
                            Text(subtitle!(v), style: t.small)
                        ]))
            ],
            onChanged: (v) {
              if (v != null) change(v);
            }));
  }
}

class MarkerAttribution extends StatelessWidget {
  const MarkerAttribution(
      {super.key,
      required this.artist,
      required this.author,
      required this.license,
      required this.self,
      required this.name,
      required this.change});
  final TextEditingController artist, author, license;
  final bool self;
  final String? name;
  final ValueChanged<bool> change;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.mapMarkerDialogAttributionSectionTitle,
          style: KubusFamilyType.of(context).rowTitle),
      const SizedBox(height: 8),
      MarkerField(
          controller: artist,
          label: l.mapMarkerDialogArtistNameLabel,
          hint: l.mapMarkerDialogArtistNameHint,
          readOnly: self,
          helper: self ? l.artworkAuthoredBySelfFieldHelper : null),
      AuthoredBySelfToggle(value: self, profileName: name, onChanged: change),
      const SizedBox(height: 8),
      MarkerField(
          controller: author,
          label: l.mapMarkerDialogImageAuthorLabel,
          hint: l.mapMarkerDialogImageAuthorHint,
          validator: (v) => (v ?? '').trim().isEmpty
              ? l.mapMarkerDialogImageAuthorRequiredError
              : null),
      const SizedBox(height: 8),
      MarkerField(
          controller: license,
          label: l.mapMarkerDialogImageLicenseLabel,
          hint: l.mapMarkerDialogImageLicenseHint,
          validator: (v) => (v ?? '').trim().isEmpty
              ? l.mapMarkerDialogImageLicenseRequiredError
              : null),
    ]);
  }
}

LatLng markerCoordinates(
    TextEditingController lat, TextEditingController lng, LatLng fallback) {
  final a = double.tryParse(lat.text), b = double.tryParse(lng.text);
  return a != null && b != null && a.abs() <= 90 && b.abs() <= 180
      ? LatLng(a, b)
      : fallback;
}

String markerCoordinateText(LatLng p) =>
    '${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}';

class MarkerCoordinates extends StatelessWidget {
  const MarkerCoordinates(
      {super.key,
      required this.lat,
      required this.lng,
      required this.onChanged,
      this.useCenter});
  final TextEditingController lat, lng;
  final ValueChanged<String> onChanged;
  final VoidCallback? useCenter;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      MarkerField(
          controller: lat,
          label: l.mapMarkerDialogLatitudeLabel,
          numeric: true,
          onChanged: onChanged,
          validator: (v) =>
              (double.tryParse(v ?? '')?.abs() ?? double.infinity) <= 90
                  ? null
                  : l.mapMarkerDialogValidLatitudeError),
      const SizedBox(height: 13),
      MarkerField(
          controller: lng,
          label: l.mapMarkerDialogLongitudeLabel,
          numeric: true,
          onChanged: onChanged,
          validator: (v) =>
              (double.tryParse(v ?? '')?.abs() ?? double.infinity) <= 180
                  ? null
                  : l.mapMarkerDialogValidLongitudeError),
      if (useCenter != null)
        TextButton(
            onPressed: useCenter,
            child: Text(l.mapMarkerDialogUseMapCenterButton,
                style: KubusFamilyType.of(context).control)),
    ]);
  }
}

/// The inset owns no sources or marker lifecycle. A fixed miniature marks
/// the centre of its independent draft camera until the form is submitted.
class MarkerPlacement extends StatefulWidget {
  const MarkerPlacement(
      {super.key,
      required this.position,
      required this.type,
      this.move,
      this.locked = false});
  final LatLng position;
  final MarkerSubjectType type;
  final ValueChanged<LatLng>? move;

  /// The place is being sent: the map takes no more gestures and what it still
  /// reports is not taken over.
  final bool locked;
  @override
  State<MarkerPlacement> createState() => _MarkerPlacementState();
}

class _MarkerPlacementState extends State<MarkerPlacement> {
  LatLng? _pending;
  int _revision = 0;
  String? _committed;
  @override
  void didUpdateWidget(MarkerPlacement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.position != oldWidget.position &&
        markerCoordinateText(widget.position) != _committed) {
      _revision++;
      _pending = null;
    }
    _committed = null;
  }

  @override
  Widget build(BuildContext context) {
    final tiles = context.read<TileProviders?>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
        color: KubusFamilyColors.of(context).panel,
        child: Stack(fit: StackFit.expand, children: [
          if (tiles != null && widget.move != null)
            ArtMapView(
                key: ValueKey(_revision),
                initialCenter: widget.position,
                initialZoom: 15,
                minZoom: 3,
                maxZoom: 24,
                isDarkMode: dark,
                styleAsset: tiles.mapStyleAsset(isDarkMode: dark),
                onMapCreated: (_) {},
                rotateGesturesEnabled: false,
                compassEnabled: false,
                onCameraMove: (p) =>
                    _pending = LatLng(p.target.latitude, p.target.longitude),
                onCameraIdle: () {
                  final point = _pending;
                  _pending = null;
                  if (point != null &&
                      !widget.locked &&
                      markerCoordinateText(point) !=
                          markerCoordinateText(widget.position)) {
                    _committed = markerCoordinateText(point);
                    widget.move!(point);
                  }
                },
                onMapClick: (_, p) {
                  if (!widget.locked) widget.move!(p);
                }),
          if (widget.locked) const MapOverlayBlocker(child: SizedBox.expand()),
          IgnorePointer(
              child: Center(child: MarkerMiniature(widget.type, width: 48)))
        ]));
  }
}
