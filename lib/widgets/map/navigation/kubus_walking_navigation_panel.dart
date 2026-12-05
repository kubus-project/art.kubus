import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../features/map/navigation/walking_navigation_models.dart';
import '../../../providers/walking_navigation_provider.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/external_link_opener.dart';
import '../../common/kubus_badge.dart';
import '../../map_overlay_blocker.dart';
import '../kubus_map_glass_surface.dart';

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
  });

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
    final scheme = Theme.of(context).colorScheme;
    final instruction = _instruction(l10n, navigation);
    final openAttribution = onOpenAttribution ??
        () => unawaited(openExternalHttpsLink(walkingRouteAttributionUri));
    final remaining = l10n.walkingNavigationRemaining(
      _distance(navigation.remainingDistanceMeters),
      _duration(navigation.remainingDurationSeconds),
    );

    return Semantics(
      container: true,
      liveRegion: true,
      label: instruction,
      child: MapOverlayBlocker(
        child: buildKubusMapGlassSurface(
          context: context,
          kind: KubusMapGlassSurfaceKind.panel,
          overlayName: 'walking-navigation',
          tintBase: scheme.surface,
          borderRadius: BorderRadius.circular(KubusRadius.xl),
          padding: const EdgeInsets.all(KubusSpacing.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_instructionIcon(navigation.activeStep),
                        color: scheme.primary),
                    const SizedBox(width: KubusSpacing.sm),
                    Expanded(
                      child: Text(
                        instruction,
                        style: KubusTypography.textTheme.titleMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    KubusBadge(
                      text: l10n.walkingNavigationBeta,
                      variant: KubusBadgeVariant.status,
                      accent: scheme.primary,
                      compact: true,
                    ),
                  ],
                ),
                if (navigation.hasActiveRoute) ...[
                  const SizedBox(height: KubusSpacing.xs),
                  Text(remaining,
                      style: KubusTypography.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      )),
                ],
                const SizedBox(height: KubusSpacing.sm),
                Text(
                  l10n.walkingNavigationPreviewNotice(
                    WalkingNavigationLimits.maxRouteKilometers,
                  ),
                  style: KubusTypography.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KubusSpacing.xs),
                Semantics(
                  container: true,
                  link: true,
                  button: true,
                  label: l10n.walkingNavigationRouteAttribution,
                  hint: l10n.walkingNavigationRouteAttributionHint,
                  // excludeSemantics hides the InkWell's own node, so the tap
                  // action a screen reader activates is carried here.
                  onTap: openAttribution,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: openAttribution,
                    borderRadius: BorderRadius.circular(KubusRadius.sm),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        child: Text(
                          l10n.walkingNavigationRouteAttribution,
                          style: KubusTypography.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            decoration: TextDecoration.underline,
                            decorationColor: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: KubusSpacing.sm),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: KubusSpacing.xs,
                  runSpacing: KubusSpacing.xs,
                  children: [
                    ..._stateActions(l10n),
                    TextButton.icon(
                      style: _actionStyle,
                      onPressed: onEnd,
                      icon: const Icon(Icons.close),
                      label: Text(l10n.walkingNavigationEnd),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
    if (navigation.hasActiveRoute ||
        navigation.status == WalkingNavigationStatus.rerouting) {
      return <Widget>[
        TextButton.icon(
          style: _actionStyle,
          onPressed: onResume,
          icon: const Icon(Icons.my_location),
          label: Text(l10n.walkingNavigationResume),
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
        final step = navigation.activeStep;
        final base = switch (step?.modifier) {
          'left' ||
          'slight left' ||
          'sharp left' =>
            l10n.walkingNavigationTurnLeft,
          'right' ||
          'slight right' ||
          'sharp right' =>
            l10n.walkingNavigationTurnRight,
          _ when step?.type == 'depart' => l10n.walkingNavigationDepart,
          _ => l10n.walkingNavigationContinue,
        };
        final roadName = step?.roadName.trim() ?? '';
        return roadName.isEmpty ? base : '$base · $roadName';
      case WalkingNavigationStatus.idle:
        return l10n.walkingNavigationContinue;
    }
  }

  IconData _instructionIcon(WalkingRouteStep? step) => switch (step?.modifier) {
        'left' || 'slight left' || 'sharp left' => Icons.turn_left,
        'right' || 'slight right' || 'sharp right' => Icons.turn_right,
        _ => Icons.navigation_outlined,
      };

  String _distance(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(1)} km'
      : '${meters.round()} m';

  String _duration(double seconds) {
    final minutes = (seconds / 60).ceil().clamp(1, 999);
    return '$minutes min';
  }
}
