import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/widgets/map/map_holiday_snow.dart';

const _snowBoundaryKey = ValueKey<String>('map-holiday-snow-repaint-boundary');

void main() {
  group('MapHolidaySnow eligibility', () {
    test('registers the existing AppConfig feature gate', () {
      expect(
        AppConfig.isFeatureEnabled('mapHolidaySnow'),
        AppConfig.enableMapHolidaySnow,
      );
    });

    test('uses an inclusive UTC start and exclusive UTC end', () {
      bool eligible(DateTime now) => MapHolidaySnow.isEligibleAt(
            now: now,
            enabled: true,
            isWeb: true,
            disableAnimations: false,
          );

      expect(eligible(DateTime.utc(2026, 12, 19, 22, 59, 59, 999)), isFalse);
      expect(eligible(DateTime.utc(2026, 12, 19, 23)), isTrue);
      expect(
        eligible(DateTime.parse('2026-12-20T00:00:00+01:00')),
        isTrue,
      );
      expect(eligible(DateTime.utc(2027, 1, 6, 22, 59, 59, 999)), isTrue);
      expect(eligible(DateTime.utc(2027, 1, 6, 23)), isFalse);
    });

    test('requires the feature gate, web renderer, and motion permission', () {
      final now = DateTime.utc(2026, 12, 21);
      bool eligible({
        bool enabled = true,
        bool isWeb = true,
        bool disableAnimations = false,
      }) =>
          MapHolidaySnow.isEligibleAt(
            now: now,
            enabled: enabled,
            isWeb: isWeb,
            disableAnimations: disableAnimations,
          );

      expect(eligible(), isTrue);
      expect(eligible(enabled: false), isFalse);
      expect(eligible(isWeb: false), isFalse);
      expect(eligible(disableAnimations: true), isFalse);
    });
  });

  testWidgets('a disabled or native decoration paints nothing', (tester) async {
    await tester.pumpWidget(_harness(
      const MapHolidaySnow(
        enabled: false,
        isWeb: true,
        clock: _campaignClock,
      ),
    ));
    expect(find.byKey(_snowBoundaryKey), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_harness(
      const MapHolidaySnow(
        enabled: true,
        isWeb: false,
        clock: _campaignClock,
      ),
    ));
    expect(find.byKey(_snowBoundaryKey), findsNothing);
  });

  testWidgets('reduced motion suppresses the complete snow pass',
      (tester) async {
    await tester.pumpWidget(_harness(
      const MapHolidaySnow(
        enabled: true,
        isWeb: true,
        clock: _campaignClock,
      ),
      disableAnimations: true,
    ));

    expect(find.byKey(_snowBoundaryKey), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('snow ignores pointers and leaves the map tap reachable',
      (tester) async {
    var mapTaps = 0;
    await tester.pumpWidget(_harness(
      const MapHolidaySnow(
        enabled: true,
        isWeb: true,
        clock: _campaignClock,
      ),
      onMapTap: () => mapTaps += 1,
    ));

    expect(find.byKey(_snowBoundaryKey), findsOneWidget);
    await tester.tapAt(const Offset(160, 240));
    expect(mapTaps, 1);
  });

  testWidgets('the one-shot painter removes itself at 4.8 seconds',
      (tester) async {
    await tester.pumpWidget(_harness(
      const MapHolidaySnow(
        enabled: true,
        isWeb: true,
        clock: _campaignClock,
      ),
    ));
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);

    await tester.pump(MapHolidaySnow.animationDuration);
    expect(find.byKey(_snowBoundaryKey), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('suspends while hidden and rechecks the campaign end on resume',
      (tester) async {
    var now = DateTime.utc(2026, 12, 21);
    final visible = ValueNotifier<bool>(true);
    Widget build() => MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(),
            child: ValueListenableBuilder<bool>(
              valueListenable: visible,
              builder: (context, isVisible, _) => TickerMode(
                enabled: isVisible,
                child: SizedBox.expand(
                  child: Stack(
                    children: [
                      MapHolidaySnow(
                        enabled: true,
                        isWeb: true,
                        clock: () => now,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(build());
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));

    visible.value = false;
    await tester.pump();
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);

    now = MapHolidaySnow.campaignEndUtc;
    visible.value = true;
    await tester.pump();
    expect(find.byKey(_snowBoundaryKey), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    visible.dispose();
  });

  testWidgets('a visible map crosses the season start without a reload',
      (tester) async {
    var now =
        MapHolidaySnow.campaignStartUtc.subtract(const Duration(seconds: 1));
    await tester.pumpWidget(_harness(
      MapHolidaySnow(enabled: true, isWeb: true, clock: () => now),
    ));
    expect(find.byKey(_snowBoundaryKey), findsNothing);
    now = MapHolidaySnow.campaignStartUtc;
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);
    await tester.pump(MapHolidaySnow.animationDuration);
    expect(find.byKey(_snowBoundaryKey), findsNothing);
  });

  testWidgets('a page opened in an inactive tab first paints on resume',
      (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    try {
      await tester.pumpWidget(_harness(
        const MapHolidaySnow(
          enabled: true,
          isWeb: true,
          clock: _campaignClock,
        ),
      ));
      expect(find.byKey(_snowBoundaryKey), findsNothing);
    } finally {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
    await tester.pump();
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);
    await tester.pump(MapHolidaySnow.animationDuration);
    expect(find.byKey(_snowBoundaryKey), findsNothing);
  });

  testWidgets('app backgrounding pauses and rechecks before restarting',
      (tester) async {
    var now = DateTime.utc(2026, 12, 21);
    await tester.pumpWidget(_harness(
      MapHolidaySnow(
        enabled: true,
        isWeb: true,
        clock: () => now,
      ),
    ));
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);

    now = MapHolidaySnow.campaignEndUtc;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byKey(_snowBoundaryKey), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('teardown disposes the ticker and a remount starts fresh',
      (tester) async {
    const snow = MapHolidaySnow(
      enabled: true,
      isWeb: true,
      clock: _campaignClock,
    );

    await tester.pumpWidget(_harness(snow));
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_harness(snow));
    expect(find.byKey(_snowBoundaryKey), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });
}

DateTime _campaignClock() => DateTime.utc(2026, 12, 21);

Widget _harness(
  Widget decoration, {
  bool disableAnimations = false,
  VoidCallback? onMapTap,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: SizedBox.expand(
        child: Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onMapTap,
              child: const SizedBox.expand(),
            ),
            decoration,
          ],
        ),
      ),
    ),
  );
}
