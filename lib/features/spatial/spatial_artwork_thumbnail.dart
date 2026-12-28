import 'dart:io';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../services/spatial_library_store.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/artwork_cover_fallback.dart';
import '../../widgets/disk_cached_artwork_image.dart';
import 'spatial_status_presentation.dart';

/// The picture of a spatial capture or its artwork; it fills the box it gets.
///
/// Prefers the capture's own thumbnail — that is what the user actually
/// recorded — and falls back to the artwork cover, then to the family's drawing
/// of a work. It never renders an id or a broken image box.
///
/// Where [record] carries a real share of its work (an upload), paper squares
/// cover the picture and leave from the lower left as the share grows. No known
/// share, no squares.
class SpatialArtworkThumbnail extends StatelessWidget {
  const SpatialArtworkThumbnail({
    super.key,
    this.record,
    this.capturePath,
    this.artwork,
    this.semanticLabel,
  });

  final SpatialLibraryRecord? record;

  /// Local path of the capture thumbnail, if one was produced.
  final String? capturePath;

  /// The linked artwork, when it still resolves.
  final Artwork? artwork;

  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final share = record == null
        ? null
        : SpatialStatusPresentation.forRecord(
                AppLocalizations.of(context)!, record!)
            .progress;
    final picture = LayoutBuilder(
      builder: (context, box) => _content(context, box.biggest),
    );
    if (share == null) return ClipRect(child: picture);
    return ClipRect(
      child: CustomPaint(
        foregroundPainter: SpatialPaperSquares(
          share: share,
          paper: KubusFamilyColors.of(context).ground,
        ),
        child: picture,
      ),
    );
  }

  Widget _content(BuildContext context, Size box) {
    final fallback = ColoredBox(
      color: KubusFamilyColors.of(context).ground,
      child: Center(
        child: ArtworkCoverFallback(
          recordId: artwork?.id ?? record?.artworkId,
          small: box.shortestSide <= 144,
        ),
      ),
    );
    final path = capturePath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: box.width,
          height: box.height,
          fit: BoxFit.cover,
          cacheWidth: (box.width * MediaQuery.devicePixelRatioOf(context))
              .round()
              .clamp(1, 4096),
          semanticLabel: semanticLabel,
          errorBuilder: (context, _, __) => fallback,
        );
      }
    }
    final cover = ArtworkMediaResolver.resolveCover(artwork: artwork);
    if (cover != null && cover.isNotEmpty) {
      return SizedBox.fromSize(
        size: box,
        child: DiskCachedArtworkImage(
          url: cover,
          fit: BoxFit.cover,
          showProgress: false,
          semanticLabel: semanticLabel,
        ),
      );
    }
    return fallback;
  }
}

/// 13 px squares of paper over the part of the work not done yet.
class SpatialPaperSquares extends CustomPainter {
  const SpatialPaperSquares({required this.share, required this.paper});

  final double share;
  final Color paper;

  static const double _side = KubusSpace.s13;

  @override
  void paint(Canvas canvas, Size size) {
    final columns = (size.width / _side).ceil();
    final rows = (size.height / _side).ceil();
    // Lower left first: by distance from that corner, in squares.
    final cells = <(int, int)>[
      for (var y = 0; y < rows; y++)
        for (var x = 0; x < columns; x++) (x, y),
    ]..sort((a, b) => (a.$1 + rows - a.$2).compareTo(b.$1 + rows - b.$2));
    final paint = Paint()
      ..color = paper
      ..isAntiAlias = false;
    for (final (x, y) in cells.skip((cells.length * share).floor())) {
      canvas.drawRect(
        Rect.fromLTWH(x * _side, y * _side, _side, _side),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(SpatialPaperSquares old) =>
      old.share != share || old.paper != paper;
}
