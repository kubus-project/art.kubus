import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;
  late String controllerSource;
  late String desktopSource;

  setUpAll(() {
    String read(String path) =>
        File(path).readAsStringSync().replaceAll('\r\n', '\n');
    // Each screen is read together with what both screens share.
    final shared = <String>[
      for (final part in const ['base', 'reads', 'targets', 'tutorial'])
        read('lib/screens/map_core/map_screen_$part.dart'),
    ].join();
    source = read('lib/screens/map_screen.dart') + shared;
    controllerSource =
        File('lib/features/map/controller/kubus_map_controller.dart')
            .readAsStringSync()
            .replaceAll('\r\n', '\n');
    desktopSource =
        read('lib/screens/desktop/desktop_map_screen.dart') + shared;
  });

  test('desktop marker preview chooses side placement on its live anchor', () {
    final overlay = desktopSource.substring(
      desktopSource.indexOf('Widget _buildMarkerOverlayLayer('),
      desktopSource.indexOf('Widget _buildMarkerOverlayPositionedCard('),
    );
    expect(overlay,
        contains('anchorPreference: MapMarkerOverlayAnchorPreference.desktop'));
    expect(overlay, contains('anchorListenable: selectedMarkerAnchorNotifier'));
    expect(overlay, contains('KubusMarkerOverlayPlacementStrategy.centered'));
  });

  group('mobile map dominant-surface integration', () {
    test('projects filters and discovery directly from coordinator state', () {
      // The former markerPreview exception let the strip hide the pin even
      // while the card itself cleared the measured chrome rectangles.
      expect(
        source,
        matches(RegExp(
          r'final showDiscovery =\s*hasDiscovery &&\s*'
          r'mapContextAllowsDiscoveryChrome\(activeSurface\) &&\s*'
          // Only a low window may put the closed strip away.
          r'\(discoveryOpen \|\|\s*room - \(_nearbySheetMinHeight \?\? 55\) >=\s*'
          r'KubusDiscoveryPathCard\.closedHeight\);',
        )),
      );
      expect(source, isNot(contains('bool _filtersExpanded')));
      expect(source, isNot(contains('bool _isDiscoveryExpanded')));
      expect(
          source,
          contains(
              'final activeSurface = mapUiStateCoordinator.value.contextSurface'));
      expect(source, contains('activeSurface == MapContextSurface.filters'));
      expect(source,
          matches(RegExp(r'contextSurface ==\s*MapContextSurface.discovery')));
    });

    test('search results suspend and restore the dominant surface', () {
      expect(
        source,
        contains('MapContextSurface.searchResults,\n'
            '          intent: MapSurfaceTransitionIntent.suspendCurrent'),
      );
      expect(source, contains('onDismiss: _dismissSearchResults'));
      expect(source, contains('restoreSuspendedSurface()'));
    });

    test('marker preview is conditionally mounted from coordinator state', () {
      expect(
        source,
        matches(
          RegExp(
            r'if \(ui\.contextSurface == MapContextSurface\.markerPreview\)\s+'
            r'_buildMarkerOverlay',
          ),
        ),
      );
    });

    test('primary controls remain mounted over the nearby sheet', () {
      expect(
        source,
        matches(
          RegExp(
            r'final nearbyStands = switch \(ui\.contextSurface\) \{\s*'
            r'MapContextSurface\.none \|\|\s*'
            r'MapContextSurface\.nearby \|\|\s*'
            r'MapContextSurface\.markerPreview =>\s*true,\s*'
            r'_ => false,\s*\};',
          ),
        ),
      );
      expect(source, contains('final tools = _buildPrimaryControls('));
      // Under the row on a phone held upright, over it when held sideways.
      expect(source, contains('if (nearbyStands && !toolsBeside) tools,'));
      expect(source, contains('if (nearbyStands && toolsBeside) tools,'));
    });

    test('marker preview uses the live anchored standard card', () {
      expect(
        source,
        contains('KubusMarkerOverlayPlacementStrategy.anchored'),
      );
      final overlayStart = source.indexOf('Widget _buildMarkerOverlay(');
      final cardStart = source.indexOf(
        'Widget _buildAnchoredMarkerOverlay(',
        overlayStart,
      );
      final overlaySource = source.substring(overlayStart, cardStart);
      expect(overlaySource, contains('MarkerSelectionDetail('));
      expect(overlaySource, isNot(contains('toScreenLocation(')));
      expect(overlaySource, isNot(contains('bottomDocked')));
      expect(overlaySource, isNot(contains('compactMobile')));
      expect(overlaySource, contains('selectedMarkerAnchorNotifier'));
      expect(overlaySource, contains('estimateCardHeight'));
      expect(overlaySource,
          contains('anchorPreference: MapMarkerOverlayAnchorPreference.phone'));
    });

    test('composition is one-shot and walking and follow retain the camera',
        () {
      expect(
        controllerSource,
        contains(
          'verticalComposition: '
          'MapMarkerOverlayVerticalComposition.lowerThird',
        ),
      );
      expect(
        controllerSource,
        contains('_lastCorrectedMarkerOverlayLayoutRevision'),
      );
      expect(controllerSource, contains('_markerCompositionInFlightToken'));
      expect(source,
          contains('cameraReserved: _isWalkingFocusedMode || autoFollow'));
      expect(controllerSource,
          contains('anchorPreference: request.anchorPreference'));
      expect(
        controllerSource,
        contains('queueOverlayAnchorRefresh(force: true)'),
      );
    });

    test('target acknowledgement is token-bound and follows final layout', () {
      final handlerStart =
          source.indexOf('void _handleMarkerOverlayLayoutResolved(');
      final nextMethod = source.indexOf(
        'void _publishMarkerChromeOcclusion(',
        handlerStart,
      );
      final handler = source.substring(handlerStart, nextMethod);
      expect(handler, contains('handleMarkerOverlayComposition'));
      expect(controllerSource, contains('_awaitingFinalMarkerLayoutToken'));
      expect(controllerSource, contains('onMarkerOverlayAcknowledged'));
      expect(
        source,
        contains('selectionToken: selection.selectionToken'),
      );
    });

    test('passive chrome is independently geometry-gated', () {
      expect(source, contains('plan.searchOccluded'));
      expect(source, contains('plan.discoveryOccluded'));
      expect(source, contains('plan.controlsOccluded'));
      expect(source, contains('plan.nearbyOccluded'));
      expect(source, contains('_rectInMapViewport(_searchSurfaceKey)'));
      expect(source, contains('_rectInMapViewport(_discoveryCardKey)'));
      expect(source, contains('_rectInMapViewport(_primaryControlsKey)'));
      expect(source, contains('_rectInMapViewport(_nearbyPeekKey)'));
    });

    test('search camera settles before marker selection', () {
      final searchStart = source.indexOf(
        'Future<void> _handleSearchResultTap(',
      );
      final searchEnd = source.indexOf(
        'ArtMarker? findLoadedMarkerForSearchResult',
        searchStart,
      );
      final searchHandler = source.substring(searchStart, searchEnd);
      expect(
        searchHandler,
        contains('await kubusMapController.animateTo('),
      );
      expect(
        searchHandler,
        isNot(contains('unawaited(\n        kubusMapController.animateTo(')),
      );
    });

    test('nearby extent sync cannot reopen during programmatic collapse', () {
      expect(source, contains('_suppressNearbySurfaceSync'));
      expect(source, contains('if (_suppressNearbySurfaceSync) return;'));
      expect(
        source,
        contains('MapContextSurface.nearby,\n'
            '        intent: MapSurfaceTransitionIntent.suspendCurrent'),
      );
      expect(source, contains('await _moveNearbySheet(_nearbySheetMinExtent)'));
      expect(source, contains('await _moveNearbySheet(target)'));
      expect(
          source,
          matches(RegExp(
              r'if \(motion.duration == Duration.zero\) \{\s*_sheetController.jumpTo\(extent\)')));
      expect('_sheetController.animateTo('.allMatches(source), hasLength(1));
    });

    test('nearby minimum follows the measured natural header', () {
      expect(source, contains('key: _nearbySheetKey'));
      expect(source, contains('headerMeasurementKey: _nearbySheetHeaderKey'));
      expect(source, contains('_scheduleNearbySheetGeometryMeasurement('));
      expect(source, contains('KubusNearbyArtSheetExtentBounds('));
      expect(source, contains('minChildSize: _nearbySheetMinExtent'));
      expect(source, contains('snapSizes: _nearbySheetSnapSizes'));
      expect(source, contains('_nearbySheetMinExtent + 0.02'));
      expect(source, contains('_nearbySheetMinExtent + 0.008'));
      expect(source, contains('_sheetController.jumpTo(bounds.minExtent)'));
      expect(
        source,
        contains('target.clamp(_nearbySheetMinExtent, _nearbySheetMax)'),
      );
    });

    test('rail builder never reads keyed chrome geometry mid-build', () {
      // The rail rebuilds on every Nearby extent change, and that change can
      // deactivate the search chrome in the same build pass. Its GlobalKey then
      // still resolves to a detached render object, and reading it throws
// The rail derives its height from available room without measuring peers.
      final builderStart = source.indexOf('Widget _buildPrimaryControls(');
      final builderEnd = source.indexOf(
        'void _scheduleNearbySheetGeometryMeasurement({',
        builderStart,
      );
      expect(builderStart, greaterThanOrEqualTo(0));
      expect(builderEnd, greaterThan(builderStart));
      final builder = source.substring(builderStart, builderEnd);
      expect(builder, contains('MapSearchRow.height(context)'));
      expect(builder, isNot(contains('_rectInMapViewport(')));

      expect(builder, isNot(contains('findRenderObject')));
      expect(builder, contains('valueListenable: _nearbySheetExtentNotifier'));
      expect(builder, contains('SingleChildScrollView('));
    });

    test('create marker becomes dominant only after prerequisites', () {
      expect(source,
          contains('final signerReady = await ensureMarkerSignerReady('));
      final signerGuard = source.indexOf('await readyMarkerEntry(');
      final begin = source.indexOf('mapUiStateCoordinator.beginCreateMarker()');
      final dialog = source.indexOf('result = await MapMarkerDialog.show(');
      final close = source.indexOf(
        'mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker)',
      );

      expect(signerGuard, greaterThanOrEqualTo(0));
      expect(begin, greaterThan(signerGuard));
      expect(dialog, greaterThan(begin));
      expect(close, greaterThan(dialog));
      expect(source, isNot(contains('bool _isCreateMarkerFlowActive')));
    });

    test('nearby-record handoff closes the form before opening its card', () {
      final handoffStart =
          source.indexOf('if (openNearbyRecord && nearbyRecord != null)');
      final handoffEnd = source.indexOf('if (result == null)', handoffStart);
      final handoff = source.substring(handoffStart, handoffEnd);
      final close = handoff.indexOf(
        'mapUiStateCoordinator.closeSurface(MapContextSurface.createMarker)',
      );
      final open = handoff.indexOf('_showArtMarkerDialog(nearbyRecord)');

      expect(close, greaterThanOrEqualTo(0));
      expect(open, greaterThan(close));
      expect(
        source,
        contains('MapContextSurface.createMarker &&\n'
            '            state.selectedMarker != null'),
        reason: 'the already selected record must survive the handoff',
      );
    });

    test('red plus always enters marker creation from location or map centre',
        () {
      final start = source.indexOf('Future<void> _handleCurrentLocationTap()');
      final end = source.indexOf(
        'MarkerSubjectData _snapshotMarkerSubjectData()',
        start,
      );
      expect(start, greaterThanOrEqualTo(0));
      expect(end, greaterThan(start));
      final handler = source.substring(start, end);

      expect(handler, contains('startMarkerCreationFlow('));
      expect(handler, contains('userLocation ?? cameraCenter'));
      expect(handler, isNot(contains('nearbyMarker')));
      expect(handler, isNot(contains('_showArtMarkerDialog(')));
    });

    test('tutorial state is mirrored and background taps clear context', () {
      expect(
        source,
        contains(
          'mapTutorialCoordinator.addListener(_handleMapTutorialStateChanged)',
        ),
      );
      expect(source, contains('mapUiStateCoordinator.setTutorial('));
      expect(source,
          contains('onBackgroundTap: () {\n        _dismissMapContext();'));
      expect(source, contains('mapUiStateCoordinator.dismissToMap('));
    });
  });
}
