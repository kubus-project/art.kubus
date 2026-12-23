import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_cached_image.dart';
import 'programme_load_failure.dart';
import '../navigation/kubus_island.dart';

class ProgrammeCoverGeometry {
  const ProgrammeCoverGeometry._();

  static double pictureColumnWidth(KubusGrid grid, {bool drawn = false}) =>
      grid.isDesktop || drawn && drawingStandsBeside(grid)
          ? grid.readingX - grid.gap
          : grid.width;

  /// From the tablet up a drawing stands in the left third, beside the head,
  /// clear of the upright rail or of Back. A photograph runs over the whole
  /// page instead and the head follows under it.
  static bool drawingStandsBeside(KubusGrid grid) => !grid.isPhone;

  static double drawingLeft(KubusGrid grid, {double railInset = 0}) =>
      grid.isDesktop
          ? grid.titleX
          : grid.isPhone
              ? 0
              : math.max(grid.gutter, railInset);

  static double drawingTop(KubusGrid grid, {double railInset = 0}) =>
      grid.isPhone
          ? 0
          : grid.isDesktop || railInset > 0
              ? 34
              // Under the page's own Back on its offset block.
              : grid.gutter + 48 + KubusSpace.s8 + KubusSpace.s13;

  static const double drawingMaxWidth = 240;

  static double drawingWidth(KubusGrid grid, {double railInset = 0}) =>
      grid.isPhone
          ? math.min(drawingMaxWidth, grid.width)
          : grid.readingX - drawingLeft(grid, railInset: railInset) - grid.gap;

  /// Room of the upright rail over this page; 0 where the phone island is.
  static double railInsetOf(BuildContext context) =>
      KubusIslandScope.maybeOf(context)?.uprightInset ??
      KubusIslandMetrics.uprightInsetOrZero(MediaQuery.sizeOf(context).width);
}

/// Keeps a real opening while a photo loads, changes to the decoded photo's
/// proportions, and retains that geometry through a failed request.
class ProgrammePhotoFrame extends StatefulWidget {
  const ProgrammePhotoFrame({
    super.key,
    required this.grid,
    required this.childBuilder,
    this.knownAspectRatio,
    this.availableHeight,
  });

  final KubusGrid grid;
  final Widget Function(ValueChanged<Size> onImageSize) childBuilder;
  final double? knownAspectRatio;
  final double? availableHeight;

  @override
  State<ProgrammePhotoFrame> createState() => _ProgrammePhotoFrameState();
}

class _ProgrammePhotoFrameState extends State<ProgrammePhotoFrame> {
  late double _aspectRatio = _validRatio(widget.knownAspectRatio) ?? 4 / 3;

  static double? _validRatio(double? value) =>
      value != null && value.isFinite && value > 0 ? value : null;

  void reportImageSize(Size size) {
    if (!mounted || size.width <= 0 || size.height <= 0) return;
    final ratio = size.width / size.height;
    if (!ratio.isFinite || (ratio - _aspectRatio).abs() < .001) return;
    setState(() => _aspectRatio = ratio);
  }

  @override
  void didUpdateWidget(covariant ProgrammePhotoFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.knownAspectRatio != widget.knownAspectRatio) {
      _aspectRatio = _validRatio(widget.knownAspectRatio) ?? 4 / 3;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final naturalHeight = width / _aspectRatio;
          final phoneCap = widget.grid.width * 4 / 3;
          final height = math.min(
            naturalHeight,
            math.min(
              widget.grid.isPhone ? phoneCap : double.infinity,
              widget.availableHeight ?? double.infinity,
            ),
          );
          return SizedBox(
            width: width,
            height: height,
            child: ClipRect(child: widget.childBuilder(reportImageSize)),
          );
        },
      );
}

class ProgrammePhotoImage extends StatefulWidget {
  const ProgrammePhotoImage({
    super.key,
    required this.imageUrl,
    required this.fallback,
    required this.onImageSize,
  });

  final String imageUrl;
  final Widget fallback;
  final ValueChanged<Size> onImageSize;

