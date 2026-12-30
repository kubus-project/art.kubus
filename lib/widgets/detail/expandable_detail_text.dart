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

  /// What fits on [ExpandableDetailText.collapsedMaxLines] lines, ending with
  /// a whole word; null where the whole text fits.
  String? _shortened(BuildContext context, TextStyle style, double width) {
    (bool, int) fit(String text) {
      final painter = TextPainter(
        // The same letters as drawn below: bold italic ones are wider.
        text: KubusFamilyBrandText.span(text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: widget.collapsedMaxLines,
      )..layout(maxWidth: width);
      final end = painter
          .getPositionForOffset(Offset(width, painter.height - 1))
          .offset;
      final fits = !painter.didExceedMaxLines;
      painter.dispose();
      return (fits, end);
    }

    final text = widget.text;
    final (fits, end) = fit(text);
    if (fits) return null;
    var words = text.substring(0, end.clamp(0, text.length));
    // The end of a line is a whole word, unless one word fills the line.
    if (end < text.length &&
        text[end].trim().isNotEmpty &&
        words.trimRight() == words) {
      words = words.substring(0, words.lastIndexOf(RegExp(r'\s')) + 1);
    }
    for (var attempt = 0; attempt < 12; attempt++) {
      words = words.replaceFirst(RegExp(r'[\s,;:–-]+$'), '');
      if (words.isEmpty) break;
      final short = '$words\u2026';
      if (fit(short).$1) return short;
      words = words.substring(0, words.lastIndexOf(RegExp(r'\s')) + 1);
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = widget.style ?? DetailTypography.body(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final short = _shortened(context, style, constraints.maxWidth);

        if (short == null) {
          return KubusFamilyBrandText(widget.text,
              style: style, textAlign: widget.textAlign);
        }

        Widget body = KubusFamilyBrandText(
          _expanded ? widget.text : short,
          // The whole text is read out in both states, as before.
          semanticsLabel: widget.text,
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
