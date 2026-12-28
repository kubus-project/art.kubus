import 'package:art_kubus/features/map/shared/map_marker_overlay_viewport_planner.dart';
import 'package:art_kubus/widgets/map/glass/kubus_map_platform_backdrop_mount.dart';
import 'package:art_kubus/widgets/map/overlays/kubus_marker_overlay_card_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final phone in [true, false]) {
    testWidgets('no transient card before map projection, phone=$phone',
        (tester) async {
      final anchor = ValueNotifier<Offset?>(null);
      addTearDown(anchor.dispose);
      const key = ValueKey('projected-card');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: KubusMarkerOverlayCardWrapper(
          anchorListenable: anchor,
          fallbackAnchorResolver: phone ? (_) => const Offset(310, 260) : null,
          cardBuilder: (_, layout) => const SizedBox.expand(key: key),
        )),
      ));
      expect(find.byKey(key), findsNothing);
      await tester.pump(const Duration(milliseconds: 75));
      expect(find.byKey(key), findsNothing);
      anchor.value = const Offset(450, 260);
      await tester.pump();
      expect(find.byKey(key), findsOneWidget);
      expect(
          find.byKey(const ValueKey<String>('kubus_marker_overlay_centered')),
          findsNothing);
      anchor.value = null;
      await tester.pump();
      expect(find.byKey(key), findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(key), findsOneWidget,
          reason: 'failed projection must still leave the record usable');
    });
  }
  for (final (mode, size, anchor, origin, lineAtDoubleText) in [
    (
      MapMarkerOverlayAnchorPreference.phone,
      const Size(390, 844),
      const Offset(239, 320),
      const Offset(21, 445),
      false,
    ),
    (
      MapMarkerOverlayAnchorPreference.desktop,
      const Size(1440, 900),
      const Offset(820, 389),
      const Offset(930, 311),
      true,
    ),
  ]) {
    testWidgets('approved ${mode.name} card follows live anchor changes',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final projection = ValueNotifier<Offset?>(anchor);
      addTearDown(projection.dispose);
      const cardKey = ValueKey<String>('selected-card');
      const connectorKey = ValueKey<String>('marker_overlay_connector');
      const animation = KubusMarkerOverlayAnimationConfig(
        duration: Duration.zero,
        allowsSpatialTransform: false,
      );
      Future<void> pump(double scale) => tester.pumpWidget(MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                  size: size, textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: KubusMarkerOverlayCardWrapper(
                  anchorListenable: projection,
                  anchorPreference: mode,
                  widthResolver: (_, __) => 348,
                  heightResolver: (_, __, ___) => 288,
                  horizontalPadding:
                      mode == MapMarkerOverlayAnchorPreference.phone ? 21 : 16,
                  markerOffset: 24,
                  animation: animation,
                  cardBuilder: (_, __) =>
                      const ColoredBox(key: cardKey, color: Colors.red),
                ),
              ),
            ),
          ));

      await pump(1);
      expect(tester.getTopLeft(find.byKey(cardKey)), origin);
      expect(find.byKey(connectorKey), findsOneWidget);

      projection.value = anchor.translate(0, 20);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(cardKey)), origin.translate(0, 20));
      expect(find.byKey(connectorKey), findsOneWidget);

      await pump(2);
      final fallback = tester.getRect(find.byKey(cardKey));
      expect(fallback.bottom, lessThan(projection.value!.dy));
      // Rule 6: a card above its marker is joined to it wherever the line has
      // 8 px between the card and the top of the 44 px badge; never through it.
      // At double text the phone card ends 40 px above the marker's point, inside
      // the badge's 44 px and its 8 px of line; the desktop card 65 px above.
      expect(find.byKey(connectorKey),
          lineAtDoubleText ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('KubusMarkerOverlayCardWrapper uses centered mode',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(null);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              placementStrategy: KubusMarkerOverlayPlacementStrategy.centered,
              cardBuilder: (context, layout) => SizedBox(
                width: layout.cardWidth,
                height: layout.cardHeight,
                child: const ColoredBox(color: Colors.red),
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey<String>('kubus_marker_overlay_centered')),
      findsOneWidget,
    );
  });

  testWidgets('KubusMarkerOverlayCardWrapper uses anchored mode',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(180, 220));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              placementStrategy: KubusMarkerOverlayPlacementStrategy.anchored,
              cardBuilder: (context, layout) => SizedBox(
                width: layout.cardWidth,
                height: layout.cardHeight,
                child: const ColoredBox(color: Colors.blue),
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey<String>('kubus_marker_overlay_anchored')),
      findsOneWidget,
    );
  });

  testWidgets('KubusMarkerOverlayCardWrapper clamps anchored card in safe area',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(8, 18));

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 400),
            padding: EdgeInsets.only(top: 24, bottom: 16),
          ),
          child: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: KubusMarkerOverlayCardWrapper(
                anchorListenable: anchor,
                placementStrategy: KubusMarkerOverlayPlacementStrategy.anchored,
                widthResolver: (_, __) => 160,
                maxHeightResolver: (_, __) => 220,
                heightResolver: (_, __, ___) => 180,
                horizontalPadding: 20,
                topPadding: 12,
                bottomPadding: 18,
                markerOffset: 24,
                cardBuilder: (context, layout) => SizedBox(
                  key: const ValueKey<String>('test_card'),
                  width: layout.cardWidth,
                  height: layout.cardHeight,
                  child: const ColoredBox(color: Colors.green),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final rect =
        tester.getRect(find.byKey(const ValueKey<String>('test_card')));
    expect(rect.left, greaterThanOrEqualTo(20));
    expect(rect.top, greaterThanOrEqualTo(36));
    expect(rect.right, lessThanOrEqualTo(380));
    expect(rect.bottom, lessThanOrEqualTo(382));
  });

  testWidgets('anchored preview yields to reserved desktop top chrome',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(200, 40));
    addTearDown(anchor.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 500,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              placementStrategy: KubusMarkerOverlayPlacementStrategy.anchored,
              widthResolver: (_, __) => 180,
              maxHeightResolver: (_, __) => 240,
              heightResolver: (_, __, ___) => 200,
              topPadding: 80,
              cardBuilder: (_, layout) => SizedBox(
                key: const ValueKey<String>('desktop_chrome_safe_card'),
                width: layout.cardWidth,
                height: layout.cardHeight,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester
          .getTopLeft(
            find.byKey(const ValueKey<String>('desktop_chrome_safe_card')),
          )
          .dy,
      greaterThanOrEqualTo(80),
    );
  });

  testWidgets('KubusMarkerOverlayCardWrapper clamps lower-right anchored card',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(396, 396));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              placementStrategy: KubusMarkerOverlayPlacementStrategy.anchored,
              widthResolver: (_, __) => 180,
              maxHeightResolver: (_, __) => 240,
              heightResolver: (_, __, ___) => 200,
              horizontalPadding: 16,
              topPadding: 12,
              bottomPadding: 20,
              markerOffset: 24,
              cardBuilder: (context, layout) => SizedBox(
                key: const ValueKey<String>('test_card'),
                width: layout.cardWidth,
                height: layout.cardHeight,
                child: const ColoredBox(color: Colors.green),
              ),
            ),
          ),
        ),
      ),
    );

    final rect =
        tester.getRect(find.byKey(const ValueKey<String>('test_card')));
    expect(rect.left, greaterThanOrEqualTo(16));
    expect(rect.right, lessThanOrEqualTo(384));
    expect(rect.bottom, lessThanOrEqualTo(380));
  });

  testWidgets('anchored preview interpolates when its map anchor moves',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(100, 260));
    addTearDown(anchor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              widthResolver: (_, __) => 160,
              maxHeightResolver: (_, __) => 160,
              heightResolver: (_, __, ___) => 120,
              animation: const KubusMarkerOverlayAnimationConfig(
                duration: Duration(milliseconds: 200),
                curve: Curves.linear,
              ),
              cardBuilder: (_, layout) => SizedBox(
                key: const ValueKey<String>('moving_card'),
                width: layout.cardWidth,
                height: layout.cardHeight,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final start = tester.getTopLeft(
      find.byKey(const ValueKey<String>('moving_card')),
    );

    anchor.value = const Offset(300, 260);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final midway = tester.getTopLeft(
      find.byKey(const ValueKey<String>('moving_card')),
    );
    expect(midway.dx, greaterThan(start.dx));
    expect(midway.dx, lessThan(220));

    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey<String>('moving_card'))).dx,
      closeTo(220, 0.01),
    );
  });

  testWidgets('anchored layout waits for reposition animation to settle',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(100, 260));
    addTearDown(anchor.dispose);
    final reportedLayouts = <KubusMarkerOverlayResolvedLayout>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              widthResolver: (_, __) => 160,
              maxHeightResolver: (_, __) => 160,
              heightResolver: (_, __, ___) => 120,
              animation: const KubusMarkerOverlayAnimationConfig(
                duration: Duration(milliseconds: 200),
                curve: Curves.linear,
              ),
              onLayoutResolved: reportedLayouts.add,
              cardBuilder: (_, layout) => SizedBox(
                key: const ValueKey<String>('settling_card'),
                width: layout.cardWidth,
                height: layout.cardHeight,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    reportedLayouts.clear();

    anchor.value = const Offset(300, 260);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(reportedLayouts, isEmpty);

    await tester.pumpAndSettle();
    expect(reportedLayouts, hasLength(1));
    expect(
      reportedLayouts.single.cardLeft,
      tester.getRect(find.byKey(const ValueKey<String>('settling_card'))).left,
    );
  });

  testWidgets('anchored layout publishes non-positional geometry changes',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(150, 20));
    addTearDown(anchor.dispose);
    var cardHeight = 120.0;
    final reportedLayouts = <KubusMarkerOverlayResolvedLayout>[];

    Widget buildOverlay() => MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: KubusMarkerOverlayCardWrapper(
                anchorListenable: anchor,
                widthResolver: (_, __) => 160,
                maxHeightResolver: (_, __) => 200,
                heightResolver: (_, __, ___) => cardHeight,
                animation: const KubusMarkerOverlayAnimationConfig(
                  duration: Duration(milliseconds: 200),
                  curve: Curves.linear,
                ),
                onLayoutResolved: reportedLayouts.add,
                cardBuilder: (_, layout) => SizedBox(
                  width: layout.cardWidth,
                  height: layout.cardHeight,
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildOverlay());
    await tester.pumpAndSettle();
    reportedLayouts.clear();

    cardHeight = 180;
    await tester.pumpWidget(buildOverlay());
    await tester.pump();

    expect(reportedLayouts, hasLength(1));
    expect(reportedLayouts.single.layout.cardHeight, 180);
    expect(reportedLayouts.single.cardTop, 12);
  });

  testWidgets('reduced motion repositions anchored preview immediately',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(100, 260));
    addTearDown(anchor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              widthResolver: (_, __) => 160,
              maxHeightResolver: (_, __) => 160,
              heightResolver: (_, __, ___) => 120,
              animation: const KubusMarkerOverlayAnimationConfig(
                duration: Duration.zero,
                curve: Curves.linear,
                allowsSpatialTransform: false,
              ),
              cardBuilder: (_, layout) => SizedBox(
                key: const ValueKey<String>('reduced_card'),
                width: layout.cardWidth,
                height: layout.cardHeight,
              ),
            ),
          ),
        ),
      ),
    );

    anchor.value = const Offset(300, 260);
    await tester.pump();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey<String>('reduced_card'))).dx,
      closeTo(220, 0.01),
    );
  });

  testWidgets('anchored layout callback reports the exact rendered card rect',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(150, 300));
    addTearDown(anchor.dispose);
    KubusMarkerOverlayResolvedLayout? resolved;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 360,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              placementStrategy: KubusMarkerOverlayPlacementStrategy.anchored,
              widthResolver: (_, __) => 260,
              maxHeightResolver: (_, __) => 180,
              heightResolver: (_, __, ___) => 160,
              horizontalPadding: 12,
              markerOffset: 24,
              animation: const KubusMarkerOverlayAnimationConfig(
                duration: Duration.zero,
                allowsSpatialTransform: false,
              ),
              onLayoutResolved: (layout) => resolved = layout,
              cardBuilder: (_, layout) => ColoredBox(
                key: const ValueKey<String>('reported_card'),
                color: Colors.orange,
                child: SizedBox(
                  width: layout.cardWidth,
                  height: layout.cardHeight,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final cardRect =
        tester.getRect(find.byKey(const ValueKey<String>('reported_card')));
    expect(resolved, isNotNull);
    expect(resolved!.cardLeft, cardRect.left);
    expect(resolved!.cardTop, cardRect.top);
    expect(resolved!.layout.cardWidth, cardRect.width);
    expect(resolved!.layout.cardHeight, cardRect.height);
    expect(cardRect.bottom, lessThanOrEqualTo(anchor.value!.dy - 24));
  });

  for (final viewport in <Size>[const Size(360, 640), const Size(390, 844)]) {
    testWidgets(
      'bottom-docked preview respects ${viewport.width.toInt()}px safe bounds',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = viewport;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final anchor = ValueNotifier<Offset?>(const Offset(24, 24));
        addTearDown(anchor.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: viewport,
                padding: const EdgeInsets.only(top: 24, bottom: 20),
              ),
              child: Scaffold(
                body: SizedBox.fromSize(
                  size: viewport,
                  child: KubusMarkerOverlayCardWrapper(
                    anchorListenable: anchor,
                    placementStrategy:
                        KubusMarkerOverlayPlacementStrategy.bottomDocked,
                    widthResolver: (constraints, _) =>
                        constraints.maxWidth - 24,
                    maxHeightResolver: (_, __) => 208,
                    heightResolver: (_, __, ___) => 208,
                    horizontalPadding: 12,
                    bottomPadding: 96,
                    cardBuilder: (context, layout) => SizedBox(
                      key: const ValueKey<String>('bottom_docked_card'),
                      width: layout.cardWidth,
                      height: 180,
                      child: const ColoredBox(color: Colors.teal),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final rect = tester.getRect(
          find.byKey(const ValueKey<String>('bottom_docked_card')),
        );
        expect(rect.left, greaterThanOrEqualTo(12));
        expect(rect.right, lessThanOrEqualTo(viewport.width - 12));
        expect(rect.bottom, viewport.height - 96);
        expect(
          find.byKey(
            const ValueKey<String>('kubus_marker_overlay_bottom_docked'),
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('bottom-docked preview does not follow map anchor updates',
      (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(24, 24));
    addTearDown(anchor.dispose);
    var buildCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 640,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              placementStrategy:
                  KubusMarkerOverlayPlacementStrategy.bottomDocked,
              widthResolver: (_, __) => 320,
              maxHeightResolver: (_, __) => 208,
              heightResolver: (_, __, ___) => 208,
              bottomPadding: 76,
              cardBuilder: (context, layout) {
                buildCount += 1;
                return const SizedBox(width: 320, height: 180);
              },
            ),
          ),
        ),
      ),
    );
    final initialBuildCount = buildCount;

    anchor.value = const Offset(300, 500);
    await tester.pump();

    expect(buildCount, initialBuildCount);
  });

  testWidgets(
      'entrance fade withholds the platform backdrop until the card shows '
      'and never remounts the card', (tester) async {
    final anchor = ValueNotifier<Offset?>(const Offset(200, 300));
    addTearDown(anchor.dispose);
    final backdropVisible = <bool>[];
    var mounts = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: KubusMarkerOverlayCardWrapper(
              anchorListenable: anchor,
              placementStrategy: KubusMarkerOverlayPlacementStrategy.centered,
              widthResolver: (_, __) => 160,
              maxHeightResolver: (_, __) => 160,
              heightResolver: (_, __, ___) => 120,
              animation: const KubusMarkerOverlayAnimationConfig(
                duration: Duration(milliseconds: 200),
                curve: Curves.linear,
              ),
              cardBuilder: (_, layout) => _MountProbe(
                onMount: () => mounts += 1,
                onBuild: backdropVisible.add,
              ),
            ),
          ),
        ),
      ),
    );

    expect(backdropVisible.last, isFalse,
        reason: 'a blur must not stand in for content that is not shown yet');
    await tester.pump(const Duration(milliseconds: 120));
    expect(backdropVisible.last, isTrue);
    await tester.pumpAndSettle();
    expect(backdropVisible.last, isTrue);
    expect(mounts, 1, reason: 'finishing the fade must not restart the card');
  });
}

class _MountProbe extends StatefulWidget {
  const _MountProbe({required this.onMount, required this.onBuild});

  final VoidCallback onMount;
  final ValueChanged<bool> onBuild;

  @override
  State<_MountProbe> createState() => _MountProbeState();
}

class _MountProbeState extends State<_MountProbe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) {
    widget.onBuild(KubusMapBackdropRegionVisibility.isVisible(context));
    return const SizedBox(width: 160, height: 120);
  }
}
