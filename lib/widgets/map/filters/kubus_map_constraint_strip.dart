import 'package:flutter/material.dart';

import '../../../features/map/filters/map_constraints.dart';
import '../../../features/map/filters/map_filter_state.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/app_animations.dart';
import '../../../utils/kubus_map_tokens.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_offset_block.dart';
import '../../common/kubus_pressable.dart';
import '../../search/kubus_search_controller.dart';

/// Localised text of one map constraint. Shared by the strip and its tests so
/// the words a visitor reads are asserted in one place.
String kubusMapConstraintLabel(
  AppLocalizations l10n,
  KubusMapConstraint constraint,
) {
  switch (constraint.kind) {
    case KubusMapConstraintKind.viewport:
      return l10n.mapFilterScopeCurrentViewport;
    case KubusMapConstraintKind.radius:
      final km = _formatKm(constraint.radiusKm ?? 0);
      return constraint.locationPending
          ? l10n.mapConstraintRadiusNoLocation(km)
          : l10n.commonDistanceKm(km);
    case KubusMapConstraintKind.query:
      return l10n.mapConstraintQuery(constraint.query ?? '');
    case KubusMapConstraintKind.discovery:
      return constraint.discoveryStatus == KubusMapDiscoveryStatus.discovered
          ? l10n.mapFilterDiscovered
          : l10n.mapFilterUndiscovered;
    case KubusMapConstraintKind.arOnly:
      return l10n.mapFilterArEnabled;
    case KubusMapConstraintKind.favoritesOnly:
      return l10n.mapFilterFavorites;
    case KubusMapConstraintKind.hiddenLayers:
      return l10n.mapFilterHiddenKinds(constraint.hiddenLayers.length);
  }
}

String _formatKm(double km) =>
    km == km.roundToDouble() ? km.round().toString() : km.toStringAsFixed(1);

/// The list of what is currently narrowing the map, each with its own clear.
///
/// Rendered only while something restricts the result (the resolver returns an
/// empty list for the plain browsing state), so it never repeats what the
/// search field and the map already show. Every restriction except the
/// baseline map area removes itself on tap; "Reset all" removes them together.
/// The strip owns no state: the screen applies each callback to its own
/// filter state and search controller.
class KubusMapConstraintStrip extends StatelessWidget {
  const KubusMapConstraintStrip({
    super.key,
    required this.constraints,
    required this.onClear,
    required this.onResetAll,
    this.accentColor,
    this.world = false,
  });

