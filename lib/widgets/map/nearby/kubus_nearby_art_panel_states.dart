import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_pressable.dart';
import '../../inline_loading.dart';
import '../map_after_delay.dart';

/// One line, "Looking around…", with the loading mark. Nothing before 300 ms.
class KubusNearbyArtLoadingState extends StatelessWidget {
  const KubusNearbyArtLoadingState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return MapAfterDelay(
        child: Semantics(
            container: true,
            liveRegion: true,
            label: l10n.mapNearbyLooking,
            child: ExcludeSemantics(
                child: Padding(
                    padding: const EdgeInsets.all(21),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 13,
                        children: [
                          const InlineLoading.square(),
                          Expanded(
                              child: Text(l10n.mapNearbyLooking,
                                  style: KubusFamilyType.of(context).body)),
                        ])))));
  }
}

/// The read did not bring the places: said, with a way to repeat it.
class KubusNearbyArtFailedState extends StatelessWidget {
  const KubusNearbyArtFailedState({super.key, required this.retry});

  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final retry = this.retry;

    return Padding(
        padding: _actionStatePadding(context),
        // The words and Retry share a line where they fit.
        child: Wrap(
            spacing: 13,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                  liveRegion: true,
                  child: Text(l10n.mapNearbyLoadFailed, style: t.rowTitle)),
              if (retry != null)
                _StateAction(label: l10n.commonRetry, onPressed: retry),
            ]));
  }
}

/// "Near me" without a location: said, with the way to allow it and the way to
/// look around the map instead.
class KubusNearbyArtNoLocationState extends StatelessWidget {
  const KubusNearbyArtNoLocationState({super.key, required this.problem});

  final MapLocationProblem? problem;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final problem = this.problem;
    final words = Semantics(
        liveRegion: true,
        child: Text(problem?.message ?? l10n.mapLocationUnavailableToast,
            style: t.rowTitle));
    final actions = problem == null
        ? null
        : Wrap(spacing: 21, children: [
            _StateAction(label: problem.actionLabel, onPressed: problem.action),
            _StateAction(
                label: l10n.mapFilterScopeCurrentViewport,
                onPressed: problem.lookAround),
          ]);
    // On a phone with large text the words alone fill the half-open sheet, so
    // the actions come first there.
    final actionsFirst = !KubusGrid.of(context).isDesktop &&
        MediaQuery.textScalerOf(context).scale(17) > 22;

    return Padding(
        // The header keeps the 34 px under the word.
        padding: _actionStatePadding(context).copyWith(top: 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (actionsFirst && actions != null) actions,
          words,
          if (!actionsFirst && actions != null) actions,
        ]));
  }
}

/// What a surface can do about a missing location.
class MapLocationProblem {
  const MapLocationProblem(
      {required this.actionLabel,
      required this.action,
      required this.lookAround,
      this.message});

  /// Said instead of the general line, when there is more to tell.
  final String? message;

  final String actionLabel;
  final VoidCallback action;
  final VoidCallback lookAround;
}

/// A state with an action stands close under the header on a phone, so that the
/// action is inside the sheet.
EdgeInsets _actionStatePadding(BuildContext context) =>
    KubusGrid.of(context).isDesktop
        ? const EdgeInsets.all(21)
        : const EdgeInsets.fromLTRB(21, 0, 21, 0);

class _StateAction extends StatelessWidget {
  const _StateAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = KubusFamilyType.of(context);
    return KubusPressable(
        label: label,
        onPressed: onPressed,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: 1,
                heightFactor: 1,
                child: Text(label,
                    style: t.link.copyWith(
                        decoration: TextDecoration.underline,
                        decorationColor: t.link.color)))));
  }
}

/// The view is too wide to list places.
class KubusNearbyArtOverviewState extends StatelessWidget {
  const KubusNearbyArtOverviewState({super.key});

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(21),
      child: Text(AppLocalizations.of(context)!.mapGlobeOpen,
          style: KubusFamilyType.of(context).body));
}

class KubusNearbyArtEmptyState extends StatelessWidget {
  const KubusNearbyArtEmptyState({
    super.key,
    required this.viewportScope,
  });

  final bool viewportScope;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final hint = viewportScope
        ? l10n.mapNearbyNothingHint
        : l10n.mapNearbyNothingNearMeHint;
    // Near me counts from the person, not from the part of the map on screen.
    final title = viewportScope
        ? l10n.mapNearbyNothingTitle
        : l10n.mapNearbyNothingNearMeTitle;
    final semanticsLabel = '$title $hint';

    return Semantics(
        container: true,
        liveRegion: true,
        label: semanticsLabel,
        child: ExcludeSemantics(
            child: Padding(
                padding: const EdgeInsets.all(21),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.rowTitle),
                      Text(hint, style: t.body)
                    ]))));
  }
}
