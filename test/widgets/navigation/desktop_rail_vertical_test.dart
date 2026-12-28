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
import 'package:art_kubus/widgets/navigation/kubus_island_side_tooltip_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/navigation/kubus_upright_islands.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/account_session_fixture.dart';
import '../../support/desktop_rail_harness.dart';
import '../../support/island_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';
import '../../support/qa_font_loader.dart';
import '../../support/signed_in_profile.dart';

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

void _expectIconsOnly() {
  expect(
      find.descendant(
          of: find.byType(KubusUprightIslands), matching: find.byType(Text)),
      findsNothing);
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
  _expectIconsOnly();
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
    if (target == _square) continue;
    await tester.pumpAndSettle();
    final tip = find.descendant(
      of: find.byType(KubusIslandSideTooltipHost),
      matching: find.byWidgetPredicate((w) => w is Text && w.data != null),
    );
    final box = tester.getRect(
        find.ancestor(of: tip, matching: find.byType(DecoratedBox)).first);
    expect(box.left, greaterThan(rect.right));
    expect(box.center.dy, closeTo(rect.center.dy, 0.01));
  }
}

const _selectionPlaces = [...KubusPlace.main, KubusPlace.settings];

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

Future<void> _switchPlaces(
  WidgetTester tester,
  Size size, {
  required bool signedIn,
}) async {
  final icons = _railInkBounds(tester);
  expect(icons.keys, containsAll(KubusPlace.main));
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
    if (last.bottom + depth >
        size.height + _railPosition(tester).maxScrollExtent) {
      failures.add('$place block below window: $last');
    }
    for (final entry in icons.entries) {
      final current = _ink(tester, entry.key);
      if (!_same(entry.value, current)) {
        failures.add('$place ${entry.key.name} ink $current vs ${entry.value}');
      }
    }
    _expectIconsOnly();
    if (KubusPlace.main.contains(place)) _expectHighlight(tester, place);
  }

  final initial = tester
      .widget<KubusIsland>(railPlates.first)
      .entries
      .singleWhere((entry) => entry.selected)
      .place;
  inspect(initial);
  for (final place in _selectionPlaces) {
    await _selectPlaceForInk(tester, place, signedIn: signedIn);
    inspect(place);
  }
  await _selectPlaceForInk(tester, KubusPlace.home, signedIn: signedIn);
  inspect(KubusPlace.home);
  expect(failures, isEmpty);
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

void _expectHighlight(WidgetTester tester, KubusPlace place) {
  final entries = tester
      .widgetList<KubusIsland>(railPlates)
      .expand((plate) => plate.entries);
  expect(entries.singleWhere((e) => e.selected).place, place);
  final colors = KubusFamilyColors.of(tester.element(railPlates.first));
  for (final entry in entries) {
    final target = _cell(entry.place);
    final selected = entry.place == place;
    final fill = tester.widget<ColoredBox>(
      find.descendant(of: target, matching: find.byType(ColoredBox)),
    );
    expect(fill.color, selected ? colors.ground : colors.ink);
    final node = tester.getSemantics(target);
    expect(node.label, entry.semanticLabel);
    expect(node.flagsCollection.isSelected,
        selected ? ui.Tristate.isTrue : ui.Tristate.isFalse);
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
      _expectIconsOnly();
      _expectHighlight(tester, place);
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
    _expectIconsOnly();
    _expectHighlight(tester, place);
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

// Independent of the layout calculations. Exercise both sides of each rung
// with the real shell, then sweep the rendered rail for unexpected transitions.
List<double> _cutoffs(bool signedIn) =>
    [280, 304, 336, 375, signedIn ? 644 : 596, 700];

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
      for (final cutoff in _cutoffs(signedIn)) {
        for (final height in [cutoff - 1, cutoff]) {
          final size = Size(width, height);
          tester.view.physicalSize = size;
          await tester.pump();
          _expectLadderState(tester, height, signedIn);
          await _switchPlaces(tester, size, signedIn: signedIn);
        }
      }
    },
  );
}

