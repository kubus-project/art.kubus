import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_focus_ring.dart';
import '../analytics_time.dart';
import '../../../utils/kubus_date_format.dart';

/// The start of every column of [window], oldest first, in local time.
List<DateTime> analyticsColumnDates(AnalyticsTimeWindow window) {
  final last = AnalyticsTimeWindow.bucketStartUtc(
    window.currentTo.subtract(const Duration(microseconds: 1)),
    window.bucket,
  );
  final first = last.subtract(window.step * (window.expectedPoints - 1));
  return <DateTime>[
    for (var i = 0; i < window.expectedPoints; i++)
      first.add(window.step * i).toLocal(),
  ];
}

/// A column's date in words: the hour of a day, else the day and the month.
String analyticsColumnName(DateTime date, String bucket, String locale) {
  if (bucket == 'hour') return DateFormat('HH:00', locale).format(date);
  return KubusDateFormat.dMMM(locale).format(date);
}

/// Flat upright columns: this period in front, the one before it a step to the
/// right. Touch, drag, hover or the arrow keys choose a column.
class AnalyticsPeriodBars extends StatefulWidget {
  const AnalyticsPeriodBars({
    super.key,
    required this.values,
    required this.previousValues,
    required this.axisLabels,
    required this.readout,
    required this.summary,
    required this.height,
  });

  final List<double> values;
  final List<double> previousValues;

  /// The first, middle and last date.
  final List<String> axisLabels;

  /// The line that names one column.
  final String Function(int index) readout;

  /// The whole chart for a screen reader.
  final String summary;
  final double height;

  @override
  State<AnalyticsPeriodBars> createState() => _AnalyticsPeriodBarsState();
}

class _AnalyticsPeriodBarsState extends State<AnalyticsPeriodBars> {
  int? _chosen;

  int get _count => widget.values.length;

  @override
  void didUpdateWidget(covariant AnalyticsPeriodBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.values.length != _count) _chosen = null;
  }

  void _choose(int? index) {
    final next = index?.clamp(0, math.max(0, _count - 1)).toInt();
    if (next != _chosen) setState(() => _chosen = next);
  }

  void _chooseAt(double x, double width) {
    if (_count == 0 || width <= 0) return;
    _choose((x / (width / _count)).floor());
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _count == 0) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final int next;
    if (key == LogicalKeyboardKey.arrowLeft) {
      next = (_chosen ?? _count) - 1;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      next = (_chosen ?? -1) + 1;
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = _count - 1;
    } else {
      return KeyEventResult.ignored;
    }
    _choose(next);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final line = scaler.scale(type.small.fontSize!) * type.small.height!;
    final chosen = _chosen;
    final readout = chosen == null ? null : widget.readout(chosen);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Its room is always kept, so nothing moves when it speaks.
        SizedBox(
          height: line,
          child: readout == null
              ? null
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    readout,
                    key: const ValueKey<String>('analytics-chart-readout'),
                    style: type.smallStrong,
                    maxLines: 1,
                  ),
                ),
        ),
        const SizedBox(height: KubusSpace.s8),
        Semantics(
          container: true,
          label: widget.summary,
          value: readout ?? '',
          child: KubusFocusRing(
            borderRadius: BorderRadius.zero,
            child: Focus(
              onKeyEvent: _onKey,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return MouseRegion(
                    onHover: (event) =>
                        _chooseAt(event.localPosition.dx, width),
                    onExit: (_) => _choose(null),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTapDown: (details) =>
                          _chooseAt(details.localPosition.dx, width),
                      onHorizontalDragStart: (details) =>
                          _chooseAt(details.localPosition.dx, width),
                      onHorizontalDragUpdate: (details) =>
                          _chooseAt(details.localPosition.dx, width),
                      child: CustomPaint(
                        key: const ValueKey<String>('analytics-chart'),
                        size: Size(width, widget.height),
                        painter: _BarsPainter(
                          values: widget.values,
                          previousValues: widget.previousValues,
                          chosen: chosen,
                          current: colors.active,
                          previous: colors.offset,
                          ink: colors.ink,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s8),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              for (final label in widget.axisLabels)
                Flexible(
                  // Large letters shrink rather than lose their end.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: type.small,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.values,
    required this.previousValues,
    required this.chosen,
    required this.current,
    required this.previous,
    required this.ink,
  });

  final List<double> values;
  final List<double> previousValues;
  final int? chosen;
  final Color current;
  final Color previous;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final floor = size.height - 1;
    canvas.drawRect(
        Rect.fromLTWH(0, floor, size.width, 1), Paint()..color = ink);
    final count = values.length;
    if (count == 0) return;
    final top = <double>[...values, ...previousValues].fold(0.0, math.max);
    if (top <= 0) return;
    final slot = size.width / count;
    final wide = slot * 0.7;
    void column(int index, double value, double step, Color color) {
      if (value <= 0) return;
      final height = math.max(2.0, value / top * floor);
      canvas.drawRect(
        Rect.fromLTWH(index * slot + step, floor - height, wide, height),
        Paint()..color = color,
      );
    }

    for (var i = 0; i < count; i++) {
      if (i < previousValues.length) {
        column(i, previousValues[i], wide / 3, previous);
      }
      column(i, values[i], 0, i == chosen ? ink : current);
    }
    // A chosen column is marked on the line too, also where it holds nothing.
    if (chosen case final index?) {
      canvas.drawRect(
        Rect.fromLTWH(index * slot, floor - 2, wide, 3),
        Paint()..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.values != values ||
      old.previousValues != previousValues ||
      old.chosen != chosen ||
      old.current != current ||
      old.previous != previous ||
      old.ink != ink;
}
