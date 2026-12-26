import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'detail_shell_tokens.dart';
import '../common/kubus_family_brand.dart';

/// Editorial body text for detail screens that clamps long descriptions and
/// lets the reader expand them in place.
///
/// Collapsed text fades out over its last line (an alpha fade on the glyphs
/// themselves, so it works on any LiquidGlass background) and a localized
/// "Show more" / "Show less" toggle switches between states. Text that fits
/// within [collapsedMaxLines] renders as plain text without a toggle.
class ExpandableDetailText extends StatefulWidget {
  const ExpandableDetailText({
    super.key,
    required this.text,
    this.collapsedMaxLines = 8,
    this.style,
    this.fade = true,
    this.textAlign = TextAlign.start,
    this.alignment = CrossAxisAlignment.start,
  });

  final bool fade;
  final String text;
  final int collapsedMaxLines;
  final TextStyle? style;

  /// Alignment of the text itself. Callers that center body copy (e.g. a
  /// profile bio) should pass [TextAlign.center] alongside
  /// [CrossAxisAlignment.center] in [alignment].
  final TextAlign textAlign;

  /// Alignment of the block as a whole — the text and the toggle button.
  final CrossAxisAlignment alignment;

  @override
  State<ExpandableDetailText> createState() => _ExpandableDetailTextState();
}

class _ExpandableDetailTextState extends State<ExpandableDetailText> {
  bool _expanded = false;

  void _toggle() {
    setState(() => _expanded = !_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final style = widget.style ?? DetailTypography.body(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          // The same letters as drawn below: bold italic ones are wider.
          text: KubusFamilyBrandText.span(widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: widget.collapsedMaxLines,
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();

        if (!overflows) {
          return KubusFamilyBrandText(widget.text,
              style: style, textAlign: widget.textAlign);
        }

        Widget body = KubusFamilyBrandText(
          widget.text,
          style: style,
          textAlign: widget.textAlign,
          maxLines: _expanded ? null : widget.collapsedMaxLines,
          overflow: _expanded ? null : TextOverflow.clip,
        );

        if (!_expanded && widget.fade) {
          // Alpha-fade the final line of the clamped text so the cut feels
          // soft without painting an opaque layer over the glass surface.
          body = ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.white, Colors.white, Colors.transparent],
              stops: [
                0.0,
                ((bounds.height - 28) / bounds.height).clamp(0.0, 1.0),
                1.0
              ],
            ).createShader(bounds),
            blendMode: BlendMode.dstIn,
            child: body,
          );
        }

        return Column(
          crossAxisAlignment: widget.alignment,
          children: [
            if (MediaQuery.disableAnimationsOf(context))
              body
            else
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                child: body,
              ),
            const SizedBox(height: DetailSpacing.sm),
            Align(
              alignment: switch (widget.alignment) {
                CrossAxisAlignment.center => Alignment.center,
                CrossAxisAlignment.end => Alignment.centerRight,
                _ => Alignment.centerLeft,
              },
              child: TextButton.icon(
                onPressed: _toggle,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DetailSpacing.sm,
                    vertical: DetailSpacing.sm,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: scheme.primary,
                ),
                icon: Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                ),
                label: Text(
                  _expanded ? l10n.detailShowLess : l10n.detailShowMore,
                  style: DetailTypography.button(context).copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
