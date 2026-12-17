import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';

/// A compact, readable register for image credits associated with an artwork.
///
/// These fields describe the image, not the cultural creator of the artwork.
/// Source identifiers and record contributors are omitted until the artwork
/// presentation contract exposes those semantics explicitly.
class ArtworkProvenanceSection extends StatelessWidget {
  const ArtworkProvenanceSection(
      {required this.artwork, this.galleryUrl, super.key});

  final Artwork artwork;
  final String? galleryUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    if (!artwork.canUsePublicMedia || artwork.mediaPreview != null) {
      return const SizedBox.shrink();
    }
    final cover = galleryUrl == null;
    final key = ArtworkMediaResolver.photoKey(
      galleryUrl ?? ArtworkMediaResolver.detailCover(artwork),
    );
    // A promoted gallery photo is not the record's original cover.
    final primary = cover &&
        key != null &&
        key ==
            ArtworkMediaResolver.photoKey(
              ArtworkMediaResolver.resolveCover(artwork: artwork),
            );
    final photo = artwork.galleryMeta
        .where((entry) =>
            key != null &&
            ArtworkMediaResolver.photoKey(_clean(entry['url'])) == key)
        .firstOrNull;
    String? field(String name, String legacy, String? fallback) =>
        _clean(photo?[name]) ??
        _clean(photo?[legacy]) ??
        (primary ? _clean(fallback) : null);
    final creator = field('author', 'imageAuthor', artwork.imageAuthor);
    final license = field('license', 'imageLicense', artwork.imageLicense);
    final credit =
        field('creditText', 'imageAttribution', artwork.imageAttribution);
    final source =
        field('sourceUrl', 'imageSourceUrl', artwork.imageSourceUrl) ??
            _clean(photo?['sourceRevisionUrl']);
    final note = cover ? _clean(artwork.metadata?['attributionNote']) : null;
    if (creator == null &&
        license == null &&
        credit == null &&
        source == null) {
      return note == null
          ? const SizedBox.shrink()
          : Text(note,
              style: KubusTypography.content(
                  color: roles.foreground, fontSize: 14));
    }

    final rows = <(String, String)>[
      if (creator != null) (l10n.artworkProvenanceImageCreator, creator),
      if (license != null) (l10n.artworkProvenanceLicense, license),
      if (credit != null &&
          credit != creator &&
          credit != license &&
          credit != [creator, license].whereType<String>().join(' / '))
        (l10n.artworkProvenanceCredit, credit),
      if (source != null) (l10n.artworkProvenanceSource, source),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note != null)
          Text(note,
              style: KubusTypography.content(
                  color: roles.foreground, fontSize: 14)),
        const SizedBox(height: KubusSpacing.lg),
        Text(
          l10n.subjectActionsProvenanceHeading,
          style: KubusTextStyles.sectionTitle.copyWith(color: roles.foreground),
        ),
        const SizedBox(height: KubusSpacing.sm),
        Divider(height: 1, thickness: 1, color: roles.rule),
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.only(top: KubusSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 116,
                  child: Text(
                    label,
                    style: KubusTypography.content(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: roles.foregroundMuted,
                    ),
                  ),
                ),
                const SizedBox(width: KubusSpacing.sm),
                Expanded(
                  child: _ProvenanceValue(value: value, roles: roles),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String? _clean(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }
}

class _ProvenanceValue extends StatelessWidget {
  const _ProvenanceValue({required this.value, required this.roles});

  final String value;
  final KubusColorRoles roles;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(value);
    final safeUri = uri != null &&
            uri.hasAuthority &&
            (uri.scheme == 'http' || uri.scheme == 'https')
        ? uri
        : null;
    final style = KubusTypography.content(
      fontSize: 14,
      color: safeUri == null ? roles.foreground : roles.active,
      height: 1.4,
    );
    return InkWell(
      onTap: safeUri == null
          ? null
          : () => launchUrl(safeUri, mode: LaunchMode.externalApplication),
      child: Text(
        value,
        style: safeUri == null
            ? style
            : style.copyWith(decoration: TextDecoration.underline),
      ),
    );
  }
}
