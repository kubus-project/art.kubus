import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../utils/kubus_family_tokens.dart';

class ProgrammePlaceRow extends StatelessWidget {
  const ProgrammePlaceRow({
    super.key,
    required this.name,
    required this.opensVenue,
    this.onOpenVenue,
    this.venueKey,
    this.mapAction,
    this.mapActionWidth = 144,
  });

  final String name;
  final bool opensVenue;
  final VoidCallback? onOpenVenue;
  final Key? venueKey;
  final Widget? mapAction;
  final double mapActionWidth;

  static const double _bandRoom = 8;

  static double recommendedMapActionWidth(BuildContext context, String label) {
    final style = KubusFamilyType.of(context).small.copyWith(
          fontSize: 15,
          height: 21 / 15,
          letterSpacing: 0,
        );
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = math.max(44, painter.width + 28).toDouble();
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final style = type.body.copyWith(
      color: opensVenue ? colors.active : colors.ink,
      decoration: opensVenue ? TextDecoration.underline : null,
      decorationColor: colors.active,
    );
    final place = Text(name, softWrap: true, style: style);
    final placeControl = onOpenVenue == null
        ? ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: place,
            ),
          )
        // Its focus and hover band hugs the name, not the column.
        : Align(
            alignment: AlignmentDirectional.topStart,
            widthFactor: 1,
            heightFactor: 1,
            child: TextButton(
              key: venueKey,
              onPressed: onOpenVenue,
              style: TextButton.styleFrom(
                padding: const EdgeInsetsDirectional.only(end: _bandRoom),
                alignment: AlignmentDirectional.topStart,
                minimumSize: const Size(48, 48),
                foregroundColor: colors.active,
                textStyle: style,
              ),
              child: place,
            ),
          );

    // With no place to name, the action is the row and starts on the text edge.
    if (name.isEmpty && onOpenVenue == null && mapAction != null) {
      return Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: 1,
          child: mapAction);
    }

    return LayoutBuilder(builder: (context, constraints) {
      final action = mapAction;
      // On a wide page the action follows the name; at the far edge it would
      // no longer read as belonging to it.
      final wide = !KubusGrid.of(context).isPhone;
      final horizontalGap = !wide
          ? KubusSpace.s8
          : KubusSpace.s21 - (onOpenVenue == null ? 0 : _bandRoom);
      final stacked = action != null &&
          constraints.maxWidth - mapActionWidth - horizontalGap < 144;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                fit: wide ? FlexFit.loose : FlexFit.tight,
                child: placeControl,
              ),
              if (action != null && !stacked) ...[
                SizedBox(width: horizontalGap),
                action,
              ],
            ],
          ),
          if (action != null && stacked)
            GapAboveIfAny(
              gap: 8,
              child: Align(
                  alignment: AlignmentDirectional.centerEnd, child: action),
            ),
        ],
      );
    });
  }
}

/// Room above [child] only when it draws something: a map action may turn out
/// to have nothing to offer, and a section may be empty.
class GapAboveIfAny extends SingleChildRenderObjectWidget {
  const GapAboveIfAny({super.key, required this.gap, required super.child});

  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGapAboveIfAny(gap);

  @override
  void updateRenderObject(
          BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderGapAboveIfAny).gap = gap;
}

class _RenderGapAboveIfAny extends RenderShiftedBox {
  _RenderGapAboveIfAny(this._gap) : super(null);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    final height = child!.size.height;
    final above = height == 0 ? 0.0 : _gap;
    (child!.parentData! as BoxParentData).offset = Offset(0, above);
    size = constraints.constrain(Size(child!.size.width, height + above));
  }
}
