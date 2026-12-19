import 'dart:ui' as ui;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_panel.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/desktop_rail_harness.dart';
import '../../support/island_harness.dart';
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

double _labelWidth(WidgetTester tester, String label) {
  final context = tester.element(railPlates.first);
  final painter = TextPainter(
    text: TextSpan(text: label, style: KubusFamilyType.of(context).smallStrong),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

double _paintedDepth(WidgetTester tester, Finder plate) => (tester
        .widget<CustomPaint>(find.descendant(
          of: plate,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is KubusOffsetBlockPainter,
          ),
        ))
        .painter! as KubusOffsetBlockPainter)
    .depth;

double _ownedDepth(WidgetTester tester) =>
    KubusOffsetBlock.depthOf(tester.element(railPlates.first));

typedef _ReachabilitySession = ({
  String name,
  bool signedIn,
  bool allRolesAndFeatures,
});

const _reachabilitySessions = <_ReachabilitySession>[
  (name: 'guest', signedIn: false, allRolesAndFeatures: false),
  (name: 'signed in', signedIn: true, allRolesAndFeatures: false),
  (
    name: 'signed in with every role and enabled feature',
    signedIn: true,
    allRolesAndFeatures: true,
  ),
];

const _omittedGroupHeights = <double>[374, 335, 303, 280];
const _scrollHeights = <double>[279, 250, 200, 120];

Set<KubusPlace> _railDestinations(WidgetTester tester) => {
      for (final plate in railPlates.evaluate())
        for (final entry in (plate.widget as KubusIsland).entries) entry.place,
    };

Set<KubusPlace> _panelDestinations(WidgetTester tester) => tester
    .widget<KubusIslandPanel>(find.byType(KubusIslandPanel))
    .entries
    .map((entry) => entry.place)
    .toSet();

Future<void> _openReachabilityPanel(WidgetTester tester) async {
  final selected = tester
      .widget<KubusIsland>(railPlates.first)
      .entries
      .singleWhere((entry) => entry.selected)
      .place;
  final opener = _cell(selected);
  expect(opener, findsOneWidget);
  expect(opener.hitTestable(), findsOneWidget);
  await tester.tap(opener);
  await tester.pumpAndSettle();
  expect(find.byType(KubusIslandPanel), findsOneWidget);
}

Future<void> _closeReachabilityPanel(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  expect(find.byType(KubusIslandPanel), findsNothing);
}

Future<void> _expectPanelDestinationHitTestable(
  WidgetTester tester,
  KubusPlace destination,
) async {
  final row = find.byKey(Key('island_open_${destination.name}'));
  expect(row, findsOneWidget,
      reason: '${destination.name} is listed in the open desktop island');
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  expect(row.hitTestable(), findsOneWidget,
      reason: '${destination.name} is hit-testable in the open desktop island');
}

Future<Set<KubusPlace>> _collectTallDestinations(
  WidgetTester tester, {
  required bool verifyEveryDestination,
  KubusPlace? destinationToVerify,
}) async {
  final rail = _railDestinations(tester);
  expect(rail, isNotEmpty, reason: 'the desktop rail offers destinations');
  for (final destination in rail) {
    final cell = _cell(destination);
    expect(cell, findsOneWidget,
        reason: '${destination.name} is present in the tall rail');
    expect(cell.hitTestable(), findsOneWidget,
        reason: '${destination.name} is hit-testable in the tall rail');
  }

  await _openReachabilityPanel(tester);
  final panel = _panelDestinations(tester);
  expect(panel, isNotEmpty,
      reason: 'the open desktop island offers destinations');
  expect(panel, containsAll(rail),
      reason: 'the open island retains every tall-rail destination');
  final destinations = <KubusPlace>{...rail, ...panel};
  final toVerify = verifyEveryDestination
      ? destinations
      : <KubusPlace>{if (destinationToVerify != null) destinationToVerify};
  for (final destination in toVerify) {
    if (panel.contains(destination)) {
      await _expectPanelDestinationHitTestable(tester, destination);
    }
  }
  await _closeReachabilityPanel(tester);
  return destinations;
}

void _expectAllEnabledReachabilitySession(WidgetTester tester) {
  final context = tester.element(find.byType(DesktopShell));
  final profile = context.read<ProfileProvider>().currentUser!;
  expect(profile.isArtist, isTrue);
  expect(profile.isInstitution, isTrue);
  final verification = context.read<AccountVerificationProvider>();
  expect(verification.isArtist, isTrue);
  expect(verification.hasInstitutionAccess, isTrue);
  expect(context.read<WalletProvider>().currentWalletAddress, isNotEmpty);
  expect(AppConfig.isFeatureEnabled('availabilityNodes'), isTrue);
  expect(AppConfig.isFeatureEnabled('web3'), isTrue);
  expect(AppConfig.isFeatureEnabled('marketplace'), isTrue);
  expect(AppConfig.isFeatureEnabled('dao'), isTrue);
  expect(AppConfig.isFeatureEnabled('collabInvites'), isTrue);
}

Future<void> _testTallDestinationSet(
  WidgetTester tester,
  _ReachabilitySession session,
) async {
  await withRail(
    tester,
    size: const Size(1440, 900),
    initialIndex: 0,
    locale: const Locale('en'),
    brightness: Brightness.light,
    signedIn: session.signedIn,
    allRolesAndEnabledDestinations: session.allRolesAndFeatures,
    reducedMotion: true,
    run: () async {
      if (session.allRolesAndFeatures) {
        _expectAllEnabledReachabilitySession(tester);
      }
      final destinations = await _collectTallDestinations(
        tester,
        verifyEveryDestination: true,
      );
      final ordered = KubusPlace.values
          .where(destinations.contains)
          .map((place) => place.name)
          .join(', ');
      debugPrint('Round 5 destinations (${session.name}): $ordered');
    },
  );
}

Future<void> _testOmittedHeightDestination(
  WidgetTester tester, {
  required _ReachabilitySession session,
  required KubusPlace destination,
  required double height,
}) async {
  await withRail(
    tester,
    size: const Size(1440, 900),
    initialIndex: 0,
    locale: const Locale('en'),
    brightness: Brightness.light,
    signedIn: session.signedIn,
    allRolesAndEnabledDestinations: session.allRolesAndFeatures,
    reducedMotion: true,
    run: () async {
      if (session.allRolesAndFeatures) {
        _expectAllEnabledReachabilitySession(tester);
      }
      final tallDestinations = await _collectTallDestinations(
        tester,
        verifyEveryDestination: false,
        destinationToVerify: destination,
      );
      if (!tallDestinations.contains(destination)) {
        markTestSkipped(
          '${destination.name} is not offered by this session at 1440 x 900; '
          'it is outside the session destination set.',
        );
        return;
      }

      tester.view.physicalSize = Size(1440, height);
      await tester.pump();
      expect(railPlates, findsOneWidget,
          reason: 'the Yours group is omitted at $height px');

      final cell = _cell(destination);
      final shortRailDestinations = _railDestinations(tester);
      if (shortRailDestinations.contains(destination) &&
          cell.evaluate().isNotEmpty &&
          cell.hitTestable().evaluate().isNotEmpty) {
        return;
      }

      await _openReachabilityPanel(tester);
      expect(_panelDestinations(tester), contains(destination),
          reason: '${destination.name} was offered at 1440 x 900 for '
              '${session.name} and must remain reachable at $height px');
      await _expectPanelDestinationHitTestable(tester, destination);
      await _closeReachabilityPanel(tester);
    },
  );
}

final _square = find.byKey(const Key('family_square'));

ScrollPosition _railPosition(WidgetTester tester) =>
    Scrollable.of(tester.element(railPlates.first)).position;

Future<void> _rightClickPlace(WidgetTester tester, KubusPlace place) async {
  final cell = _cell(place);
  expect(cell.hitTestable(), findsOneWidget);
  final mouse = await tester.startGesture(tester.getCenter(cell),
      kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
  await mouse.up();
  // Don't hover a footer tooltip as the panel scrolls under the pointer.
  await mouse.removePointer();
  await tester.pumpAndSettle();
  expect(find.byType(KubusIslandPanel), findsOneWidget);
}

Future<void> _testScrollingDestinations(
  WidgetTester tester,
  _ReachabilitySession session,
  double height,
) async {
  await withRail(
    tester,
    size: const Size(1440, 900),
    initialIndex: 0,
    locale: const Locale('en'),
    brightness: Brightness.light,
    signedIn: session.signedIn,
    allRolesAndEnabledDestinations: session.allRolesAndFeatures,
    run: () async {
      final tall =
          await _collectTallDestinations(tester, verifyEveryDestination: true);
      tester.view.physicalSize = Size(1024, height);
      await tester.pumpAndSettle();
      expect(_railDestinations(tester), KubusPlace.main.toSet());
      for (final place in KubusPlace.main) {
        await tester.ensureVisible(_cell(place));
        await tester.pumpAndSettle();
        expect(_cell(place).hitTestable(), findsOneWidget, reason: place.name);
      }

      Future<void> checkPanel() async {
        expect(_panelDestinations(tester), tall);
        for (final place in tall) {
          await _expectPanelDestinationHitTestable(tester, place);
        }
        await _closeReachabilityPanel(tester);
      }

      // The last place is still visible after scrolling through the rail.
      await _rightClickPlace(tester, KubusPlace.profile);
      await checkPanel();

      // Tab through the family square to the first place.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final map = _cell(KubusPlace.map);
      expect(FocusManager.instance.primaryFocus!.rect, tester.getRect(map));
      expect(map.hitTestable(), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsOneWidget);
      await checkPanel();
    },
  );
}

// Keep transparent space outside the safe area so a missing clip cannot
// pass just because the test image ended at the viewport edge.
Future<void> _pumpInsetRail(WidgetTester tester, double height) =>
    pumpWithIsland(
      tester,
      RepaintBoundary(
        key: railCapture,
        child: DesktopShellFrame(
          island: KubusUprightIslands(
            selected: const {KubusPlace.home},
            onPressed: (_) {},
            onOpen: () {},
          ),
          child: const SizedBox.expand(),
        ),
      ),
      size: Size(1024, height + 40),
      insets: const EdgeInsets.symmetric(vertical: 20),
    );

Future<void> _expectClippedRail(WidgetTester tester, int bottom) async {
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(railCapture));
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    } finally {
      image.dispose();
    }
  });
  int alpha(int x, int y) => bytes!.getUint8((y * 1024 + x) * 4 + 3);
  for (var y = 0; y < bottom + 20; y++) {
    if (y >= 20 && y < bottom) continue;
    for (var x = 0; x < 1024; x++) {
      if (alpha(x, y) != 0) fail('Rail painted outside safe area at ($x, $y)');
    }
  }
  // The full eight-pixel block to the right of the 56 px plate survives
  // clipping, including the very last pixel when scrolled to the end.
  expect(alpha(103, bottom - 1), 255);
  expect(alpha(104, bottom - 1), 0);
}

