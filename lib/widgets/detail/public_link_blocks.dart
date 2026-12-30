import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/public_entry_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/institution_navigation.dart';
import '../../utils/user_profile_navigation.dart';
import 'detail_shell_sections.dart';
import 'detail_shell_tokens.dart';
import '../common/kubus_stock_icon.dart';

/// Most rows one link block shows (contract 3.2).
const int kPublicLinkBlockLimit = 6;

/// One public record in a link block: its title, an optional line, and the relative address the server built for
/// it (`presentation.links`, contract 7.7). A city row also carries the city's own institutions and artworks.
class PublicLinkItem {
  const PublicLinkItem({
    required this.title,
    required this.url,
    this.subtitle,
    this.institutions = const <PublicLinkItem>[],
    this.artworks = const <PublicLinkItem>[],
  });

  final String title;
  final String url;
  final String? subtitle;
  final List<PublicLinkItem> institutions;
  final List<PublicLinkItem> artworks;

  /// Parses one server row. A malformed row is dropped, never shown.
  static PublicLinkItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = _text(raw['title']) ?? _text(raw['name']);
    final url = _relativeUrl(raw['url']);
    if (title == null || url == null) return null;
    return PublicLinkItem(
      title: title,
      url: url,
      subtitle: _text(raw['subtitle']),
    );
  }

  /// Parses the `city` object: its name and address, with its own block. The row is kept even when the block holds no
  /// rows: the server page always links the city (contract 3.2), and the city sheet says that nothing is listed.
  static PublicLinkItem? cityFromJson(Object? raw) {
    final city = fromJson(raw);
    if (city == null || raw is! Map) return null;
    final block = raw['block'];
    final institutions = block is Map
        ? _publicLinkRows(block['institutions'])
        : const <PublicLinkItem>[];
    final artworks = block is Map
        ? _publicLinkRows(block['artworks'])
        : const <PublicLinkItem>[];
    return PublicLinkItem(
      title: city.title,
      url: city.url,
      institutions: institutions,
      artworks: artworks,
    );
  }

  static String? _text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Only same-origin paths: a single leading slash, no control characters, no backslash.
  static String? _relativeUrl(Object? value) {
    final url = _text(value);
    if (url == null || !url.startsWith('/') || url.startsWith('//')) {
      return null;
    }
    if (url.contains('\\') || RegExp(r'[\u0000-\u001F\u007F]').hasMatch(url)) {
      return null;
    }
    return url;
  }
}

/// One heading and its rows, in page order.
class PublicLinkSection {
  const PublicLinkSection({required this.heading, required this.items});

  final String heading;
  final List<PublicLinkItem> items;
}

/// The artwork page blocks, in contract 3.2 order. The author line already names the artist and links to the
/// profile, so the artist row is not repeated.
List<PublicLinkSection> publicArtworkLinkSections({
  required Map<String, dynamic>? links,
  required AppLocalizations l10n,
}) {
  final city =
      links == null ? null : PublicLinkItem.cityFromJson(links['city']);
  return _sections([
    (l10n.publicLinksCity, [if (city != null) city]),
    (l10n.publicLinksNearbyArtworks, _rows(links, 'nearbyArtworks')),
    (l10n.publicLinksMoreByArtist, _rows(links, 'moreByArtist')),
    (
      l10n.publicLinksInstitutionsWithArtwork,
      _rows(links, 'institutionsWithArtwork'),
    ),
    (l10n.publicLinksNearbyInstitutions, _rows(links, 'nearbyInstitutions')),
  ]);
}

/// The institution page blocks, in contract 3.2 order.
List<PublicLinkSection> publicInstitutionLinkSections({
  required Map<String, dynamic>? links,
  required AppLocalizations l10n,
}) {
  final city =
      links == null ? null : PublicLinkItem.cityFromJson(links['city']);
  return _sections([
    (l10n.publicLinksCity, [if (city != null) city]),
    (
      l10n.publicLinksOtherInstitutionsInCity,
      _rows(links, 'sameCityInstitutions'),
    ),
    (l10n.publicLinksArtworksHere, _rows(links, 'artworksHere')),
    (l10n.publicLinksNearbyArtworks, _rows(links, 'nearbyArtworks')),
  ]);
}

List<PublicLinkItem> _rows(Map<String, dynamic>? links, String key) {
  if (links == null) return const <PublicLinkItem>[];
  return _publicLinkRows(links[key]);
}

