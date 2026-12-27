import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_distance_format.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_square_title.dart';
import '../map_overlay_blocker.dart';
import '../search/kubus_search_result.dart';
import '../search/kubus_search_result_fallback.dart';
import '../search/kubus_search_result_portrait.dart';
import '../search/kubus_search_result_row.dart';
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
      this.compact = false,
      this.placeholder});
  final String title, detail;
  final String? cover, distance;
  final Widget? extra, byline;
  final VoidCallback onTap;
  final FocusNode? focus;
  final Color? color;
  final bool person, compact;
  final KubusSearchResult? identityResult;

  /// What stands where there is no picture; the picture ground if null.
  final Widget? placeholder;
  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final url = MediaUrlResolver.resolveDisplayUrl(cover, maxWidth: 256);
    final thumb = placeholder ??
        ColoredBox(color: person ? colors.photoAlt : colors.photo);
    final size = person || compact ? 55.0 : 77.0;
    final identity = identityResult;
    return MapOverlayBlocker(
        child: KubusSearchResultRow(
            title: title,
            detail: detail,
            onTap: onTap,
            byline: byline,
            focus: focus,
            color: color,
            distance: distance,
            extra: extra,
            person: person,
            size: size,
            leading: identity != null &&
                    (identity.kind == KubusSearchResultKind.profile ||
                        identity.kind == KubusSearchResultKind.institution)
                ? KubusSearchResultPortrait(
                    result: identity, size: size, flat: true)
                : url == null
                    ? thumb
                    : KubusCachedImage(
                        imageUrl: url,
                        width: size,
                        height: size,
                        fit: BoxFit.cover,
                        placeholderBuilder: (_) => thumb,
                        errorBuilder: (_, __, ___) => thumb)));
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
      final detail = r.kind == KubusSearchResultKind.event
          ? r.eventDetailText(l)
          : r.detail?.trim() ?? '';
      final distance = location != null && r.position != null
          ? const Distance().as(LengthUnit.Meter, location!, r.position!)
          : null;
      return MapResultRow(
          title: r.label,
          detail: detail.isNotEmpty ? detail : r.subtitleText(l),
          person: group(r) == 2,
          placeholder: switch (r.kind) {
            KubusSearchResultKind.artwork ||
            KubusSearchResultKind.event ||
            KubusSearchResultKind.exhibition =>
              KubusSearchResultFallback(result: r),
            _ => null
          },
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
          distance: distance == null ? null : formatDistanceMeters(l, distance),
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
                              KubusFlatLink(
                                  onPressed: onDismiss, label: l.commonClose),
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