Future<void> _testCompactPaint(WidgetTester tester, double height) async {
  await _pumpInsetRail(tester, height);
  final position = _railPosition(tester);
  expect(position.viewportDimension, height);
  expect(position.pixels, 0);
  expect(position.maxScrollExtent, 280 - height);
  expect(railPlates, findsOneWidget);
  expect(tester.widget<KubusIsland>(railPlates).uprightNameHeight, 0);
  expect(tester.getRect(_square), const Rect.fromLTWH(40, 20, 56, 44));
  expect(tester.getRect(railPlates), const Rect.fromLTWH(40, 64, 56, 228));
  for (final place in KubusPlace.main) {
    expect(tester.getSize(_cell(place)), const Size(48, 44));
  }
  final bottom = 20 + height.toInt();
  await _expectClippedRail(tester, bottom);
  await tester.drag(_cell(KubusPlace.map), const Offset(0, -300));
  await tester.pumpAndSettle();
  expect(position.pixels, 280 - height);
  expect(tester.getBottomLeft(railPlates).dy + 8, bottom);
  await _expectClippedRail(tester, bottom);
}

Future<void> _testCompactTab(WidgetTester tester, double height) async {
  await _pumpInsetRail(tester, height);
  for (final target in [_square, ...KubusPlace.main.map(_cell)]) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final rect = tester.getRect(target);
    expect(FocusManager.instance.primaryFocus!.rect, rect);
    expect(rect.top, greaterThanOrEqualTo(20));
    expect(rect.bottom, lessThanOrEqualTo(20 + height));
    expect(target.hitTestable(), findsOneWidget);
  }
}