/// The first [kPublicLinkBlockLimit] well-formed rows of one server list.
List<PublicLinkItem> _publicLinkRows(Object? raw) {
  if (raw is! List) return const <PublicLinkItem>[];
  final items = <PublicLinkItem>[];
  for (final row in raw) {
    final item = PublicLinkItem.fromJson(row);
    if (item != null) items.add(item);
    if (items.length == kPublicLinkBlockLimit) break;
  }
  return List<PublicLinkItem>.unmodifiable(items);
}

List<PublicLinkSection> _sections(
  List<(String, List<PublicLinkItem>)> lists,
) {
  return [
    for (final (heading, items) in lists)
      if (items.isNotEmpty) PublicLinkSection(heading: heading, items: items),
  ];
}

/// The link blocks the takeover holds for this exact entity, or null when there are none. A route rendered without
/// the takeover provider (tests, embeds) has none.
Map<String, dynamic>? publicLinksForEntity(
  BuildContext context, {
  required String type,
  required String id,
}) {
  try {
    return context
        .read<PublicEntityTakeoverProvider>()
        .publicLinksForCanonicalPath(
          type: type,
          id: id,
          pathname: PublicEntryNavigation.instance.browserUri.path,
        );
  } catch (_) {
    return null;
  }
}

/// Opens a server-built address inside the app: artworks, institutions and profiles open their screens, and a city
/// opens its own block. Other addresses do nothing.
Future<void> openPublicLinkItem(
    BuildContext context, PublicLinkItem item) async {
  final segments = Uri.tryParse(item.url)?.pathSegments ?? const <String>[];
  if (segments.length != 3) return;
  final id = segments[2];
  if (id.isEmpty) return;
  switch (segments[1]) {
    case 'artworks' || 'umetnine':
      await openArtwork(context, id);
    case 'institutions' || 'institucije':
      await InstitutionNavigation.open(
        context,
        institutionId: id,
        recordOnly: true,
      );
    case 'profiles' || 'profili':
      await UserProfileNavigation.open(context, userId: id);
    case 'cities' || 'mesta':
      if (!context.mounted) return;
      await showPublicCityBlock(context, item);
  }
}

/// The city block: the institutions and artworks of one city, opened from a city row.
Future<void> showPublicCityBlock(BuildContext context, PublicLinkItem city) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final l10n = AppLocalizations.of(sheetContext)!;
      final sections = <PublicLinkSection>[
        if (city.institutions.isNotEmpty)
          PublicLinkSection(
            heading: l10n.publicLinksCityInstitutions,
            items: city.institutions,
          ),
        if (city.artworks.isNotEmpty)
          PublicLinkSection(
            heading: l10n.publicLinksCityArtworks,
            items: city.artworks,
          ),
      ];
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            DetailSpacing.lg,
            0,
            DetailSpacing.lg,
            DetailSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                city.title,
                style: DetailTypography.screenTitle(sheetContext),
              ),
              const SizedBox(height: DetailSpacing.lg),
              if (sections.isEmpty)
                Text(
                  l10n.publicLinksCityEmpty,
                  style: DetailTypography.body(sheetContext),
                )
              else
                PublicLinkBlocks(
                  sections: sections,
                  onOpen: (item) {
                    Navigator.of(sheetContext).pop();
                    unawaited(openPublicLinkItem(context, item));
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The link blocks of a public entity page: headed sections of plain rows, each row opening its record in the app.
class PublicLinkBlocks extends StatelessWidget {
  const PublicLinkBlocks({
    super.key,
    required this.sections,
    required this.onOpen,
  });

  final List<PublicLinkSection> sections;
  final ValueChanged<PublicLinkItem> onOpen;

  @override
  Widget build(BuildContext context) {
    if (sections.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < sections.length; index++) ...[
          if (index > 0) const SizedBox(height: DetailSpacing.cardGap),
          DetailSection(
            title: sections[index].heading,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in sections[index].items)
                  _PublicLinkRow(item: item, onOpen: onOpen),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PublicLinkRow extends StatelessWidget {
  const _PublicLinkRow({required this.item, required this.onOpen});

  final PublicLinkItem item;
  final ValueChanged<PublicLinkItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = item.subtitle;
    return Semantics(
      button: true,
      label: subtitle == null ? item.title : '${item.title}, $subtitle',
      child: InkWell(
        onTap: () => onOpen(item),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: DetailSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: DetailTypography.cardTitle(context).copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: DetailTypography.caption(context),
                        ),
                    ],
                  ),
                ),
                KubusStockIcon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
