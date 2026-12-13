import 'package:flutter/material.dart';

import '../../../features/map/filters/map_filter_state.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_square_title.dart';
import '../map_family_chrome.dart';
import '../map_request_failure.dart';
import 'kubus_map_marker_layer_chips.dart';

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
    this.onRetry,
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
  final VoidCallback? onRetry;
  final bool loading;
  final double minNearMeRadiusKm;
  final double maxNearMeRadiusKm;

  void _emit(KubusMapFilterState next) {
    if (next != state) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sl = mapSl(context);
    final c = KubusFamilyColors.of(context);
    final t = KubusFamilyType.of(context);
    final count = onRetry == null && !loading ? resultCount : null;
    final label = count == null
        ? l10n.mapFilterActiveCountLabel(state.activeFilterCount)
        : sl
            ? 'Na zemljevidu: $count'
            : '$count on the map';
    final show = count == null || sl
        ? (sl ? 'Prikaži na zemljevidu' : 'Show on map')
        : 'Show $count ${count == 1 ? 'place' : 'places'}';
    Widget choice(String text, bool active, VoidCallback? press) =>
        KubusPressable(
            label: text,
            selected: active,
            onPressed: press,
            child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                color: active ? c.ink : null,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(text,
                          style: active
                              ? t.control.copyWith(color: c.ground)
                              : t.body.copyWith(color: c.secondary))
                    ])));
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
    final countText = Semantics(
        key: const ValueKey('map_filter_active_count'),
        liveRegion: true,
        child:
            Text(loading ? l10n.commonLoading : label, style: t.smallStrong));
    return Padding(
        padding: const EdgeInsets.fromLTRB(21, 3, 21, 34),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LayoutBuilder(builder: (context, box) {
            final compact = box.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(17) > 19;
            final title = KubusSquareTitle(
                title: sl ? 'Filtri' : 'Filters', square: 8, contentGap: 0);
            return compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [countText, title, reset])
                : SizedBox(
                    height: 217,
                    child: Stack(children: [
                      title,
                      Positioned(top: 10, child: countText),
                      Positioned(top: 92, right: 0, child: reset)
                    ]));
          }),
          if (onRetry != null)
            MapRequestFailure(retry: onRetry!, filters: true),
          Text(sl ? 'Kje' : 'Where', style: t.smallStrong),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            choice(sl ? 'Na zemljevidu' : 'Map area', !near,
                () => _emit(state.withScope(KubusMapScope.currentViewport))),
            choice(sl ? 'V bližini' : 'Near me', near,
                () => _emit(state.withScope(KubusMapScope.nearMe)))
          ]),
          const SizedBox(height: 21),
          Text(sl ? 'Tvoja odkritja' : 'Found by you', style: t.smallStrong),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final entry in {
              KubusMapDiscoveryStatus.all: sl ? 'Vse' : 'All',
              KubusMapDiscoveryStatus.undiscovered: sl ? 'Še ne' : 'Not yet',
              KubusMapDiscoveryStatus.discovered: sl ? 'Odkrito' : 'Found'
            }.entries)
              choice(entry.value, state.discoveryStatus == entry.key,
                  () => _emit(state.withDiscoveryStatus(entry.key)))
          ]),
          Semantics(
              key: const ValueKey('map_filter_layer_count'),
              label: l10n.mapFilterVisibleLayerCountLabel(
                  state.visibleContentLayers.length,
                  ArtMarkerType.values.length),
              child: heading(sl ? 'Kaj naj prikažem' : 'What to show')),
          KubusMapMarkerLayerChips(
              l10n: l10n,
              visibility: {
                for (final type in ArtMarkerType.values)
                  type: state.visibleContentLayers.contains(type)
              },
              onToggle: (type, visible) => _emit(
                  state.withContentLayerVisibility(type, visible: visible))),
          heading(sl ? 'Dodatno' : 'Also'),
          MapFilterCheck(
              key: const ValueKey('map_filter_ar'),
              label: sl ? 'Na voljo v AR' : 'Ready for AR',
              active: state.arOnly,
              tap: () => _emit(state.withArOnly(!state.arOnly))),
          MapFilterCheck(
              key: const ValueKey('map_filter_favorites'),
              label: sl ? 'Shranjeno' : 'Saved by me',
              active: state.favoritesOnly,
              tap: () => _emit(state.withFavoritesOnly(!state.favoritesOnly))),
          heading(sl ? 'Razdalja' : 'Distance'),
          Wrap(spacing: 8, children: [
            for (final km in <num>{1, 5, 10, state.nearMeRadiusKm})
              if (km >= minNearMeRadiusKm && km <= maxNearMeRadiusKm)
                choice(
                    '${km == km.round() ? km.round() : km} km',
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

  String _formatRadius(double radius) {
    return radius == radius.roundToDouble()
        ? radius.toStringAsFixed(0)
        : radius.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final resolvedValue = value.clamp(min, max).toDouble();
    final label = l10n.mapFilterNearMeRadiusLabel(_formatRadius(resolvedValue));
    final divisions = ((max - min) * 2).round();

    return Semantics(
      container: true,
      label: label,
      enabled: enabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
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
            label: _formatRadius(resolvedValue),
            semanticFormatterCallback: (radius) =>
                l10n.mapFilterNearMeRadiusLabel(_formatRadius(radius)),
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}