List<KubusPlace> _selectionPlaces(WidgetTester tester) {
  final entries = tester.widget<KubusIsland>(railPlates.first).entries;
  final mainEntries =
      entries.where((entry) => KubusPlace.main.contains(entry.place)).toList();
  expect(
    mainEntries.map((entry) => entry.place).toList(),
    KubusPlace.main
        .where((place) => entries.any((entry) => entry.place == place))
        .toList(),
  );
  final longest = mainEntries.reduce((a, b) =>
      _labelWidth(tester, a.label) >= _labelWidth(tester, b.label) ? a : b);
  return [
    ...mainEntries.map((entry) => entry.place),
    longest.place,
    KubusPlace.settings,
  ];
}

Future<void> _selectPlaceForInk(
  WidgetTester tester,
  KubusPlace place, {
  required bool signedIn,
}) async {
  final shell = railScope(tester);
  if (place == KubusPlace.profile && !signedIn) {
    // The guest Profile command opens sign-in outside the shell. Navigate to
    // its mapped shell route so the guest rail can be measured in that state.
    shell.navigateToRoute('/artist-studio');
  } else {
    shell.openPlace!(place);
  }
  if (KubusPlace.main.contains(place) && place != KubusPlace.home) {
    // Keep the selected route in shell state while a neutral page replaces
    // its unrelated destination body in this rail-only widget test.
    shell.pushScreen(const SizedBox.shrink());
  }
  await tester.pumpAndSettle();
}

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

