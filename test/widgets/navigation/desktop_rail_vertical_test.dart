import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/desktop_rail_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';
import '../../support/qa_font_loader.dart';

Finder _cell(KubusPlace place) => find.byKey(Key('island_${place.name}'));

// The painter leaves some grid rows and columns empty. Bound only filled
// squares, including its device pixel rounding and all ancestor transforms.
Rect _ink(WidgetTester tester, KubusPlace place) {
  final paint = tester.renderObject<RenderCustomPaint>(find.descendant(
    of: _cell(place),
    matching: find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is KubusGlyphPainter,
    ),
  ));
  final painter = paint.painter! as KubusGlyphPainter;
  final glyph = painter.glyph;
  expect(glyph, place.glyph);
  Rect? bounds;
  for (var y = 0; y < glyph.cells; y++) {
    for (var x = 0; x < glyph.cells; x++) {
      if (!glyph.isSquare(x, y)) continue;
      final square = Rect.fromLTRB(
        painter.edge(x, paint.size.width),
        painter.edge(y, paint.size.height),
        painter.edge(x + 1, paint.size.width),
        painter.edge(y + 1, paint.size.height),
      );
      bounds = bounds?.expandToInclude(square) ?? square;
    }
  }
  return MatrixUtils.transformRect(paint.getTransformTo(null), bounds!);
}

bool _same(Rect a, Rect b) =>
    (a.left - b.left).abs() <= 0.01 &&
    (a.top - b.top).abs() <= 0.01 &&
    (a.right - b.right).abs() <= 0.01 &&
    (a.bottom - b.bottom).abs() <= 0.01;

typedef _ExpectedLadderState = ({
  bool name,
  bool yours,
  double spacing,
  double pitch,
  double? familyTop,
});

typedef _BoundaryExpectation = ({
  int cutoff,
  _ExpectedLadderState below,
  _ExpectedLadderState at,
  _ExpectedLadderState? belowSlGuest,
});

// Literal expectations transcribed from R35 and RESULT.md. `spacing` is the
// effective space between the family control and main plate; the name can
// also vary by locale where the measured word slot differs.
const _shortWindowBoundaries = <_BoundaryExpectation>[
  (
    cutoff: 700,
    below: (name: false, yours: true, spacing: 21, pitch: 48, familyTop: 21),
    at: (name: false, yours: true, spacing: 21, pitch: 48, familyTop: 40),
    belowSlGuest: (
      name: true,
      yours: true,
      spacing: 21,
      pitch: 48,
      familyTop: 21,
    ),
  ),
  (
    cutoff: 375,
    below: (name: false, yours: false, spacing: 8, pitch: 48, familyTop: 8),
    at: (name: false, yours: false, spacing: 21, pitch: 48, familyTop: 21),
    belowSlGuest: null,
  ),
  (
    cutoff: 336,
    below: (name: false, yours: false, spacing: 0, pitch: 48, familyTop: null),
    at: (name: false, yours: false, spacing: 8, pitch: 48, familyTop: null),
    belowSlGuest: null,
  ),
  (
    cutoff: 304,
    below: (name: false, yours: false, spacing: 0, pitch: 44, familyTop: null),
    at: (name: false, yours: false, spacing: 0, pitch: 48, familyTop: null),
    belowSlGuest: null,
  ),
];

List<KubusPlace> _reachabilityDestinations({required bool signedIn}) => [
      KubusPlace.notifications,
      KubusPlace.saved,
      KubusPlace.settings,
      KubusPlace.wallet,
      if (signedIn) KubusPlace.invites,
    ];

