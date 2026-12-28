import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';

@immutable
class SquareBarGroup {
  const SquareBarGroup({
    required this.startIndex,
    required this.endIndex,
    required this.value,
  });

  final int startIndex;
  final int endIndex;
  final double value;
}

class SquareBars extends StatefulWidget {
  const SquareBars({
    super.key,
    required this.timeframe,
    required this.values,
    required this.labels,
    required this.columnSemantics,
    this.formatValue,
  });

  final String timeframe;
  final List<double> values;
  final List<String> labels;
  final List<String> columnSemantics;
  final String Function(double value)? formatValue;

  static const int maxSquares = 14;

  static List<SquareBarGroup> group(List<double> values, String timeframe) {
    if (values.isEmpty) return const <SquareBarGroup>[];
    final normalized = timeframe.trim().toLowerCase();
    final groups = <SquareBarGroup>[];
    final fixedSize = switch (normalized) {
      '24h' => 4,
      '7d' => 1,
      '30d' => 6,
      '90d' => 7,
      _ => 0,
    };
    if (fixedSize > 0) {
      for (var start = 0; start < values.length; start += fixedSize) {
        final endExclusive =
            (start + fixedSize).clamp(0, values.length).toInt();
        var total = 0.0;
        for (var valueIndex = start;
            valueIndex < endExclusive;
            valueIndex += 1) {
          total += values[valueIndex];
        }
        groups.add(
          SquareBarGroup(
            startIndex: start,
            endIndex: endExclusive - 1,
            value: total,
          ),
        );
      }
      return List<SquareBarGroup>.unmodifiable(groups);
    }
    final groupCount = normalized == '1y' ? 12 : 5;
    final actualCount = groupCount < values.length ? groupCount : values.length;
    for (var index = 0; index < actualCount; index += 1) {
      final start = (index * values.length) ~/ actualCount;
      final endExclusive = ((index + 1) * values.length) ~/ actualCount;
      var total = 0.0;
      for (var valueIndex = start; valueIndex < endExclusive; valueIndex += 1) {
        total += values[valueIndex];
      }
      groups.add(
        SquareBarGroup(
          startIndex: start,
          endIndex: endExclusive - 1,
          value: total,
        ),
      );
    }
    return List<SquareBarGroup>.unmodifiable(groups);
  }

  @override
  State<SquareBars> createState() => _SquareBarsState();
}

class _SquareBarsState extends State<SquareBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _didStart = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startOnce();
  }

  @override
  void didUpdateWidget(covariant SquareBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startOnce();
  }

  void _startOnce() {
    if (_didStart || widget.values.isEmpty) return;
    _didStart = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final groups = SquareBars.group(widget.values, widget.timeframe);
    if (groups.isEmpty) return const SizedBox.shrink();
    final maxValue =
        groups.map((group) => group.value).reduce((a, b) => a > b ? a : b);
    String valueText(SquareBarGroup group) =>
        widget.formatValue?.call(group.value) ?? group.value.round().toString();
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    var widest = 0.0;
    for (final group in groups) {
      widest = math.max(widest, measure(_labelFor(group), type.small));
      widest = math.max(widest, measure(valueText(group), type.smallStrong));
    }
    final textHeight = scaler.scale(KubusSpace.s21);

    return LayoutBuilder(
      builder: (context, constraints) {
        final columnWidth = constraints.maxWidth / groups.length;
        // Words keep their size: where they do not fit under every column,
        // they stand under every second or third one, always under the newest.
        final every =
            math.max(1, ((widest + KubusSpace.s8) / columnWidth).ceil());
        final across = ((columnWidth * 0.62 + _gap) / (_square + _gap))
            .floor()
            .clamp(1, 4);
        Widget words(String text, TextStyle style) => SizedBox(
              height: textHeight,
              child: OverflowBox(
                maxWidth: columnWidth * every,
                child: Text(text, style: style, maxLines: 1, softWrap: false),
              ),
            );
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (var index = 0; index < groups.length; index += 1)
                Expanded(
                  child: Semantics(
                    container: true,
                    label: index < widget.columnSemantics.length
                        ? widget.columnSemantics[index]
                        : null,
                    child: ExcludeSemantics(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if ((groups.length - 1 - index) % every == 0)
                            words(valueText(groups[index]), type.smallStrong)
                          else
                            SizedBox(height: textHeight),
                          const SizedBox(height: KubusSpace.s8),
                          _SquareStack(
                            key: ValueKey<String>('reach_bar_$index'),
                            count: _squareCount(
                              groups[index].value,
                              maxValue,
                              _controller.value,
                            ),
                            across: across,
                            color: index == groups.length - 1
                                ? colors.ink
                                : colors.secondary,
                            barIndex: index,
                          ),
                          const SizedBox(height: KubusSpace.s8),
                          if ((groups.length - 1 - index) % every == 0)
                            words(_labelFor(groups[index]), type.small)
                          else
                            SizedBox(height: textHeight),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _labelFor(SquareBarGroup group) {
    if (widget.labels.isEmpty) return '';
    final start = group.startIndex.clamp(0, widget.labels.length - 1).toInt();
    return widget.labels[start];
  }

  int _squareCount(double value, double maxValue, double progress) {
    if (value <= 0 || maxValue <= 0) return 0;
    final scaled =
        (value / maxValue * SquareBars.maxSquares * progress).round();
    return scaled.clamp(1, SquareBars.maxSquares).toInt();
  }
}

const double _square = 12;
const double _gap = 3;

class _SquareStack extends StatelessWidget {
  const _SquareStack({
    super.key,
    required this.count,
    required this.across,
    required this.color,
    required this.barIndex,
  });

  final int count;
  final int across;
  final Color color;
  final int barIndex;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height:
          SquareBars.maxSquares * _square + (SquareBars.maxSquares - 1) * _gap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          for (var index = 0; index < count; index += 1) ...<Widget>[
            if (index > 0) const SizedBox(height: _gap),
            Row(
              key: ValueKey<String>('reach_bar_${barIndex}_square_$index'),
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var cell = 0; cell < across; cell += 1) ...<Widget>[
                  if (cell > 0) const SizedBox(width: _gap),
                  ColoredBox(
                    color: color,
                    child: const SizedBox.square(dimension: _square),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
