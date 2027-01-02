import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mobile and desktop share leased walking-session semantics', () {
    // Each screen together with the state both screens share.
    final shared =
        File('lib/screens/map_core/map_screen_base.dart').readAsStringSync();
    final mobile =
        File('lib/screens/map_screen.dart').readAsStringSync() + shared;
    final desktop =
        File('lib/screens/desktop/desktop_map_screen.dart').readAsStringSync() +
            shared;

    for (final source in <String>[mobile, desktop]) {
      // The session lease is created from the intent, but only after the build
      // phase: `start` notifies listeners and would otherwise rebuild the
      // provider scope mid-build.
      expect(source, contains('walkingNavigationLease ??= provider.start('));
      expect(source, contains('addPostFrameCallback'));
      expect(source, contains('stopOwned(walkingNavigationLease)'));
      expect(source, contains('lease: walkingNavigationLease'));
      expect(source, contains('WalkingLocationApi? walkingLocationApi'));
      expect(
        source,
        contains('widget.walkingNavigationIntent == null &&'),
      );
      expect(source, contains('initialTarget.hasIdentity'));
    }
  });

  test('walking panel has foreground priority over marker previews', () {
    final mobile = File('lib/screens/map_screen.dart').readAsStringSync();
    final desktop =
        File('lib/screens/desktop/desktop_map_screen.dart').readAsStringSync();

    final mobileStack = mobile.indexOf('child: Stack(');
    final desktopStack = desktop.indexOf('child: Stack(');
    expect(
      mobile.indexOf('if (walkingIntent != null)', mobileStack),
      greaterThan(
          mobile.indexOf('_buildMarkerOverlay(themeProvider', mobileStack)),
    );
    expect(
      // Desktop draws the route panel after the marker layer.
      desktop.indexOf(
        '_buildWalkingNavigationOverlay(frame, show: route)',
        desktopStack,
      ),
      greaterThan(
          desktop.indexOf('return _buildMarkerOverlayLayer(', desktopStack)),
    );
  });

  test('desktop keeps the walking binding mounted while its panel gives way',
      () {
    // The binding is the only caller that keeps the route line and the follow
    // camera in step with the session. Search, filters and side panels hide
    // the panel; they must not unmount the binding.
    final desktop = File('lib/screens/desktop/desktop_map_screen.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    expect(
      desktop,
      contains('if (walkingIntent != null) '
          '_buildWalkingNavigationOverlay(frame, show: route),'),
    );
    expect(desktop, isNot(contains('if (route) _buildWalkingNavigation')));
    expect(
      desktop,
      contains('if (!show || !navigation.isVisible) '
          'return const SizedBox.shrink();'),
    );
  });

  test('desktop recenter requests permission while initial load stays passive',
      () {
    final desktop =
        File('lib/screens/desktop/desktop_map_screen.dart').readAsStringSync();
    final compactDesktop = desktop.replaceAll(RegExp(r'\s+'), ' ');

    // The control hands its tap to the recenter coordinator, which owns the
    // explicit (prompting) acquisition. Behaviour is pinned in
    // map_recenter_controller_test.dart; this keeps the wiring honest.
    expect(compactDesktop, contains('onCenterOnMe: _recenterOnUser,'));
    final recenterBody = compactDesktop.indexOf('void _recenterOnUser() {');
    expect(recenterBody, greaterThanOrEqualTo(0));
    final recenterCall =
        compactDesktop.indexOf('recenter.recenterOnUser(', recenterBody);
    expect(recenterCall, greaterThanOrEqualTo(0));
    expect(recenterCall - recenterBody, lessThan(300));
    final coordinator = File(
      'lib/features/map/shared/map_recenter_controller.dart',
    ).readAsStringSync();
    expect(coordinator, contains('acquire(requestPermission: true)'));

    final initialRefreshStart = compactDesktop.indexOf(
      'if (walkingIntent == null) { unawaited(_refreshUserLocation(',
    );
    final initialRefreshEnd = compactDesktop.indexOf(
      '_prefetchMarkerSubjects()',
      initialRefreshStart,
    );
    expect(initialRefreshStart, greaterThanOrEqualTo(0));
    expect(initialRefreshEnd, greaterThan(initialRefreshStart));
    expect(
      compactDesktop.substring(initialRefreshStart, initialRefreshEnd),
      isNot(contains('requestPermission: true')),
    );
    expect(compactDesktop,
        contains('_refreshUserLocation(requestPermission: true)'));
  });
}
