import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/collectible.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_check_square.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import '../forms/kubus_form.dart';

enum EditionOrder { newest, title, supply, fewestLeft, listedFirst }

enum EditionView { wall, rows }

/// What the person asked the Editions and Trending lists for.
@immutable
class EditionFilter {
  const EditionFilter({
    this.query = '',
    this.forSaleOnly = false,
    this.arOnly = false,
    this.mineOnly = false,
    this.order = EditionOrder.newest,
  });

  final String query;
  final bool forSaleOnly;
  final bool arOnly;
  final bool mineOnly;
  final EditionOrder order;

  /// Something narrows the list, so an empty result is not an empty market.
  bool get narrows =>
      query.trim().isNotEmpty || forSaleOnly || arOnly || mineOnly;

  bool get isDefault => !narrows && order == EditionOrder.newest;

  EditionFilter copyWith({
    String? query,
    bool? forSaleOnly,
    bool? arOnly,
    bool? mineOnly,
    EditionOrder? order,
  }) =>
      EditionFilter(
        query: query ?? this.query,
        forSaleOnly: forSaleOnly ?? this.forSaleOnly,
        arOnly: arOnly ?? this.arOnly,
        mineOnly: mineOnly ?? this.mineOnly,
        order: order ?? this.order,
      );

  /// [isMine] says whether the reader holds one of the entry's editions.
  List<MarketplaceArtworkEntry> apply(
    Iterable<MarketplaceArtworkEntry> entries, {
    required bool Function(MarketplaceArtworkEntry) isMine,
  }) {
    final needle = query.trim().toLowerCase();
    final found = entries.where((entry) {
      if (forSaleOnly && !entry.isListed) return false;
      if (arOnly && !entry.requiresArInteraction) return false;
      if (mineOnly && !isMine(entry)) return false;
      if (needle.isEmpty) return true;
      return [
        entry.title,
        entry.artistName,
        entry.artwork.category,
        entry.artwork.description,
      ].join(' ').toLowerCase().contains(needle);
    }).toList();

    int newest(MarketplaceArtworkEntry a, MarketplaceArtworkEntry b) =>
        compareCollectibleDatesNewestFirst(a.sortTimestamp, b.sortTimestamp);
    int? left(MarketplaceArtworkEntry e) =>
        e.totalSupply == null || e.mintedCount == null
            ? null
            : e.totalSupply! - e.mintedCount!;
    found.sort(switch (order) {
      EditionOrder.newest => newest,
      EditionOrder.title => (a, b) =>
          a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      EditionOrder.supply => (a, b) =>
          (b.totalSupply ?? 0).compareTo(a.totalSupply ?? 0),
      EditionOrder.fewestLeft => (a, b) {
          final aLeft = left(a);
          final bLeft = left(b);
          if (aLeft == null || bLeft == null) {
            if (aLeft == null && bLeft != null) return 1;
            if (aLeft != null && bLeft == null) return -1;
            return newest(a, b);
          }
          final comparison = aLeft.compareTo(bLeft);
          return comparison != 0 ? comparison : newest(a, b);
        },
      EditionOrder.listedFirst => (a, b) {
          final listed = (b.isListed ? 1 : 0).compareTo(a.isListed ? 1 : 0);
          return listed != 0 ? listed : newest(a, b);
        },
    });
    return found;
  }
}

/// The flat search field above the wall.
class EditionSearchField extends StatelessWidget {
  const EditionSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusFormTextField(
      key: const Key('desktop-editions-search'),
      flat: true,
      label: l10n.commonSearch,
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: l10n.commonClear,
              onPressed: () {
                controller.clear();
                onChanged('');
              },
              icon: const KubusIcon(KubusGlyph.close, size: 20),
            ),
    );
  }
}

/// Filters, order and view as plain words: open beside the wall on a wide
/// page, in the shared sheet on a phone.
class EditionFilterControls extends StatelessWidget {
  const EditionFilterControls({
    super.key,
    required this.filter,
    required this.view,
    required this.canShowMine,
    required this.onFilter,
    required this.onView,
    required this.onClear,
    required this.network,
    required this.walletAddress,
  });

  /// The network and wallet the page is reading, said quietly at the foot.
  final String network;
  final String walletAddress;

  final EditionFilter filter;
  final EditionView view;
  final bool canShowMine;
  final ValueChanged<EditionFilter> onFilter;
  final ValueChanged<EditionView> onView;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    Widget check(Key key, String label, bool value, ValueChanged<bool> set) =>
        KubusCheckRow(
          key: key,
          label: label,
          title: Text(label, style: type.body),
          value: value,
          onChanged: set,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        check(
          const Key('desktop-editions-ar-filter'),
          l10n.marketplaceFilterAr,
          filter.arOnly,
          (v) => onFilter(filter.copyWith(arOnly: v)),
        ),
        check(
          const Key('desktop-editions-listed-filter'),
          l10n.marketplaceFilterForSale,
          filter.forSaleOnly,
          (v) => onFilter(filter.copyWith(forSaleOnly: v)),
        ),
        if (canShowMine)
          check(
            const Key('desktop-editions-owned-filter'),
            l10n.marketplaceFilterMine,
            filter.mineOnly,
            (v) => onFilter(filter.copyWith(mineOnly: v)),
          ),
        const SizedBox(height: KubusSpace.s21),
        Text(l10n.marketplaceOrderLabel, style: type.small),
        _Words<EditionOrder>(
          key: const Key('desktop-editions-sort'),
          selected: filter.order,
          words: {
            EditionOrder.newest: l10n.mapSortNewest,
            EditionOrder.title: l10n.commonTitle,
            EditionOrder.supply: l10n.marketplaceOrderCount,
            EditionOrder.fewestLeft: l10n.marketplaceOrderFewestLeft,
            EditionOrder.listedFirst: l10n.marketplaceOrderForSale,
          },
          onSelected: (order) => onFilter(filter.copyWith(order: order)),
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(l10n.marketplaceViewLabel, style: type.small),
        _Words<EditionView>(
          key: const Key('desktop-editions-view-toggle'),
          selected: view,
          words: {
            EditionView.wall: l10n.marketplaceViewWall,
            EditionView.rows: l10n.marketplaceViewRows,
          },
          onSelected: onView,
        ),
        if (!filter.isDefault)
          KubusFlatLink(
            key: const Key('desktop-editions-reset'),
            label: l10n.marketplaceClearFilter,
            onPressed: onClear,
          ),
        const SizedBox(height: KubusSpace.s21),
        Text(l10n.marketplaceNetworkLabel(network), style: type.small),
        if (walletAddress.isNotEmpty)
          Text(
            l10n.marketplaceWalletLabel(walletAddress),
            style: type.small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}

/// A choice written as words; the chosen one is ink and underlined.
class _Words<T> extends StatelessWidget {
  const _Words({
    super.key,
    required this.words,
    required this.selected,
    required this.onSelected,
  });

  final Map<T, String> words;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Wrap(
      spacing: KubusSpace.s21,
      children: [
        for (final entry in words.entries)
          KubusPressable(
            label: entry.value,
            selected: entry.key == selected,
            onPressed: () => onSelected(entry.key),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  entry.value,
                  style: entry.key == selected
                      ? type.smallStrong.copyWith(
                          decoration: TextDecoration.underline,
                          decorationThickness: 2,
                        )
                      : type.small.copyWith(color: colors.secondary),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
