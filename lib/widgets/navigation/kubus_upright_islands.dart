import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_offset_block.dart';
import 'kubus_family_header.dart';
import 'kubus_island.dart';
import 'kubus_island_entries.dart';
import 'kubus_place.dart';

/// Desktop: the family square top left, the island upright on the left edge
/// with the current place written along it, and a second island under it.
///
/// A low window first drops the written name, then the second island; every
/// place stays in the open island.
class KubusUprightIslands extends StatelessWidget {
  const KubusUprightIslands({
    super.key,
    required this.selected,
    required this.onPressed,
    required this.onOpen,
    this.onBack,
  });

  final Set<KubusPlace> selected;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;

  /// Leaves a page opened over a place. Back then stands where the family
  /// square is; the open island still lists the family.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return KubusUprightIslandLayout(
      entries:
          watchKubusIslandEntries(context, selected: selected, desktop: true),
      onPressed: onPressed,
      onOpen: onOpen,
      onBack: onBack,
    );
  }
}

/// Shared by the connected rail and boards with their own sample entries.
class KubusUprightIslandLayout extends StatefulWidget {
  const KubusUprightIslandLayout({
    super.key,
    required this.entries,
    required this.onPressed,
    required this.onOpen,
    this.onBack,
  });

  final List<KubusIslandEntry> entries;
  final ValueChanged<KubusPlace> onPressed;
  final VoidCallback onOpen;
  final VoidCallback? onBack;

  @visibleForTesting
  static int debugNameMeasurementCount = 0;

  @visibleForTesting
  static void debugResetNameMeasurementCount() {
    debugNameMeasurementCount = 0;
  }

  @visibleForTesting
  static List<double> debugHeightThresholds({
    required double nameHeight,
    required int mainCount,
    required int besideCount,
    required double depth,
  }) =>
      _KubusUprightIslandLayoutState.debugHeightThresholds(
        nameHeight: nameHeight,
        mainCount: mainCount,
        besideCount: besideCount,
        depth: depth,
      );

  @visibleForTesting
  static double debugCompactOnlyHeight({
    required int mainCount,
    required double depth,
  }) =>
      KubusIslandMetrics.cell +
      KubusIslandMetrics.uprightIcons(mainCount) +
      depth -
      1;

  @visibleForTesting
  static ({
    bool showName,
    bool showSecond,
    double pitch,
    double margin,
    double squareTop,
    double top,
    double from,
    double length,
    double plateSpacing,
    double visibleGap,
    double depth,
    bool joined,
  }) debugPlanAt({
    required double height,
    required double nameHeight,
    required int mainCount,
    required int besideCount,
    required double depth,
  }) =>
      _KubusUprightIslandLayoutState.debugPlanAt(
        height: height,
        nameHeight: nameHeight,
        mainCount: mainCount,
        besideCount: besideCount,
        depth: depth,
      );

  @override
  State<KubusUprightIslandLayout> createState() =>
      _KubusUprightIslandLayoutState();
}

typedef _UprightLayoutPlan = ({
  double pitch,
  double margin,
  double squareTop,
  double top,
  double from,
  double contentHeight,
  double length,
  double plateSpacing,
  double visibleGap,
  double depth,
  bool joined,
  bool showName,
  bool showSecond,
});

class _KubusUprightIslandLayoutState extends State<KubusUprightIslandLayout> {
  static const double _familySquareTopThreshold = 700;

  List<String>? _measuredLabels;
  TextStyle? _measuredStyle;
  TextScaler? _measuredScaler;
  Locale? _measuredLocale;
  double? _nameHeight;

  double _measureNameIfNeeded(
    BuildContext context,
    List<KubusIslandEntry> main,
  ) {
    final labels = [for (final entry in main) entry.label];
    final style = KubusFamilyType.of(context).smallStrong;
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.localeOf(context);
    final sameLabels = listEquals(_measuredLabels, labels);
    if (_nameHeight == null ||
        !sameLabels ||
        _measuredStyle != style ||
        _measuredScaler != scaler ||
        _measuredLocale != locale) {
      _measuredLabels = labels;
      _measuredStyle = style;
      _measuredScaler = scaler;
      _measuredLocale = locale;
      _nameHeight = KubusIsland.measureUprightName(context, main);
      KubusUprightIslandLayout.debugNameMeasurementCount++;
    }
    return _nameHeight!;
  }

  static _UprightLayoutPlan _plan({
    required double height,
    required double name,
    required int mainCount,
    required int besideCount,
    required double depth,
  }) {
    final joinedHeight = KubusIslandMetrics.cell +
        KubusIslandMetrics.uprightIcons(mainCount) +
        depth;
    final plateSpacing =
        KubusIslandMetrics.uprightPlateSpacing(offsetDepth: depth);
    final second = plateSpacing + KubusIslandMetrics.uprightIcons(besideCount);
    bool fitsApart(double air) => height >= joinedHeight + depth + 3 * air;
    final joined = !fitsApart(KubusSpace.s8);
    final pitch = height < joinedHeight
        ? KubusIslandMetrics.compactCell
        : KubusIslandMetrics.cell;
    final bare = KubusIslandMetrics.uprightIcons(mainCount, pitch: pitch);
    // Five places cannot all fit below this height at the minimum target
    // size, so the joined square, plate and offset scroll as one.
    final contentHeight = math.max(height, pitch + bare + depth);
    final margin = fitsApart(KubusSpace.s21) ? KubusSpace.s21 : KubusSpace.s8;
    final squareTop = joined
        ? ((contentHeight - pitch - bare - depth) / 2).floorToDouble()
        : height >= _familySquareTopThreshold
            ? KubusFamilySquare.top
            : margin;
    final from = squareTop + pitch + (joined ? 0 : depth + margin);
    final free = contentHeight - from - (joined ? 0 : margin) - depth;
    final named = bare + name;
    final (showName, showSecond) = switch (free) {
      _ when named + second <= free => (true, true),
      _ when bare + second <= free => (false, true),
      _ when named <= free => (true, false),
      _ => (false, false),
    };
    final length = (showName ? named : bare) + (showSecond ? second : 0);
    final top = math.max(from, ((contentHeight - length) / 2).floorToDouble());
    return (
      pitch: pitch,
      margin: margin,
      squareTop: squareTop,
      top: top,
      from: from,
      contentHeight: contentHeight,
      length: length,
      plateSpacing: plateSpacing,
      visibleGap: KubusIslandMetrics.uprightGap,
      depth: depth,
      joined: joined,
      showName: showName,
      showSecond: showSecond,
    );
  }

