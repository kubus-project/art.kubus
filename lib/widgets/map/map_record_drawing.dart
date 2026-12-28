import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/art_marker.dart';
import '../../utils/family_picture_variant.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/programme_cover_fallback.dart';
import '../identity/default_portrait.dart';

/// What stands in a map surface where a record has no picture: the family's
/// default drawing of its kind (R59/5): a work, an event or an exhibition its
/// drawing, a place of any kind its default portrait.
/// Never saved as the record's media.
class MapRecordDrawing extends StatelessWidget {
  const MapRecordDrawing({
    super.key,
    required this.type,
    required this.recordId,
    this.exhibition = false,
  });

  final ArtMarkerType type;
  final String recordId;
  final bool exhibition;

  @override
  Widget build(BuildContext context) {
    if (exhibition || type == ArtMarkerType.event) {
      return ProgrammeCoverFallback(
        kind: exhibition
            ? ProgrammeCoverKind.exhibition
            : ProgrammeCoverKind.event,
        recordId: recordId,
      );
    }
    final ground = KubusFamilyColors.of(context).ground;
    // A place is its default portrait, never a cover drawing (owner, 15
    // December): the same slot as a work's picture, on the card's own ground.
    if (type == ArtMarkerType.institution || type == ArtMarkerType.residency) {
      return ColoredBox(
        color: ground,
        child: FittedBox(
          child: DefaultPortrait(
              subjectId: recordId, isInstitution: true, size: 44),
        ),
      );
    }
    final asset = 'assets/programme_covers/artwork-'
        '${familyPictureVariant(recordId)}-gallery-'
        '${Theme.of(context).brightness.name}.svg';
    return ColoredBox(
      // The drawing has its own ground; any other colour would frame it
      // with two bars.
      color: ground,
      child: SvgPicture.asset(
        asset,
        key: ValueKey<String>(asset),
        excludeFromSemantics: true,
      ),
    );
  }
}
