import 'package:flutter/material.dart';

import '../../../features/map/filters/map_filter_state.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_text_size.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_square_title.dart';
import '../map_family_chrome.dart';
import '../map_request_failure.dart';
import 'kubus_map_marker_layer_chips.dart';
import '../../../utils/kubus_distance_format.dart';

/// Semantic, live-update content for the shared map filter surface.
///
/// This widget deliberately owns no filter state. Mobile and desktop pass the
/// same immutable [state] and apply every [onChanged] value immediately. Its
/// presentation keeps exclusive choices, independent attributes, and content
/// visibility visually distinct.
class KubusMapFilterContent extends StatelessWidget {
  const KubusMapFilterContent({
    super.key,
    required this.state,
    required this.onChanged,
    this.nearMeRadiusEnabled = true,
    this.resultCount,
    this.onShow,
    this.aboveShow,
    this.onRetry,
    this.onClose,
    this.room = double.infinity,
    this.loading = false,
    this.minNearMeRadiusKm = KubusMapFilterState.minNearMeRadiusKm,
    this.maxNearMeRadiusKm = KubusMapFilterState.maxNearMeRadiusKm,
  })  : assert(minNearMeRadiusKm < maxNearMeRadiusKm),
        assert(minNearMeRadiusKm >= KubusMapFilterState.minNearMeRadiusKm),
        assert(maxNearMeRadiusKm <= KubusMapFilterState.maxNearMeRadiusKm);

  final KubusMapFilterState state;
  final ValueChanged<KubusMapFilterState> onChanged;

  /// Whether users may adjust the near-me radius.
  final bool nearMeRadiusEnabled;
  final int? resultCount;
  final VoidCallback? onShow;
  final Widget? aboveShow;
  final VoidCallback? onRetry;

  /// Closes a panel that has no other way out on screen: the Near panel's Close.
  final VoidCallback? onClose;

  /// The height of the panel this scrolls in. Held sideways a phone leaves it
  /// little: the word is then drawn only as large as it is seen whole.
  final double room;
  final bool loading;
  final double minNearMeRadiusKm;
  final double maxNearMeRadiusKm;

  /// The free line over the phone's panel.
  static const double _phoneTop = 3;

  /// The column of the word beside the choices, and what the choices keep.
  static const double _wordColumn = 168;
  static const double _choices = 233;

  /// The squares in which the whole word is in sight in [width], under what
  /// takes [above] of the panel. Null where it would be cut: smaller ones than
  /// these are weaker than the choices by it.
  double? _squareInSight(BuildContext context, String word, double width,
      {double above = 0}) {
    for (final square in const <double>[8, 7]) {
      // A ramp too wide for the room comes back in smaller squares.
      final ramp = KubusSquareTitle.rampOf(context, word,
          slant: KubusSlant.rising, room: width, square: square);
      if (ramp != null &&
          ramp.square == square &&
          _phoneTop + above + ramp.overshoot + ramp.lowest <= room) {
        return square;
      }
    }
    return null;
  }

