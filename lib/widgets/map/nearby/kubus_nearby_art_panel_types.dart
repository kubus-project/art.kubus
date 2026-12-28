import 'package:art_kubus/l10n/app_localizations.dart';

enum KubusNearbyArtPanelLayout { mobileBottomSheet, desktopSidePanel }

/// Minimum and detent sizes for the mobile Nearby sheet.
///
/// The collapsed sheet must expose its naturally laid out header. Standard
/// detents are retained only when they remain above that measured minimum.
class KubusNearbyArtSheetExtentBounds {
  factory KubusNearbyArtSheetExtentBounds({
    required double availableHeight,
    required double headerHeight,
    double? expandedHeaderHeight,
    double? firstRowHeight,
  }) {
    final minExtent = _resolveMinimum(availableHeight, headerHeight);
    final middleExtent = _resolveMiddle(
      availableHeight: availableHeight,
      minExtent: minExtent,
      expandedHeaderHeight: expandedHeaderHeight,
      firstRowHeight: firstRowHeight,
    );
    return KubusNearbyArtSheetExtentBounds._(
      minExtent,
      middleExtent,
      _resolveSnaps(minExtent, middleExtent),
    );
  }

  const KubusNearbyArtSheetExtentBounds._(
    this.minExtent,
    this.middleExtent,
    this.snapSizes,
  );

  static const double baselineMinExtent = 0.04;
  static const double maxExtent = 0.85;
  static const double rowGap = 13;
  static const double usualHeaderHeight = 205;
  static const double usualRowHeight = 89;

  final double minExtent;
  final double middleExtent;
  final List<double> snapSizes;

  static double _resolveMinimum(double availableHeight, double headerHeight) {
    if (!availableHeight.isFinite ||
        availableHeight <= 0 ||
        !headerHeight.isFinite ||
        headerHeight <= 0) {
      return baselineMinExtent;
    }
    return (headerHeight / availableHeight)
        .clamp(baselineMinExtent, maxExtent)
        .toDouble();
  }

  static double _resolveMiddle({
    required double availableHeight,
    required double minExtent,
    required double? expandedHeaderHeight,
    required double? firstRowHeight,
  }) {
    if (!availableHeight.isFinite || availableHeight <= 0) return minExtent;
    // The rows are laid out only once the sheet shows them, so its first
    // opening goes by their usual heights.
    double known(double? height, double usual) =>
        height != null && height.isFinite && height > 0 ? height : usual;
    final wanted = known(expandedHeaderHeight, usualHeaderHeight) +
        known(firstRowHeight, usualRowHeight) * 1.5 +
        rowGap;
    return (wanted / availableHeight).clamp(minExtent, maxExtent).toDouble();
  }

  static List<double> _resolveSnaps(double minExtent, double middleExtent) =>
      List<double>.unmodifiable(
        <double>[
          minExtent,
          if (middleExtent > minExtent && middleExtent < maxExtent)
            middleExtent,
          if (maxExtent > minExtent) maxExtent,
        ],
      );
}

enum KubusNearbyArtSort { nearest, newest, popular }

extension KubusNearbyArtSortLabel on KubusNearbyArtSort {
  String label(AppLocalizations l10n) {
    switch (this) {
      case KubusNearbyArtSort.nearest:
        return l10n.mapSortNearest;
      case KubusNearbyArtSort.newest:
        return l10n.mapSortNewest;
      case KubusNearbyArtSort.popular:
        return l10n.mapSortMostViewed;
    }
  }
}
