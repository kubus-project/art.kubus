import 'dart:async';

import 'package:flutter/material.dart';
import 'inline_loading.dart';

import '../utils/media_url_resolver.dart';
import 'common/kubus_cached_image.dart';
import 'common/kubus_stock_icon.dart';

final Map<String, Future<void>> _prefetchInFlight = <String, Future<void>>{};

/// Removes only temporary display images. Downloaded records and preferences stay.
Future<void> clearTemporaryArtworkImages() async {
  PaintingBinding.instance.imageCache.clear();
}

Future<void> prefetchDiskCachedArtworkImage(String url) {
  final normalized = MediaUrlResolver.resolveDisplayUrl(url);
  if (normalized == null) return Future<void>.value();

  final existing = _prefetchInFlight[normalized];
  if (existing != null) return existing;

  final completer = Completer<void>();
  _prefetchInFlight[normalized] = completer.future;
  final timeoutTimer = Timer(const Duration(seconds: 20), () {
    _prefetchInFlight.remove(normalized);
    if (!completer.isCompleted) completer.complete();
  });

  final provider = NetworkImage(normalized);
  final stream = provider.resolve(const ImageConfiguration());
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (ImageInfo _, bool __) {
      timeoutTimer.cancel();
      stream.removeListener(listener);
      _prefetchInFlight.remove(normalized);
      if (!completer.isCompleted) completer.complete();
    },
    onError: (Object _, StackTrace? __) {
      timeoutTimer.cancel();
      stream.removeListener(listener);
      _prefetchInFlight.remove(normalized);
      if (!completer.isCompleted) completer.complete();
    },
  );
  stream.addListener(listener);
  return completer.future;
}

class DiskCachedArtworkImage extends StatelessWidget {
  const DiskCachedArtworkImage({
    super.key,
    required this.url,
    required this.fit,
    this.showProgress = true,
    this.errorIconColor,
    this.semanticLabel,
    this.excludeFromSemantics = false,
  }) : assert(
          semanticLabel == null || !excludeFromSemantics,
          'semanticLabel cannot be provided when excludeFromSemantics is true.',
        );

  final String url;
  final BoxFit fit;
  final bool showProgress;
  final Color? errorIconColor;
  final String? semanticLabel;
  final bool excludeFromSemantics;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final errorColor = errorIconColor ?? scheme.outline.withValues(alpha: 0.8);
    return KubusCachedImage(
      imageUrl: url,
      fit: fit,
      placeholderBuilder: (context) {
        if (!showProgress) return const SizedBox.shrink();
        return Center(
          child: InlineLoading(tileSize: 4, color: scheme.primary),
        );
      },
      errorBuilder: (_, __, ___) => Center(
        child: KubusStockIcon(Icons.image_not_supported, color: errorColor),
      ),
      semanticLabel: semanticLabel,
      excludeFromSemantics: excludeFromSemantics,
    );
  }
}