  final List<KubusMapConstraint> constraints;
  final ValueChanged<KubusMapConstraint> onClear;
  final VoidCallback onResetAll;
  final bool world;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (world && constraints.isNotEmpty) {
      final t = KubusFamilyType.of(context);
      return Row(children: [
        Expanded(
            child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final constraint in constraints) ...[
                    if (constraint != constraints.first)
                      Text(' · ', style: t.small),
                    Builder(builder: (context) {
                      final label = kubusMapConstraintLabel(l10n, constraint);
                      final item = ConstrainedBox(
                          constraints:
                              const BoxConstraints(minHeight: 44, minWidth: 44),
                          child: Center(child: Text(label, style: t.small)));
                      if (!constraint.clearable) {
                        return item;
                      }
                      return KubusPressable(
                          label: l10n.mapConstraintClear(label),
                          tooltip: l10n.mapConstraintClear(label),
                          onPressed: () => onClear(constraint),
                          onHold: onResetAll,
                          child: item);
                    })
                  ]
                ]))),
        if (constraints.any((c) => c.clearable))
          KubusPressable(
              label: l10n.mapConstraintResetAll,
              onPressed: onResetAll,
              child: const SizedBox.square(
                  dimension: 44,
                  child: Center(child: KubusIcon(KubusGlyph.close, size: 20))))
      ]);
    }
    final motion = KubusMapMotion.fromMediaQuery(
      animationTheme: context.animationTheme,
      mediaQuery: MediaQuery.of(context),
    ).panelEnter;

    final wide = KubusGrid.of(context).isDesktop;
    return AnimatedSize(
        clipBehavior: Clip.none,
        duration: motion.duration,
        curve: motion.curve,
        alignment: Alignment.topLeft,
        child: constraints.isEmpty
            ? const SizedBox(
                key: ValueKey<String>('map_constraint_strip_empty'),
                width: 0,
              )
            : Semantics(
                container: true,
                label: l10n.mapConstraintsLabel,
                child: Padding(
                    key: const ValueKey<String>('map_constraint_strip'),
                    padding: wide
                        ? const EdgeInsets.only(bottom: 8, right: 8)
                        : const EdgeInsets.only(top: 24),
                    child: Wrap(spacing: 13, children: [
                      for (final constraint in constraints)
                        Builder(builder: (context) {
                          final label =
                              kubusMapConstraintLabel(l10n, constraint);
                          final c = KubusFamilyColors.of(context);
                          return KubusPressable(
                              key: ValueKey<String>(
                                  'map_constraint_${constraint.stableKey}'),
                              label: constraint.clearable
                                  ? l10n.mapConstraintClear(label)
                                  : label,
                              onPressed: constraint.clearable
                                  ? () => onClear(constraint)
                                  : null,
                              onHold: onResetAll,
                              holdHint: l10n.mapConstraintResetAll,
                              child: KubusOffsetBlock(
                                  depth: wide ? 8 : 0,
                                  color: c.ground,
                                  child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                          minHeight: wide ? 48 : 44),
                                      child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              spacing: 8,
                                              children: [
                                                Flexible(
                                                    child: Text(label,
                                                        style:
                                                            KubusFamilyType.of(
                                                                    context)
                                                                .smallStrong)),
                                                if (constraint.clearable)
                                                  KubusIcon(KubusGlyph.close,
                                                      size: 16,
                                                      color: c.secondary)
                                              ])))));
                        }),
                      if (constraints
                          .any((c) => c.kind == KubusMapConstraintKind.query))
                        KubusPressable(
                            key: const ValueKey<String>(
                                'map_constraint_reset_all'),
                            label: l10n.mapConstraintResetAll,
                            onPressed: onResetAll,
                            child: Padding(
                                padding: const EdgeInsets.all(13),
                                child: Text(l10n.mapConstraintResetAll,
                                    style: KubusFamilyType.of(context).link))),
                    ]))));
  }
}

/// Binds [KubusMapConstraintStrip] to a screen's search controller and filter
/// state so mobile and desktop share one implementation.
///
/// It rebuilds with the search text (the query is a constraint) and applies
/// "clear one" and "reset all" through [onFiltersChanged], the same entry point
/// the filter panel uses, so a restriction removed here and one removed in the
/// panel take identical paths (data reload, marker resync).
class KubusMapConstraintStripBinding extends StatelessWidget {
  const KubusMapConstraintStripBinding({
    super.key,
    required this.searchController,
    required this.filters,
    required this.hasLocation,
    required this.onFiltersChanged,
    this.accentColor,
    this.world = false,
  });

  final KubusSearchController searchController;
  final KubusMapFilterState filters;
  final bool hasLocation;
  final ValueChanged<KubusMapFilterState> onFiltersChanged;
  final Color? accentColor;
  final bool world;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: searchController,
      builder: (context, _) {
        // While the results list is open the typed query is already on screen
        // in the field, and the list is the thing to read. The strip would sit
        // half under it, so it steps aside and returns when the list closes.
        if (searchController.state.isOverlayVisible) {
          return const SizedBox.shrink();
        }
        return KubusMapConstraintStrip(
          world: world,
          constraints: resolveMapConstraints(
            filters: filters,
            query: searchController.state.query,
            hasLocation: hasLocation,
          ),
          accentColor: accentColor,
          onClear: (constraint) {
            if (constraint.kind == KubusMapConstraintKind.query) {
              searchController.clearQueryWithContext(context);
              return;
            }
            onFiltersChanged(clearMapConstraint(filters, constraint));
          },
          onResetAll: () {
            if (searchController.state.query.trim().isNotEmpty) {
              searchController.clearQueryWithContext(context);
            }
            onFiltersChanged(filters.reset());
          },
        );
      },
    );
  }
}
