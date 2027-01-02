import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../inline_loading.dart';
import 'kubus_icon.dart';

/// The family's square action: solid ink, or an outline in 2 px ink. No
/// radius, at least 48 px high, its label wrapping when the room is narrow.
class KubusSquareButton extends StatelessWidget {
  const KubusSquareButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.outlined = false,
    this.isLoading = false,
    this.icon,
    this.minHeight = 48,
    this.focusNode,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool outlined;

  /// Keeps the button's width and blocks a second press.
  final bool isLoading;

  /// A small mark before the label.
  final KubusGlyph? icon;

  /// The minimum visible face height. Family actions default to 48.
  final double minHeight;

  /// Lets a shared presenter place keyboard focus on this action when it opens.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    // Nothing to press: quiet, and still read. A running action keeps its full
    // strength.
    final off = onPressed == null && !isLoading;
    final ink = off ? colors.secondary : colors.ink;
    // R63.1: the disabled label is secondary. On the dark offset that is only
    // 4.45:1, so there the filled one is ink.
    final offLabel = Theme.of(context).brightness == Brightness.dark
        ? colors.ink
        : colors.secondary;
    final foreground = outlined
        ? ink
        : off
            ? offLabel
            : colors.ground;
    final style = ButtonStyle(
      shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
      minimumSize: WidgetStatePropertyAll(Size(48, minHeight)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      ),
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(
        outlined
            ? Colors.transparent
            : off
                ? colors.offset
                : ink,
      ),
      foregroundColor: WidgetStatePropertyAll(foreground),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: colors.active, width: 3)
            : outlined
                ? BorderSide(color: ink, width: 2)
                : BorderSide.none,
      ),
    );
    final child = Stack(
      alignment: Alignment.center,
      children: [
        Visibility(
          visible: !isLoading,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          maintainSemantics: true,
          child: _labelled(foreground),
        ),
        if (isLoading)
          SizedBox(
            width: 20,
            height: 20,
            child: InlineLoading(tileSize: 4, color: foreground),
          ),
      ],
    );
    final action = isLoading ? null : onPressed;
    final button = outlined
        ? OutlinedButton(
            onPressed: action,
            focusNode: focusNode,
            style: style,
            child: ExcludeSemantics(child: child),
          )
        : FilledButton(
            onPressed: action,
            focusNode: focusNode,
            style: style,
            child: ExcludeSemantics(child: child),
          );
    return MergeSemantics(
      child: Semantics(
        label: label,
        value: isLoading ? AppLocalizations.of(context)!.commonLoading : null,
        child: button,
      ),
    );
  }

  Widget _labelled(Color foreground) {
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: KubusTypography.content(
        fontSize: 17,
        height: 21 / 17,
        fontWeight: FontWeight.w800,
        color: foreground,
      ),
    );
    final glyph = icon;
    if (glyph == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KubusIcon(glyph, size: 20, color: foreground),
        const SizedBox(width: KubusSpace.s8),
        Flexible(child: text),
      ],
    );
  }
}
