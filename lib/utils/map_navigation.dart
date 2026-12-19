import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../config/config.dart';
import '../core/place_navigation.dart';
import '../core/shell_entry_screen.dart';
import '../features/map/controller/map_target_coordinator.dart';
import '../features/map/navigation/walking_navigation_models.dart';
import '../providers/map_deep_link_provider.dart';
import '../screens/desktop/desktop_shell_registry.dart';
import '../screens/desktop/desktop_shell.dart' show DesktopBreakpoints;
import '../screens/desktop/desktop_shell_scope.dart';

/// Every internal destination belongs to the shell's main map.
class MapNavigation {
  static void open(
    BuildContext context, {
    LatLng? center,
    double? zoom,
    bool autoFollow = false,
    String? initialMarkerId,
    String? initialArtworkId,
    String? initialSubjectId,
    String? initialSubjectType,
    String? initialTargetLabel,
    WalkingNavigationIntent? walkingNavigationIntent,
  }) {
    if (!AppConfig.allowsDestination('/explore')) return;
    final request = MapShellRequest(
      MapTargetIntent(
        exactMarkerId: initialMarkerId,
        artworkId: initialArtworkId,
        subjectId: initialSubjectId,
        subjectType: initialSubjectType,
        preferredPosition: center,
        preferredLabel: initialTargetLabel,
        minZoom: zoom ?? 16,
      ),
      walking: walkingNavigationIntent,
      autoFollow: autoFollow,
    );
    final requests = context.read<MapDeepLinkProvider>();
    void deliver() => requests.showOnMap(request);
    final desktop = DesktopShellScope.of(context);
    if (desktop != null) {
      _activate(desktop, deliver);
      return;
    }
    final shell = DesktopShellRegistry.instance.context;
    if (shell != null && Navigator.of(shell) == Navigator.of(context)) {
      unawaited(_returnToDesktop(shell, deliver));
      return;
    }
    if (DesktopBreakpoints.isDesktop(context)) {
      deliver();
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const ShellEntryScreen.map(),
      )));
      return;
    }
    unawaited(openShellTab(context, 0, onActivated: deliver));
  }

  static void _activate(DesktopShellScope shell, VoidCallback deliver) {
    final activate = shell.activateMap;
    if (activate == null) {
      shell.navigateToRoute('/explore');
    } else if (!activate()) {
      return;
    }
    deliver();
  }

  static Future<void> _returnToDesktop(
      BuildContext shell, VoidCallback deliver) async {
    final route = ModalRoute.of(shell);
    final navigator = Navigator.of(shell);
    if (route == null) return;
    while (shell.mounted && route.isActive && !route.isCurrent) {
      Route<dynamic>? top;
      navigator.popUntil((r) {
        top = r;
        return true;
      });
      if (!await navigator.maybePop() || top?.isActive == true) return;
    }
    if (!shell.mounted || !route.isCurrent) return;
    final scope = DesktopShellScope.of(shell);
    if (scope != null) _activate(scope, deliver);
  }

  static void openWalking(
    BuildContext context, {
    required WalkingNavigationIntent intent,
  }) {
    if (!AppConfig.isFeatureEnabled('mapWalkingNavigation')) return;
    open(
      context,
      center: intent.destination,
      zoom: 17,
      autoFollow: true,
      walkingNavigationIntent: intent,
    );
  }
}
