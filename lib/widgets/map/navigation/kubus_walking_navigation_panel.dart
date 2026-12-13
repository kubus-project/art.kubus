import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../features/map/navigation/walking_navigation_models.dart';
import '../../../providers/walking_navigation_provider.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/external_link_opener.dart';
import '../../../utils/map_destination_actions.dart';
import '../../common/kubus_offset_block.dart';
import '../../map_overlay_blocker.dart';
import 'map_route_sheet.dart';

/// Where the OpenStreetMap licence (ODbL) notice links to.
final Uri walkingRouteAttributionUri =
    Uri.parse('https://www.openstreetmap.org/copyright');

class KubusWalkingNavigationPanel extends StatelessWidget {
  const KubusWalkingNavigationPanel({
    super.key,
    required this.navigation,
    required this.onEnd,
    required this.onResume,
    required this.onRetry,
    required this.onAllowLocation,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
    required this.onUseExternalMaps,
    required this.onViewDestination,
    this.onOpenAttribution,
    this.desktop = false,
  });

  final bool desktop;
  final WalkingNavigationProvider navigation;
  final VoidCallback onEnd;
  final VoidCallback onResume;
  final VoidCallback onRetry;
  final VoidCallback onAllowLocation;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onOpenLocationSettings;
  final VoidCallback onUseExternalMaps;
  final VoidCallback onViewDestination;

