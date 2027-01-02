import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/plain_credit.dart';
import '../kubus_snackbar.dart';

/// A compact, readable register for image credits associated with an artwork.
///
/// These fields describe the image, not the cultural creator of the artwork.
/// Source identifiers and record contributors are omitted until the artwork
/// presentation contract exposes those semantics explicitly.
class ArtworkProvenanceSection extends StatelessWidget {
  const ArtworkProvenanceSection(
      {this.compact = false,
      this.runOn = false,
      required this.artwork,
      this.galleryUrl,
      this.galleryIndex,
      super.key});

  final bool compact;

  /// Compact only: person, licence and archive in one line and the source
  /// after it, for a fact that already says "Photo" (R48.3).
  final bool runOn;

  /// Whether the compact form has anything to say about this picture.
  bool hasCompactCredit(int? index) =>
      artwork.canUsePublicMedia &&
      artwork.mediaPreview == null &&
      (_identity(index) != (null, null, null, null) ||
          _clean(artwork.metadata?['attributionNote']) != null);
  final Artwork artwork;

  /// Exact index in [Artwork.galleryUrls] when the picture came from its
  /// gallery. A null index identifies the record's own cover.
  final int? galleryIndex;

  /// Legacy URL selector for callers without source-index information.
  final String? galleryUrl;

  /// True when the picture at [galleryIndex] names the same person, licence
  /// and source as the cover, so its credit need not be written a second time.
  bool repeatsCoverCredit(int? galleryIndex, {required int? coverIndex}) {
    final of = _identity(galleryIndex);
    return of != (null, null, null, null) && of == _identity(coverIndex);
  }

  (String?, String?, String?, String?) _identity(int? index) {
    final photo = index == null ? null : _galleryPhotoAt(index);
    final primary = index == null &&
        ArtworkMediaResolver.photoKey(
                ArtworkMediaResolver.detailCover(artwork)) ==
            ArtworkMediaResolver.photoKey(
                ArtworkMediaResolver.resolveCover(artwork: artwork));
    return _resolvedPhotoCredit(photo, primary: primary);
  }

  (String?, String?, String?, String?) _resolvedPhotoCredit(
    Map<String, dynamic>? photo, {
    required bool primary,
  }) {
    String? raw(String name, String legacy) =>
        _clean(photo?[name]) ?? _clean(photo?[legacy]);
    String? credit(String name, String legacy, String? coverCredit) {
      final value = raw(name, legacy);
      if (value != null) return plainCredit(value);
      return primary ? coverCredit : null;
    }

    final creator = credit('author', 'imageAuthor', artwork.imageAuthor);
    final attribution =
        credit('creditText', 'imageAttribution', artwork.imageAttribution);
    final license = raw('license', 'imageLicense') ??
        (primary ? _clean(artwork.imageLicense) : null);
    final source = raw('sourceUrl', 'imageSourceUrl') ??
        (primary ? _clean(artwork.imageSourceUrl) : null) ??
        _clean(photo?['sourceRevisionUrl']);
    return (
      creator,
      license,
      source,
      attribution == null ||
              creator != null && _creditNamesCreator(attribution, creator)
          ? null
          : attribution,
    );
  }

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
    final (creator, license, source, credit) =
        _resolvedPhotoCredit(photo, primary: primary);
    var note = (compact ? primary : cover)
        ? _clean(artwork.metadata?['attributionNote'])
        : null;
    if (note != null && _noteRepeats(note, credit)) note = null;
    final sameCreditPerson = creator != null &&
        credit != null &&
        _creditNamesCreator(credit, creator);
    // What the credit adds to the person and licence already named.
    final more = credit == null || sameCreditPerson
        ? null
        : _creditRest(credit, creator, license, source);

