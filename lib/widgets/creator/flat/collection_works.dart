import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/artwork_cover_fallback.dart';
import '../../common/kubus_cached_image.dart';
import '../../common/kubus_family_brand.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_problem_line.dart';
import '../../inline_loading.dart';
import 'creator_fields.dart';

/// One work as the grid of a collection shows it.
@immutable
class CollectionWork {
  const CollectionWork({
    required this.id,
    required this.title,
    this.artist,
    this.imageUrl,
    this.cacheVersion,
    this.about = '',
  });

  final String id;
  final String title;

  /// The recorded artist, where one is recorded.
  final String? artist;
  final String? imageUrl;
  final String? cacheVersion;

  /// Searched beside the title.
  final String about;
}

/// What the works block of a collection shows and does.
class CollectionWorksData {
  const CollectionWorksData({
    required this.works,
    required this.chosen,
    required this.search,
    this.busy = const <String>{},
    this.onToggle,
    this.loading = false,
    this.failed = false,
    this.onRetry,
    this.unavailable,
    this.unavailableAction,
    this.onUnavailableAction,
    this.note,
    this.onMakeOne,
  });

  final List<CollectionWork> works;
  final Set<String> chosen;

  /// Ids whose change is still on its way.
  final Set<String> busy;
  final TextEditingController search;

  /// Null where the works cannot be changed.
  final ValueChanged<String>? onToggle;
  final bool loading;
  final bool failed;
  final VoidCallback? onRetry;

  /// Said in place of the library where an account or wallet is needed.
  final String? unavailable;
  final String? unavailableAction;
  final VoidCallback? onUnavailableAction;

  /// A sentence on how choosing behaves here.
  final String? note;
  final VoidCallback? onMakeOne;
}

/// "Works": how many are chosen, a search, and an even grid of pictures. Two
/// slivers, set straight into the page's group: a group inside that group
/// loses taps once the page has scrolled beside the title column.
class CollectionWorks {
  const CollectionWorks(this.data, {this.kept, this.onOrderSeen});

  final CollectionWorksData data;

  /// The order to keep once the person has begun to choose; a tile must not
  /// run from under the finger. Works that came later stand at the end.
  final List<String>? kept;

  /// Told the order on the page at the moment of a tap.
  final ValueChanged<List<String>>? onOrderSeen;

  /// Chosen works stand first, each group in its own order.
  List<CollectionWork> get _ordered {
    final order = kept;
    if (order == null) {
      return <CollectionWork>[
        ...data.works.where((work) => data.chosen.contains(work.id)),
        ...data.works.where((work) => !data.chosen.contains(work.id)),
      ];
    }
    final byId = <String, CollectionWork>{
      for (final work in data.works) work.id: work,
    };
    return <CollectionWork>[
      for (final id in order)
        if (byId.remove(id) case final work?) work,
      ...byId.values,
    ];
  }

  List<Widget> slivers(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final query = data.search.text.trim().toLowerCase();
    final all = _ordered;
    final ordered = query.isEmpty
        ? all
        : all
            .where((work) =>
                work.title.toLowerCase().contains(query) ||
                work.about.toLowerCase().contains(query))
            .toList(growable: false);
    return [
      SliverToBoxAdapter(child: _head(context, l10n, ordered)),
      SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.crossAxisExtent >= 560 ? 4 : 2;
          final gap = columns == 4 ? KubusSpace.s21 : KubusSpace.s13;
          return SliverList.builder(
            itemCount: (ordered.length + columns - 1) ~/ columns,
            itemBuilder: (context, row) => Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s21),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < columns; i++) ...[
                    if (i > 0) SizedBox(width: gap),
                    Expanded(
                      child: row * columns + i < ordered.length
                          ? _tile(ordered[row * columns + i])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    ];
  }

  Widget _tile(CollectionWork work) => _Tile(
        key: ValueKey<String>('collection_work_${work.id}'),
        work: work,
        chosen: data.chosen.contains(work.id),
        onPressed: data.onToggle == null || data.busy.contains(work.id)
            ? null
            : () {
                onOrderSeen?.call([for (final one in _ordered) one.id]);
                data.onToggle!(work.id);
              },
      );

  Widget _head(
    BuildContext context,
    AppLocalizations l10n,
    List<CollectionWork> matching,
  ) {
    final type = KubusFamilyType.of(context);
    final hasWorks = data.works.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: KubusSpace.s13,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.exhibitionCreatorWorksStep,
                style: type.subheading,
              ),
            ),
            Text(
              l10n.collectionWorksChosen(data.chosen.length),
              style: type.small,
            ),
          ],
        ),
        if (data.unavailable != null) ...[
          const SizedBox(height: KubusSpace.s13),
          Text(data.unavailable!, style: type.body),
          if (data.onUnavailableAction != null)
            CreatorLink(
              label: data.unavailableAction!,
              onPressed: data.onUnavailableAction,
            ),
        ],
        if (data.failed) ...[
          const SizedBox(height: KubusSpace.s13),
          KubusProblemLine(
            l10n.commonDidNotLoad,
            retryLabel: l10n.commonRetry,
            onRetry: data.onRetry,
          ),
        ],
        if (hasWorks) ...[
          const SizedBox(height: KubusSpace.s13),
          CreatorTextBox(
            key: const Key('collection_search'),
            label: l10n.collectionCreatorSearchArtworksLabel,
            controller: data.search,
            textInputAction: TextInputAction.search,
          ),
          if (data.note != null) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(data.note!, style: type.small),
          ],
        ],
        if (data.loading) ...[
          const SizedBox(height: KubusSpace.s13),
          const InlineLoading(width: 55, height: 34, tileSize: 8),
        ] else if (!hasWorks && !data.failed && data.unavailable == null) ...[
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.collectionWorksEmpty, style: type.body),
          if (data.onMakeOne != null)
            CreatorLink(
              key: const Key('collection_make_work'),
              label: l10n.collectionWorksMakeOne,
              onPressed: data.onMakeOne,
            ),
        ],
        if (hasWorks && matching.isEmpty) ...[
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.collectionCreatorNoArtworksAvailable, style: type.body),
        ],
        const SizedBox(height: KubusSpace.s21),
      ],
    );
  }
}

/// The whole tile is the tap area and says whether it is chosen.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.work,
    required this.chosen,
    required this.onPressed,
  });

  final CollectionWork work;
  final bool chosen;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final artist = work.artist;
    final drawing = ArtworkCoverFallback(recordId: work.id, small: true);
    return KubusPressable(
      label: [work.title, if (artist != null) artist].join(', '),
      checked: chosen,
      onPressed: onPressed,
      focusGap: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 4 / 5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                work.imageUrl == null
                    ? drawing
                    : KubusCachedImage(
                        imageUrl: work.imageUrl,
                        fit: BoxFit.cover,
                        cacheVersion: work.cacheVersion,
                        maxDisplayWidth: 480,
                        errorBuilder: (_, __, ___) => drawing,
                      ),
                Positioned(
                  top: KubusSpace.s8,
                  right: KubusSpace.s8,
                  child: Container(
                    key: ValueKey<bool>(chosen),
                    width: KubusSpace.s21,
                    height: KubusSpace.s21,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: chosen ? colors.ink : colors.ground,
                      border: Border.all(color: colors.ink, width: 2),
                    ),
                    child: chosen
                        ? KubusIcon(
                            KubusGlyph.check,
                            size: KubusSpace.s13,
                            color: colors.ground,
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(
            work.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: type.rowTitle,
          ),
          if (artist != null)
            Text(
              artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.small,
            ),
        ],
      ),
    );
  }
}