void _expectLadderState(WidgetTester tester, double height, bool signedIn) {
  final family = tester.getRect(find.byType(KubusFamilySquare));
  final main = tester.getRect(railPlates.first);
  final pitch = height < 304 ? 44.0 : 48.0;
  expect(family.height, pitch);
  expect(main.height, height < 304 ? 228 : 248);
  expect(
      _railPosition(tester).maxScrollExtent, height < 280 ? 280 - height : 0);
  if (height < 336) {
    expect(main.top, family.bottom);
  } else {
    final space = height < 375 ? 8.0 : 21.0;
    expect(family.top, height >= 700 ? 40 : space);
    expect(main.top - family.bottom - 8, greaterThanOrEqualTo(space));
  }
  final yours = height >= (signedIn ? 644 : 596);
  expect(railPlates, findsNWidgets(yours ? 2 : 1));
  if (yours) {
    final l10n = AppLocalizations.of(tester.element(railPlates.last))!;
    expect(tester.widget<KubusIsland>(railPlates.last).semanticLabel,
        l10n.islandGroupYours);
    expect(tester.getTopLeft(railPlates.last).dy - main.bottom, 21);
  }
}

Future<void> _testGeometrySweep(
  WidgetTester tester, {
  required String language,
  required bool signedIn,
}) async {
  if (signedIn) addTearDown(AccountSessionFixture.end);
  await pumpWithIsland(
      tester,
      DesktopShellFrame(
        island: KubusUprightIslands(
          selected: const {KubusPlace.home},
          onPressed: (_) {},
          onOpen: () {},
        ),
        child: const SizedBox.expand(),
      ),
      size: const Size(1024, 250),
      locale: Locale(language),
      profile: signedIn ? signedInProfile(accountId: 'user-a') : null);
  ({bool scrolls, double pitch, double? separatedTop, bool yours}) state() {
    final square = tester.getRect(_square);
    final plate = tester.getRect(railPlates.first);
    return (
      scrolls: _railPosition(tester).maxScrollExtent > 0,
      pitch: tester.getSize(_cell(KubusPlace.map)).height,
      separatedTop: plate.top == square.bottom ? null : square.top,
      yours: railPlates.evaluate().length == 2,
    );
  }

  for (final width in [1024.0, 900.0]) {
    final changes = <double>[];
    tester.view.physicalSize = Size(width, 250);
    await tester.pump();
    var previous = state();
    for (var height = 251.0; height <= 780; height++) {
      tester.view.physicalSize = Size(width, height);
      await tester.pump();
      final current = state();
      if (current != previous) changes.add(height);
      previous = current;
    }
    // At 900–1023 px the offset is six pixels deep.
    expect(
        changes,
        width == 1024
            ? _cutoffs(signedIn)
            : <double>[278, 302, 332, 371, signedIn ? 638 : 590, 700]);
  }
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
      expect(mainPlate, const Rect.fromLTWH(21, 116, 56, 248));
      expect(secondPlate, const Rect.fromLTWH(21, 383, 56, 200));
      expect(secondPlate.top - mainPlate.bottom - paintedDepth, 13);
    },
  );
}

