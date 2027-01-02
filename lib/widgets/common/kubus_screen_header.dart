import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_family_brand.dart';
import 'kubus_offset_block.dart';

class KubusHeaderTitleBlock extends StatelessWidget {
  const KubusHeaderTitleBlock({
    super.key,
    required this.title,
    required this.minHeight,
    this.subtitle,
    this.titleColor,
    this.titleStyle,
    this.maxTitleLines = 2,
  });

  final String title;
  final String? subtitle;

  final Color? titleColor;
  final TextStyle? titleStyle;
  final int maxTitleLines;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resolvedSubtitle = subtitle?.trim();

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: SizedBox(
        width: double.infinity,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth =
                constraints.maxWidth.isFinite && constraints.maxWidth > 0
                    ? constraints.maxWidth
                    : (MediaQuery.maybeOf(context)?.size.width ?? 360);
            final baseTitleStyle =
                (titleStyle ?? KubusTextStyles.screenTitle).copyWith(
              color: titleColor ?? scheme.onSurface,
            );
            final resolvedTitleStyle = KubusTextStyles.responsiveTitleStyle(
              baseTitleStyle,
              availableWidth: availableWidth,
            );
            final effectiveTitleLines = KubusTextStyles.responsiveTitleLines(
              availableWidth,
              // Preserve the caller's requested line cap; responsive logic may
              // still relax ultra-narrow layouts for readability.
              maxLines: maxTitleLines,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                KubusFamilyBrandText(
                  title,
                  style: resolvedTitleStyle,
                  maxLines: effectiveTitleLines,
                  overflow: TextOverflow.ellipsis,
                ),
                if (resolvedSubtitle != null &&
                    resolvedSubtitle.isNotEmpty) ...[
                  const SizedBox(height: KubusHeaderMetrics.sectionSubtitleGap),
                  KubusFamilyBrandText(
                    resolvedSubtitle,
                    style: KubusTextStyles.sectionSubtitle.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.72),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The title of a section, with its optional line under it.
class KubusHeaderText extends StatelessWidget {
  const KubusHeaderText({
    super.key,
    required this.title,
    this.subtitle,
    this.titleColor,
  });

  final String title;
  final String? subtitle;

  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    return KubusHeaderTitleBlock(
      title: title,
      subtitle: subtitle,
      titleColor: titleColor,
      titleStyle: KubusTextStyles.sectionTitle,
      maxTitleLines: 1,
      minHeight: KubusHeaderMetrics.compactHeaderMinHeight,
    );
  }
}

class KubusScreenHeaderBar extends StatelessWidget {
  const KubusScreenHeaderBar({
    super.key,
    required this.title,
    required this.minHeight,
    this.leading,
    this.actions,
    this.padding,
    this.titleColor,
  });

  final String title;

  final Widget? leading;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? padding;
  final double minHeight;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ??
          const EdgeInsets.symmetric(
            horizontal: KubusHeaderMetrics.appBarHorizontalPadding,
            vertical: KubusHeaderMetrics.appBarVerticalPadding,
          ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(
                width: KubusOffsetBlock.desktopDepth + KubusSpace.s13),
          ],
          Expanded(
            child: KubusHeaderTitleBlock(
              title: title,
              minHeight: minHeight,
              titleColor: titleColor,
            ),
          ),
          if (actions != null && actions!.isNotEmpty) ...[
            const SizedBox(width: KubusSpacing.sm),
            ...actions!,
          ],
        ],
      ),
    );
  }
}
