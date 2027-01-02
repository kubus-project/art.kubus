
import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_family_brand.dart';

class ProgrammeRecordName extends StatelessWidget {
  const ProgrammeRecordName(
    this.title, {
    required this.desktop,
    this.textKey,
    this.semanticsKey,
    this.size,
    super.key,
  });

  final String title;

  /// A record page names itself at its own size (R77.4: 44 beside the picture,
  /// 34 on the phone), one step smaller when it takes more than two lines.
  final double? size;
  final bool desktop;
  final Key? textKey;
  final Key? semanticsKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          var base = KubusFamilyType.of(context).objectTitle;
          if (size case final double own) {
            base = base.copyWith(
                fontSize: own, height: desktop ? 48 / 44 : 38 / 34);
          }
          final measure = TextPainter(
            text: KubusFamilyBrandText.span(title, style: base),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 2,
          )..layout(maxWidth: constraints.maxWidth);
          var selected = measure.didExceedMaxLines
              ? base.copyWith(
                  fontSize:
                      size == null ? (desktop ? 44 : 34) : (desktop ? 34 : 29),
                  height: size == null
                      ? (desktop ? 48 / 44 : 38 / 34)
                      : (desktop ? 38 / 34 : 1.14),
                  letterSpacing: desktop ? base.letterSpacing : 0,
                )
              : base;
          measure.dispose();

          final smallerSizes = desktop ? <double>[34] : <double>[34, 29, 24];
          for (final word in title.trim().split(RegExp(r'\s+'))) {
            if (word.isEmpty) continue;
            bool fits(TextStyle style) {
              final wordMeasure = TextPainter(
                text: KubusFamilyBrandText.span(word, style: style),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout(maxWidth: constraints.maxWidth);
              final result = !wordMeasure.didExceedMaxLines;
              wordMeasure.dispose();
              return result;
            }

            if (fits(selected)) continue;
            for (final size in smallerSizes) {
              selected = base.copyWith(
                fontSize: size,
                height: size == 34 ? 38 / 34 : 1.1,
                letterSpacing: 0,
              );
              if (fits(selected)) break;
            }
          }

          return Semantics(
            key: semanticsKey,
            header: true,
            headingLevel: 1,
            label: title,
            child: ExcludeSemantics(
              child: KubusFamilyBrandText(
                title,
                key: textKey,
                softWrap: true,
                style: selected,
              ),
            ),
          );
        },
      );
}