  @override
  State<ProgrammePhotoImage> createState() => _ProgrammePhotoImageState();
}

class _ProgrammePhotoImageState extends State<ProgrammePhotoImage> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) => KubusCachedImage(
        key: ValueKey<int>(_attempt),
        imageUrl: widget.imageUrl,
        width: double.infinity,
        fit: BoxFit.contain,
        onImageDimensions: widget.onImageSize,
        placeholderBuilder: (_) => widget.fallback,
        errorBuilder: (context, _, __) {
          final l10n = AppLocalizations.of(context)!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: widget.fallback),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
                child: ProgrammeLoadFailure(
                  message: l10n.workPhotoFailed,
                  onRetry: () => setState(() => _attempt++),
                ),
              ),
            ],
          );
        },
      );
}

/// What a record page knows about its cover photograph.
class ProgrammeCoverPhoto {
  const ProgrammeCoverPhoto({this.size, this.retry});

  /// The photograph's size once it has decoded; null before that, after a
  /// failure and without a photograph, so all three open on the drawing.
  final Size? size;

  /// Present after a failure.
  final VoidCallback? retry;
}

/// Loads a record's cover out of sight and composes the page as if there were
/// none until it has arrived, so nothing jumps before it.
class ProgrammeCoverPhotoGate extends StatefulWidget {
  const ProgrammeCoverPhotoGate({
    super.key,
    required this.imageUrl,
    required this.builder,
  });

  final String? imageUrl;
  final Widget Function(BuildContext context, ProgrammeCoverPhoto photo)
      builder;

  @override
  State<ProgrammeCoverPhotoGate> createState() =>
      _ProgrammeCoverPhotoGateState();
}

class _ProgrammeCoverPhotoGateState extends State<ProgrammeCoverPhotoGate> {
  Size? _size;
  bool _failed = false;
  int _attempt = 0;

