import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/community_subject.dart';
import '../../models/exhibition.dart';
import '../../providers/collections_provider.dart';
import '../../providers/community_subject_provider.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/backend_api_service.dart';
import '../../utils/creator_display_format.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/search_suggestions.dart';
import '../../utils/media_url_resolver.dart';
import '../common/keyboard_inset_padding.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_pressable.dart';
import '../inline_loading.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../glass_components.dart';

class CommunitySubjectSelection {
  final CommunitySubjectPreview? preview;
  final bool cleared;

  const CommunitySubjectSelection({this.preview, this.cleared = false});
}

class CommunitySubjectPicker {
  CommunitySubjectPicker._();

  static Future<CommunitySubjectSelection?> pick(
    BuildContext context, {
    String? initialType,
  }) async {
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final content = _CommunitySubjectPickerContent(initialType: initialType);

    return showAccountModalBottomSheet<CommunitySubjectSelection>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => KeyboardInsetPadding(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  isDesktop ? 720 : MediaQuery.of(sheetContext).size.width,
              maxHeight: isDesktop
                  ? 720
                  : MediaQuery.of(sheetContext).size.height * 0.75,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(sheetContext).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(KubusRadius.xl),
                ),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class _CommunitySubjectPickerContent extends StatefulWidget {
  const _CommunitySubjectPickerContent({this.initialType});

  final String? initialType;

  @override
  State<_CommunitySubjectPickerContent> createState() =>
      _CommunitySubjectPickerContentState();
}

class _CommunitySubjectPickerContentState
    extends State<_CommunitySubjectPickerContent> {
  late final List<String> _types;
  final Map<String, Future<List<Map<String, dynamic>>>>
      _institutionSearchCache = {};

  late String _selectedType;
  String _query = '';
  bool _askedForExhibitions = false;

  @override
  void initState() {
    super.initState();
    _types = _buildTypes();
    final initial = (widget.initialType ?? '').trim().toLowerCase();
    _selectedType = _types.contains(initial) ? initial : 'none';
  }

  List<String> _buildTypes() {
    final types = <String>['none', 'artwork'];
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
    final scheme = Theme.of(context).colorScheme;
    final subjectProvider = context.read<CommunitySubjectProvider>();

    return Column(
      children: [
        Container(
          width: KubusChromeMetrics.sheetHandleWidth,
          height: KubusChromeMetrics.sheetHandleHeight,
          margin: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.outline.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(KubusRadius.xs),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            KubusSpacing.lg,
            KubusSpacing.none,
            KubusSpacing.lg,
            KubusSpacing.sm,
          ),
          child: Row(
            children: [
              Text(
                l10n.communitySubjectPickerTitle,
                style: KubusTextStyles.sheetTitle
                    .copyWith(color: scheme.onSurface),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                color: scheme.onSurface,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.lg),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _types.map((type) {
                final selected = _selectedType == type;
                return Padding(
                  padding: const EdgeInsets.only(right: KubusSpacing.sm),
                  child: ChoiceChip(
                    label: Text(
                      _typeLabel(l10n, type),
                      style: KubusTypography.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurface,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() {
                        _selectedType = type;
                        _query = '';
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: KubusSpacing.sm),
        if (_selectedType == 'none')
          _buildNoneState(context, l10n)
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.lg),
            child: TextField(
              decoration: InputDecoration(
                hintText: l10n.communitySubjectPickerSearchHint,
                prefixIcon: Icon(
                  Icons.search,
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.72),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KubusRadius.lg),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: scheme.primaryContainer.withValues(alpha: 0.4),
              ),
              style: KubusTypography.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onPrimaryContainer),
              cursorColor: scheme.onPrimaryContainer,
              onChanged: (value) => setState(() => _query = value.trim()),
            ),
          ),
          const SizedBox(height: KubusSpacing.sm),
          Expanded(
            child: _buildSubjectList(
              context,
              l10n,
              subjectProvider,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNoneState(BuildContext context, AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.link_off,
                color: scheme.onSurface.withValues(alpha: 0.5)),
            const SizedBox(height: KubusSpacing.sm),
            Text(
              l10n.communitySubjectNoneLabel,
              style: KubusTextStyles.sheetSubtitle.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: KubusSpacing.sm),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context)
                    .pop(const CommunitySubjectSelection(cleared: true));
              },
              style: kubusDestructiveStyle(context),
              child: Text(l10n.commonRemove),
            ),
          ],
        ),
      ),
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

  Widget _buildArtworkList(
    BuildContext context,
    AppLocalizations l10n,
    CommunitySubjectProvider subjectProvider,
  ) {
    final wallet = context.read<WalletProvider>().currentWalletAddress;
    if (wallet == null || wallet.isEmpty) {
      return Center(
        child: Text(
          l10n.communityConnectWalletFirstToast,
          style: KubusTypography.textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
      );
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: BackendApiService()
          .getProfileArtworks(wallet, relationship: 'managed', limit: 50)
          .then<List<Map<String, dynamic>>>((page) => page.items),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: InlineLoading(expand: false));
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              l10n.communitySubjectPickerLoadFailed,
              style: KubusTypography.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          );
        }
        final artworks = snapshot.data ?? const [];
        final filtered = _filterByQuery(
          artworks,
          (item) => (item['title'] ?? '').toString(),
        );
        if (filtered.isEmpty) {
          return _buildEmptyList(l10n.communitySubjectPickerEmptyArtwork);
        }
        return ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: filtered.length,
          separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
          itemBuilder: (ctx, index) {
            final raw = filtered[index];
            final ref = CommunitySubjectRef(
              type: 'artwork',
              id: (raw['id'] ?? raw['artworkId']).toString(),
            );
            final preview = CommunitySubjectPreview(
              ref: ref,
              title: (raw['title'] ?? 'Artwork').toString(),
              imageUrl: MediaUrlResolver.resolveDisplayUrl(
                raw['imageUrl'] ?? raw['coverImage'] ?? raw['cover_image'],
              ),
            );
            return _SubjectRow(
              preview: preview,
              onTap: () {
                subjectProvider.upsertPreview(preview);
                Navigator.of(ctx)
                    .pop(CommunitySubjectSelection(preview: preview));
              },
            );
          },
        );
      },
    );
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
    if (provider.isListLoading && listed.isEmpty) {
      return const Center(child: InlineLoading(expand: false));
    }
    final filtered = _filterByQuery(
      listed,
      (exhibition) => exhibition.title,
    );
    if (filtered.isEmpty) {
      return _buildEmptyList(l10n.communitySubjectPickerEmptyExhibition);
    }
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
      itemBuilder: (ctx, index) {
        final Exhibition exhibition = filtered[index];
        final preview = CommunitySubjectPreview(
          ref: CommunitySubjectRef(type: 'exhibition', id: exhibition.id),
          title: exhibition.title,
          subtitle: exhibition.locationName,
          imageUrl: MediaUrlResolver.resolveDisplayUrl(exhibition.coverUrl),
        );
        return _SubjectRow(
          preview: preview,
          onTap: () {
            subjectProvider.upsertPreview(preview);
            Navigator.of(ctx).pop(CommunitySubjectSelection(preview: preview));
          },
        );
      },
    );
  }

  Widget _buildCollectionList(
    BuildContext context,
    AppLocalizations l10n,
    CommunitySubjectProvider subjectProvider,
  ) {
    final provider = context.watch<CollectionsProvider>();
    if (!provider.listInitialized && !provider.listLoading) {
      Future.microtask(() => provider.loadCollections(refresh: true));
    }
    if (provider.listLoading && provider.collections.isEmpty) {
      return const Center(child: InlineLoading(expand: false));
    }
    final filtered = _filterByQuery(
      provider.collections,
      (collection) => collection.name,
    );
    if (filtered.isEmpty) {
      return _buildEmptyList(l10n.communitySubjectPickerEmptyCollection);
    }
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
      itemBuilder: (ctx, index) {
        final collection = filtered[index];
        final preview = CommunitySubjectPreview(
          ref: CommunitySubjectRef(type: 'collection', id: collection.id),
          title: collection.name,
          imageUrl: MediaUrlResolver.resolveDisplayUrl(collection.thumbnailUrl),
        );
        return _SubjectRow(
          preview: preview,
          onTap: () {
            subjectProvider.upsertPreview(preview);
            Navigator.of(ctx).pop(CommunitySubjectSelection(preview: preview));
          },
        );
      },
    );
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
          return const Center(child: InlineLoading(expand: false));
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              l10n.communitySubjectPickerLoadFailed,
              style: KubusTypography.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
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
        if (filtered.isEmpty) {
          return _buildEmptyList(l10n.communitySubjectPickerEmptyInstitution);
        }
        return ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: filtered.length,
          separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
          itemBuilder: (ctx, index) {
            final profile = filtered[index];
            final wallet = (profile['walletAddress'] ?? profile['wallet'] ?? '')
                .toString();
            if (wallet.isEmpty) {
              return const SizedBox.shrink();
            }
            final rawUsername = (profile['username'] ?? '').toString().trim();
            final formatted = CreatorDisplayFormat.format(
              fallbackLabel: maskWallet(wallet),
              displayName: (profile['displayName'] ?? profile['display_name'])
                  ?.toString(),
              username: rawUsername,
              wallet: wallet,
            );
            final title = formatted.primary;
            final subtitle = formatted.secondary;
            final image = profile['coverImageUrl'] ??
                profile['cover_image_url'] ??
                profile['avatar'];
            final preview = CommunitySubjectPreview(
              ref: CommunitySubjectRef(type: 'institution', id: wallet),
              title: title,
              subtitle: subtitle,
              imageUrl: MediaUrlResolver.resolveDisplayUrl(image?.toString()),
            );
            return _SubjectRow(
              preview: preview,
              onTap: () {
                subjectProvider.upsertPreview(preview);
                Navigator.of(ctx)
                    .pop(CommunitySubjectSelection(preview: preview));
              },
            );
          },
        );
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

  Widget _buildEmptyList(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(KubusSpacing.lg),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: KubusTypography.textTheme.bodyMedium,
        ),
      ),
    );
  }

  String _typeLabel(AppLocalizations l10n, String type) {
    switch (type) {
      case 'none':
        return l10n.communitySubjectNoneLabel;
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

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({
    required this.preview,
    required this.onTap,
  });

  final CommunitySubjectPreview preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final imageUrl = preview.imageUrl;
    final subtitle = (preview.subtitle ?? '').trim();
    return KubusPressable(
      label: [preview.title, if (subtitle.isNotEmpty) subtitle].join(', '),
      onPressed: onTap,
      focusGap: 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: KubusSpace.s55),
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
                        errorBuilder: (_, __, ___) => ColoredBox(
                          color: colors.offset,
                          child: Center(
                            child: Icon(
                              Icons.image_not_supported_outlined,
                              size: 20,
                              color: colors.secondary,
                            ),
                          ),
                        ),
                      )
                    : ColoredBox(
                        color: colors.offset,
                        child: Center(
                          child: Icon(
                            Icons.insert_drive_file_outlined,
                            size: 20,
                            color: colors.secondary,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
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
              const SizedBox(width: KubusSpace.s13),
              Icon(Icons.chevron_right, size: 18, color: colors.secondary),
            ],
          ),
        ),
      ),
    );
  }
}
