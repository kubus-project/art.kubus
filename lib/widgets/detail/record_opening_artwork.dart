part of 'record_opening.dart';

/// The artwork's opening (R77): the photograph is never cropped, the map square
/// hangs under its edge and touches it, and what is close by stands beside the
/// square. A walk around the work may make the picture taller, so everything
/// under it is placed after it was measured.
extension _ArtworkOpening on _RecordOpeningState {
  Widget _framed(Widget picture) =>
      widget.pictureFrame?.call(picture) ?? picture;

  /// The menu is read and reached with Tab before the page, as on the other
  /// record pages; it is painted over the picture.
  Widget _toolsFirst(Positioned? tools, Widget page) => tools == null
      ? page
      : KubusReadingOrder(
          child: Stack(
            children: [
              KubusReadingOrderPart(order: 1, child: page),
              Positioned(
                top: tools.top,
                right: tools.right,
                child: KubusReadingOrderPart(order: 0, child: tools.child),
              ),
            ],
          ),
        );

  Widget _artworkDesktop(BuildContext context, RecordOpeningGeometry geometry) {
    final scale = geometry.squareSize / 254;
    final hasPicture = _hasPicture;
    final floor = geometry.floorHeight;
    final emptySide = math
        .min(437 * scale,
            geometry.personLeft - geometry.contentLeft - KubusSpace.s21)
        .toDouble();
    final head = _headTools(context, onPicture: false);
    final tall = hasPicture && geometry.pictureLeft >= geometry.contentLeft - 1;
    // Where the picture's lower edge stands, and how far above it the square
    // begins: it hangs under a wide picture and stands beside a tall one or a
    // drawing, on the same lower edge.
    final pictureTop = hasPicture ? 0.0 : floor - 34 * scale - emptySide;
    final squareRise = tall || !hasPicture ? geometry.squareSize : 0.0;
    final picture = _framed(
      hasPicture
          ? SizedBox(
              width: geometry.pictureWidth,
              height: geometry.pictureHeight,
              child: _picture(context, geometry),
            )
          : SizedBox.square(
              dimension: emptySide,
              child: widget.artworkFallback,
            ),
    );
    final words = Padding(
      padding: EdgeInsets.only(left: geometry.personLeft, right: 40 * scale),
      child: _OpeningColumn(
        floor: floor,
        top: math.max(
          91 * scale,
          head == null
              ? 0
              : KubusStatusGround.clear(context, 34 * scale) +
                  48 +
                  KubusSpace.s8,
        ),
        children: [
          _topHeader(context, desktop: true),
          _lowerHeader(context),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _toolsFirst(
          head == null
              ? null
              : Positioned(
                  top: KubusStatusGround.clear(context, 34 * scale),
                  right: 40 * scale,
                  child: head,
                ),
          _ArtworkLayout(
            pictureLeft:
                hasPicture ? geometry.pictureLeft : geometry.contentLeft,
            pictureTop: pictureTop,
            pictureWidth: hasPicture ? geometry.pictureWidth : emptySide,
            squareLeft: geometry.squareLeft,
            squareWidth: widget.square == null ? 0 : geometry.squareSize,
            squareRise: squareRise,
            besideLeft: geometry.contentLeft,
            besideEnd: 40 * scale,
            besideGap: KubusSpace.s34,
            floor: floor,
            children: [
              words,
              picture,
              if (widget.square == null)
                const SizedBox.shrink()
              else
                KeyedSubtree(
                  key: RecordColumns.maybeOf(context)?.squareKey,
                  child: _square(
                    context,
                    geometry.squareSize,
                    key: const ValueKey<String>('record-opening-square'),
                  ),
                ),
              widget.beside ?? const SizedBox.shrink(),
            ],
          ),
        ),
        if (widget.below != null)
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
                geometry.contentLeft, 0, 40 * scale, 0),
            child:
                GapAboveIfAny(gap: KubusSpace.s55 * scale, child: widget.below),
          ),
      ],
    );
  }

  Widget _artworkPhone(
      BuildContext context, double width, RecordOpeningGeometry geometry) {
    final hasPicture = _hasPicture;
    final gutter = math.min(21.0, width / 2).toDouble();
    final toolsTop = KubusStatusGround.clear(context, KubusSpace.s34);
    final largeTop = toolsTop + 48 + KubusSpace.s21;
    final largeSide = _bareSide(width, gutter,
        under: (widget.square == null ? 301 : 375) + largeTop);
    final beside = widget.phoneTextBesideSquare;
    final head = _headTools(
      context,
      onPicture: hasPicture,
      tools: widget.phoneHeadTools,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _toolsFirst(
          head == null
              ? null
              : Positioned(top: toolsTop, right: gutter, child: head),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasPicture)
                _framed(SizedBox(
                  width: geometry.pictureWidth,
                  height: geometry.pictureHeight,
                  child: _picture(context, geometry),
                ))
              else ...[
                Padding(
                  padding: EdgeInsets.fromLTRB(gutter, largeTop, gutter, 0),
                  child: _framed(SizedBox.square(
                    dimension: largeSide,
                    child: widget.artworkFallback,
                  )),
                ),
                if (widget.square != null)
                  const SizedBox(height: KubusSpace.s21),
              ],
              if (widget.square != null || beside != null)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.square != null)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                            start: geometry.squareLeft),
                        child: _square(
                          context,
                          geometry.squareSize,
                          key: const ValueKey<String>('record-opening-square'),
                        ),
                      ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          start:
                              widget.square != null ? KubusSpace.s13 : gutter,
                          end: gutter,
                          top: KubusSpace.s13,
                        ),
                        child: beside ?? const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: KubusSpace.s34),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: _phoneHeader(context),
        ),
        if (widget.below != null)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: GapAboveIfAny(gap: KubusSpace.s55, child: widget.below),
          ),
      ],
    );
  }
}