Future<void> _switchPlaces(
  WidgetTester tester,
  Size size, {
  required bool signedIn,
}) async {
  final visiblePlaces = {
    for (final plate in railPlates.evaluate())
      for (final entry in (plate.widget as KubusIsland).entries) entry.place,
  };
  final icons = {for (final p in visiblePlaces) p: _ink(tester, p)};
  final selectionPlaces = _selectionPlaces(tester);
  final depth = _ownedDepth(tester);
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
    if (last.bottom + depth > size.height) {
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
  for (final place in selectionPlaces) {
    await _selectPlaceForInk(tester, place, signedIn: signedIn);
    inspect(place);
  }
  await _selectPlaceForInk(tester, KubusPlace.home, signedIn: signedIn);
  inspect(KubusPlace.home);
  expect(failures, isEmpty);
}

void _expectLadderState(
  WidgetTester tester, {
  required double height,
  required double nameHeight,
  required int mainCount,
  required int besideCount,
  required double depth,
  required _ExpectedLadderState expected,
}) {
  final plan = KubusUprightIslandLayout.debugPlanAt(
    height: height,
    nameHeight: nameHeight,
    mainCount: mainCount,
    besideCount: besideCount,
    depth: depth,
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
      greaterThanOrEqualTo(expected.spacing + _ownedDepth(tester) - 0.01),
      reason: 'separated family square to rail at safe height $height',
    );
  }

  double? plateGap;
  if (hasYours) {
    plateGap = tester.getTopLeft(railPlates.last).dy - mainRect.bottom;
    expect(plateGap, closeTo(plan.plateSpacing, 0.01),
        reason: 'plate spacing at safe height $height');
  }
}

Future<void> _expectInkStationaryAcrossPlaces(
  WidgetTester tester, {
  required bool signedIn,
}) async {
  final visiblePlaces = {
    for (final plate in railPlates.evaluate())
      for (final entry in (plate.widget as KubusIsland).entries) entry.place,
  };
  final icons = {for (final place in visiblePlaces) place: _ink(tester, place)};
  for (final place in _selectionPlaces(tester)) {
    await _selectPlaceForInk(tester, place, signedIn: signedIn);
    for (final entry in icons.entries) {
      expect(_same(entry.value, _ink(tester, entry.key)), isTrue,
          reason: '${entry.key.name} ink stays fixed when selecting $place');
    }
  }
  await _selectPlaceForInk(tester, KubusPlace.home, signedIn: signedIn);
}

Map<KubusPlace, Rect> _railInkBounds(WidgetTester tester) => {
      for (final plate in railPlates.evaluate())
        for (final entry in (plate.widget as KubusIsland).entries)
          entry.place: _ink(tester, entry.place),
    };

