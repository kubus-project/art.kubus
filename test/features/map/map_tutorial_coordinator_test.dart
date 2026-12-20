import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/features/map/tutorial/map_tutorial_coordinator.dart';
import 'package:art_kubus/widgets/tutorial/interactive_tutorial_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MapTutorialCoordinator', () {
    test('progresses through steps and persists dismissal', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'one'),
          _binding(id: 'two'),
        ],
      );

      await coordinator.maybeStart();
      expect(coordinator.state.show, isTrue);
      expect(coordinator.state.index, 0);
      expect(coordinator.steps.length, 2);

      coordinator.next();
      expect(coordinator.state.index, 1);

      coordinator.back();
      expect(coordinator.state.index, 0);

      await coordinator.dismiss();
      expect(coordinator.state.show, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isTrue,
      );
    });

    test('deactivateForOwnerExit hides tutorial without persisting seen',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'one'),
        ],
      );
      await coordinator.maybeStart();

      expect(coordinator.state.show, isTrue);

      coordinator.deactivateForOwnerExit(reason: 'test-owner-exit');

      expect(coordinator.state.show, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isNot(isTrue),
      );
    });

    test('owner exit discards a pending tutorial start after disposal',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final pendingPreferences = Completer<SharedPreferences>();
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingDesktopSeenV2,
        sharedPreferencesLoader: () => pendingPreferences.future,
      );
      coordinator.configure(
        bindings: <MapTutorialStepBinding>[_binding(id: 'map')],
      );

      final pendingStart = coordinator.maybeStart();
      coordinator.deactivateForOwnerExit(reason: 'leave-map');
      coordinator.dispose();
      pendingPreferences.complete(prefs);
      await pendingStart;

      expect(coordinator.state.show, isFalse);
    });

    test('owner generation rejects a stale preferences completion', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final oldOwnerPreferences = Completer<SharedPreferences>();
      final currentOwnerPreferences = Completer<SharedPreferences>();
      var loaderCalls = 0;
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingDesktopSeenV2,
        sharedPreferencesLoader: () => ++loaderCalls == 1
            ? oldOwnerPreferences.future
            : currentOwnerPreferences.future,
      );
      coordinator.configure(
        bindings: <MapTutorialStepBinding>[_binding(id: 'map')],
      );

      final oldOwnerStart = coordinator.maybeStart();
      expect(loaderCalls, 1);
      coordinator.deactivateForOwnerExit(reason: 'leave-map');
      final currentOwnerStart = coordinator.maybeStart();
      expect(loaderCalls, 2);

      oldOwnerPreferences.complete(prefs);
      await oldOwnerStart;
      expect(
        coordinator.state.show,
        isFalse,
        reason: 'the previous owner preferences read must not start the new '
            'owner tutorial before its preferences read completes',
      );

      currentOwnerPreferences.complete(prefs);
      await currentOwnerStart;
      expect(coordinator.state.show, isTrue);
      coordinator.dispose();
    });

    test('dismiss still persists seen', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'one'),
        ],
      );
      await coordinator.maybeStart();
      await coordinator.dismiss();

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isTrue,
      );
    });

    test('filters out disabled/unavailable step bindings', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingDesktopSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'enabled'),
          _binding(id: 'disabled', enabled: false),
          _binding(
            id: 'missing_anchor',
            isAnchorAvailable: () => false,
          ),
        ],
      );

      expect(coordinator.steps.length, 1);
      expect(coordinator.state.stepCount, 1);
    });

    test('configure with empty active resolution does not mark seen', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var anchorReady = true;
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'map', isAnchorAvailable: () => anchorReady),
        ],
      );
      await coordinator.maybeStart();

      expect(coordinator.visible, isTrue);
      anchorReady = false;
      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'map', isAnchorAvailable: () => anchorReady),
        ],
      );

      expect(coordinator.visible, isTrue);
      expect(coordinator.steps.length, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isNot(isTrue),
      );
      coordinator.dispose();
    });

    test('does not start when already seen', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        PreferenceKeys.mapOnboardingDesktopSeenV2: true,
      });
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingDesktopSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'one'),
        ],
      );
      await coordinator.maybeStart();

      expect(coordinator.state.show, isFalse);
      expect(coordinator.state.index, 0);
    });

    test('starts later when maybeStart runs before anchors are available',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var anchorReady = false;
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(
            id: 'delayed',
            isAnchorAvailable: () => anchorReady,
          ),
        ],
      );

      await coordinator.maybeStart();
      expect(coordinator.state.show, isFalse);
      expect(coordinator.steps, isEmpty);

      anchorReady = true;
      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(
            id: 'delayed',
            isAnchorAvailable: () => anchorReady,
          ),
        ],
      );
      await Future<void>.delayed(Duration.zero);

      expect(coordinator.steps.length, 1);
      expect(coordinator.state.show, isTrue);
      expect(coordinator.state.index, 0);
    });

    test('retries start until anchors become available without reconfigure',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var anchorReady = false;
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(
            id: 'delayed_retry',
            isAnchorAvailable: () => anchorReady,
          ),
        ],
      );

      await coordinator.maybeStart();
      expect(coordinator.state.show, isFalse);

      anchorReady = true;
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(coordinator.state.show, isTrue);
      expect(coordinator.state.index, 0);
      expect(coordinator.steps.length, 1);
    });

    test('keeps visible tutorial through transient empty anchor frame',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var anchorReady = true;
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(
            id: 'transient',
            isAnchorAvailable: () => anchorReady,
          ),
        ],
      );
      await coordinator.maybeStart();

      expect(coordinator.state.show, isTrue);
      expect(coordinator.steps.length, 1);

      anchorReady = false;
      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(
            id: 'transient',
            isAnchorAvailable: () => anchorReady,
          ),
        ],
      );

      expect(coordinator.state.show, isTrue);
      expect(coordinator.steps.length, 1);

      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(coordinator.state.show, isTrue);
      expect(coordinator.steps.length, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isNot(isTrue),
      );

      await coordinator.dismiss();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isTrue,
      );
    });

    test('keeps visible tutorial through transient partial anchor frame',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var secondAnchorReady = true;
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'map'),
          _binding(
            id: 'filters',
            isAnchorAvailable: () => secondAnchorReady,
          ),
        ],
      );
      await coordinator.maybeStart();

      expect(coordinator.state.show, isTrue);
      expect(coordinator.steps.length, 2);

      secondAnchorReady = false;
      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'map'),
          _binding(
            id: 'filters',
            isAnchorAvailable: () => secondAnchorReady,
          ),
        ],
      );

      expect(coordinator.state.show, isTrue);
      expect(coordinator.steps.length, 2);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isNot(isTrue),
      );

      coordinator.dispose();
    });

    test('allows visible tutorial to update when a step is explicitly disabled',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'map'),
          _binding(id: 'travel'),
        ],
      );
      await coordinator.maybeStart();

      expect(coordinator.state.show, isTrue);
      expect(coordinator.steps.length, 2);

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'map'),
          _binding(id: 'travel', enabled: false),
        ],
      );

      expect(coordinator.state.show, isTrue);
      expect(coordinator.steps.length, 1);
    });

    test('remains visible across frames until intentionally dismissed',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final coordinator = MapTutorialCoordinator(
        seenPreferenceKey: PreferenceKeys.mapOnboardingMobileSeenV2,
      );

      coordinator.configure(
        bindings: <MapTutorialStepBinding>[
          _binding(id: 'one'),
          _binding(id: 'two'),
        ],
      );
      await coordinator.maybeStart();

      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(coordinator.visible, isTrue);
      expect(coordinator.currentIndex, 0);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isNot(isTrue),
      );

      await coordinator.dismiss();

      expect(coordinator.visible, isFalse);
      expect(
        prefs.getBool(PreferenceKeys.mapOnboardingMobileSeenV2),
        isTrue,
      );
    });
  });
}

MapTutorialStepBinding _binding({
  required String id,
  bool enabled = true,
  bool Function()? isAnchorAvailable,
}) {
  return MapTutorialStepBinding(
    id: id,
    enabled: enabled,
    isAnchorAvailable: isAnchorAvailable,
    step: TutorialStepDefinition(
      targetKey: GlobalKey(debugLabel: 'target_$id'),
      title: 'Title $id',
      body: 'Body $id',
      icon: Icons.map_outlined,
    ),
  );
}
