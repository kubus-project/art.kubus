import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_square_title.dart';
import '../map_overlay_blocker.dart';
import '../search/kubus_search_result.dart';
import '../search/kubus_search_result_portrait.dart';
import 'map_request_failure.dart';

class MapResultRow extends StatelessWidget {
  const MapResultRow(
      {super.key,
      required this.title,
      required this.detail,
      required this.onTap,
      this.byline,
      this.focus,
      this.cover,
      this.color,
      this.distance,
      this.extra,
      this.person = false,
      this.identityResult,
      this.compact = false});
  final String title, detail;
  final String? cover, distance;
  final Widget? extra, byline;
  final VoidCallback onTap;
  final FocusNode? focus;
  final Color? color;
  final bool person, compact;
  final KubusSearchResult? identityResult;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final url = MediaUrlResolver.resolveDisplayUrl(cover, maxWidth: 256);
    final thumb = ColoredBox(color: person ? colors.photoAlt : colors.photo);
    final size = person || compact ? 55.0 : 77.0;
    final facts = Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
      if (color != null)
        ColoredBox(color: color!, child: const SizedBox.square(dimension: 13)),
      Flexible(child: byline ?? Text(detail, style: type.small))
    ]);
    final name = Text(title, style: type.rowTitle);
    final large = MediaQuery.textScalerOf(context).scale(15) > 19;
    return MapOverlayBlocker(
        child: KubusPressable(
            label: [title, detail, if (distance != null) distance!].join(', '),
            onPressed: onTap,
            focusNode: focus,
            child: Row(spacing: 13, children: [
              SizedBox.square(
                  dimension: size,
                  child: Stack(fit: StackFit.expand, children: [
                    if (identityResult != null &&
                        (identityResult!.kind ==
                                KubusSearchResultKind.profile ||
                            identityResult!.kind ==
                                KubusSearchResultKind.institution))
                      KubusSearchResultPortrait(
                          result: identityResult!, size: size, flat: true)
                    else if (url == null)
                      thumb
                    else
                      KubusCachedImage(
                          imageUrl: url,
                          width: size,
                          height: size,
                          fit: BoxFit.cover,
                          placeholderBuilder: (_) => thumb,
                          errorBuilder: (_, __, ___) => thumb),
                    if (extra != null)
                      Align(alignment: Alignment.bottomRight, child: extra),
                  ])),
              Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    if (person) name,
                    if (detail.isNotEmpty || byline != null) facts,
                    if (!person) name,
                    if (distance != null && large)
                      Text(distance!, style: type.small),
                  ])),
              if (distance != null && !large)
                Text(distance!, style: type.small),
            ])));
  }
}

class MapSearchSheet extends StatelessWidget {
  const MapSearchSheet(
      {super.key,
      required this.results,
      required this.select,
      required this.loading,
      required this.onDismiss,
      this.onRetry,
      this.location,
      this.desktop = false});
  final List<KubusSearchResult> results;
  final ValueChanged<KubusSearchResult> select;
  final VoidCallback onDismiss;
  final VoidCallback? onRetry;
  final LatLng? location;
  final bool loading, desktop;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final l = AppLocalizations.of(context)!;
    final c = KubusFamilyColors.of(context);
    final headings = [
      l.communitySearchTypePlaces,
      desktop ? l.mapSearchArtworks : l.exhibitionCreatorWorksStep,
      l.mapSearchPeople,
      l.mapMarkerTypeEvents
    ];
    int group(KubusSearchResult r) => switch (r.kind) {
          KubusSearchResultKind.profile => 2,
          KubusSearchResultKind.artwork ||
          KubusSearchResultKind.collection ||
          KubusSearchResultKind.exhibition =>
            1,
          KubusSearchResultKind.event => 3,
          _ => 0
        };
    Widget row(KubusSearchResult r) {
      final distance = location != null && r.position != null
          ? const Distance().as(LengthUnit.Meter, location!, r.position!)
          : null;
      return MapResultRow(
          title: r.label,
          detail: r.detail?.trim().isNotEmpty == true
              ? r.detail!
              : r.subtitleText(l),
          person: group(r) == 2,
          identityResult: (r.kind == KubusSearchResultKind.profile ||
                  r.kind == KubusSearchResultKind.institution)
              ? r
              : null,
          compact: desktop,
          cover: r.previewImageUrl ?? r.avatarUrl,
          color: switch (r.kind) {
            KubusSearchResultKind.profile => null,
            KubusSearchResultKind.exhibition =>
              KubusColorRoles.of(context).exhibition,
            KubusSearchResultKind.event => c.artMember,
            KubusSearchResultKind.institution =>
              KubusColorRoles.of(context).statGreen,
            _ => c.kubusMember
          },
          distance: distance == null
              ? null
              : distance >= 1000
                  ? l.commonDistanceKm((distance / 1000).toStringAsFixed(1))
                  : l.commonDistanceM(distance.round()),
          onTap: () => select(r));
    }

    return MapOverlayBlocker(
        child: SizedBox.expand(
            child: KubusOffsetBlock(
                child: SingleChildScrollView(
                    primary: false,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(21, desktop ? 21 : 34, 21, 34),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (results.isEmpty || onRetry != null)
                            KubusSquareTitle(
                                title: l.mapTutorialStepSearchTitle, square: 8),
                          if (onRetry != null)
                            MapRequestFailure(retry: onRetry!),
                          if (results.isEmpty && onRetry == null) ...[
                            Semantics(
                                liveRegion: true,
                                child: Text(
                                    loading
                                        ? l.commonLoading
                                        : l.mapNoSuggestions,
                                    style: type.body)),
                            if (!loading)
                              TextButton(
                                  onPressed: onDismiss,
                                  child:
                                      Text(l.commonClose, style: type.control)),
                          ],
                          if (results.isNotEmpty) ...[
                            if (desktop)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 21),
                                  child: Text(
                                      l.mapSearchResultSummary(results.length),
                                      style: type.smallStrong
                                          .copyWith(color: c.secondary))),
                            for (final (i, heading) in headings.indexed)
                              if (results.any((r) => group(r) == i)) ...[
                                Text(heading,
                                    style: desktop
                                        ? type.smallStrong
                                        : type.rowTitle.copyWith(
                                            fontSize: 21, height: 25 / 21)),
                                SizedBox(height: desktop ? 8 : 13),
                                Column(spacing: desktop ? 16 : 13, children: [
                                  for (final r
                                      in results.where((r) => group(r) == i))
                                    row(r)
                                ]),
                                SizedBox(height: desktop ? 29 : 21),
                              ],
                          ]
                        ])))));
  }
}
