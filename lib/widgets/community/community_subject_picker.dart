import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/community_subject.dart';
import '../../models/exhibition.dart';
import '../../models/artwork.dart';
import '../../providers/collections_provider.dart';
import '../../providers/community_subject_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/backend_api_service.dart';
import '../../utils/creator_display_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/page_progress.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../common/kubus_problem_line.dart';
import '../common/kubus_sheet.dart';
import '../creator/flat/creator_fields.dart';
import '../home/home_parts.dart' show HomeChoices, HomeLink;
import '../inline_loading.dart';

class CommunitySubjectSelection {
  final CommunitySubjectPreview? preview;
  final bool cleared;

  const CommunitySubjectSelection({this.preview, this.cleared = false});
}

class CommunitySubjectPicker {
  CommunitySubjectPicker._();

  /// [current] is the subject that is linked now, shown on top with its
  /// "Remove" link. A caller that only knows the kind passes [initialType].
  static Future<CommunitySubjectSelection?> pick(
    BuildContext context, {
    String? initialType,
    CommunitySubjectPreview? current,
  }) {
    final search = TextEditingController();
    return showKubusSheet<CommunitySubjectSelection>(
      context: context,
      title: AppLocalizations.of(context)!.communitySubjectSelectTitle,
      builder: (_) => KubusDisposedWithSheet(
        onDispose: search.dispose,
        child: _CommunitySubjectPickerContent(
          initialType: initialType,
          current: current,
          search: search,
        ),
      ),
    );
  }
}

class _CommunitySubjectPickerContent extends StatefulWidget {
  const _CommunitySubjectPickerContent({
    required this.search,
    this.initialType,
    this.current,
  });

  final String? initialType;
  final CommunitySubjectPreview? current;
  final TextEditingController search;

  @override
  State<_CommunitySubjectPickerContent> createState() =>
      _CommunitySubjectPickerContentState();
}

