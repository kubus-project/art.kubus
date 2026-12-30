import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../widgets/common/kubus_square_title.dart';

/// The title of the exhibitions list with its two corners.
class ExhibitionWorkspaceHeading extends StatelessWidget {
  const ExhibitionWorkspaceHeading({super.key, this.caption, this.controls});
  final String? caption;
  final Widget? controls;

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
                    textAlign: TextAlign.end,
                    style: KubusTypography.content(
                        fontSize: 15,
                        height: 1.4,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurfaceVariant)));
        if (compact) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (controls != null) controls!,
                Align(alignment: Alignment.centerLeft, child: title),
                if (note != null) note,
                const SizedBox(height: 21),
              ]);
        }
        return SizedBox(
            height: 276,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(left: 0, top: 32, child: title),
              if (note != null)
                Positioned(right: 0, top: 151, width: width * .49, child: note),
              if (controls != null)
                Positioned(left: -12, right: -12, top: 7, child: controls!),
            ]));
      });
}