/// The side words, the picture, the square and what stands beside the square,
/// in that order.
class _ArtworkLayout extends MultiChildRenderObjectWidget {
  const _ArtworkLayout({
    required this.pictureLeft,
    required this.pictureTop,
    required this.pictureWidth,
    required this.squareLeft,
    required this.squareWidth,
    required this.squareRise,
    required this.besideLeft,
    required this.besideEnd,
    required this.besideGap,
    required this.floor,
    required super.children,
  });

  final double pictureLeft;
  final double pictureTop;
  final double pictureWidth;
  final double squareLeft;
  final double squareWidth;

  /// How far above the picture's lower edge the square begins.
  final double squareRise;
  final double besideLeft;
  final double besideEnd;
  final double besideGap;
  final double floor;

  @override
  _RenderArtwork createRenderObject(BuildContext context) =>
      _RenderArtwork(this);

  @override
  void updateRenderObject(BuildContext context, _RenderArtwork renderObject) {
    renderObject
      ..spec = this
      ..markNeedsLayout();
  }
}

class _ArtworkParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderArtwork extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ArtworkParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ArtworkParentData> {
  _RenderArtwork(this.spec);

  _ArtworkLayout spec;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ArtworkParentData) {
      child.parentData = _ArtworkParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final words = firstChild!;
    final picture = childAfter(words)!;
    final square = childAfter(picture)!;
    final beside = childAfter(square)!;
    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _ArtworkParentData).offset = Offset(x, y);

    words.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    place(words, 0, 0);
    picture.layout(BoxConstraints.tightFor(width: spec.pictureWidth),
        parentUsesSize: true);
    place(picture, spec.pictureLeft, spec.pictureTop);
    final pictureBottom = spec.pictureTop + picture.size.height;
    square.layout(BoxConstraints.tightFor(width: spec.squareWidth),
        parentUsesSize: true);
    final squareTop = pictureBottom - spec.squareRise;
    place(square, spec.squareLeft, squareTop);
    var height = math.max(words.size.height, pictureBottom);
    beside.layout(
      BoxConstraints(
        maxWidth: math.max(0, width - spec.besideLeft - spec.besideEnd),
      ),
      parentUsesSize: true,
    );
    final besideTop = math.max(spec.floor, height) + spec.besideGap;
    place(beside, spec.besideLeft, besideTop);
    if (beside.size.height > 0) height = besideTop + beside.size.height;
    if (spec.squareWidth > 0) {
      height = math.max(height, squareTop + square.size.height);
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