  void _emit(KubusMapFilterState next) {
    if (next != state) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = KubusFamilyColors.of(context);
    final t = KubusFamilyType.of(context);
    final count = onRetry == null && !loading ? resultCount : null;
    final label = count == null
        ? l10n.mapFilterActiveCountLabel(state.activeFilterCount)
        : l10n.mapFilterOnMapCount(count);
    final show = count == null
        ? l10n.artDetailShowOnMap
        : l10n.mapFilterShowPlaces(count);
    Widget choice(String text, bool active, VoidCallback? press) =>
        KubusMapFilterChoice(
          label: text,
          selected: active,
          onPressed: press,
        );
    Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 34, bottom: 13),
        child: Text(text,
            style: t.rowTitle.copyWith(fontSize: 21, height: 25 / 21)));
    final near = state.scope == KubusMapScope.nearMe;
    final reset = KubusPressable(
        key: const ValueKey('map_filter_reset'),
        label: l10n.commonReset,
        onPressed: () => _emit(state.reset()),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Text(l10n.commonReset, style: t.link)));
    // "Active filters: 0" says nothing: the line appears with something to say.
    // The quiet names above a choice, and the count, as drawn.
    final quiet = t.smallStrong.copyWith(color: c.secondary);
    final said = loading ? l10n.commonLoading : label;
    final countText = !loading && count == null && state.activeFilterCount == 0
        ? null
        : Semantics(
            key: const ValueKey('map_filter_active_count'),
            liveRegion: true,
            child: Text(said, style: quiet));
    final closing = onClose != null;
    // A large phone on its side: the panel is the wide window's, and as low as
    // a phone's. The word stands small in the first line, so that the first
    // choices are in sight.
    final low = closing && MapNearbyPeek.besideTools(context);
    final smallWord = Semantics(
        header: true,
        child: Text(l10n.mapFiltersTitle,
            style: t.rowTitle.copyWith(fontSize: 21, height: 25 / 21)));
    final where = Wrap(spacing: 8, children: [
      choice(l10n.mapFilterAreaChoice, !near,
          () => _emit(state.withScope(KubusMapScope.currentViewport))),
      choice(l10n.mapFilterScopeNearMe, near,
          () => _emit(state.withScope(KubusMapScope.nearMe)))
    ]);
    final whereName = Text(l10n.mapFilterWhere, style: quiet);
    final foundByYou = [
      const SizedBox(height: 21),
      Text(l10n.mapFilterFoundByYou, style: quiet),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        for (final entry in {
          KubusMapDiscoveryStatus.all: l10n.mapFilterAll,
          KubusMapDiscoveryStatus.undiscovered: l10n.mapFilterNotYet,
          KubusMapDiscoveryStatus.discovered: l10n.mapFilterFound
        }.entries)
          choice(entry.value, state.discoveryStatus == entry.key,
              () => _emit(state.withDiscoveryStatus(entry.key)))
      ]),
    ];
    final failure = onRetry == null
        ? null
        : MapRequestFailure(retry: onRetry!, filters: true);
    return Padding(
        padding: EdgeInsets.fromLTRB(21, closing ? 13 : _phoneTop, 21, 34),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (closing)
            Row(children: [
              if (low) ...[smallWord, const SizedBox(width: 13)],
              Expanded(child: countText ?? const SizedBox.shrink()),
              MapSquare(l10n.commonClose, KubusGlyph.close, onClose,
                  alignInkToEnd: true)
            ]),
          LayoutBuilder(builder: (context, box) {
            final compact = box.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(17) > 19;
            // A phone on its side has no height for the word above the choices:
            // they stand beside it.
            final sideBySide =
                !closing && !compact && MapNearbyPeek.besideTools(context);
            // Reset is there only with something to reset (R59/9).
            final shown = state.isDefault ? null : reset;
            if (low) {
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    if (failure != null) failure,
                    whereName,
                    const SizedBox(height: 8),
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: where),
                          if (shown != null) shown,
                        ]),
                    ...foundByYou,
                  ]);
            }
            // The closing panel is the desktop one: the word is drawn as
            // "Near" is in the panel that shares its place.
            final wordColumn =
                (box.maxWidth - 34 - _choices).clamp(89.0, _wordColumn);
            final square = closing
                ? 10.0
                : sideBySide
                    ? _squareInSight(context, l10n.mapFiltersTitle, wordColumn)
                    : compact
                        ? _squareInSight(
                            context, l10n.mapFiltersTitle, box.maxWidth,
                            above: countText == null
                                ? 0
                                : kubusTextSize(context, said, quiet,
                                        maxWidth: box.maxWidth)
                                    .height)
                        : 8.0;
            final title = KubusSquareTitle(
                title: l10n.mapFiltersTitle,
                square: square,
                maxWidth: closing ? 218 : null,
                contentGap: KubusSpace.s34,
                underHighEnd: compact && shown != null
                    ? Align(alignment: Alignment.centerRight, child: shown)
                    : null);
            if (sideBySide) {
              // The small word stands on the line of "Where".
              return Row(
                crossAxisAlignment: square == null
                    ? CrossAxisAlignment.baseline
                    : CrossAxisAlignment.start,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  SizedBox(
                      width: wordColumn,
                      child: square == null ? smallWord : title),
                  const SizedBox(width: 34),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (failure != null) failure,
                        Row(children: [
                          Expanded(child: whereName),
                          if (countText != null) countText,
                        ]),
                        const SizedBox(height: 8),
                        Row(
                          // Two rows of choices: Reset stays by the first.
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: where),
                            if (shown != null) shown,
                          ],
                        ),
                        ...foundByYou,
                      ],
                    ),
                  ),
                ],
              );
            }
            final top = compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        // The small heading comes first: with the largest
                        // letters there is room for it alone.
                        if (square == null) smallWord,
                        if (!closing && countText != null) countText,
                        if (square != null)
                          title
                        else ...[
                          if (shown != null)
                            Align(
                                alignment: Alignment.centerRight, child: shown)
                          else
                            const SizedBox(height: 13),
                        ],
                      ])
                : Stack(clipBehavior: Clip.none, children: [
                    title,
                    if (!closing && countText != null)
                      Positioned(top: 10, child: countText),
                    if (shown != null)
                      Positioned(top: 92, right: 0, child: shown)
                  ]);
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  top,
                  if (failure != null) failure,
                  whereName,
                  const SizedBox(height: 8),
                  where,
                  ...foundByYou,
                ]);
          }),
          Semantics(
              key: const ValueKey('map_filter_layer_count'),
              label: l10n.mapFilterVisibleLayerCountLabel(
                  state.visibleContentLayers.length,
                  ArtMarkerType.values.length),
              child: heading(l10n.mapFilterWhatToShow)),
          KubusMapMarkerLayerChips(
              l10n: l10n,
              visibility: {
                for (final type in ArtMarkerType.values)
                  type: state.visibleContentLayers.contains(type)
              },
              onToggle: (type, visible) => _emit(
                  state.withContentLayerVisibility(type, visible: visible))),
          heading(l10n.mapFilterAlso),
          MapFilterCheck(
              key: const ValueKey('map_filter_ar'),
              label: l10n.mapFilterReadyForAr,
              active: state.arOnly,
              tap: () => _emit(state.withArOnly(!state.arOnly))),
          MapFilterCheck(
              key: const ValueKey('map_filter_favorites'),
              label: l10n.mapFilterSavedByMe,
              active: state.favoritesOnly,
              tap: () => _emit(state.withFavoritesOnly(!state.favoritesOnly))),
          heading(l10n.desktopMapSortDistance),
          Wrap(spacing: 8, children: [
            for (final km in <num>{1, 5, 10, state.nearMeRadiusKm})
              if (km >= minNearMeRadiusKm && km <= maxNearMeRadiusKm)
                choice(
                    l10n.commonDistanceKm(
                        formatRadiusNumber(l10n, km.toDouble())),
                    state.nearMeRadiusKm == km,
                    nearMeRadiusEnabled
                        ? () => _emit(state
                            .withScope(KubusMapScope.nearMe)
                            .withNearMeRadiusKm(km.toDouble()))
                        : null)
          ]),
          if (near)
            _NearMeRadiusControl(
                value: state.nearMeRadiusKm,
                enabled: nearMeRadiusEnabled,
                min: minNearMeRadiusKm,
                max: maxNearMeRadiusKm,
                onChanged: (value) => _emit(state.withNearMeRadiusKm(value))),
          if (aboveShow != null) ...[
            const SizedBox(height: KubusSpace.s21),
            aboveShow!,
          ],
          if (onShow != null && onRetry == null && !loading) ...[
            const SizedBox(height: 34),
            KubusPressable(
                label: show,
                onPressed: onShow,
                child: Container(
                    constraints: const BoxConstraints(minHeight: 55),
                    alignment: Alignment.center,
                    color: c.ink,
                    child:
                        Text(show, style: t.control.copyWith(color: c.ground))))
          ],
        ]));
  }
}