  /// Opens the OpenStreetMap copyright page. Defaults to the system browser.
  final VoidCallback? onOpenAttribution;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final instruction = _instruction(l10n, navigation);
    final openAttribution = onOpenAttribution ??
        () => unawaited(openExternalHttpsLink(walkingRouteAttributionUri));
    final header = desktop
        ? MapRouteHeader(
            destination: navigation.intent?.destinationLabel ?? '',
            close: onEnd,
            desktop: true)
        : null;
    final active = navigation.hasActiveRoute &&
        navigation.status != WalkingNavigationStatus.error &&
        navigation.status != WalkingNavigationStatus.arrived;
    final details = Semantics(
        container: true,
        liveRegion: true,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (desktop && active && navigation.route != null) ...[
                Text(
                    Localizations.localeOf(context).languageCode == 'sl'
                        ? 'Na poti'
                        : 'On the way',
                    style: t.smallStrong),
                for (final step
                    in navigation.route!.steps.skip(navigation.activeStepIndex))
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      child: Row(spacing: 8, children: [
                        Expanded(child: Text(_step(l10n, step), style: t.body)),
                        Text(_distance(step.distanceMeters), style: t.small)
                      ]))
              ] else
                Text(instruction, style: t.rowTitle),
              Text(l10n.walkingNavigationBeta, style: t.smallStrong),
              Text(
                  l10n.walkingNavigationPreviewNotice(
                      WalkingNavigationLimits.maxRouteKilometers),
                  style: t.small),
              Semantics(
                  container: true,
                  link: true,
                  button: true,
                  label: l10n.walkingNavigationRouteAttribution,
                  hint: l10n.walkingNavigationRouteAttributionHint,
                  onTap: openAttribution,
                  excludeSemantics: true,
                  child: InkWell(
                      onTap: openAttribution,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: 1,
                              child: Text(
                                  l10n.walkingNavigationRouteAttribution,
                                  style: t.link))))),
              Wrap(children: [
                if (!active) ..._stateActions(l10n),
                TextButton(
                    style: _actionStyle,
                    onPressed: onEnd,
                    child: Text(l10n.walkingNavigationEnd))
              ])
            ]));
    if (!active) {
      return MapOverlayBlocker(
          child: KubusOffsetBlock(
              child: SingleChildScrollView(
                  primary: false,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (header != null) header,
                    Padding(padding: const EdgeInsets.all(21), child: details)
                  ]))));
    }
    final eta = DateTime.now()
        .add(Duration(seconds: navigation.remainingDurationSeconds.ceil()));
    final intent = navigation.intent;
    return MapRouteSheet(
        header: header,
        desktop: desktop,
        details: details,
        duration: _duration(navigation.remainingDurationSeconds),
        distance: _distance(navigation.remainingDistanceMeters),
        arrival:
            '${eta.hour.toString().padLeft(2, '0')}:${eta.minute.toString().padLeft(2, '0')}',
        walkAction: l10n.walkingNavigationResume,
        onWalk: onResume,
        onExternal: intent == null
            ? null
            : (mode) async {
                final target = MapDestination.fromWalkingIntent(intent);
                if (!target.isValid) return;
                final base = target.walkingExternalUri;
                final ok = await openExternalHttpsLink(base.replace(
                    queryParameters: {
                      ...base.queryParameters,
                      'travelmode': mode
                    }));
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.commonSomethingWentWrong)));
                }
              });
  }

  /// Every action in the panel is at least 44 logical pixels tall, also on
  /// desktop platforms, whose default shrink-wraps buttons and applies the
  /// compact visual density that takes another 8 px off the minimum height.
  /// Only the size is set: shape and colours still come from the app theme.
  static final ButtonStyle _actionStyle = TextButton.styleFrom(
    minimumSize: const Size(0, 44),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.padded,
  );

  List<Widget> _stateActions(AppLocalizations l10n) {
    if (navigation.status == WalkingNavigationStatus.arrived) {
      return <Widget>[
        TextButton.icon(
          style: _actionStyle,
          onPressed: onViewDestination,
          icon: const Icon(Icons.place_outlined),
          label: Text(l10n.walkingNavigationViewDestination),
        ),
      ];
    }
    if (navigation.status == WalkingNavigationStatus.error) {
      if (navigation.isOutOfCoverage) {
        // Permanent state: the only way forward is the external-maps handoff,
        // so no retry control is offered.
        return <Widget>[
          TextButton.icon(
            style: _actionStyle,
            onPressed: onUseExternalMaps,
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.walkingNavigationOpenInMapsApp),
          ),
        ];
      }
      final primary = switch (navigation.failureKind) {
        WalkingNavigationFailureKind.locationPermissionDenied =>
          TextButton.icon(
            style: _actionStyle,
            onPressed: onAllowLocation,
            icon: const Icon(Icons.location_on_outlined),
            label: Text(l10n.walkingNavigationAllowLocation),
          ),
        WalkingNavigationFailureKind.locationPermissionDeniedPermanently =>
          TextButton.icon(
            style: _actionStyle,
            onPressed: onOpenAppSettings,
            icon: const Icon(Icons.settings_outlined),
            label: Text(l10n.walkingNavigationOpenAppSettings),
          ),
        WalkingNavigationFailureKind.locationServicesDisabled =>
          TextButton.icon(
            style: _actionStyle,
            onPressed: onOpenLocationSettings,
            icon: const Icon(Icons.location_searching),
            label: Text(l10n.walkingNavigationOpenLocationSettings),
          ),
        _ => TextButton.icon(
            style: _actionStyle,
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(l10n.walkingNavigationRetry),
          ),
      };
      return <Widget>[
        primary,
        TextButton.icon(
          style: _actionStyle,
          onPressed: onUseExternalMaps,
          icon: const Icon(Icons.open_in_new),
          label: Text(l10n.walkingNavigationOpenInMapsApp),
        ),
      ];
    }
    return const <Widget>[];
  }

  String _instruction(
    AppLocalizations l10n,
    WalkingNavigationProvider navigation,
  ) {
    switch (navigation.status) {
      case WalkingNavigationStatus.awaitingLocation:
        return l10n.walkingNavigationWaitingForLocation;
      case WalkingNavigationStatus.requestingPermission:
        return l10n.walkingNavigationRequestingPermission;
      case WalkingNavigationStatus.calculating:
        return l10n.walkingNavigationCalculating;
      case WalkingNavigationStatus.arrived:
        return l10n.walkingNavigationArrived;
      case WalkingNavigationStatus.error:
        return switch (navigation.failureKind) {
          WalkingNavigationFailureKind.locationPermissionDenied =>
            l10n.walkingNavigationPermissionDenied,
          WalkingNavigationFailureKind.locationPermissionDeniedPermanently =>
            l10n.walkingNavigationPermissionDeniedPermanently,
          WalkingNavigationFailureKind.locationServicesDisabled =>
            l10n.walkingNavigationServicesDisabled,
          WalkingNavigationFailureKind.locationUnavailable =>
            l10n.walkingNavigationLocationUnavailable,
          WalkingNavigationFailureKind.locationTimedOut =>
            l10n.walkingNavigationLocationTimedOut,
          WalkingNavigationFailureKind.noRoute => l10n.walkingNavigationNoRoute,
          WalkingNavigationFailureKind.routeTooLong =>
            l10n.walkingNavigationRouteTooLong(
              WalkingNavigationLimits.maxRouteKilometers,
            ),
          WalkingNavigationFailureKind.routeSourceTimeout =>
            l10n.walkingNavigationRouteSourceTimeout,
          WalkingNavigationFailureKind.routeNetwork =>
            l10n.walkingNavigationRouteNetworkFailure,
          WalkingNavigationFailureKind.routeMalformed =>
            l10n.walkingNavigationRouteMalformed,
          WalkingNavigationFailureKind.routeOutOfCoverage =>
            l10n.walkingNavigationOutOfCoverage,
          null => l10n.walkingNavigationRouteUnavailable,
        };
      case WalkingNavigationStatus.rerouting:
        return l10n.walkingNavigationRerouting;
      case WalkingNavigationStatus.active:
        return _step(l10n, navigation.activeStep);
      case WalkingNavigationStatus.idle:
        return l10n.walkingNavigationContinue;
    }
  }

  String _step(AppLocalizations l10n, WalkingRouteStep? step) {
    final base = switch (step?.modifier) {
      'left' || 'slight left' || 'sharp left' => l10n.walkingNavigationTurnLeft,
      'right' ||
      'slight right' ||
      'sharp right' =>
        l10n.walkingNavigationTurnRight,
      _ when step?.type == 'depart' => l10n.walkingNavigationDepart,
      _ => l10n.walkingNavigationContinue,
    };
    final roadName = step?.roadName.trim() ?? '';
    return roadName.isEmpty ? base : '$base · $roadName';
  }

  String _distance(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(1)} km'
      : '${meters.round()} m';

  String _duration(double seconds) {
    final minutes = (seconds / 60).ceil().clamp(1, 999);
    return '$minutes min';
  }
}