List<KubusPlace> _enabledMainPlaces(
  WidgetTester tester, {
  required bool signedIn,
}) =>
    tester
        .widget<KubusIsland>(railPlates.first)
        .entries
        .where((entry) =>
            KubusPlace.main.contains(entry.place) &&
            !entry.locked &&
            // Guest Profile is the sign-in command; it does not select a place.
            (signedIn || entry.place != KubusPlace.profile))
        .map((entry) => entry.place)
        .toList(growable: false);

void _expectRailInkUnchanged(
  WidgetTester tester,
  Map<KubusPlace, Rect> before, {
  required KubusPlace target,
  required int frame,
  required Duration elapsed,
}) {
  for (final entry in before.entries) {
    final actual = _ink(tester, entry.key);
    final delta = Rect.fromLTRB(
      actual.left - entry.value.left,
      actual.top - entry.value.top,
      actual.right - entry.value.right,
      actual.bottom - entry.value.bottom,
    );
    expect(
      _same(entry.value, actual),
      isTrue,
      reason: 'frame $frame at ${elapsed.inMilliseconds} ms while selecting '
          '${target.name}: ${entry.key.name} ink moved by $delta '
          'from ${entry.value} to $actual',
    );
  }
}

void _expectSelectedRailName(WidgetTester tester, KubusPlace place) {
  final island = tester.widget<KubusIsland>(railPlates.first);
  final selected = island.entries.singleWhere((entry) => entry.selected);
  expect(selected.place, place);
  final name =
      find.descendant(of: railPlates.first, matching: find.byType(Text));
  if (island.uprightNameHeight == 0) {
    expect(name, findsNothing);
  } else {
    expect(name, findsOneWidget);
    expect(tester.widget<Text>(name).data, selected.label);
  }
}

Future<void> _testMotionRailInkAcrossPlaceTransitions(WidgetTester tester,
    {required bool signedIn}) async {
  final shellContext = tester.element(find.byType(DesktopShell));
  expect(MediaQuery.disableAnimationsOf(shellContext), isFalse);

  final places = _enabledMainPlaces(tester, signedIn: signedIn);
  expect(places, isNotEmpty);
  var lastBounds = <KubusPlace, Rect>{};
  const step = Duration(milliseconds: 16);
  const maxFrames = 120;

  for (final place in places) {
    final before = _railInkBounds(tester);
    final gesture = await tester.startGesture(tester.getCenter(_cell(place)));
    await gesture.up();
    // Keep the tap-driven selected route while preventing an unrelated page
    // body (notably AR) from adding layout failures to this rail-only check.
    railScope(tester).pushScreen(const SizedBox.shrink());

    var elapsed = Duration.zero;
    var frame = 0;
    while (true) {
      await tester.pump(step);
      elapsed += step;
      frame++;
      _expectRailInkUnchanged(
        tester,
        before,
        target: place,
        frame: frame,
        elapsed: elapsed,
      );
      _expectSelectedRailName(tester, place);
      expect(tester.takeException(), isNull, reason: 'selecting ${place.name}');
      if (tester.binding.transientCallbackCount == 0) break;
      expect(
        frame,
        lessThan(maxFrames),
        reason: 'transition to ${place.name} did not settle within '
            '${(step * maxFrames).inMilliseconds} ms',
      );
    }
    lastBounds = before;
  }

  // The animation frames above are sampled explicitly. Settle only after all
  // destination transitions have been inspected.
  await tester.pumpAndSettle();
  _expectRailInkUnchanged(
    tester,
    lastBounds,
    target: places.last,
    frame: 0,
    elapsed: Duration.zero,
  );
}