/// A choice in the shared map filter surface, also used by its desktop sort.
class KubusMapFilterChoice extends StatelessWidget {
  const KubusMapFilterChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return KubusPressable(
      label: label,
      selected: selected,
      onPressed: onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        color: selected ? colors.ink : null,
        padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: selected
                  ? type.control.copyWith(color: colors.ground)
                  : type.body.copyWith(color: colors.secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _NearMeRadiusControl extends StatelessWidget {
  const _NearMeRadiusControl({
    required this.value,
    required this.enabled,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final double value;
  final bool enabled;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final resolvedValue = value.clamp(min, max).toDouble();
    final label = l10n
        .mapFilterNearMeRadiusLabel(formatRadiusNumber(l10n, resolvedValue));
    final divisions = ((max - min) * 2).round();

    return Semantics(
      container: true,
      label: label,
      enabled: enabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: KubusSpace.s13),
          Text(
            label,
            key: const ValueKey<String>('map_filter_radius_label'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Slider(
            key: const ValueKey<String>('map_filter_radius_slider'),
            value: resolvedValue,
            min: min,
            max: max,
            divisions: divisions,
            label: formatRadiusNumber(l10n, resolvedValue),
            semanticFormatterCallback: (radius) => l10n
                .mapFilterNearMeRadiusLabel(formatRadiusNumber(l10n, radius)),
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}
