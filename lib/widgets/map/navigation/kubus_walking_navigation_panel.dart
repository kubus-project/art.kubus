import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../features/map/navigation/walking_navigation_models.dart';
import '../../../features/map/shared/map_recenter_feedback.dart';
import '../../../providers/walking_navigation_provider.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/kubus_distance_format.dart';
import '../../../utils/external_link_opener.dart';
import '../../../utils/map_destination_actions.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../common/kubus_offset_block.dart';
import '../../map_overlay_blocker.dart';
import 'map_route_sheet.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../utils/kubus_date_format.dart';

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
                Text(l10n.mapRouteOnTheWay, style: t.smallStrong),
                for (final step
                    in navigation.route!.steps.skip(navigation.activeStepIndex))
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      child: Row(spacing: 8, children: [
                        Expanded(child: Text(_step(l10n, step), style: t.body)),
                        Text(formatDistanceMeters(l10n, step.distanceMeters),
                            style: t.small)
                      ]))
              ] else ...[
                KubusFamilyBrandText(instruction, style: t.rowTitle),
                // The last step of the desktop list brings its own 13.
                const SizedBox(height: 13),
              ],
              // Three groups, 13 apart: the above, the beta note, the source.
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
                  // The 13 above the line is part of its 44 px target.
                  child: InkWell(
                      onTap: openAttribution,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Padding(
                              padding:
                                  const EdgeInsets.only(top: 13, bottom: 9.5),
                              child: Text(
                                  l10n.walkingNavigationRouteAttribution,
                                  style: t.link.copyWith(
                                      fontWeight: FontWeight.w400,
                                      decoration: TextDecoration.underline,
                                      decorationColor: t.link.color)))))),
              // One under the other, so that each starts on the text's edge.
              if (!active) ..._stateActions(l10n),
              TextButton(
                  style: _actionStyle,
                  onPressed: onEnd,
                  child: Text(l10n.walkingNavigationEnd))
            ]));
    if (!active) {
      return MapOverlayBlocker(
          child: KubusOffsetBlock(
              child: SingleChildScrollView(
                  primary: false,
                  // As wide as its place, never as its longest line: the
                  // browser's pointer shield lets go of the width.
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (header != null) header,
                        Padding(
                            padding: const EdgeInsets.all(21), child: details)
                      ]))));
    }
    final eta = DateTime.now()
        .add(Duration(seconds: navigation.remainingDurationSeconds.ceil()));
    final intent = navigation.intent;
    return MapRouteSheet(
        header: header,
        desktop: desktop,
        details: details,
        duration: _duration(l10n, navigation.remainingDurationSeconds),
        distance:
            formatDistanceMeters(l10n, navigation.remainingDistanceMeters),
        arrival: KubusDateFormat.clock(context, eta),
        walkAction: l10n.mapCenterOnMeTooltip,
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
                  ScaffoldMessenger.of(context).showKubusSnackBar(
                    SnackBar(content: Text(l10n.commonSomethingWentWrong)),
                    overMap: true,
                  );
                }
              });
  }

  /// Every action in the panel is at least 44 logical pixels tall, also on
  /// desktop platforms, whose default shrink-wraps buttons and applies the
  /// compact visual density that takes another 8 px off the minimum height.
  /// The words stand 11.5 below the top of the target at every text size, so
  /// that the first action is 21 under the source line.
  ///
  /// Only size and place are set: how a link looks is the app theme's to say.
  static final ButtonStyle _actionStyle = TextButton.styleFrom(
    minimumSize: const Size(48, 44),
    // The words start on the panel's text edge.
    padding: const EdgeInsets.symmetric(vertical: 11.5),
    alignment: Alignment.topLeft,
    visualDensity: VisualDensity.standard,
    // The 44 above is the target; a padded one would push the words down.
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  /// Blocked for the site: there are no app settings to open, only the
  /// browser's own, and then another try.
  bool get _blockedInBrowser =>
      navigation.failureKind ==
          WalkingNavigationFailureKind.locationPermissionDeniedPermanently &&
      MapRecenterFeedback.blockedInBrowser(
          WalkingLocationAccessStatus.permissionDeniedPermanently);

  List<Widget> _stateActions(AppLocalizations l10n) {
    if (navigation.status == WalkingNavigationStatus.arrived) {
      return <Widget>[
        TextButton(
          style: _actionStyle,
          onPressed: onViewDestination,
          child: Text(l10n.walkingNavigationViewDestination),
        ),
      ];
    }
    if (navigation.status == WalkingNavigationStatus.error) {
      if (navigation.isOutOfCoverage) {
        // Permanent state: the only way forward is the external-maps handoff,
        // so no retry control is offered.
        return <Widget>[
          TextButton(
            style: _actionStyle,
            onPressed: onUseExternalMaps,
            child: Text(l10n.walkingNavigationOpenInMapsApp),
          ),
        ];
      }
      final primary = switch (navigation.failureKind) {
        WalkingNavigationFailureKind.locationPermissionDeniedPermanently
            when _blockedInBrowser =>
          TextButton(
            style: _actionStyle,
            onPressed: onAllowLocation,
            child: Text(l10n.walkingNavigationRetry),
          ),
        WalkingNavigationFailureKind.locationPermissionDenied => TextButton(
            style: _actionStyle,
            onPressed: onAllowLocation,
            child: Text(l10n.walkingNavigationAllowLocation),
          ),
        WalkingNavigationFailureKind.locationPermissionDeniedPermanently =>
          TextButton(
            style: _actionStyle,
            onPressed: onOpenAppSettings,
            child: Text(l10n.walkingNavigationOpenAppSettings),
          ),
        WalkingNavigationFailureKind.locationServicesDisabled => TextButton(
            style: _actionStyle,
            onPressed: onOpenLocationSettings,
            child: Text(l10n.walkingNavigationOpenLocationSettings),
          ),
        _ => TextButton(
            style: _actionStyle,
            onPressed: onRetry,
            child: Text(l10n.walkingNavigationRetry),
          ),
      };
      return <Widget>[
        primary,
        TextButton(
          style: _actionStyle,
          onPressed: onUseExternalMaps,
          child: Text(l10n.walkingNavigationOpenInMapsApp),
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
            _blockedInBrowser
                ? l10n.mapCenterOnMePermissionBlockedBrowser
                : l10n.walkingNavigationPermissionDeniedPermanently,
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

  String _duration(AppLocalizations l10n, double seconds) {
    final minutes = (seconds / 60).ceil().clamp(1, 999);
    return l10n.spatialDurationMinutes(minutes);
  }
}