Future<void> _switchPlaces(
  WidgetTester tester,
  Size size,
) async {
  final visiblePlaces = {
    for (final plate in railPlates.evaluate())
      for (final entry in (plate.widget as KubusIsland).entries) entry.place,
  };
  final icons = {for (final p in visiblePlaces) p: _ink(tester, p)};
  final main = tester.getRect(railPlates.first);
  final failures = <String>{};
  void inspect(KubusPlace place) {
    expect(tester.takeException(), isNull, reason: place.name);
    final plate = tester.getRect(railPlates.first);
    final control = tester.getRect(find.descendant(
      of: find.byType(KubusUprightIslands),
      matching: find.byWidgetPredicate(
        (w) =>
            w.key == const Key('family_square') ||
            w.key == const Key('page_back'),
      ),
    ));
    if (control.top < 0 || control.bottom > plate.top) {
      failures.add('$place family or Back $control overlaps $plate');
    }
    if (!_same(main, plate)) failures.add('$place plate $plate vs $main');
    final last = tester.getRect(railPlates.last);
    if (last.bottom + KubusOffsetBlock.desktopDepth > size.height) {
      failures.add('$place block below window: $last');
    }
    for (final entry in icons.entries) {
      final current = _ink(tester, entry.key);
      if (!_same(entry.value, current)) {
        failures.add('$place ${entry.key.name} ink $current vs ${entry.value}');
      }
    }
    final island = tester.widget<KubusIsland>(railPlates.first);
    final selected = island.entries.singleWhere((e) => e.selected);
    if (KubusPlace.main.contains(place)) expect(selected.place, place);
    final text =
        find.descendant(of: railPlates.first, matching: find.byType(Text));
    if (island.uprightNameHeight == 0) {
      expect(text, findsNothing);
      return;
    }
    expect(text, findsOneWidget);
    expect(tester.widget<Text>(text).data, selected.label);
    final paragraph = tester.renderObject<RenderParagraph>(text);
    final name = MatrixUtils.transformRect(
        paragraph.getTransformTo(null), Offset.zero & paragraph.size);
    final slot = Rect.fromLTRB(
        plate.left + KubusIslandMetrics.edge,
        tester.getBottomLeft(_cell(KubusPlace.profile)).dy,
        plate.right - KubusIslandMetrics.edge,
        plate.bottom - KubusIslandMetrics.edge);
    if (name.left < slot.left ||
        name.right > slot.right ||
        name.top < slot.top + KubusSpace.s13 ||
        name.bottom > slot.bottom - KubusSpace.s13 ||
        (name.center - slot.center).distance > 0.01 ||
        paragraph.didExceedMaxLines) {
      failures.add('$place name $name outside centred slot $slot');
    }
  }

  final initial = tester
      .widget<KubusIsland>(railPlates.first)
      .entries
      .singleWhere((entry) => entry.selected)
      .place;
  inspect(initial);
  for (final place in [KubusPlace.settings, KubusPlace.home]) {
    railScope(tester).openPlace!(place);
    await tester.pumpAndSettle();
    inspect(place);
  }
  expect(failures, isEmpty);
}

void _expectLadderState(
  WidgetTester tester, {
  required double height,
  required double nameHeight,
  required int mainCount,
  required int besideCount,
  required _ExpectedLadderState expected,
}) {
  final plan = KubusUprightIslandLayout.debugPlanAt(
    height: height,
    nameHeight: nameHeight,
    mainCount: mainCount,
    besideCount: besideCount,
  );
  expect(plan.showName, expected.name, reason: 'planned name at $height');
  expect(plan.showSecond, expected.yours, reason: 'planned Yours at $height');
  expect(plan.pitch, expected.pitch, reason: 'planned target at $height');
  expect(plan.joined, expected.spacing == 0, reason: 'planned join at $height');
  expect(
    plan.joined ? 0 : plan.margin,
    expected.spacing,
    reason: 'planned spacing at $height',
  );
  if (expected.familyTop != null) {
    expect(plan.squareTop, expected.familyTop,
        reason: 'planned family top at $height');
  }

  final main = tester.widget<KubusIsland>(railPlates.first);
  final nameText =
      find.descendant(of: railPlates.first, matching: find.byType(Text));
  final hasName = main.uprightNameHeight > 0;
  expect(hasName, expected.name, reason: 'name at safe height $height');
  expect(nameText, expected.name ? findsOneWidget : findsNothing);

  final hasYours = railPlates.evaluate().length == 2;
  expect(hasYours, expected.yours,
      reason: 'Yours group at safe height $height');
  if (hasYours) {
    final yours = tester.widget<KubusIsland>(railPlates.last);
    final localizations =
        AppLocalizations.of(tester.element(railPlates.first))!;
    expect(yours.semanticLabel, localizations.islandGroupYours);
  }

  final pitch = tester.getSize(_cell(KubusPlace.map)).height;
  expect(pitch, expected.pitch, reason: 'target height at safe height $height');
  final mainRect = tester.getRect(railPlates.first);
  final familyRect = tester.getRect(find.byType(KubusFamilySquare));
  if (expected.familyTop != null) {
    expect(familyRect.top, expected.familyTop,
        reason: 'family square top at safe height $height');
  }
  final familyGap = mainRect.top - familyRect.bottom;
  if (expected.spacing == 0) {
    expect(familyGap, closeTo(0, 0.01),
        reason: 'joined family square to rail at safe height $height');
  } else {
    expect(
      familyGap,
      greaterThanOrEqualTo(
          expected.spacing + KubusOffsetBlock.desktopDepth - 0.01),
      reason: 'separated family square to rail at safe height $height',
    );
  }

  double? plateGap;
  if (hasYours) {
    plateGap = tester.getTopLeft(railPlates.last).dy - mainRect.bottom;
    expect(plateGap, closeTo(21, 0.01),
        reason: 'plate spacing at safe height $height');
  }
}

