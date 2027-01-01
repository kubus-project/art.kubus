import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_text_size.dart';
import 'place_square.dart' show placeLinkStyle;

/// A record's place and the way to the map: beside it where both stand on one
/// line, else under it, so that the last word of a long place never stands
/// alone on a second line.
class PlaceWithMapLink extends StatelessWidget {
  const PlaceWithMapLink({
    super.key,
    required this.words,
    required this.place,
    required this.link,
    this.small = false,
  });

  /// The place as it is written in [place].
  final String words;

  /// The place is set in the small type; the gap is then a step smaller too.
  final bool small;
  final Widget place;
  final Widget Function(bool beside) link;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final type = KubusFamilyType.of(context);
          final gap = small ? KubusSpace.s13 : KubusSpace.s21;
          final needed = math.max(
                // A place that opens its page keeps its room for a finger.
                48,
                kubusTextSize(
                  context,
                  words,
                  small ? type.small : type.body,
                ).width,
              ) +
              gap +
              kubusTextSize(
                context,
                AppLocalizations.of(context)!.commonOpenOnMap,
                placeLinkStyle(context),
              ).width;
          final beside = needed <= box.maxWidth;
          // One layout for both, so that a link keeps the keyboard's focus
          // when the window changes.
          return Flex(
            direction: beside ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment:
                beside ? CrossAxisAlignment.baseline : CrossAxisAlignment.start,
            textBaseline: TextBaseline.alphabetic,
            mainAxisSize: beside ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Flexible(flex: beside ? 1 : 0, child: place),
              SizedBox(width: beside ? gap : 0),
              link(beside),
            ],
          );
        },
      );
}