Future<void> _testReducedMotionRailInkAcrossPlaceSwitches(WidgetTester tester,
    {required bool signedIn}) async {
  final shellContext = tester.element(find.byType(DesktopShell));
  expect(MediaQuery.disableAnimationsOf(shellContext), isTrue);

  final places = _enabledMainPlaces(tester, signedIn: signedIn);
  expect(places, isNotEmpty);
  var lastBounds = <KubusPlace, Rect>{};

  for (final place in places) {
    final before = _railInkBounds(tester);
    final gesture = await tester.startGesture(tester.getCenter(_cell(place)));
    await gesture.up();
    railScope(tester).pushScreen(const SizedBox.shrink());

    // A zero-duration pump renders the switch's first frame without advancing
    // time. Reduced motion must expose the new selection immediately.
    await tester.pump();
    _expectRailInkUnchanged(
      tester,
      before,
      target: place,
      frame: 1,
      elapsed: Duration.zero,
    );
    _expectSelectedRailName(tester, place);
    expect(tester.takeException(), isNull, reason: 'selecting ${place.name}');
    lastBounds = before;
  }

  await tester.pumpAndSettle();
  _expectRailInkUnchanged(
    tester,
    lastBounds,
    target: places.last,
    frame: 0,
    elapsed: Duration.zero,
  );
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
      final depth = _ownedDepth(tester);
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
            depth: depth,
            expected: sample.state,
          );
          await _expectInkStationaryAcrossPlaces(
            tester,
            signedIn: signedIn,
          );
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
      final depth = _ownedDepth(tester);
      final available = resolveKubusPlaces(signedIn: signedIn);
      final mainCount = available.where(KubusPlace.main.contains).length;
      final besideCount = available.where(KubusPlace.beside.contains).length;
      final derived = KubusUprightIslandLayout.debugHeightThresholds(
        nameHeight: nameHeight,
        mainCount: mainCount,
        besideCount: besideCount,
        depth: depth,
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
          depth: depth,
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

Future<void> _testAdaptiveGap(WidgetTester tester, double width) async {
  await withRail(
    tester,
    size: Size(width, 700),
    initialIndex: 0,
    locale: const Locale('en'),
    brightness: Brightness.light,
    signedIn: false,
    reducedMotion: true,
    run: () async {
      final mainPlate = tester.getRect(railPlates.first);
      final secondPlate = tester.getRect(railPlates.last);
      final depth = _ownedDepth(tester);
      final paintedDepth = _paintedDepth(tester, railPlates.first);
      expect(paintedDepth, depth);
      expect(_paintedDepth(tester, railPlates.last), depth);
      expect(depth, KubusOffsetBlock.phoneDepth);

      final mainIsland = tester.widget<KubusIsland>(railPlates.first);
      final context = tester.element(railPlates.first);
      final nameHeight = KubusIsland.measureUprightName(
        context,
        mainIsland.entries,
      );
      final plan = KubusUprightIslandLayout.debugPlanAt(
        height: 700,
        nameHeight: nameHeight,
        mainCount: mainIsland.entries.length,
        besideCount: tester.widget<KubusIsland>(railPlates.last).entries.length,
        depth: depth,
      );

      expect(plan.showSecond, isTrue);
      expect(secondPlate.top - mainPlate.bottom, plan.plateSpacing);
      expect(plan.depth, depth);
      expect(plan.visibleGap, KubusIslandMetrics.uprightGap);
      expect(
        secondPlate.top - mainPlate.bottom - paintedDepth,
        plan.visibleGap,
      );
      expect(mainPlate.top, plan.top);
      expect(secondPlate.bottom - mainPlate.top, plan.length);
      expect(plan.top, greaterThanOrEqualTo(plan.from));
      expect(
        plan.top + plan.length,
        lessThanOrEqualTo(700 - plan.margin - depth),
      );
    },
  );
}

Future<void> _testR35Positions(
  WidgetTester tester, {
  required Size size,
  required String language,
  required Rect mainExpected,
  required Rect secondExpected,
}) async {
  await withRail(
    tester,
    size: size,
    initialIndex: 0,
    locale: Locale(language),
    brightness: Brightness.light,
    signedIn: false,
    reducedMotion: true,
    run: () async {
      expect(_ownedDepth(tester), KubusOffsetBlock.desktopDepth);
      expect(tester.getRect(railPlates.first), mainExpected);
      expect(tester.getRect(railPlates.last), secondExpected);
    },
  );
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  for (final height in [..._scrollHeights, 280.0]) {
    testWidgets('compact rail paint stays inside $height safe pixels',
        (tester) => _testCompactPaint(tester, height));
    testWidgets('compact rail Tab immediately reveals each place at $height',
        (tester) => _testCompactTab(tester, height));
  }

  testWidgets('compact rail has no overflow at every height from 60 to 320',
      (tester) async {
    await withRail(tester,
        size: const Size(1024, 320),
        initialIndex: 0,
        locale: const Locale('en'),
        brightness: Brightness.light, run: () async {
      for (var height = 60; height <= 320; height++) {
        tester.view.physicalSize = Size(1024, height.toDouble());
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'height $height');
        final position = _railPosition(tester);
        expect(position.viewportDimension, height);
        expect(position.maxScrollExtent, height < 280 ? 280 - height : 0);
      }
      // The narrower desktop grid paints a six-pixel offset block.
      tester.view.physicalSize = const Size(900, 277);
      await tester.pump();
      expect(_railPosition(tester).maxScrollExtent, 1);
      tester.view.physicalSize = const Size(900, 278);
      await tester.pump();
      expect(_railPosition(tester).maxScrollExtent, 0);
    });
  });

  testWidgets('compact rail scrolls by wheel and trackpad, not by mouse drag',
      (tester) async {
    await _pumpInsetRail(tester, 200);
    expect(
        find.descendant(
          of: find.byType(KubusUprightIslands),
          matching: find.bySubtype<RawScrollbar>(),
        ),
        findsNothing);
    final position = _railPosition(tester);
    final point = tester.getCenter(_cell(KubusPlace.map));
    await tester.sendEventToBinding(
        PointerScrollEvent(position: point, scrollDelta: const Offset(0, 20)));
    await tester.pumpAndSettle();
    expect(position.pixels, 20);
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(point);
    await pad.panZoomUpdate(point, pan: const Offset(0, -30));
    await pad.panZoomUpdate(point, pan: const Offset(0, -120));
    await pad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(position.pixels, 80);
    await tester.dragFrom(point, const Offset(0, 160),
        kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(position.pixels, 80);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a click that moves a few pixels still opens the place at 200 px',
      (tester) async {
    final pressed = <KubusPlace>[];
    await pumpWithIsland(
      tester,
      DesktopShellFrame(
        island: KubusUprightIslands(
          selected: const {KubusPlace.home},
          onPressed: pressed.add,
          onOpen: () {},
        ),
        child: const SizedBox.expand(),
      ),
      size: const Size(1024, 240),
      insets: const EdgeInsets.symmetric(vertical: 20),
    );
    final position = _railPosition(tester);
    expect(position.maxScrollExtent, 80);
    for (final jitter in const [Offset(0, 3), Offset(0, -9), Offset(2, 17)]) {
      pressed.clear();
      final click = await tester.startGesture(
          tester.getCenter(_cell(KubusPlace.map)),
          kind: PointerDeviceKind.mouse);
      await click.moveBy(jitter);
      await click.up();
      await tester.pumpAndSettle();
      expect(pressed, [KubusPlace.map], reason: 'jitter $jitter');
      expect(position.pixels, 0, reason: 'jitter $jitter');
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('compact rail square opens the family header at 250 px',
      (tester) async {
    await withRail(tester,
        size: const Size(1024, 250),
        initialIndex: 0,
        locale: const Locale('en'),
        brightness: Brightness.light, run: () async {
      _railPosition(tester).jumpTo(16);
      await tester.pump();
      expect(tester.getBottomLeft(_square), const Offset(40, 28));
      final title = AppLocalizations.of(tester.element(_square))!.familyTitle;
      expect(tester.getSemantics(_square).label, title);
      await tester.tap(_square);
      await tester.pumpAndSettle();
      expect(find.byType(KubusFamilyHeader), findsOneWidget);
      expect(find.byType(KubusIslandPanel), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(KubusFamilyHeader), findsNothing);
    });
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
      'compact rail scroll and resize leave panel placement independent',
      (tester) async {
    await withRail(tester,
        size: const Size(1024, 250),
        initialIndex: 0,
        locale: const Locale('en'),
        brightness: Brightness.light, run: () async {
      _railPosition(tester).jumpTo(16);
      await tester.pump();
      await _rightClickPlace(tester, KubusPlace.map);
      final panel = find.byType(KubusIslandPanel);
      expect(tester.getRect(panel), const Rect.fromLTWH(40, 21, 280, 208));
      tester.view.physicalSize = const Size(1024, 279);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(_square), const Offset(40, 43));
      expect(tester.getRect(panel), const Rect.fromLTWH(40, 21, 280, 237));
      tester.view.physicalSize = const Size(1024, 280);
      await tester.pumpAndSettle();
      expect(_railPosition(tester).pixels, 0);
      expect(tester.getRect(panel), const Rect.fromLTWH(40, 21, 280, 238));
      tester.view.physicalSize = const Size(1024, 60);
      await tester.pumpAndSettle();
      expect(tester.getRect(panel), const Rect.fromLTWH(40, 0, 280, 39));
      await _expectPanelDestinationHitTestable(tester, KubusPlace.governance);
      await _closeReachabilityPanel(tester);

      tester.view.physicalSize = const Size(1024, 200);
      await tester.pumpAndSettle();
      _railPosition(tester).jumpTo(80);
      await tester.pump();
      expect(tester.getBottomLeft(_square).dy, -36);
      await _rightClickPlace(tester, KubusPlace.home);
      expect(tester.getRect(panel), const Rect.fromLTWH(40, 21, 280, 158));
      expect(
          tester.getSize(find.byKey(const Key('island_open_map'))).height, 40);
      await _closeReachabilityPanel(tester);
    });
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  for (final session in _reachabilitySessions) {
    for (final height in _scrollHeights) {
      testWidgets(
          'compact rail right-click and Shift+F10 retain the tall ${session.name} set at $height',
          (tester) => _testScrollingDestinations(tester, session, height),
          variant: TargetPlatformVariant(<TargetPlatform>{
            TargetPlatform.android,
            TargetPlatform.windows,
          }));
    }
    testWidgets(
      'Round 5 tall destination set is reachable for ${session.name}',
      (tester) => _testTallDestinationSet(tester, session),
    );
    for (final destination in KubusPlace.values) {
      for (final height in _omittedGroupHeights) {
        testWidgets(
          '${session.name}: ${destination.name} remains reachable at '
          '${height.toInt()} px if offered at 1440 x 900',
          (tester) => _testOmittedHeightDestination(
            tester,
            session: session,
            destination: destination,
            height: height,
          ),
        );
      }
    }
  }

  for (final width in [900.0, 1023.0]) {
    testWidgets('planned and painted plate gap is 13 px at $width wide',
        (tester) => _testAdaptiveGap(tester, width));
  }

  testWidgets(
      'R35 rail positions stay exact at 1024 by 700',
      (tester) => _testR35Positions(
            tester,
            size: const Size(1024, 700),
            language: 'en',
            mainExpected: const Rect.fromLTRB(40, 117, 96, 365),
            secondExpected: const Rect.fromLTRB(40, 386, 96, 586),
          ));

  for (final sample in [
    (
      language: 'en',
      main: const Rect.fromLTRB(40, 163, 96, 515),
      second: const Rect.fromLTRB(40, 536, 96, 736),
    ),
    (
      language: 'sl',
      main: const Rect.fromLTRB(40, 170, 96, 509),
      second: const Rect.fromLTRB(40, 530, 96, 730),
    ),
  ]) {
    testWidgets(
        'R35 rail positions stay exact at 1440 by 900 '
        '${sample.language}',
        (tester) => _testR35Positions(
              tester,
              size: const Size(1440, 900),
              language: sample.language,
              mainExpected: sample.main,
              secondExpected: sample.second,
            ));
  }

  for (final signedIn in [false, true]) {
    for (final language in ['en', 'sl']) {
      testWidgets(
        'R12 rail ink stays fixed through animated taps '
        '$language ${signedIn ? 'signed in' : 'guest'}',
        (tester) async {
          await withRail(
            tester,
            size: const Size(1440, 900),
            initialIndex: 0,
            locale: Locale(language),
            brightness: Brightness.light,
            signedIn: signedIn,
            reducedMotion: false,
            run: () => _testMotionRailInkAcrossPlaceTransitions(
              tester,
              signedIn: signedIn,
            ),
          );
        },
      );
      testWidgets(
        'R12 reduced-motion rail switches are immediate '
        '$language ${signedIn ? 'signed in' : 'guest'}',
        (tester) async {
          await withRail(
            tester,
            size: const Size(1440, 900),
            initialIndex: 0,
            locale: Locale(language),
            brightness: Brightness.light,
            signedIn: signedIn,
            reducedMotion: true,
            run: () => _testReducedMotionRailInkAcrossPlaceSwitches(
              tester,
              signedIn: signedIn,
            ),
          );
        },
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
                  signedIn: signedIn,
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