Future<void> _expectOmittedDestinationsReachable(
  WidgetTester tester, {
  required bool signedIn,
  required double safeHeight,
}) async {
  final destinations = _reachabilityDestinations(signedIn: signedIn);
  final available = resolveKubusPlaces(signedIn: signedIn);
  final selected = tester
      .widget<KubusIsland>(railPlates.first)
      .entries
      .singleWhere((entry) => entry.selected)
      .place;
  final opener = _cell(selected);
  await tester.tap(opener);
  await tester.pumpAndSettle();
  expect(find.byType(KubusIslandPanel), findsOneWidget);
  for (final destination in destinations) {
    final row = find.byKey(Key('island_open_${destination.name}'));
    if (!available.contains(destination)) {
      expect(row, findsNothing,
          reason:
              '${destination.name} has no entry at safe height $safeHeight');
      continue;
    }
    expect(row, findsOneWidget,
        reason:
            '${destination.name} remains in the open desktop island at $safeHeight');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(row.hitTestable(), findsOneWidget,
        reason:
            '${destination.name} is reachable in the open desktop island at $safeHeight');
  }
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  expect(find.byType(KubusIslandPanel), findsNothing);
}

Future<void> _expectInkStationaryAcrossPlaces(WidgetTester tester) async {
  final visiblePlaces = {
    for (final plate in railPlates.evaluate())
      for (final entry in (plate.widget as KubusIsland).entries) entry.place,
  };
  final icons = {for (final place in visiblePlaces) place: _ink(tester, place)};
  for (final place in [KubusPlace.settings, KubusPlace.home]) {
    railScope(tester).openPlace!(place);
    await tester.pumpAndSettle();
    for (final entry in icons.entries) {
      expect(_same(entry.value, _ink(tester, entry.key)), isTrue,
          reason: '${entry.key.name} ink stays fixed when selecting $place');
    }
  }
}

Future<void> _testLiteralBoundaries(
  WidgetTester tester, {
  required String language,
  required bool signedIn,
}) async {
  final width = 1024.0;
  await withRail(
    tester,
    size: Size(width, 2000),
    initialIndex: 0,
    locale: Locale(language),
    brightness: Brightness.light,
    signedIn: signedIn,
    reducedMotion: true,
    run: () async {
      final initial = tester.widget<KubusIsland>(railPlates.first);
      final nameHeight = initial.uprightNameHeight;
      expect(nameHeight, greaterThan(0));
      final available = resolveKubusPlaces(signedIn: signedIn);
      final mainCount = available.where(KubusPlace.main.contains).length;
      final besideCount = available.where(KubusPlace.beside.contains).length;
      for (final boundary in _shortWindowBoundaries) {
        final below = language == 'sl' && !signedIn
            ? boundary.belowSlGuest ?? boundary.below
            : boundary.below;
        for (final sample in [
          (height: boundary.cutoff - 1.0, state: below),
          (height: boundary.cutoff.toDouble(), state: boundary.at),
        ]) {
          tester.view.physicalSize = Size(width, sample.height);
          await tester.pump();
          _expectLadderState(
            tester,
            height: sample.height,
            nameHeight: nameHeight,
            mainCount: mainCount,
            besideCount: besideCount,
            expected: sample.state,
          );
          if (!sample.state.yours) {
            await _expectOmittedDestinationsReachable(
              tester,
              signedIn: signedIn,
              safeHeight: sample.height,
            );
          }
          await _expectInkStationaryAcrossPlaces(tester);
        }
      }
    },
  );
}

