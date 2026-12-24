import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../utils/family_picture_variant.dart';

/// The drawing a work without a picture shows, the same one as its page.
class ArtworkCoverFallback extends StatelessWidget {
  const ArtworkCoverFallback({super.key, this.recordId, this.small = false});

  final String? recordId;

  /// For pictures in rows: the object alone, without the corner bars and the
  /// loose squares of the full drawing, so it fills its box.
  final bool small;

  /// Where the object stands in the 240 by 300 drawing, the same for all three.
  static const _object = Rect.fromLTWH(42, 62, 156, 182);

  String drawingFor(Brightness brightness) =>
      'assets/programme_covers/artwork-${familyPictureVariant(recordId)}'
      '-gallery-${brightness.name}.svg';

  @override
  Widget build(BuildContext context) {
    final asset = drawingFor(Theme.of(context).brightness);
    final picture = SvgPicture.asset(asset,
        key: ValueKey(asset), excludeFromSemantics: true);
    if (!small) return picture;
    return FittedBox(
      child: SizedBox.fromSize(
        size: _object.size,
        child: Stack(children: [
          Positioned(
              left: -_object.left,
              top: -_object.top,
              width: 240,
              height: 300,
              child: picture),
        ]),
      ),
    );
  }
}
