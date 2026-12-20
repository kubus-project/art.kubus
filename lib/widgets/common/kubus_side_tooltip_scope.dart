import 'package:flutter/widgets.dart';

/// Events a pressable can report to the rail that owns its side tooltip.
abstract interface class KubusSideTooltipHost {
  void pointerEntered({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String text,
    required Duration waitDuration,
  });

  void pointerMoved({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String text,
    required Duration waitDuration,
  });

  void pointerLeft({
    required Object identity,
    required Duration exitDuration,
  });

  void focusShown({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String text,
  });

  void focusGone(Object identity);

  void pressed(Object identity);

  void held(Object identity);

  void updateCell({
    required Object identity,
    required GlobalKey targetKey,
    required RenderBox? viewport,
    required String? text,
    required bool enabled,
  });

  void cellDisposed(Object identity);
}

/// Makes one rail-owned side-tooltip host available to its pressables.
class KubusSideTooltipScope extends InheritedWidget {
  const KubusSideTooltipScope({
    super.key,
    required this.host,
    required super.child,
  });

  final KubusSideTooltipHost host;

  static KubusSideTooltipHost? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KubusSideTooltipScope>()?.host;

  @override
  bool updateShouldNotify(KubusSideTooltipScope oldWidget) =>
      !identical(host, oldWidget.host);
}
