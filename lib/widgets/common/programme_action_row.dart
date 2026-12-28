import 'package:flutter/material.dart';

import 'kubus_icon.dart';

/// Shared 48 px targets for the event and exhibition action glyphs.
class ProgrammeActionRow extends StatelessWidget {
  const ProgrammeActionRow({
    super.key,
    required this.label,
    required this.children,
    this.leadingGlyph,
  });

  final String label;
  final List<Widget> children;

  /// The glyph of the first action: the row moves out by the empty room a 24 px
  /// drawing of it has in front of its squares, so its ink is on the text edge.
  final KubusGlyph? leadingGlyph;

  double get _inkMargin {
    final glyph = leadingGlyph;
    return glyph == null
        ? 0
        : (24 - (glyph.ink.right + 1 - glyph.ink.left) * 24 / glyph.cells) / 2;
  }

  @override
  Widget build(BuildContext context) {
    // Every glyph stands at the start of its target, so the distances are even
    // and the row can be set on the text edge by its ink.
    const atStart = ButtonStyle(
      alignment: AlignmentDirectional.centerStart,
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
    );
    final outer = IconButtonTheme.of(context).style;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: IconButtonTheme(
        data: IconButtonThemeData(
            style: outer?.copyWith(
                    alignment: atStart.alignment, padding: atStart.padding) ??
                atStart),
        child: Transform.translate(
          offset: Offset(
              Directionality.of(context) == TextDirection.rtl
                  ? _inkMargin
                  : -_inkMargin,
              0),
          child: Wrap(
            key: const ValueKey<String>('programme-action-row'),
            children: [
              for (final child in children)
                SizedBox.square(dimension: 48, child: child),
            ],
          ),
        ),
      ),
    );
  }
}
