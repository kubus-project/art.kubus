import 'dart:async';

import 'package:art_kubus/widgets/common/kubus_arrival.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('arrival overlay ignores pointers and ends after 360 ms',
      (tester) async {
    await tester.pumpWidget(_app((context) => _open(context)));
    await _pressOpen(tester);

    expect(find.byType(ArrivalTarget), findsOneWidget);
    expect(find.byKey(KubusArrival.overlayKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 359));
    expect(find.byKey(KubusArrival.overlayKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pump();
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
  });

  testWidgets('destination accepts a press with the arrival above it',
      (tester) async {
    var presses = 0;
    await tester.pumpWidget(_app((context) => _open(
          context,
          destination: TextButton(
            onPressed: () => presses++,
            child: const Text('Destination action'),
          ),
        )));
    await _pressOpen(tester);

    expect(find.byKey(KubusArrival.overlayKey), findsOneWidget);
    await tester.tap(find.text('Destination action'));
    await tester.pump();

    expect(presses, 1);
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
  });

  testWidgets('reduced motion inserts no arrival overlay', (tester) async {
    await tester.pumpWidget(
      _app((context) => _open(context), reducedMotion: true),
    );
    await _pressOpen(tester);

    expect(find.byType(ArrivalTarget), findsOneWidget);
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
  });

  testWidgets('missing pin anchor or drawing inserts no arrival overlay',
      (tester) async {
    await tester.pumpWidget(_app((context) => _open(
          context,
          origin: null,
        )));
    await _pressOpen(tester);
    expect(find.byKey(KubusArrival.overlayKey), findsNothing,
        reason: 'a missing pin anchor skips the arrival');
    Navigator.of(tester.element(find.byType(ArrivalTarget))).pop();
    await tester.pumpAndSettle();

    await tester.pumpWidget(_app((context) => _open(
          context,
          drawing: null,
        )));
    await _pressOpen(tester);
    expect(find.byType(ArrivalTarget), findsOneWidget);
    expect(find.byKey(KubusArrival.overlayKey), findsNothing,
        reason: 'a missing marker drawing skips the animation');
  });

  testWidgets('popping the destination mid-arrival removes the overlay',
      (tester) async {
    await tester.pumpWidget(_app((context) => _open(context)));
    await _pressOpen(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(KubusArrival.overlayKey), findsOneWidget);

    Navigator.of(tester.element(find.byType(ArrivalTarget))).pop();
    await tester.pumpAndSettle();

    expect(find.byType(ArrivalTarget), findsNothing);
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
  });

  testWidgets('the drawing waits for a target that comes late and lands on it',
      (tester) async {
    final ready = ValueNotifier<bool>(false);
    addTearDown(ready.dispose);
    await tester.pumpWidget(_app((context) => _open(
          context,
          hasTarget: false,
          destination: _LateTarget(ready: ready),
        )));
    await _pressOpen(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_drawingRect(tester).center, const Offset(40, 40),
        reason: 'it stays on its marker while the page is still reading');

    ready.value = true;
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await _fly(tester);
    expect((_drawingRect(tester).center - _targetCentre(tester)).distance,
        lessThan(2));
  });

  testWidgets('without a target the drawing leaves for the upper third',
      (tester) async {
    await tester
        .pumpWidget(_app((context) => _open(context, hasTarget: false)));
    await _pressOpen(tester);
    await tester.pump(KubusArrival.targetWait);
    await tester.pump(const Duration(milliseconds: 359));
    expect((_drawingRect(tester).center - const Offset(400, 200)).distance,
        lessThan(1));
    await tester.pump(const Duration(milliseconds: 3));
    await tester.pump();
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
  });

  testWidgets('the drawing follows a target that moves with its page',
      (tester) async {
    await tester.pumpWidget(_app((context) => _open(
          context,
          hasTarget: false,
          destination: const _MovingTarget(),
        )));
    await _pressOpen(tester);
    await tester.pump();
    final early = _targetCentre(tester);
    await _fly(tester);
    final late = _targetCentre(tester);
    expect((late - early).distance, greaterThan(100),
        reason: 'the page really moved');
    expect((_drawingRect(tester).center - late).distance, lessThan(15),
        reason: 'never further behind than one frame of the page');
  });

  testWidgets('a second destination takes the first arrival away with it',
      (tester) async {
    await tester.pumpWidget(_app((context) => _open(
          context,
          destination: Builder(
            builder: (inner) => TextButton(
              onPressed: () => _open(
                inner,
                drawing: const SizedBox.square(
                    key: ValueKey<String>('second'), dimension: 56),
              ),
              child: const Text('Open second'),
            ),
          ),
        )));
    await _pressOpen(tester);
    expect(_drawing, findsOneWidget);

    // Without a press: the overlay also ends on any touch.
    tester
        .widget<TextButton>(find.widgetWithText(TextButton, 'Open second'))
        .onPressed!();
    await tester.pump();
    expect(_drawing, findsNothing,
        reason: 'the first drawing never chases the second page');
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('second')), findsOneWidget);
    expect(find.byKey(KubusArrival.overlayKey), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
  });

  testWidgets('a page behind that is redrawn does not take the arrival',
      (tester) async {
    final behind = ValueNotifier<int>(0);
    addTearDown(behind.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<int>(
          valueListenable: behind,
          builder: (context, count, _) => Column(
            children: [
              ArrivalTarget(child: Text('behind $count')),
              TextButton(
                onPressed: () => _open(
                  context,
                  hasTarget: false,
                  destination: const Align(
                    alignment: Alignment.bottomRight,
                    child: ArrivalTarget(
                      key: ValueKey<String>('front'),
                      child: SizedBox.square(dimension: 120),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ],
          ),
        ),
      ),
    ));
    await _pressOpen(tester);
    behind.value++;
    await tester.pump();
    await _fly(tester);
    final front = tester.getCenter(find.byKey(const ValueKey<String>('front')));
    expect((_drawingRect(tester).center - front).distance, lessThan(15));
  });

  testWidgets('a destination that did not open gets no arrival',
      (tester) async {
    await tester.pumpWidget(_app((context) => unawaited(KubusArrival.open(
          context: context,
          origin: const Rect.fromLTWH(12, 12, 56, 56),
          drawing: const SizedBox.square(dimension: 56),
          openDestination: () => false,
        ))));
    await _pressOpen(tester);
    expect(find.byKey(KubusArrival.overlayKey), findsNothing);
  });
}

/// Frame by frame to just before the end, as a screen draws it: the drawing
/// reads where its target stood in the frame before.
Future<void> _fly(WidgetTester tester) async {
  for (var frame = 0; frame < 22; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

final Finder _drawing = find.byKey(const ValueKey<String>('drawing'));

Rect _drawingRect(WidgetTester tester) => tester.getRect(_drawing);

Offset _targetCentre(WidgetTester tester) =>
    tester.getCenter(find.byType(ArrivalTarget));

class _LateTarget extends StatelessWidget {
  const _LateTarget({required this.ready});

  final ValueNotifier<bool> ready;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: ready,
        builder: (_, isReady, __) => isReady
            ? const Align(
                alignment: Alignment.bottomRight,
                child: ArrivalTarget(child: SizedBox.square(dimension: 120)),
              )
            : const SizedBox.shrink(),
      );
}

class _MovingTarget extends StatelessWidget {
  const _MovingTarget();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 300, end: 0),
        duration: const Duration(milliseconds: 340),
        builder: (_, left, child) => Stack(
          children: [Positioned(left: left, top: 300, child: child!)],
        ),
        child: const ArrivalTarget(child: SizedBox.square(dimension: 120)),
      );
}

/// The page is pushed, draws its first frame, and the overlay follows on it.
Future<void> _pressOpen(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  for (var frame = 0; frame < 4; frame++) {
    await tester.pump();
  }
}

Widget _app(
  ValueChanged<BuildContext> open, {
  bool reducedMotion = false,
}) =>
    MaterialApp(
      home: Builder(
        builder: (outerContext) => MediaQuery(
          data: MediaQuery.of(outerContext).copyWith(
            disableAnimations: reducedMotion,
          ),
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => open(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

void _open(
  BuildContext context, {
  Rect? origin = const Rect.fromLTWH(12, 12, 56, 56),
  Widget? drawing =
      const SizedBox.square(key: ValueKey<String>('drawing'), dimension: 56),
  Widget destination = const Text('Destination'),
  bool hasTarget = true,
}) {
  unawaited(KubusArrival.open(
    context: context,
    origin: origin,
    drawing: drawing,
    openDestination: () => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: hasTarget ? ArrivalTarget(child: destination) : destination,
        ),
      ),
    ),
  ));
}