Future<void> _testGuestPositions(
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
  for (final origin in [KubusPlace.home, KubusPlace.profile]) {
    testWidgets(
        'Settings alone is selected above ${origin.name}, restored on Back',
        (tester) async {
      await withRail(tester,
          size: const Size(1440, 900),
          locale: const Locale('en'),
          brightness: Brightness.light, run: () async {
        await _selectPlaceForInk(tester, origin, signedIn: true);
        _expectHighlight(tester, origin);
        await _selectPlaceForInk(tester, KubusPlace.settings, signedIn: true);
        _expectHighlight(tester, KubusPlace.settings);
        await tester.tap(find.byType(KubusBackSquare));
        await tester.pumpAndSettle();
        _expectHighlight(tester, origin);
      });
    });
  }

  for (final (width, left) in [(1440.0, 155.083), (2400.0, 635.083)]) {
    testWidgets('in the shell Settings stands where it is drawn at $width',
        (tester) async {
      await withRail(tester,
          size: Size(width, 900),
          locale: const Locale('en'),
          brightness: Brightness.light, run: () async {
        await _selectPlaceForInk(tester, KubusPlace.settings, signedIn: true);
        expect(tester.getTopLeft(find.byKey(const Key('settings_search'))).dx,
            closeTo(left, 0.01));
        expect(find.byType(KubusBackSquare), findsOneWidget);
        expect(find.byTooltip('Back'), findsOneWidget);
      });
    });
  }

  testWidgets('beside the rail one Back goes up a step, then leaves Settings',
      (tester) async {
    await withRail(tester,
        size: const Size(960, 900),
        locale: const Locale('en'),
        brightness: Brightness.light, run: () async {
      await _selectPlaceForInk(tester, KubusPlace.home, signedIn: true);
      await _selectPlaceForInk(tester, KubusPlace.settings, signedIn: true);
      final row = find.byKey(const Key('settings_row_looks'));
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(row, findsNothing);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(row, findsOneWidget, reason: 'Escape goes up one step');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(KubusBackSquare));
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      _expectHighlight(tester, KubusPlace.settings);
      await tester.tap(find.byType(KubusBackSquare));
      await tester.pumpAndSettle();
      expect(row, findsNothing);
      _expectHighlight(tester, KubusPlace.home);
      // Nothing of the closed page waits for another Back.
      expect(railScope(tester).canPop, isFalse);
      expect(railScope(tester).backHandlerCountForTesting, 0);
    });
  });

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

  testWidgets('hosted updates replace the family square with Back in place',
      (tester) async {
    await withRail(tester,
        size: const Size(1440, 900),
        initialIndex: 0,
        locale: const Locale('sl'),
        brightness: Brightness.dark, run: () async {
      final family = tester.getRect(_square);
      final ink = _railInkBounds(tester);
      await tester.tap(_cell(KubusPlace.notifications));
      await tester.pumpAndSettle();
      final back = find.descendant(
          of: find.byType(KubusUprightIslands),
          matching: find.byKey(const Key('page_back')));
      expect(tester.getRect(back), family);
      expect(_railInkBounds(tester), ink);
      _expectIconsOnly();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(tester.getRect(_square), family);
      expect(_railInkBounds(tester), ink);
    });
  });

  testWidgets('hold and context-menu key still open the places panel',
      (tester) async {
    await withRail(tester,
        size: const Size(1024, 560),
        initialIndex: 0,
        locale: const Locale('en'),
        brightness: Brightness.light, run: () async {
      await tester.longPress(_cell(KubusPlace.home));
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsOneWidget);
      await _closeReachabilityPanel(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final map = _cell(KubusPlace.map);
      expect(FocusManager.instance.primaryFocus!.rect, tester.getRect(map));
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.byType(KubusIslandPanel), findsOneWidget);
      await _closeReachabilityPanel(tester);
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
    testWidgets('painted plate gap is 13 px at $width wide',
        (tester) => _testAdaptiveGap(tester, width));
  }

  testWidgets(
      'guest rail positions stay exact at 1024 by 700',
      (tester) => _testGuestPositions(
            tester,
            size: const Size(1024, 700),
            language: 'en',
            mainExpected: const Rect.fromLTRB(40, 117, 96, 365),
            secondExpected: const Rect.fromLTRB(40, 386, 96, 586),
          ));

  for (final language in ['en', 'sl']) {
    testWidgets(
        'guest rail positions stay exact at 1440 by 900 $language',
        (tester) => _testGuestPositions(
              tester,
              size: const Size(1440, 900),
              language: language,
              mainExpected: const Rect.fromLTRB(40, 215, 96, 463),
              secondExpected: const Rect.fromLTRB(40, 484, 96, 684),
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
        Size(1024, 700),
        Size(1024, 560),
        Size(1024, 336),
        Size(1024, 280),
        Size(1024, 250),
        Size(900, 280),
      ]) {
        for (final brightness in [Brightness.light, Brightness.dark]) {
          testWidgets(
            'fixed rail ink without text $size $language '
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
        'rendered short-window geometry changes only at fixed cutoffs '
        '$language ${signedIn ? 'signed in' : 'guest'}',
        (tester) => _testGeometrySweep(
          tester,
          language: language,
          signedIn: signedIn,
        ),
      );
    }
  }

  testWidgets('unread-only rail rebuild preserves icon positions',
      (tester) async {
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
        final beforeUnreadUpdate = _railInkBounds(tester);

        notifications.handleUnreadSummaryForTesting({
          'recipientUserId': owner.userId,
          'notificationUnreadCount': 2,
          'messageUnreadCount': 0,
        });
        await tester.pump();

        expect(notifications.unreadCount, 2);
        expect(_railInkBounds(tester), beforeUnreadUpdate);
        _expectIconsOnly();
      },
    );
  });
}