Future<void> _testDerivedGeometrySweep(
  WidgetTester tester, {
  required String language,
  required bool signedIn,
}) async {
  await withRail(
    tester,
    size: const Size(1024, 760),
    initialIndex: 0,
    locale: Locale(language),
    brightness: Brightness.light,
    signedIn: signedIn,
    reducedMotion: true,
    run: () async {
      final initial = tester.widget<KubusIsland>(railPlates.first);
      final nameHeight = initial.uprightNameHeight;
      final available = resolveKubusPlaces(signedIn: signedIn);
      final mainCount = available.where(KubusPlace.main.contains).length;
      final besideCount = available.where(KubusPlace.beside.contains).length;
      final derived = KubusUprightIslandLayout.debugHeightThresholds(
        nameHeight: nameHeight,
        mainCount: mainCount,
        besideCount: besideCount,
      );
      expect(derived, containsAll([304.0, 336.0, 375.0, 700.0]));

      // Name and Yours visibility follow content-fit rules. This sweep checks
      // only the four fixed geometry rungs recorded in the literal table.
      ({double spacing, double pitch, bool joined, bool familyAnchor}) stateAt(
        double height,
      ) {
        final plan = KubusUprightIslandLayout.debugPlanAt(
          height: height,
          nameHeight: nameHeight,
          mainCount: mainCount,
          besideCount: besideCount,
        );
        return (
          spacing: plan.joined ? 0 : plan.margin,
          pitch: plan.pitch,
          joined: plan.joined,
          familyAnchor: !plan.joined && height >= 700,
        );
      }

      final transitions = <double>[];
      var previous = stateAt(250);
      for (var height = 251; height <= 760; height++) {
        final current = stateAt(height.toDouble());
        if (current != previous) transitions.add(height.toDouble());
        previous = current;
      }
      expect(transitions, [304.0, 336.0, 375.0, 700.0]);
    },
  );
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  for (final signedIn in [false, true]) {
    final places = resolveKubusPlaces(signedIn: signedIn);
    final missing = _reachabilityDestinations(signedIn: signedIn)
        .where((place) => !places.contains(place));
    final safeHeight = KubusUprightIslandLayout.debugCompactOnlyHeight(
      mainCount: KubusPlace.main.length,
    );
    for (final destination in missing) {
      testWidgets(
        'open question: ${destination.name} has no entry at safe height '
        '$safeHeight (skipped)',
        (tester) async {},
        skip: true,
      );
    }
  }

  for (final signedIn in [false, true]) {
    for (final language in ['en', 'sl']) {
      for (final size in const [
        Size(1440, 900),
        Size(1920, 1080),
        Size(2400, 1300),
        Size(1024, 280),
        Size(900, 280),
      ]) {
        for (final brightness in [Brightness.light, Brightness.dark]) {
          testWidgets(
            'fixed rail ink and name slot $size $language '
            '${signedIn ? 'signed in' : 'guest'} ${brightness.name}',
            (tester) async {
              await withRail(
                tester,
                size: size,
                initialIndex: 0,
                locale: Locale(language),
                brightness: brightness,
                signedIn: signedIn,
                reducedMotion: true,
                run: () => _switchPlaces(
                  tester,
                  size,
                ),
              );
            },
          );
        }
      }

      testWidgets(
        'literal short-window ladder boundaries and omitted destinations '
        '$language ${signedIn ? 'signed in' : 'guest'}',
        (tester) => _testLiteralBoundaries(
          tester,
          language: language,
          signedIn: signedIn,
        ),
      );
      testWidgets(
        'derived short-window geometry changes only at fixed cutoffs '
        '$language ${signedIn ? 'signed in' : 'guest'}',
        (tester) => _testDerivedGeometrySweep(
          tester,
          language: language,
          signedIn: signedIn,
        ),
      );
    }
  }

  testWidgets('unread-only rail rebuild reuses the measured name slot',
      (tester) async {
    KubusUprightIslandLayout.debugResetNameMeasurementCount();
    await withRail(
      tester,
      size: const Size(1440, 900),
      initialIndex: 0,
      locale: const Locale('en'),
      brightness: Brightness.light,
      signedIn: true,
      run: () async {
        final context = tester.element(find.byType(DesktopShell));
        final notifications = context.read<NotificationProvider>();
        final owner = qaOwner();
        notifications.setAuthenticatedSessionForTesting(
          wallet: owner.walletAddress,
          accountId: owner.userId,
        );
        notifications.handleUnreadSummaryForTesting({
          'recipientUserId': owner.userId,
          'notificationUnreadCount': 1,
          'messageUnreadCount': 0,
        });
        await tester.pump();
        expect(notifications.unreadCount, 1);
        final beforeUnreadUpdate =
            KubusUprightIslandLayout.debugNameMeasurementCount;
        expect(beforeUnreadUpdate, greaterThan(0));

        notifications.handleUnreadSummaryForTesting({
          'recipientUserId': owner.userId,
          'notificationUnreadCount': 2,
          'messageUnreadCount': 0,
        });
        await tester.pump();

        expect(notifications.unreadCount, 2);
        expect(
          KubusUprightIslandLayout.debugNameMeasurementCount,
          beforeUnreadUpdate,
        );
      },
    );
  });
}
