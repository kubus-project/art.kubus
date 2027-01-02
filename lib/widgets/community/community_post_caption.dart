import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_tap_area.dart';

/// Feed caption that collapses after a few lines, with `more` and `less`.
///
/// Whether a caption is long is decided by measuring the laid-out text at the
/// current width and text scale, not by counting characters. A caption that
/// fits the preview shows neither control. The full text is kept as-is and is
/// only visually clipped, and expanding it does not affect any sibling media.
class CommunityPostCaption extends StatefulWidget {
  const CommunityPostCaption({
    super.key,
    required this.text,
    required this.style,
    this.hasMedia = false,
    this.initiallyExpanded = false,
    this.onTap,
    this.flat = false,
  });

  static const int mediaPreviewLines = 4;
  static const int textPreviewLines = 8;

  final String text;
  final TextStyle style;

  /// Captions over media collapse sooner, so the artwork stays in view.
  final bool hasMedia;

  /// Starts with the complete text, for surfaces that show the whole post.
  final bool initiallyExpanded;

  /// Tapping the caption body (not the more/less control).
  final VoidCallback? onTap;

  /// The phone Feed's `more` and `less`: a square link in the active colour at
  /// the Control size, with a 48 px target. Other surfaces keep the small one.
  final bool flat;

  @override
  State<CommunityPostCaption> createState() => _CommunityPostCaptionState();
}

class _CommunityPostCaptionState extends State<CommunityPostCaption> {
  late bool _expanded = widget.initiallyExpanded;

  int get _previewLines => widget.hasMedia
      ? CommunityPostCaption.mediaPreviewLines
      : CommunityPostCaption.textPreviewLines;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final linkColor = widget.flat
        ? KubusColorRoles.of(context).active
        : Theme.of(context).colorScheme.primary;
    final effectiveStyle =
        DefaultTextStyle.of(context).style.merge(widget.style);
    final direction = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: KubusFamilyBrandText.span(
            widget.text,
            style: effectiveStyle,
          ),
          maxLines: _previewLines,
          textDirection: direction,
          textScaler: textScaler,
          locale: locale,
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();

        final collapsed = overflows && !_expanded;
        final body = KubusFamilyBrandText(
          widget.text,
          style: widget.style,
          maxLines: collapsed ? _previewLines : null,
          overflow: collapsed ? TextOverflow.ellipsis : TextOverflow.visible,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.onTap != null)
              KubusTapArea(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                child: body,
              )
            else
              body,
            if (overflows)
              // Merged, so the expanded state sits on the control itself and
              // not on the post around it.
              MergeSemantics(
                  child: Semantics(
                expanded: _expanded,
                child: TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize:
                        widget.flat ? const Size(48, 48) : const Size(0, 28),
                    alignment:
                        widget.flat ? AlignmentDirectional.centerStart : null,
                    shape: widget.flat ? const RoundedRectangleBorder() : null,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: linkColor,
                  ),
                  child: Text(
                    _expanded
                        ? l10n.communityPostShowLess
                        : l10n.communityPostShowMore,
                    // A text action by itself is underlined (R64).
                    style: effectiveStyle.copyWith(
                      color: linkColor,
                      decoration: TextDecoration.underline,
                      decorationColor: linkColor,
                      fontSize: widget.flat ? 15 : null,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              )),
          ],
        );
      },
    );
  }
}
