import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/common/kubus_square_title.dart';

/// The Shows title and its two corners belong to both the list and the editor.
class ExhibitionWorkspaceHeading extends StatelessWidget {
  const ExhibitionWorkspaceHeading(
      {super.key,
      this.caption,
      this.controls,
      this.progress,
      this.captionTop = 151,
      this.height = 276,
      this.captionWidth,
      this.leadingCaption = false});
  final String? caption;
  final (int, int)? progress;
  final Widget? controls;
  final double captionTop, height;
  final double? captionWidth;
  final bool leadingCaption;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final scheme = Theme.of(context).colorScheme;
        final width = constraints.maxWidth;
        final compact =
            width < 295 || MediaQuery.textScalerOf(context).scale(17) > 22;
        final title = KubusSquareTitle(
            contentGap: 0,
            title: AppLocalizations.of(context)!.exhibitionListTitle,
            stopColor: Theme.of(context).brightness == Brightness.dark
                ? KubusProductPalette.appMemberDark
                : KubusProductPalette.appMemberLight,
            maxWidth: width.clamp(1, 300).toDouble());
        final note = caption == null
            ? null
            : Semantics(
                liveRegion: true,
                child: Text(caption!,
                    textAlign: leadingCaption ? TextAlign.start : TextAlign.end,
                    style: KubusTypography.content(
                        fontSize: 15,
                        height: 1.4,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurfaceVariant)));
        final marks = progress == null
            ? null
            : ExcludeSemantics(
                child: Row(
                    mainAxisAlignment: leadingCaption
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.end,
                    children: [
                    for (int i = 0; i < progress!.$2; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Flexible(
                          child: Container(
                              height: 8,
                              width: 34,
                              color: i < progress!.$1
                                  ? scheme.onSurface
                                  : scheme.outlineVariant)),
                    ]
                  ]));
        if (compact) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (controls != null) controls!,
                Align(alignment: Alignment.centerLeft, child: title),
                if (marks != null) marks,
                if (note != null) note,
                const SizedBox(height: 21),
              ]);
        }
        return SizedBox(
            height: height,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(left: 0, top: 32, child: title),
              if (marks != null)
                Positioned(
                    right: 0,
                    top: captionTop - 16,
                    width: captionWidth ?? width * .49,
                    child: marks),
              if (note != null)
                Positioned(
                    right: 0,
                    top: captionTop,
                    width: captionWidth ?? width * .49,
                    child: note),
              if (controls != null)
                Positioned(left: -12, right: -12, top: 7, child: controls!),
            ]));
      });
}