  @override
  void didUpdateWidget(covariant ProgrammeCoverPhotoGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _size = null;
      _failed = false;
    }
  }

  void _fail(int attempt) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && attempt == _attempt && !_failed) {
        setState(() => _failed = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl ?? '';
    final attempt = _attempt;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.builder(
          context,
          ProgrammeCoverPhoto(
            size: _size,
            retry: _failed
                ? () => setState(() {
                      _failed = false;
                      _attempt++;
                    })
                : null,
          ),
        ),
        if (url.isNotEmpty && _size == null && !_failed)
          Positioned(
            width: 1,
            height: 1,
            child: Offstage(
              child: KubusCachedImage(
                key: ValueKey<(String, int)>((url, attempt)),
                imageUrl: url,
                excludeFromSemantics: true,
                onImageDimensions: (size) {
                  if (mounted && size.width > 0 && size.height > 0) {
                    setState(() => _size = size);
                  }
                },
                placeholderBuilder: (_) => const SizedBox.shrink(),
                errorBuilder: (_, __, ___) {
                  _fail(attempt);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// Puts something around the picture that can take its place. [words] is the
/// room beside lines under it, [rail] the upright rail over its left edge, and
/// [beside] the empty room right of a picture narrower than the page.
typedef ProgrammePictureFrame = Widget Function(
  Widget picture, {
  required EdgeInsets words,
  required double rail,
  required double beside,
});

/// One picture opening for artwork, events, and exhibitions.
class ProgrammeCoverOpening extends StatelessWidget {
  const ProgrammeCoverOpening({
    super.key,
    required this.grid,
    required this.drawing,
    this.pictureKey,
    this.photographBuilder,
    this.pictureFrame,
    this.note,
    this.photoIdentity,
    this.knownAspectRatio,
    this.drawingAspectRatio = 4 / 3,
    this.drawingBleedsOnPhone = false,
    this.drawingCaption,
    this.credit,
    this.availableHeight,
  });

  final KubusGrid grid;
  final Widget drawing;

  /// Marks the picture itself, without the space around it.
  final Key? pictureKey;
  final Widget Function(ValueChanged<Size> onImageSize)? photographBuilder;
  final ProgrammePictureFrame? pictureFrame;

  /// A line between the caption and the credit; it brings its own room, so an
  /// empty one leaves none.
  final Widget? note;
  final Object? photoIdentity;
  final double? knownAspectRatio;
  final double drawingAspectRatio;
  final bool drawingBleedsOnPhone;
  final Widget? drawingCaption;
  final Widget? credit;
  final double? availableHeight;

  @override
  Widget build(BuildContext context) {
    final pictureBuilder = photographBuilder;
    final opening = pictureBuilder != null
        ? _framed(
            KeyedSubtree(
              key: pictureKey,
              child: ProgrammePhotoFrame(
                key: ValueKey<Object?>(photoIdentity),
                grid: grid,
                knownAspectRatio: knownAspectRatio,
                availableHeight: availableHeight,
                childBuilder: pictureBuilder,
              ),
            ),
            words: _wordsEdge(context),
            rail: ProgrammeCoverGeometry.railInsetOf(context),
          )
        : _drawingOpening(context);
    return Column(
      key: const ValueKey<String>('programme-cover-opening'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        opening,
        if (drawingCaption != null) ...[
          const SizedBox(height: 8),
          _contentEdge(context, drawingCaption!, underDrawing: true),
        ],
        if (note != null)
          _contentEdge(context, note!, underDrawing: pictureBuilder == null),
        if (credit != null) ...[
          const SizedBox(height: 13),
          _contentEdge(context, credit!),
        ],
      ],
    );
  }

  Widget _drawingOpening(BuildContext context) {
    final rail = ProgrammeCoverGeometry.railInsetOf(context);
    final bleed = drawingBleedsOnPhone && grid.isPhone;
    final width = bleed
        ? grid.width
        : ProgrammeCoverGeometry.drawingWidth(grid, railInset: rail);
    final left =
        bleed ? 0.0 : ProgrammeCoverGeometry.drawingLeft(grid, railInset: rail);
    return Padding(
      padding: EdgeInsets.only(
        left: left,
        top: ProgrammeCoverGeometry.drawingTop(grid, railInset: rail),
      ),
      // A drawing beside the head has only its own column, not the page.
      child: LayoutBuilder(
        builder: (context, room) => _framed(
          Align(
            alignment: bleed || grid.isPhone
                ? Alignment.topCenter
                : AlignmentDirectional.topStart,
            heightFactor: 1,
            child: SizedBox(
              key: pictureKey,
              width: width,
              child:
                  AspectRatio(aspectRatio: drawingAspectRatio, child: drawing),
            ),
          ),
          words: grid.isPhone ? _wordsEdge(context) : EdgeInsets.zero,
          beside: math.max(0, room.maxWidth - width) / (grid.isPhone ? 2 : 1),
        ),
      ),
    );
  }

  Widget _framed(Widget picture,
      {required EdgeInsets words, double rail = 0, double beside = 0}) {
    final frame = pictureFrame;
    return frame == null
        ? picture
        : frame(picture, words: words, rail: rail, beside: beside);
  }

  /// Words under the picture: clear of the rail beside a desktop picture, on
  /// the reading edge under a full-width one, under the drawing they name.
  Widget _contentEdge(BuildContext context, Widget child,
          {bool underDrawing = false}) =>
      Padding(
        padding: _wordsEdge(context, underDrawing: underDrawing),
        child: child,
      );

  EdgeInsets _wordsEdge(BuildContext context, {bool underDrawing = false}) {
    final rail = ProgrammeCoverGeometry.railInsetOf(context);
    final inset = grid.isPhone
        ? grid.gutter
        : grid.isDesktop && !underDrawing
            ? math.max(grid.gutter, rail)
            : underDrawing
                ? ProgrammeCoverGeometry.drawingLeft(grid, railInset: rail)
                : grid.readingX;
    return EdgeInsetsDirectional.only(
      start: inset,
      end: underDrawing && !grid.isPhone && !grid.isDesktop ? 0 : grid.gutter,
    ).resolve(Directionality.of(context));
  }
}
