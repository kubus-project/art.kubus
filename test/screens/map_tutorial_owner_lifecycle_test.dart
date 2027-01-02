import 'dart:async';
import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/map/tutorial/map_tutorial_coordinator.dart';
import 'package:art_kubus/widgets/tutorial/interactive_tutorial_overlay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

// A map screen is read together with what both screens share.
String _readNormalized(String path) => !path.endsWith('map_screen.dart')
    ? _read(path)
    : <String>[
        path,
        for (final part in const ['base', 'reads', 'targets', 'tutorial'])
          'lib/screens/map_core/map_screen_$part.dart',
      ].map(_read).join();

void main() {
  group('map tutorial owner lifecycle wiring', () {
    test('mobile map tab switch away deactivates tutorial without persisting',
        () {
      final source = _readNormalized('lib/screens/map_screen.dart');

      expect(
        source,
        contains(
          "deactivateRootTutorialOwner(reason: 'mobile-map-tab-hidden')",
        ),
      );
      expect(
        source,
        contains(
          "deactivateRootTutorialOwner(reason: 'mobile-map-route-hidden')",
        ),
      );
      expect(
        source,
        contains("deactivateRootTutorialOwner(reason: 'mobile-map-dispose')"),
      );
      expect(
        source,
        isNot(contains(
          "mapTutorialCoordinator.dismiss();\n"
          "    tutorialOverlayController?.unbindDriver",
        )),
      );
    });

    test('mobile map removes build-time tutorial mutation', () {
      final source = _readNormalized('lib/screens/map_screen.dart');

      expect(source, contains('scheduleMapTutorialConfigure('));
      expect(source, contains('scheduleMapTutorialStartIfEligible('));
      expect(
        source,
        isNot(contains(
          'final l10n = AppLocalizations.of(context)!;\n'
          '    mapTutorialCoordinator.configure(',
        )),
      );
    });

    test('desktop map removes build-time tutorial mutation', () {
      final source =
          _readNormalized('lib/screens/desktop/desktop_map_screen.dart');

      expect(source, contains('scheduleMapTutorialConfigure('));
      expect(source, contains('scheduleMapTutorialStartIfEligible('));
      expect(
        source,
        isNot(contains(
          'final l10n = AppLocalizations.of(context)!;\n'
          '    mapTutorialCoordinator.configure(',
        )),
      );
    });

    test('startup gate requires active owner and two stable checks', () {
      final mobile = _readNormalized('lib/screens/map_screen.dart');
      final desktop =
          _readNormalized('lib/screens/desktop/desktop_map_screen.dart');

      for (final source in <String>[mobile, desktop]) {
        expect(
            source, contains('final generation = _mapTutorialOwnerGeneration'));
        expect(source, contains('await WidgetsBinding.instance.endOfFrame'));
        expect(source, contains('second.signature != first.signature'));
        expect(source, contains('_isMapTutorialFirstRectStable('));
        expect(source, contains('hasPersistedSeen()'));
      }
    });

    test('direct map targets suppress automatic tutorial takeover', () {
      final mobile = _readNormalized('lib/screens/map_screen.dart');
      final desktop =
          _readNormalized('lib/screens/desktop/desktop_map_screen.dart');

      for (final source in <String>[mobile, desktop]) {
        expect(source, contains('if (hasInitialDirectTarget) return;'));
        // A place handed over by another page counts the same.
        expect(source, contains('if (askedForPlace) return;'));
        expect(source, contains('request.target.hasIdentity ||'));
        expect(source, contains('widget.initialMarkerId'));
        expect(source, contains('widget.initialArtworkId'));
        expect(source, contains('widget.initialSubjectId'));
      }
    });

    test('the shared start gate waits for a panel to close on both layouts',
        () async {
      for (final layout in const ['phone', 'desktop']) {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final preferences = await SharedPreferences.getInstance();
        final heldRead = Completer<SharedPreferences>();
        var reads = 0;
        var panelOpen = false;
        var visibleChanges = 0;
        final coordinator = MapTutorialCoordinator(
          seenPreferenceKey: layout == 'phone'
              ? PreferenceKeys.mapOnboardingMobileSeenV2
              : PreferenceKeys.mapOnboardingDesktopSeenV2,
          sharedPreferencesLoader: () => ++reads == 1
              ? heldRead.future
              : Future<SharedPreferences>.value(preferences),
        );
        coordinator.configure(bindings: <MapTutorialStepBinding>[
          _binding(layout),
        ]);
        coordinator.addListener(() {
          if (coordinator.visible) visibleChanges += 1;
        });

        final pendingStart = coordinator.maybeStart(
          mayShow: () => !panelOpen,
        );
        expect(reads, 1, reason: '$layout starts its final read');
        panelOpen = true;
        heldRead.complete(preferences);
        await pendingStart;

        expect(coordinator.visible, isFalse,
            reason: '$layout opened a panel during the final wait');
        panelOpen = false;
        coordinator.retryPendingStart();
        await Future<void>.delayed(Duration.zero);
        expect(coordinator.visible, isTrue,
            reason: '$layout starts after the panel closes');
        expect(visibleChanges, 1,
            reason: '$layout starts the unseen tour once');
        coordinator.dispose();
      }
    });

    test('mobile schedules tutorial start only when route and tab are active',
        () {
      final source = _readNormalized('lib/screens/map_screen.dart');

      expect(source, contains('if (!isRouteVisible) return false;'));
      expect(source, contains('if (!mapTabShown) return false;'));
      expect(source, contains('bool get mapTabShown => _isMapTabVisible;'));
      expect(source,
          contains('if (tutorialOverlayController == null) return false;'));
    });

    test('pending tutorial starts are cancelled before mobile owner exit', () {
      final source = _readNormalized('lib/screens/map_screen.dart');
      final generationIndex =
          source.indexOf('_mapTutorialOwnerGeneration += 1;');
      final cancelIndex = source.indexOf('_cancelMapTutorialStartRetry();');
      final deactivateIndex = source.indexOf(
        'mapTutorialCoordinator.deactivateForOwnerExit(reason: reason);',
      );

      expect(generationIndex, isNonNegative);
      expect(cancelIndex, isNonNegative);
      expect(deactivateIndex, isNonNegative);
      expect(generationIndex, lessThan(deactivateIndex));
      expect(cancelIndex, lessThan(deactivateIndex));
    });

    test('route invisible deactivates before mobile targets can detach', () {
      final source = _readNormalized('lib/screens/map_screen.dart');
      final routeHiddenIndex = source.indexOf(
        "deactivateRootTutorialOwner(reason: 'mobile-map-route-hidden')",
      );
      final routeVisibleAssignIndex = source.indexOf(
        'isRouteVisible = isVisible;',
        routeHiddenIndex,
      );

      expect(routeHiddenIndex, isNonNegative);
      expect(routeVisibleAssignIndex, isNonNegative);
      expect(routeHiddenIndex, lessThan(routeVisibleAssignIndex));
    });

    test('desktop map route switch deactivates tutorial without persisting',
        () {
      final source =
          _readNormalized('lib/screens/desktop/desktop_map_screen.dart');

      expect(
        source,
        contains(
          "deactivateRootTutorialOwner(reason: 'desktop-map-route-hidden')",
        ),
      );
      expect(
        source,
        contains(
          "deactivateRootTutorialOwner(reason: 'desktop-map-dispose')",
        ),
      );
    });

    test('pending tutorial starts are cancelled before desktop owner exit', () {
      final source =
          _readNormalized('lib/screens/desktop/desktop_map_screen.dart');
      final generationIndex =
          source.indexOf('_mapTutorialOwnerGeneration += 1;');
      final cancelIndex = source.indexOf('_cancelMapTutorialStartRetry();');
      final deactivateIndex = source.indexOf(
        'mapTutorialCoordinator.deactivateForOwnerExit(reason: reason);',
      );

      expect(generationIndex, isNonNegative);
      expect(cancelIndex, isNonNegative);
      expect(deactivateIndex, isNonNegative);
      expect(generationIndex, lessThan(deactivateIndex));
      expect(cancelIndex, lessThan(deactivateIndex));
    });

    test('scope changes deactivate and cancel pending tutorial starts', () {
      final mobile = _readNormalized('lib/screens/map_screen.dart');
      final desktop =
          _readNormalized('lib/screens/desktop/desktop_map_screen.dart');

      expect(
        mobile,
        contains(
            "deactivateRootTutorialOwner(reason: 'mobile-map-scope-changed')"),
      );
      expect(
        desktop,
        contains(
            "deactivateRootTutorialOwner(reason: 'desktop-map-scope-changed')"),
      );
    });

    test('readiness failure cannot call maybeStart', () {
      final source = _readNormalized('lib/screens/map_screen.dart');
      final readinessFailureIndex = source.indexOf('if (!first.ready)');
      final retryIndex = source.indexOf(
        '_scheduleMapTutorialStartRetry(reason: first.reason);',
        readinessFailureIndex,
      );
      final maybeStartIndex = source.indexOf(
        'mapTutorialCoordinator.maybeStart(',
        readinessFailureIndex,
      );

      expect(readinessFailureIndex, isNonNegative);
      expect(retryIndex, isNonNegative);
      expect(maybeStartIndex, isNonNegative);
      expect(retryIndex, lessThan(maybeStartIndex));
    });

    test('desktop shell switch away from Explore deactivates map owner', () {
      final source = _readNormalized('lib/screens/desktop/desktop_shell.dart');

      expect(source, contains("deactivateOwner(\n      'desktop-explore-map'"));
      expect(
        source,
        contains(
            "_deactivateExploreTutorial(reason: 'desktop-shell-nav-change')"),
      );
      expect(
        source,
        contains(
            "_deactivateExploreTutorial(reason: 'desktop-shell-route-change')"),
      );
    });

    test('mobile shell switch away from map deactivates map owner', () {
      final source = _readNormalized('lib/main_app.dart');

      expect(source, contains("deactivateOwner(\n        'mobile-map'"));
      expect(source, contains("reason: 'mobile-shell-nav-tap'"));
      expect(source, contains("reason: 'mobile-shell-tab-change'"));
    });

    test('overlay geometry is scoped by tutorial session key', () {
      final presenter = _readNormalized(
          'lib/widgets/tutorial/tutorial_overlay_presenter.dart');
      final overlay = _readNormalized(
          'lib/widgets/tutorial/interactive_tutorial_overlay.dart');

      expect(presenter, contains('sessionKey:'));
      expect(presenter, contains('driver.hashCode'));
      expect(overlay, contains('oldWidget.sessionKey != widget.sessionKey'));
      expect(overlay, contains('_clearCachedGeometry();'));
    });
  });
}

MapTutorialStepBinding _binding(String id) => MapTutorialStepBinding(
      id: id,
      step: TutorialStepDefinition(
        targetKey: GlobalKey(debugLabel: 'target_$id'),
        title: 'Title $id',
        body: 'Body $id',
      ),
    );
