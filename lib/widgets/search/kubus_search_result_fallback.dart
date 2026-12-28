import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../common/artwork_cover_fallback.dart';
import '../common/kubus_icon.dart';
import '../common/programme_cover_fallback.dart';
import 'kubus_search_result.dart';
import '../common/kubus_stock_icon.dart';

/// The drawing or kind glyph used when a search record has no working image.
class KubusSearchResultFallback extends StatelessWidget {
  const KubusSearchResultFallback({
    super.key,
    required this.result,
  });

  final KubusSearchResult result;

  @override
  Widget build(BuildContext context) {
    switch (result.kind) {
      case KubusSearchResultKind.artwork:
        return ArtworkCoverFallback(recordId: result.id, small: true);
      case KubusSearchResultKind.event:
      case KubusSearchResultKind.exhibition:
        // The full drawing, scaled: the small cut is a bare black shape.
        return FittedBox(
          child: SizedBox.square(
            dimension: 96,
            child: ProgrammeCoverFallback(
              kind: result.kind == KubusSearchResultKind.event
                  ? ProgrammeCoverKind.event
                  : ProgrammeCoverKind.exhibition,
              recordId: result.id,
            ),
          ),
        );
      case KubusSearchResultKind.collection:
      case KubusSearchResultKind.profile:
      case KubusSearchResultKind.institution:
      case KubusSearchResultKind.marker:
      case KubusSearchResultKind.screen:
        return Center(
          child: KubusStockIcon(
            result.icon,
            color: KubusColorRoles.of(context).foregroundMuted,
            size: 20,
          ),
        );
      case KubusSearchResultKind.post:
        return Center(
          child: KubusIcon(
            result.hasPostVideo ? KubusGlyph.video : KubusGlyph.community,
            color: KubusColorRoles.of(context).foregroundMuted,
            size: 20,
          ),
        );
    }
  }
}
