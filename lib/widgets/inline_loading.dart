import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../utils/kubus_color_roles.dart';
import 'isometric_pulse.dart';

/// InlineLoading wraps the IsometricPulse indicator and provides a single
/// point of customization for inlined loading states (avatars, buttons,
/// small progress bars). Use `shape` or `borderRadius` to customize clip.
class InlineLoading extends StatelessWidget {
  final double? width;
  final double? height;
  final double tileSize;
  final double? progress; // 0..1 determinate
  final Color? color;
  final Color? highlight;
  final Duration duration;
  final bool animate;
  final BoxShape? shape; // null -> rounded rect with borderRadius
  final BorderRadius? borderRadius;
  final bool expand; // when true, occupy all available parent space

  /// What a screen reader says while this loads; the tiles are only a drawing.
  final String? semanticLabel;

  const InlineLoading({
    super.key,
    this.width,
    this.height,
    this.tileSize = 6.0,
    this.progress,
    this.color,
    this.highlight,
    this.duration = const Duration(milliseconds: 700),
    this.animate = true,
    this.shape,
    this.borderRadius,
    this.expand = false,
  }) : semanticLabel = null;

  /// The family's flat loading tiles: a fixed square with no radius (contract
  /// 12), for the surfaces where nothing else is rounded (the phone Feed).
  const InlineLoading.square({
    super.key,
    double size = 20,
    this.tileSize = 3,
    this.progress,
    this.color,
    this.semanticLabel,
  })  : width = size,
        height = size,
        highlight = null,
        duration = const Duration(milliseconds: 700),
        animate = true,
        shape = BoxShape.rectangle,
        borderRadius = BorderRadius.zero,
        expand = false;

  @override
  Widget build(BuildContext context) {
    // A very flat box across its parent is a loading line. The tile drawing
    // covers only a short stretch of it.
    if (!expand && width == null && height != null && height! <= 8) {
      return _line(context, height!);
    }

    // When the caller supplies both dimensions the incoming constraints are
    // irrelevant — skip the LayoutBuilder entirely. This matters under
    // intrinsic-measuring parents (SliverFillRemaining(hasScrollBody: false),
    // IntrinsicHeight, ...): LayoutBuilder cannot answer intrinsics and
    // throws in debug builds.
    if (!expand && width != null && height != null) {
      final sized = _buildSized(width!, height!);
      return semanticLabel == null
          ? sized
          : Semantics(container: true, label: semanticLabel, child: sized);
    }

    // Single LayoutBuilder to determine constraints and apply clipping.
    // (Previously had nested LayoutBuilders which is inefficient.)
    return LayoutBuilder(builder: (context, constraints) {
      double? finalWidth = width;
      double? finalHeight = height;

      // If width/height not supplied, try to use the incoming constraints
      if (finalWidth == null && constraints.hasBoundedWidth) {
        finalWidth = constraints.maxWidth;
      }
      if (finalHeight == null && constraints.hasBoundedHeight) {
        finalHeight = constraints.maxHeight;
      }

      // As a last resort, provide a reasonable default box size so the painter has bounds.
      final fallback = tileSize * 8.0;
      finalWidth = finalWidth ?? fallback;
      finalHeight = finalHeight ?? fallback;

      Widget inner;
      if (expand) {
        // Expand to fill available parent space
        inner = SizedBox.expand(
          child: IsometricPulse(
            color: color,
            highlight: highlight,
            duration: duration,
            tileSize: tileSize,
            animate: animate,
            progress: progress,
          ),
        );
      } else {
        inner = SizedBox(
          width: finalWidth,
          height: finalHeight,
          child: IsometricPulse(
            color: color,
            highlight: highlight,
            duration: duration,
            tileSize: tileSize,
            animate: animate,
            progress: progress,
          ),
        );
      }

      // If a circular shape is requested, only apply ClipOval when the
      // final render box will be square — otherwise a circular clip over a
      // rectangular parent would produce the "just a circle" effect.
      if (shape == BoxShape.circle && (finalWidth - finalHeight).abs() < 0.5) {
        return ClipOval(child: inner);
      }

      return ClipRRect(
        borderRadius: borderRadius ?? BorderRadius.circular(6.0),
        child: inner,
      );
    });
  }

  /// Square ends, the whole width; still and full with reduced motion.
  Widget _line(BuildContext context, double thickness) {
    final label = semanticLabel ??
        AppLocalizations.of(context)?.commonLoading ??
        'Loading';
    final still = MediaQuery.disableAnimationsOf(context);
    final value = progress ?? (still || !animate ? 1.0 : null);
    return Semantics(
      container: true,
      label: label,
      value: progress == null ? null : '${(progress! * 100).floor()}%',
      child: ExcludeSemantics(
        child: LinearProgressIndicator(
          value: value,
          minHeight: thickness,
          borderRadius: BorderRadius.zero,
          color: color ?? Theme.of(context).colorScheme.primary,
          backgroundColor: KubusColorRoles.of(context).rule,
        ),
      ),
    );
  }

  /// Constraint-independent path used when both dimensions are explicit.
  Widget _buildSized(double finalWidth, double finalHeight) {
    final inner = SizedBox(
      width: finalWidth,
      height: finalHeight,
      child: IsometricPulse(
        color: color,
        highlight: highlight,
        duration: duration,
        tileSize: tileSize,
        animate: animate,
        progress: progress,
      ),
    );

    if (shape == BoxShape.circle && (finalWidth - finalHeight).abs() < 0.5) {
      return ClipOval(child: inner);
    }

    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(6.0),
      child: inner,
    );
  }
}
