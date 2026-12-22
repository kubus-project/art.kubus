import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';

/// A tappable area of the family's flat surfaces (the phone Feed): square ink
/// and the Feed's focus colour (contract 12), spoken as one button that also
/// holds the tap and the keyboard focus. A `Semantics` beside an `InkWell`
/// splits them instead: the name lands on one node and the action on another.
class KubusFlatTap extends StatelessWidget {
  const KubusFlatTap({
    super.key,
    required this.onTap,
    required this.child,
    this.semanticLabel,
    this.semanticValue,
    this.selected,
    this.toggled,
    this.inkKey,
    this.focusColor,
    this.splashColor,
    this.highlightColor,
  }) : holdsControls = false;

  /// An area that opens something and holds controls of its own (a quoted post
  /// with its author, "more" and pictures): those stay separate nodes, and the
  /// plain text inside names this one.
  const KubusFlatTap.around({
    super.key,
    required this.onTap,
    required this.child,
  })  : holdsControls = true,
        semanticLabel = null,
        semanticValue = null,
        selected = null,
        toggled = null,
        inkKey = null,
        focusColor = null,
        splashColor = null,
        highlightColor = null;

  final VoidCallback onTap;
  final Widget child;

  /// The spoken name. Unset, the text inside is the name.
  final String? semanticLabel;
  final String? semanticValue;
  final bool? selected;
  final bool? toggled;
  final Key? inkKey;

  /// Unset, the focus role at the Feed's strength; a filled control passes its
  /// own so the state shows on the fill.
  final Color? focusColor;
  final Color? splashColor;
  final Color? highlightColor;
  final bool holdsControls;

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      // MergeSemantics is a node of its own already.
      container: holdsControls,
      button: true,
      selected: selected,
      toggled: toggled,
      label: semanticLabel,
      value: semanticValue,
      child: InkWell(
        key: inkKey,
        onTap: onTap,
        focusColor: focusColor ??
            KubusColorRoles.of(context).focus.withValues(alpha: 0.16),
        splashColor: splashColor,
        highlightColor: highlightColor,
        child: semanticLabel == null ? child : ExcludeSemantics(child: child),
      ),
    );
    return holdsControls ? button : MergeSemantics(child: button);
  }
}
