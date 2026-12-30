import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';

/// A large light numeral whose ink starts where its box starts.
///
/// Every letter keeps a little room at its left. At the size of a caption
/// nobody sees it; at 144 px it is 11 px, and the figure stands beside the
/// line its label and its rule begin on.
class KubusInkNumeral extends StatelessWidget {
  const KubusInkNumeral(
    this.text, {
    super.key,
    required this.style,
  });

  final String text;
  final TextStyle style;

  /// The room at the left of a character as a share of the type size, measured
  /// in Sofia Sans at weight 200. Half of the letter spacing stands before the
  /// first character. The small label beside the figure keeps its own room
  /// (about 1.5 px), so that much is left standing here too.
  static double lead(String text, double fontSize, {double spacing = 0}) {
    if (text.isEmpty) return 0;
    final share = const <String, double>{
          '1': .051,
          '3': .070,
          '4': .017,
          '5': .061,
          '7': .058,
          '8': .062,
        }[text.characters.first] ??
        .077;
    return share * fontSize + spacing / 2 - 1.5;
  }

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: Offset(
          -lead(
            text,
            MediaQuery.textScalerOf(context).scale(
              style.fontSize ?? KubusFamilyType.of(context).body.fontSize!,
            ),
            spacing: style.letterSpacing ?? 0,
          ),
          0,
        ),
        child: Text(text, maxLines: 1, softWrap: false, style: style),
      );
}
