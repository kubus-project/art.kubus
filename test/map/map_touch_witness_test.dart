import 'dart:io';

import 'package:art_kubus/utils/map_touch_witness.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// After a finger has left the screen the browser sends a click of its own.
/// When the page was rebuilt in between, that click lands on the map although
/// the finger was on a control above it (the filter button on phones).
void main() {
  setUp(MapTouchWitness.watch);
  tearDown(MapTouchWitness.stop);

  Future<void> pumpMap(WidgetTester tester) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(children: [
              const Positioned.fill(
                child: MapTouchArea(child: ColoredBox(color: Colors.green)),
              ),
              Align(
                alignment: Alignment.topRight,
                child:
                    TextButton(onPressed: () {}, child: const Text('Filters')),
              ),
            ]),
          ),
        ),
      );

  testWidgets('a click after a touch above the map is only its echo',
      (tester) async {
    await pumpMap(tester);
    await tester.tap(find.text('Filters'));
    await tester.pump();
    expect(MapTouchWitness.clickIsAnEcho, isTrue);
  });

  testWidgets('a touch on the map counts, also right after a control',
      (tester) async {
    await pumpMap(tester);
    await tester.tap(find.text('Filters'));
    await tester.tapAt(const Offset(120, 420));
    expect(MapTouchWitness.clickIsAnEcho, isFalse);
  });

  testWidgets('a click without any touch before it counts', (tester) async {
    await pumpMap(tester);
    expect(MapTouchWitness.clickIsAnEcho, isFalse);
  });

  testWidgets('a touch that began above the map and ended on it is no click',
      (tester) async {
    await pumpMap(tester);
    final finger =
        await tester.startGesture(tester.getCenter(find.text('Filters')));
    await finger.moveTo(const Offset(120, 420));
    await finger.up();
    expect(MapTouchWitness.clickIsAnEcho, isTrue);
  });

  testWidgets('nobody watches on Android and iPhone: every click counts',
      (tester) async {
    MapTouchWitness.stop();
    await pumpMap(tester);
    await tester.tap(find.text('Filters'));
    expect(MapTouchWitness.clickIsAnEcho, isFalse);
  });

  // The map is a plain box in widget tests, so its own wiring is read.
  test('every map asks the witness before it takes a click', () {
    final view = File('lib/widgets/art_map_view.dart').readAsStringSync();
    expect(
        RegExp(r'if \(kIsWeb\) \{\s+MapTouchWitness\.watch\(\);')
            .hasMatch(view),
        isTrue);
    expect(RegExp(r'MapTouchArea\(\s+child: ml\.MapLibreMap\(').hasMatch(view),
        isTrue);
    expect('MapTouchWitness.clickIsAnEcho'.allMatches(view), hasLength(2));
  });
}
