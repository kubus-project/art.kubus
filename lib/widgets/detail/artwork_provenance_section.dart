import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../kubus_snackbar.dart';

/// A compact, readable register for image credits associated with an artwork.
///
/// These fields describe the image, not the cultural creator of the artwork.
/// Source identifiers and record contributors are omitted until the artwork
/// presentation contract exposes those semantics explicitly.
class ArtworkProvenanceSection extends StatelessWidget {
  const ArtworkProvenanceSection(
      {this.compact = false,
      required this.artwork,
      this.galleryUrl,
      this.galleryIndex,
      super.key});

  final bool compact;
  final Artwork artwork;

  /// Exact index in [Artwork.galleryUrls] when the picture came from its
  /// gallery. A null index identifies the record's own cover.
  final int? galleryIndex;

  /// Legacy URL selector for callers without source-index information.
  final String? galleryUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    if (!artwork.canUsePublicMedia || artwork.mediaPreview != null) {
      return const SizedBox.shrink();
    }
    final cover = galleryUrl == null && galleryIndex == null;
    final sourceGalleryUrl = galleryIndex != null &&
            galleryIndex! >= 0 &&
            galleryIndex! < artwork.galleryUrls.length
        ? artwork.galleryUrls[galleryIndex!]
        : galleryUrl;
    final key = ArtworkMediaResolver.photoKey(
      sourceGalleryUrl ?? ArtworkMediaResolver.detailCover(artwork),
    );
    final primary = cover &&
        key != null &&
        key ==
            ArtworkMediaResolver.photoKey(
              ArtworkMediaResolver.resolveCover(artwork: artwork),
            );
    final photo = galleryIndex != null
        ? _galleryPhotoAt(galleryIndex!)
        : cover
            ? null
            : artwork.galleryMeta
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
    final note = (compact ? primary : cover)
        ? _clean(artwork.metadata?['attributionNote'])
        : null;

    if (compact) {
      final type = KubusFamilyType.of(context);
      bool link(String? text) {
        final uri = Uri.tryParse(text ?? '');
        return uri != null &&
            uri.host.isNotEmpty &&
            ['https', 'http'].contains(uri.scheme);
      }

      final combined =
          creator != null && source != null && !link(creator) && !link(source);
      final fields = <(String, String)>[
        if (_clean(photo?['caption']) case final caption?) ('', caption),
        if (combined)
          ('', l10n.workPhotoVia(creator, source))
        else ...[
          if (creator != null)
            ('', link(creator) ? creator : l10n.workPhotoBy(creator)),
          if (source != null) (l10n.workPhotoSource, source)
        ],
        if (license != null) (l10n.workPhotoLicence, license),
        if (credit != null &&
            credit != creator &&
            credit != license &&
            credit != [creator, license].whereType<String>().join(' / '))
          (l10n.workPhotoCredit, credit),
        if (note != null) ('', note),
        if (license != null ||
            credit != null ||
            !cover && (creator != null || source != null))
          ('', l10n.workPhotoScope)
      ];
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (label, value) in fields)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: link(value)
                  ? InkWell(
                      onTap: () async {
                        bool opened = false;
                        try {
                          opened = await launchUrl(Uri.parse(value),
                              mode: LaunchMode.externalApplication);
                        } catch (_) {}
                        if (!opened && context.mounted) {
                          ScaffoldMessenger.of(context).showKubusSnackBar(
                              SnackBar(content: Text(l10n.workOpenFailed)));
                        }
                      },
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Text(
                              [if (label.isNotEmpty) label, value].join(' '),
                              semanticsLabel: l10n.workOpenExternal(value),
                              style: type.link)))
                  : Text([if (label.isNotEmpty) label, value].join(' '),
                      style: type.small))
      ]);
    }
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

  Map<String, dynamic>? _galleryPhotoAt(int index) {
    if (index < 0 || index >= artwork.galleryUrls.length) return null;
    final key = ArtworkMediaResolver.photoKey(artwork.galleryUrls[index]);
    if (index < artwork.galleryMeta.length) {
      final candidate = artwork.galleryMeta[index];
      final candidateKey =
          ArtworkMediaResolver.photoKey(_clean(candidate['url']));
      if (candidateKey == null || candidateKey == key) return candidate;
    }
    if (key == null) return null;
    final occurrence = artwork.galleryUrls
        .take(index)
        .where((url) => ArtworkMediaResolver.photoKey(url) == key)
        .length;
    final matches = artwork.galleryMeta
        .where((entry) =>
            ArtworkMediaResolver.photoKey(_clean(entry['url'])) == key)
        .toList(growable: false);
    return occurrence < matches.length ? matches[occurrence] : null;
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
