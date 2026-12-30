import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'detail_shell_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_flat_link.dart';

/// Editorial body text for detail screens that clamps long descriptions and
/// lets the reader expand them in place.
///
/// A localized "Show more" / "Show less" toggle switches between states.
/// Text that fits within [collapsedMaxLines] renders as plain text without a
/// toggle.
class ExpandableDetailText extends StatefulWidget {
  const ExpandableDetailText({
    super.key,
    required this.text,
    this.collapsedMaxLines = 8,
    this.style,
    this.textAlign = TextAlign.start,
    this.alignment = CrossAxisAlignment.start,
  });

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
          overflow: _expanded ? null : TextOverflow.ellipsis,
        );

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
            Align(
              alignment: switch (widget.alignment) {
                CrossAxisAlignment.center => Alignment.center,
                CrossAxisAlignment.end => Alignment.centerRight,
                _ => Alignment.centerLeft,
              },
              // Merged, so the control itself says whether the text is open.
              child: MergeSemantics(
                child: Semantics(
                  expanded: _expanded,
                  child: KubusFlatLink(
                    onPressed: _toggle,
                    label:
                        _expanded ? l10n.detailShowLess : l10n.detailShowMore,
                    padding: EdgeInsets.zero,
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