  /// Integer safe heights at which an observable rung of the short-window
  /// ladder changes. Widget tests use these instead of copying thresholds.
  @visibleForTesting
  static List<double> debugHeightThresholds({
    required double nameHeight,
    required int mainCount,
    required int besideCount,
    required double depth,
  }) {
    final bare = KubusIslandMetrics.uprightIcons(mainCount);
    final second = KubusIslandMetrics.uprightPlateSpacing(offsetDepth: depth) +
        KubusIslandMetrics.uprightIcons(besideCount);
    final limit = _familySquareTopThreshold +
        KubusFamilySquare.size.height +
        bare +
        nameHeight +
        second +
        4 * (depth + KubusSpace.s21);
    final thresholds = <double>[];
    var previous = _thresholdState(
      _plan(
        height: 0,
        name: nameHeight,
        mainCount: mainCount,
        besideCount: besideCount,
        depth: depth,
      ),
      0,
    );
    for (var height = 1.0; height <= limit; height++) {
      final plan = _plan(
        height: height,
        name: nameHeight,
        mainCount: mainCount,
        besideCount: besideCount,
        depth: depth,
      );
      final current = _thresholdState(plan, height);
      if (current != previous) thresholds.add(height);
      previous = current;
    }
    return thresholds;
  }

  @visibleForTesting
  static ({
    bool showName,
    bool showSecond,
    double pitch,
    double margin,
    double squareTop,
    double top,
    double from,
    double length,
    double plateSpacing,
    double visibleGap,
    double depth,
    bool joined,
  }) debugPlanAt({
    required double height,
    required double nameHeight,
    required int mainCount,
    required int besideCount,
    required double depth,
  }) {
    final plan = _plan(
      height: height,
      name: nameHeight,
      mainCount: mainCount,
      besideCount: besideCount,
      depth: depth,
    );
    return (
      showName: plan.showName,
      showSecond: plan.showSecond,
      pitch: plan.pitch,
      margin: plan.margin,
      squareTop: plan.squareTop,
      top: plan.top,
      from: plan.from,
      length: plan.length,
      plateSpacing: plan.plateSpacing,
      visibleGap: plan.visibleGap,
      depth: plan.depth,
      joined: plan.joined,
    );
  }

  static ({
    bool name,
    bool second,
    double pitch,
    double margin,
    bool joined,
    bool tallSquare
  }) _thresholdState(_UprightLayoutPlan plan, double height) => (
        name: plan.showName,
        second: plan.showSecond,
        pitch: plan.pitch,
        margin: plan.margin,
        joined: plan.joined,
        tallSquare: !plan.joined && height >= _familySquareTopThreshold,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entries = widget.entries;
    final main = [
      for (final entry in entries)
        if (KubusPlace.main.contains(entry.place)) entry,
    ];
    final beside = [
      for (final place in KubusPlace.beside)
        ...entries.where((entry) => entry.place == place),
    ];
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final name = _measureNameIfNeeded(context, main);
    final depth = KubusOffsetBlock.depthOf(context);
    return Padding(
        padding: EdgeInsets.only(
          top: viewPadding.top,
          bottom: math.max(viewPadding.bottom, viewInsets.bottom),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            final plan = _plan(
              height: height,
              name: name,
              mainCount: main.length,
              besideCount: beside.length,
              depth: depth,
            );
            final scrolls = plan.contentHeight > height;
            final rail = Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: plan.squareTop,
                  height: plan.pitch,
                  child: widget.onBack == null
                      ? const KubusFamilySquare()
                      : KubusBackSquare(onPressed: widget.onBack!),
                ),
                Positioned(
                  left: 0,
                  top: plan.top,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KubusIsland(
                        axis: Axis.vertical,
                        semanticLabel: l10n.mobileNavSemanticLabel,
                        entries: main,
                        uprightPitch: plan.pitch,
                        uprightNameHeight: plan.showName ? name : 0,
                        onPressed: widget.onPressed,
                        onOpen: widget.onOpen,
                      ),
                      if (plan.showSecond) ...[
                        SizedBox(height: plan.plateSpacing),
                        KubusIsland(
                          axis: Axis.vertical,
                          semanticLabel: l10n.islandGroupYours,
                          entries: beside,
                          onPressed: widget.onPressed,
                          onOpen: widget.onOpen,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
            // The viewport clips both axes while scrolling. Include the
            // painted right edge without widening the plate or shell slot.
            final width = scrolls ? constraints.maxWidth + depth : null;
            final behavior = ScrollConfiguration.of(context);
            return OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: width,
              maxWidth: width,
              child: ScrollConfiguration(
                behavior: behavior.copyWith(
                  scrollbars: false,
                  overscroll: false,
                  dragDevices: {
                    ...behavior.dragDevices,
                    PointerDeviceKind.mouse
                  },
                ),
                child: SingleChildScrollView(
                  primary: false,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(height: plan.contentHeight, child: rail),
                ),
              ),
            );
          },
        ));
  }
}