class _CommunitySubjectPickerContentState
    extends State<_CommunitySubjectPickerContent> {
  late final List<String> _types;
  final Map<String, Future<List<Map<String, dynamic>>>>
      _institutionSearchCache = {};
  Future<List<Artwork>>? _artworks;
  String? _artworksOf;

  late String _selectedType;
  String _query = '';
  bool _askedForExhibitions = false;
  bool _askedForCollections = false;

  @override
  void initState() {
    super.initState();
    _types = _buildTypes();
    final initial = (widget.initialType ?? '').trim().toLowerCase();
    _selectedType = _types.contains(initial) ? initial : _types.first;
  }

  /// Something is linked now, so there is something to take off.
  bool get _linked =>
      widget.current != null || (widget.initialType ?? '').trim().isNotEmpty;

  List<String> _buildTypes() {
    final types = <String>['artwork'];
    if (AppConfig.isFeatureEnabled('exhibitions')) {
      types.add('exhibition');
    }
    if (AppConfig.isFeatureEnabled('collections')) {
      types.add('collection');
    }
    if (AppConfig.isFeatureEnabled('institutions')) {
      types.add('institution');
    }
    return types;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final subjectProvider = context.read<CommunitySubjectProvider>();
    final current = widget.current;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_linked) ...[
          if (current != null) _SubjectRow(preview: current),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: HomeLink(
              l10n.commonRemove,
              () => Navigator.of(context)
                  .pop(const CommunitySubjectSelection(cleared: true)),
              start: true,
              semanticLabel: l10n.communitySubjectRemoveTooltip,
            ),
          ),
          const SizedBox(height: KubusSpace.s21),
        ],
        HomeChoices(
          [for (final type in _types) _typeLabel(l10n, type)],
          _types.indexOf(_selectedType),
          (index) => setState(() {
            _selectedType = _types[index];
            _query = '';
            widget.search.clear();
          }),
          choiceKeyPrefix: 'subject-kind',
        ),
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.communitySubjectPickerSearchHint,
          controller: widget.search,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _query = value.trim()),
        ),
        const SizedBox(height: KubusSpace.s13),
        _buildSubjectList(context, l10n, subjectProvider),
      ],
    );
  }

  Widget _buildSubjectList(
    BuildContext context,
    AppLocalizations l10n,
    CommunitySubjectProvider subjectProvider,
  ) {
    switch (_selectedType) {
      case 'artwork':
        return _buildArtworkList(context, l10n, subjectProvider);
      case 'exhibition':
        return _buildExhibitionList(context, l10n, subjectProvider);
      case 'collection':
        return _buildCollectionList(context, l10n, subjectProvider);
      case 'institution':
        return _buildInstitutionList(context, l10n, subjectProvider);
      default:
        return const SizedBox.shrink();
    }
  }

  static const Widget _loading = Padding(
    padding: EdgeInsets.symmetric(vertical: KubusSpace.s21),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: InlineLoading.square(size: 24, tileSize: 4),
    ),
  );

  Widget _buildFailed(AppLocalizations l10n, VoidCallback retry) =>
      KubusProblemLine(
        l10n.commonDidNotLoad,
        retryLabel: l10n.commonRetry,
        onRetry: retry,
      );

  Widget _buildRows(
    CommunitySubjectProvider subjectProvider,
    List<CommunitySubjectPreview> previews,
  ) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final preview in previews)
            _SubjectRow(
              preview: preview,
              onTap: () {
                subjectProvider.upsertPreview(preview);
                Navigator.of(context)
                    .pop(CommunitySubjectSelection(preview: preview));
              },
            ),
        ],
      );

  Widget _buildArtworkList(
    BuildContext context,
    AppLocalizations l10n,
    CommunitySubjectProvider subjectProvider,
  ) {
    final profile = context.watch<ProfileProvider>();
    final account = profile.accountKey ?? '';
    // The works of one account are never offered under the next.
    if (account != _artworksOf) {
      _artworksOf = account;
      _artworks = null;
    }
    if (account.isEmpty) {
      return _buildEmptyList(l10n.communitySubjectPickerEmptyArtwork);
    }

    return FutureBuilder<List<Artwork>>(
      key: ValueKey<String>('subject-artworks-$account'),
      // Only public works belong under a post.
      future: _artworks ??= _loadPublicArtworks(account, profile),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _loading;
        }
        if (snapshot.hasError) {
          return _buildFailed(l10n, () => setState(() => _artworks = null));
        }
        final artworks = snapshot.data ?? const <Artwork>[];
        final filtered = _filterByQuery(
          artworks,
          (artwork) => artwork.title,
        );
        if (filtered.isEmpty) {
          return _buildEmptyList(l10n.communitySubjectPickerEmptyArtwork);
        }
        return _buildRows(subjectProvider, [
          for (final artwork in filtered)
            CommunitySubjectPreview(
              ref: CommunitySubjectRef(
                type: 'artwork',
                id: artwork.id,
              ),
              title: artwork.title,
              imageUrl: MediaUrlResolver.resolveDisplayUrl(
                artwork.imageUrl,
              ),
            ),
        ]);
      },
    );
  }

  Future<List<Artwork>> _loadPublicArtworks(
    String account,
    ProfileProvider profile,
  ) async {
    const pageSize = 50;
    const publicLimit = 50;
    final visible = <Artwork>[];
    final seenIds = <String>{};
    var progress = const PageProgress();

    for (var page = 1;
        progress.hasMore && visible.length < publicLimit;
        page++) {
      if (!mounted ||
          _artworksOf != account ||
          (profile.accountKey ?? '') != account) {
        return visible;
      }
      final batch = await BackendApiService().getArtworks(
        mine: true,
        page: page,
        limit: pageSize,
      );
      if (!mounted ||
          _artworksOf != account ||
          (profile.accountKey ?? '') != account) {
        return visible;
      }
      var newItemCount = 0;
      var droppedCount = 0;
      for (final artwork in batch) {
        final id = artwork.id.trim();
        if (id.isEmpty || !seenIds.add(id)) {
          droppedCount++;
          continue;
        }
        newItemCount++;
        if (artwork.canUsePublicMedia) visible.add(artwork);
        if (visible.length == publicLimit) break;
      }
      progress = progress.afterPage(
        succeeded: true,
        returnedCount: batch.length,
        newItemCount: newItemCount,
        droppedCount: droppedCount,
        pageSize: pageSize,
        shortPageEndsList: true,
      );
    }
    return visible;
  }

  Widget _buildExhibitionList(
    BuildContext context,
    AppLocalizations l10n,
    CommunitySubjectProvider subjectProvider,
  ) {
    final provider = context.watch<ExhibitionsProvider>();
    // A record that was opened is not the list, and the owner's draft among
    // them is not a subject of a public post.
    // An empty list is asked for once more each time the picker opens.
    if (!_askedForExhibitions && !provider.isListLoading) {
      _askedForExhibitions = true;
      Future.microtask(provider.ensurePublicList);
    }
    final listed = [
      for (final exhibition in provider.exhibitions)
        if (exhibition.status?.trim().toLowerCase() != 'draft') exhibition,
    ];
    if (provider.isListLoading && listed.isEmpty) return _loading;
    if (listed.isEmpty && provider.error != null) {
      return _buildFailed(l10n, () => unawaited(provider.ensurePublicList()));
    }
    final filtered = _filterByQuery(
      listed,
      (exhibition) => exhibition.title,
    );
    if (filtered.isEmpty) {
      return _buildEmptyList(l10n.communitySubjectPickerEmptyExhibition);
    }
    return _buildRows(subjectProvider, [
      for (final Exhibition exhibition in filtered)
        CommunitySubjectPreview(
          ref: CommunitySubjectRef(type: 'exhibition', id: exhibition.id),
          title: exhibition.title,
          subtitle: exhibition.locationName,
          imageUrl: MediaUrlResolver.resolveDisplayUrl(exhibition.coverUrl),
        ),
    ]);
  }

  Widget _buildCollectionList(
    BuildContext context,
    AppLocalizations l10n,
    CommunitySubjectProvider subjectProvider,
  ) {
    final provider = context.watch<CollectionsProvider>();
    // Asked once each time the picker opens, so a failure is not asked again
    // in a loop.
    if (!_askedForCollections &&
        !provider.listInitialized &&
        !provider.listLoading) {
      _askedForCollections = true;
      Future.microtask(() => provider.loadCollections(refresh: true));
    }
    if (provider.listLoading && provider.collections.isEmpty) return _loading;
    if (provider.collections.isEmpty && provider.listError != null) {
      return _buildFailed(
        l10n,
        () => unawaited(provider.loadCollections(refresh: true)),
      );
    }
    final filtered = _filterByQuery(
      provider.collections,
      (collection) => collection.name,
    );
    if (filtered.isEmpty) {
      return _buildEmptyList(l10n.communitySubjectPickerEmptyCollection);
    }
    return _buildRows(subjectProvider, [
      for (final collection in filtered)
        CommunitySubjectPreview(
          ref: CommunitySubjectRef(type: 'collection', id: collection.id),
          title: collection.name,
          imageUrl: MediaUrlResolver.resolveDisplayUrl(collection.thumbnailUrl),
        ),
    ]);
  }

  Widget _buildInstitutionList(
    BuildContext context,
    AppLocalizations l10n,
    CommunitySubjectProvider subjectProvider,
  ) {
    if (_query.isEmpty) {
      return _buildEmptyList(l10n.communitySubjectPickerSearchPrompt);
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _searchInstitutions(_query),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _loading;
        }
        if (snapshot.hasError) {
          return _buildFailed(
            l10n,
            () => setState(() {
              _institutionSearchCache.remove(_query.toLowerCase());
            }),
          );
        }
        final results = snapshot.data ?? const [];
        final filtered = _filterByQuery(
          results,
          (profile) => (profile['displayName'] ??
                  profile['username'] ??
                  profile['walletAddress'] ??
                  '')
              .toString(),
        );
        final previews = <CommunitySubjectPreview>[];
        for (final profile in filtered) {
          final wallet =
              (profile['walletAddress'] ?? profile['wallet'] ?? '').toString();
          if (wallet.isEmpty) continue;
          final rawUsername = (profile['username'] ?? '').toString().trim();
          final formatted = CreatorDisplayFormat.format(
            fallbackLabel: l10n.commonUnknown,
            displayName:
                (profile['displayName'] ?? profile['display_name'])?.toString(),
            username: rawUsername,
            wallet: wallet,
          );
          final image = profile['coverImageUrl'] ??
              profile['cover_image_url'] ??
              profile['avatar'];
          previews.add(CommunitySubjectPreview(
            ref: CommunitySubjectRef(type: 'institution', id: wallet),
            title: formatted.primary,
            subtitle: formatted.secondary,
            imageUrl: MediaUrlResolver.resolveDisplayUrl(image?.toString()),
          ));
        }
        if (previews.isEmpty) {
          return _buildEmptyList(l10n.communitySubjectPickerEmptyInstitution);
        }
        return _buildRows(subjectProvider, previews);
      },
    );
  }

  Future<List<Map<String, dynamic>>> _searchInstitutions(String query) {
    final normalized = query.trim().toLowerCase();
    return _institutionSearchCache.putIfAbsent(normalized, () async {
      final response = await BackendApiService().search(
        query: query.trim(),
        type: 'profiles',
        limit: 40,
        page: 1,
      );
      if (response['success'] == false) {
        throw StateError('institution search refused');
      }
      final results = response['results'];
      if (results is Map<String, dynamic>) {
        final profiles = results['profiles'];
        if (profiles is List) {
          return profiles
              .whereType<Map>()
              .map((entry) => Map<String, dynamic>.from(entry))
              .where((entry) =>
                  entry['isInstitution'] == true ||
                  entry['is_institution'] == true)
              .toList();
        }
      }
      return const <Map<String, dynamic>>[];
    });
  }

  List<T> _filterByQuery<T>(
    List<T> items,
    String Function(T item) extractor,
  ) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return items;
    return items
        .where((item) => extractor(item).toLowerCase().contains(q))
        .toList();
  }

  Widget _buildEmptyList(String message) => Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
        child: Text(message, style: KubusFamilyType.of(context).body),
      );

  String _typeLabel(AppLocalizations l10n, String type) {
    switch (type) {
      case 'artwork':
        return l10n.commonArtwork;
      case 'exhibition':
        return l10n.commonExhibition;
      case 'collection':
        return l10n.commonCollection;
      case 'institution':
        return l10n.commonInstitution;
      default:
        return type;
    }
  }
}

/// One subject as a ruled row. Without [onTap] it only says what is linked.
class _SubjectRow extends StatelessWidget {
  const _SubjectRow({
    required this.preview,
    this.onTap,
  });

  final CommunitySubjectPreview preview;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final imageUrl = preview.imageUrl;
    final subtitle = (preview.subtitle ?? '').trim();
    final noPicture = ColoredBox(
      color: colors.offset,
      child: Center(
        child: KubusIcon(KubusGlyph.nopicture, size: 21, color: colors.ink),
      ),
    );
    final row = DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.offset, width: 2)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
        child: Row(
          children: [
            SizedBox.square(
              dimension: KubusSpace.s55,
              child: imageUrl != null && imageUrl.isNotEmpty
                  ? Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => noPicture,
                    )
                  : noPicture,
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  KubusFamilyBrandText(
                    preview.title,
                    style: type.rowTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: KubusSpace.s8),
                    KubusFamilyBrandText(
                      subtitle,
                      style: type.smallStrong.copyWith(
                        color: colors.secondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return KubusPressable(
      label: [preview.title, if (subtitle.isNotEmpty) subtitle].join(', '),
      onPressed: onTap,
      focusGap: 0,
      child: row,
    );
  }
}