    if (compact) {
      final type = KubusFamilyType.of(context);
      final compactStyle = type.small.copyWith(
        fontSize: 15,
        height: 21 / 15,
        letterSpacing: 0,
      );
      // A source is named, not done: the words of the line, underlined.
      final active = KubusFamilyColors.of(context).active;
      final compactLinkStyle = compactStyle.copyWith(
        color: active,
        decoration: TextDecoration.underline,
        decorationColor: active,
      );
      bool link(String? text) {
        final uri = Uri.tryParse(text ?? '');
        return uri != null &&
            uri.host.isNotEmpty &&
            ['https', 'http'].contains(uri.scheme);
      }

      // The site is named, the address stays with the link.
      Widget openLink(String address, {String label = ''}) => InkWell(
          onTap: () async {
            bool opened = false;
            try {
              opened = await launchUrl(Uri.parse(address),
                  mode: LaunchMode.externalApplication);
            } catch (_) {
              // The localized open-failed message below reports this result.
            }
            if (!opened && context.mounted) {
              ScaffoldMessenger.of(context).showKubusSnackBar(
                  SnackBar(content: Text(l10n.workOpenFailed)));
            }
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                [if (label.isNotEmpty) label, siteName(address)].join(' '),
                semanticsLabel: l10n.workOpenExternal(address),
                style: compactLinkStyle,
              ),
            ),
          ));

      final combined =
          creator != null && source != null && !link(creator) && !link(source);
      if (runOn) {
        final said = [creator, source, license, more]
            .whereType<String>()
            .where((text) => !link(text));
        return Wrap(
          spacing: 13,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final text in [
              if (_clean(photo?['caption']) case final caption?) caption,
              // A line never begins with the dot.
              if (said.isNotEmpty) said.join('\u00a0\u00b7 '),
              if (note != null) note,
            ])
              Text(text, style: compactStyle),
            for (final address in {creator, source}
                .whereType<String>()
                .where((text) => link(text)))
              openLink(address),
          ],
        );
      }
      final fields = <(String, String)>[
        if (_clean(photo?['caption']) case final caption?) ('', caption),
        if (combined)
          ('', l10n.workPhotoVia(creator, source))
        else ...[
          if (creator != null)
            (
              '',
              // A creator that is only a link stays a link, unless the credit
              // names the same one.
              link(creator) && !sameCreditPerson
                  ? creator
                  : l10n.workPhotoBy(creator)
            ),
          if (source != null) (l10n.workPhotoSource, source)
        ],
        if (license != null) (l10n.workPhotoLicence, license),
        if (more != null) (l10n.workPhotoCredit, more),
        if (note != null) ('', note),
        // A licence always says what it covers. Without one, a plain credit of
        // the person already named needs no more.
        if (license != null ||
            !sameCreditPerson &&
                (credit != null ||
                    !cover && (creator != null || source != null)))
          ('', l10n.workPhotoScope)
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (label, value) in fields)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: link(value)
                  ? openLink(value, label: label)
                  : Text([if (label.isNotEmpty) label, value].join(' '),
                      style: compactStyle),
            ),
        ],
      );
    }
    if (creator == null &&
        license == null &&
        credit == null &&
        source == null) {
      return note == null
          ? const SizedBox.shrink()
          : Text(note,
              style: KubusTypography.content(
                  color: roles.foreground, fontSize: 15));
    }

    final rows = <(String, String)>[
      if (creator != null) (l10n.artworkProvenanceImageCreator, creator),
      if (license != null) (l10n.artworkProvenanceLicense, license),
      if (credit != null &&
          !sameCreditPerson &&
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
                  color: roles.foreground, fontSize: 15)),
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
                      fontSize: 15,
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

  /// The note says nothing of its own when it is the app's sentence about the
  /// photograph, in either language, or the credit again.
  static bool _noteRepeats(String note, String? credit) {
    String plain(String text) =>
        text.trim().toLowerCase().replaceFirst(RegExp(r'\.+$'), '');
    final said = plain(note);
    return credit != null && said == plain(credit) ||
        AppLocalizations.supportedLocales.any((locale) =>
            said == plain(lookupAppLocalizations(locale).workPhotoScope));
  }

  static final RegExp _creditPrefix = RegExp(
    r'^(?:credit\s+)?(?:photo|photography|fotografija|foto)(?:\s+(?:by|od))?\s*[:\-]?\s*',
    caseSensitive: false,
  );

  static bool _creditNamesCreator(String credit, String creator) =>
      credit.trim().replaceFirst(_creditPrefix, '').trim().toLowerCase() ==
      creator.trim().toLowerCase();

  /// "Photo: Ana Novak / CC BY 2.0 (Wikimedia Commons)" beside its own person
  /// and licence only adds the archive. A credit of any other form stays whole.
  static String? _creditRest(
      String credit, String? creator, String? license, String? source) {
    var rest = credit.trim().replaceFirst(_creditPrefix, '').trim();
    var took = false;
    for (final said in [creator, license].whereType<String>()) {
      // Only as words of its own: "CC BY" is not the start of "CC BY-SA 4.0".
      final at = RegExp(
        r'(?<![\p{L}\p{N}]|[\p{L}\p{N}][-.])' +
            RegExp.escape(said) +
            r'(?![\p{L}\p{N}]|[-.][\p{L}\p{N}])',
        caseSensitive: false,
        unicode: true,
      ).firstMatch(rest);
      if (at == null) continue;
      rest = rest.replaceRange(at.start, at.end, ' ');
      took = true;
    }
    if (!took) return credit;
    rest = rest
        .replaceAll(RegExp(r'\s*[/|\u00b7,;]\s*(?=[/|\u00b7,;()]|$)'), ' ')
        .replaceAll(RegExp(r'\([\s/|\u00b7,;]+'), '(')
        .replaceAll(RegExp(r'\(\s*\)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(' )', ')')
        .replaceAll(RegExp(r'^[\s/|\u00b7,;:.\-]+|[\s/|\u00b7,;:.\-]+$'), '')
        .replaceFirstMapped(RegExp(r'^\(([^()]*)\)$'), (m) => m[1]!);
    if ('('.allMatches(rest).length != ')'.allMatches(rest).length) {
      return credit;
    }
    return rest.isEmpty || rest.toLowerCase() == source?.toLowerCase()
        ? null
        : rest;
  }

  /// "wikidata.org" for an address on it.
  static String siteName(String address) =>
      Uri.parse(address).host.replaceFirst(RegExp(r'^www\.'), '');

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
      fontSize: 15,
      color: safeUri == null ? roles.foreground : roles.active,
      height: 1.4,
    );
    if (safeUri == null) return Text(value, style: style);
    return InkWell(
      onTap: () => launchUrl(safeUri, mode: LaunchMode.externalApplication),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            value,
            style: style.copyWith(decoration: TextDecoration.underline),
          ),
        ),
      ),
    );
  }
}
