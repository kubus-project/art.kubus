import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_cube.dart';
import 'kubus_title_ramp.dart';

export 'kubus_title_ramp.dart';

/// A screen or section title in the family's squares, set on the diagonal and
/// closed by the member's square.
///
/// The word is measured in the font. Its size, the room it reserves and the
/// place of everything around it follow from that width, so a translation keeps
/// the composition. The widget is as high as the slant, its corners and
/// [contentGap] together: the next thing in the column starts where it should.
///
/// Around a falling word: [overLowEnd] (top right) and [underHighEnd] (bottom
/// left). Around a rising word: [overLowEnd] (top left, the back arrow),
/// [besideHighEnd] (top right, the actions) and [underHighEnd] (bottom right).
/// [beside] sets data level with the middle of the word, and [stair] rests a
/// cube menu against it.
class KubusSquareTitle extends StatelessWidget {
  const KubusSquareTitle({
    super.key,
    required this.title,
    this.slant = KubusSlant.rising,
    this.headingLevel = 1,
    this.gutter = 0,
    this.contentGap = KubusSpace.s34,
    this.square,
    this.maxWidth,
    this.overLowEnd,
    this.besideHighEnd,
    this.underHighEnd,
    this.underHighInset,
    this.underHighAtEnd = false,
    this.startsAtInk = false,
    this.beside,
    this.stair = const <KubusCubeItem>[],
    this.evenStair = false,
    this.stopColor,
    this.stopRaise = 0,
    this.fallbackStyle,
    this.headingFocusNode,
    @Deprecated('The size follows the measured word; a sheet sets square.')
    this.fontSize,
  }) : assert(
          besideHighEnd == null || slant == KubusSlant.rising,
          'A falling word has its actions over the low end.',
        );

  /// The word, in sentence case, without the stop.
  final String title;
  final KubusSlant slant;
  final FocusNode? headingFocusNode;

  /// 1 for the screen's own title, 2 for a section inside it.
  final int headingLevel;

  /// Free room on both sides that belongs to this widget. With 48 px controls
  /// in the top corners give the widget the full page width and the page gutter
  /// here: the drawings then stand on the gutter line and the whole control can
  /// be pressed.
  final double gutter;

  /// Room kept under the lowest square or corner.
  final double contentGap;

  /// A fixed square size. Leave it out on screens; sheets use 8.
  final double? square;

  /// A narrower limit than the parent's.
  final double? maxWidth;

  /// Over the low end: the 48 px back control on a rising word; actions or
  /// facts, up to half the width, on a falling one.
  final Widget? overLowEnd;

  /// Over the right edge of a rising word: 48 px controls.
  final Widget? besideHighEnd;

  /// Under the high end: the section's own small control, its count or a
  /// person.
  final Widget? underHighEnd;

  /// Where [underHighEnd] starts under a rising word, from the content's left
  /// edge. It is as wide as the room from there to the right edge.
  final double? underHighInset;

  /// Under a rising word, [underHighEnd] takes its own width and stands as
  /// high as the clearance from the word allows, its right edge on the
  /// content's or, on a wide column, 89 px past the word.
  final bool underHighAtEnd;

  /// Leaves out the type's empty line above the high end, where the word
  /// opens a page and nothing stands in its corners.
  final bool startsAtInk;

  /// Data that belongs to the word, at the right edge and level with the middle
  /// of the ink.
  final Widget? beside;

  /// A cube menu resting on the slope: above a falling word, under a rising
  /// one.
  final List<KubusCubeItem> stair;

  /// Under a rising word on a phone or tablet: cubes past the last letter
  /// keep climbing by the same step instead of standing level.
  final bool evenStair;

  /// Defaults to the app's member colour.
  final Color? stopColor;

  /// How far the stop stands above its place, for the one moment it hops.
  final double stopRaise;

  /// The style of a title too long for squares.
  final TextStyle? fallbackStyle;
  final double? fontSize;

  /// The ramp [title] makes in [room] px, for content that follows the slope
  /// (a gallery whose columns start at the heights of the two ends). Null when
  /// the word is too long for squares.
  static KubusTitleRamp? rampOf(
    BuildContext context,
    String title, {
    required KubusSlant slant,
    required double room,
    double? square,
  }) {
    final grid = KubusGrid.of(context);
    return _rampFor(
      word: title,
      slant: slant,
      room: room,
      desktopRoom: grid.isDesktop ? grid.titleWidth : null,
      square: square,
    );
  }

  @override
  Widget build(BuildContext context) {
    assert(
      stair.isEmpty || slant == KubusSlant.rising || overLowEnd == null,
      'A stair above a falling word takes the corner over its low end.',
    );
    if (stair.isEmpty) return _build(context, null);
    return LayoutBuilder(
      builder: (context, constraints) {
        final steps = KubusStairSteps.fit(
          grid: KubusGrid.of(context),
          width: constraints.maxWidth - 2 * gutter,
          count: stair.length,
        );
        if (KubusCube.labelsFit(context, stair, steps.column)) {
          return _build(context, steps);
        }
        // The cubes keep their place; the words stand under them as links.
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _build(context, steps, labelled: false),
            Padding(
              padding: EdgeInsets.only(
                left: gutter,
                right: gutter,
                bottom: contentGap,
              ),
              child: KubusCubeLinks(items: stair),
            ),
          ],
        );
      },
    );
  }

  Widget _build(
    BuildContext context,
    KubusStairSteps? steps, {
    bool labelled = true,
  }) {
    final colors = KubusFamilyColors.of(context);
    final grid = KubusGrid.of(context);
    final rising = slant == KubusSlant.rising;
    final low = overLowEnd == null
        ? null
        : _TitleSlot(slot: _Slot.overLowEnd, child: overLowEnd!);
    final heading = Semantics(
      header: true,
      headingLevel: headingLevel,
      label: title,
      child: const SizedBox.expand(),
    );
    return _TitleLayout(
      word: title,
      slant: slant,
      square: square ?? (fontSize == null ? null : fontSize! * 0.104),
      gutter: gutter,
      contentGap: labelled ? contentGap : KubusSpace.s21,
      maxWidth: maxWidth ?? double.infinity,
      openWidth: grid.width - 2 * grid.gutter,
      desktopRoom: grid.isDesktop ? grid.titleWidth : null,
      underHighInset: underHighInset,
      underHighAtEnd: underHighAtEnd,
      startsAtInk: startsAtInk,
      evenStair: evenStair,
      steps: steps,
      ink: colors.ink,
      stop: stopColor ?? colors.stop,
      stopRaise: stopRaise,
      fallbackStyle: fallbackStyle ?? KubusFamilyType.of(context).heading,
      textScaler: MediaQuery.textScalerOf(context),
      children: <Widget>[
        if (low != null && rising) low,
        _TitleSlot(
          slot: _Slot.heading,
          child: headingFocusNode == null
              ? heading
              // Its own node: words under the title are not part of its name.
              : Semantics(
                  container: true,
                  child: Focus(focusNode: headingFocusNode, child: heading),
                ),
        ),
        if (low != null && !rising) low,
        if (besideHighEnd != null)
          _TitleSlot(slot: _Slot.besideHighEnd, child: besideHighEnd!),
        if (underHighEnd != null)
          _TitleSlot(slot: _Slot.underHighEnd, child: underHighEnd!),
        if (beside != null) _TitleSlot(slot: _Slot.beside, child: beside!),
        for (final item in stair)
          _TitleSlot(
            slot: _Slot.cube,
            child: KubusCube(
              item: item,
              width: steps!.column,
              slant: slant,
              labelled: labelled,
            ),
          ),
      ],
    );
  }
}

TextPainter _squaresText(
  String word,
  double fontSize, {
  Color? ink,
  Color? stop,
}) =>
    TextPainter(
      text: TextSpan(
        style: TextStyle(
          fontFamily: 'kubus squares',
          fontSize: fontSize,
          height: 104 / 96,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w400,
          fontStyle: FontStyle.normal,
          letterSpacing: 0,
          color: ink,
        ),
        children: <InlineSpan>[
          TextSpan(text: word),
          TextSpan(text: '.', style: TextStyle(color: stop)),
        ],
      ),
      // The squares are a drawing with a fixed size. The accessible name and
      // the words around the title follow the reader's text size.
      textScaler: TextScaler.noScaling,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

double _inkBottomFrom(KubusTitleRamp ramp, String word, double x) {
  // The letters without a descender give the slope; each descender letter
  // that reaches past [x] adds its own depth where it stands.
  final plain = KubusTitleRamp(
    word: 'o',
    widthAt96: ramp.width * 10 / ramp.square,
    square: ramp.square,
    slant: ramp.slant,
  );
  var bottom = plain.bottomAt(x);
  final painter = _squaresText(word, ramp.fontSize);
  for (var i = 0; i < word.length; i++) {
    if (!KubusTitleRamp.hasDescender(word[i])) continue;
    for (final box in painter.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    )) {
      if (box.right <= x) continue;
      // The ramp's own edge already has the descender's depth.
      bottom = math.max(bottom, ramp.bottomAt(math.max(x, box.left)));
    }
  }
  painter.dispose();
  return bottom;
}

KubusTitleRamp? _rampFor({
  required String word,
  required KubusSlant slant,
  required double room,
  required double? desktopRoom,
  required double? square,
}) {
  final painter = _squaresText(word, 96);
  final widthAt96 = painter.width;
  painter.dispose();
  final size = square != null && KubusTitleRamp.fits(square, widthAt96, room)
      ? square
      : KubusTitleRamp.squareFor(
          widthAt96: widthAt96,
          room: room,
          desktopRoom: square == null ? desktopRoom : null,
        );
  return size == null
      ? null
      : KubusTitleRamp(
          word: word,
          widthAt96: widthAt96,
          square: size,
          slant: slant,
        );
}

enum _Slot { heading, overLowEnd, besideHighEnd, underHighEnd, beside, cube }

class _SlotData extends ContainerBoxParentData<RenderBox> {
  _Slot? slot;
}

class _TitleSlot extends ParentDataWidget<_SlotData> {
  const _TitleSlot({required this.slot, required super.child});

  final _Slot slot;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _SlotData;
    if (data.slot == slot) return;
    data.slot = slot;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _TitleLayout;
}

class _TitleLayout extends MultiChildRenderObjectWidget {
  const _TitleLayout({
    required this.word,
    required this.slant,
    required this.square,
    required this.gutter,
    required this.contentGap,
    required this.maxWidth,
    required this.openWidth,
    required this.desktopRoom,
    required this.underHighInset,
    required this.underHighAtEnd,
    required this.startsAtInk,
    required this.evenStair,
    required this.steps,
    required this.ink,
    required this.stop,
    required this.stopRaise,
    required this.fallbackStyle,
    required this.textScaler,
    required super.children,
  });

  final String word;
  final KubusSlant slant;
  final double? square;
  final double gutter;
  final double contentGap;
  final double maxWidth;

  /// The width to work with where the parent sets no limit.
  final double openWidth;
  final double? desktopRoom;
  final double? underHighInset;
  final bool underHighAtEnd;
  final bool startsAtInk;
  final KubusStairSteps? steps;
  final bool evenStair;
  final Color ink;
  final Color stop;
  final double stopRaise;
  final TextStyle fallbackStyle;
  final TextScaler textScaler;

  @override
  RenderKubusSquareTitle createRenderObject(BuildContext context) =>
      RenderKubusSquareTitle._(this);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderKubusSquareTitle renderObject,
  ) =>
      renderObject._configure(this);
}

/// Lays out a [KubusSquareTitle]. Public so that tests can read its geometry.
class RenderKubusSquareTitle extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SlotData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SlotData>,
        RelayoutWhenSystemFontsChangeMixin {
  RenderKubusSquareTitle._(this._config);

  _TitleLayout _config;
  TextPainter? _text;

  /// Null while the title is set in Sofia Sans.
  KubusTitleRamp? get ramp => _ramp;
  KubusTitleRamp? _ramp;

  /// The top of the word's line inside this box.
  double get wordTop => _wordTop;
  double _wordTop = 0;

  /// The canvas origin used to paint the word, inside the title's gutter.
  Offset get wordInkOrigin => Offset(_config.gutter, _wordTop);

  /// The lowest square of the word at [x] or further along, below [wordTop].
  /// Unlike the ramp's own edge, which allows for a descender everywhere, this
  /// counts one only under the letters that have it. Zero for a title set in
  /// Sofia Sans.
  double inkBottomFrom(double x) =>
      _ramp == null ? 0 : _inkBottomFrom(_ramp!, _config.word, x);

  /// The space between the drawing of a 48 px control and its edge.
  static const double _controlInset = 12;

  /// Where facts over a falling word start.
  static const double _factsTop = 8;

  void _configure(_TitleLayout config) {
    _config = config;
    markNeedsLayout();
  }

  /// How far the stop stands above its place now.
  double get stopRaise => _config.stopRaise;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SlotData) child.parentData = _SlotData();
  }

  @override
  void dispose() {
    _text?.dispose();
    super.dispose();
  }

  Iterable<RenderBox> _in(_Slot slot) sync* {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if ((child.parentData! as _SlotData).slot == slot) yield child;
    }
  }

  RenderBox? _one(_Slot slot) => _in(slot).firstOrNull;

  double _contentWidth(BoxConstraints constraints) =>
      constraints.hasBoundedWidth
          ? math.max(0, constraints.maxWidth - 2 * _config.gutter)
          : _config.openWidth;

  TextPainter _fallbackText(double content) => TextPainter(
        text: TextSpan(text: _config.word, style: _config.fallbackStyle),
        textDirection: TextDirection.ltr,
        textScaler: _config.textScaler,
      )..layout(maxWidth: math.min(content, _config.maxWidth));

  @override
  double computeMinIntrinsicWidth(double height) =>
      computeMaxIntrinsicWidth(height);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      getDryLayout(const BoxConstraints()).width;

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeMaxIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints
      .constrain(_arrange(constraints, ChildLayoutHelper.dryLayoutChild).size);

  @override
  void performLayout() {
    final result = _arrange(constraints, ChildLayoutHelper.layoutChild);
    size = constraints.constrain(result.size);
    _ramp = result.ramp;
    _wordTop = result.wordTop;
    result.offsets.forEach((child, offset) {
      (child.parentData! as _SlotData).offset =
          offset + Offset(_config.gutter, 0);
    });
    _text?.dispose();
    final ramp = _ramp;
    _text = ramp == null
        ? _fallbackText(_contentWidth(constraints))
        : _squaresText(
            _config.word,
            ramp.fontSize,
            ink: _config.ink,
            stop: _config.stop,
          );
  }

  _Arrangement _arrange(BoxConstraints constraints, ChildLayouter lay) {
    final content = _contentWidth(constraints);
    final ramp = _rampFor(
      word: _config.word,
      slant: _config.slant,
      room: math.min(content, _config.maxWidth),
      desktopRoom: _config.desktopRoom,
      square: _config.square,
    );
    return ramp == null
        ? _arrangeFlat(content, lay)
        : _arrangeRamp(content, ramp, lay);
  }

  /// A bare title is as wide as its word; with a gutter or neighbours it takes
  /// the whole width.
  double _outerWidth(double content, double word) =>
      (childCount > 1 || _config.gutter > 0 ? content : word) +
      2 * _config.gutter;

  _Arrangement _arrangeRamp(
    double content,
    KubusTitleRamp ramp,
    ChildLayouter lay,
  ) {
    const clear = KubusTitleRamp.clearance;
    final falling = _config.slant == KubusSlant.falling;
    final desktop = _config.desktopRoom != null;
    final half = math.max(0.0, (content - clear) / 2);
    // 48 px controls reach this far into the gutter, so that their drawings
    // stand on the gutter line.
    final hang = math.min(clear, _config.gutter);
    final offsets = <RenderBox, Offset>{};

    // First everything above the word: it decides where the word starts.
    var top = _config.startsAtInk
        ? -ramp.topAt(falling ? 0 : ramp.end)
        : ramp.overshoot;
    void keepInkBelow(double limit, double x) =>
        top = math.max(top, limit - ramp.topAt(x));

    final cubes = _in(_Slot.cube).toList();
    final steps = _config.steps;
    final cubeHeights = <double>[
      for (final cube in cubes) lay(cube, const BoxConstraints()).height,
    ];
    if (falling) {
      for (var i = 0; i < cubes.length; i++) {
        final x = steps!.x(i);
        final y = i * steps.rise;
        offsets[cubes[i]] = Offset(x, y);
        keepInkBelow(y + cubeHeights[i] + KubusTitleRamp.stairGap, x);
      }
    }

    var cornerBottom = 0.0;
    final low = _one(_Slot.overLowEnd);
    if (low != null) {
      // Over a rising word with nothing beside its high end, controls may
      // take the whole width; the word moves down for them.
      final corner = lay(
        low,
        BoxConstraints(
          maxWidth:
              !falling && _one(_Slot.besideHighEnd) == null ? content : half,
        ),
      );
      if (falling) {
        final x = content - corner.width;
        offsets[low] = Offset(x, _factsTop);
        cornerBottom = _factsTop + corner.height;
        if (x < ramp.width) keepInkBelow(cornerBottom + clear, x);
      } else {
        offsets[low] = Offset(-hang, 0);
        cornerBottom = corner.height;
        keepInkBelow(
          corner.height - _controlInset + clear,
          corner.width - hang - _controlInset,
        );
      }
    }

    final actions = _one(_Slot.besideHighEnd);
    if (actions != null) {
      final corner = lay(actions, BoxConstraints(maxWidth: content));
      final x = content + hang - corner.width;
      offsets[actions] = Offset(x, 0);
      cornerBottom = math.max(cornerBottom, corner.height);
      if (x + _controlInset < ramp.end + clear) {
        keepInkBelow(corner.height - _controlInset + clear, ramp.end);
      }
    }

    // Under a rising word the stair follows the word's lower edge, and past
    // the last letter it keeps the same step, so no two cubes stand level.
    double lineUnder(double x) =>
        ramp.bottomAt(x) -
        (_config.evenStair
            ? KubusTitleRamp.slope * math.max(0, x - ramp.end)
            : 0);
    if (_config.evenStair &&
        !falling &&
        !desktop &&
        cubes.isNotEmpty &&
        _one(_Slot.underHighEnd) == null) {
      // The highest cube stays on the page and clear of the controls there.
      final x = steps!.x(cubes.length - 1);
      top = math.max(
        top,
        (actions == null ? 0.0 : cornerBottom) -
            (lineUnder(x) +
                KubusTitleRamp.stairGap -
                KubusCube.edgeFor(steps.column) / 2),
      );
    }

    final beside = _one(_Slot.beside);
    Size? stacked;
    if (beside != null) {
      final data = lay(beside, BoxConstraints(maxWidth: content));
      if (data.width + ramp.end + clear <= content) {
        top = math.max(top, cornerBottom + data.height / 2 - ramp.inkMiddle);
        final y = top + ramp.inkMiddle - data.height / 2;
        offsets[beside] = Offset(content - data.width, y);
        cornerBottom = y + data.height;
      } else {
        stacked = data;
      }
    }

    // Then what stands under it.
    final lowest = _config.underHighAtEnd && !falling
        ? _inkBottomFrom(ramp, _config.word, 0)
        : ramp.lowest;
    var bottom = math.max(cornerBottom, top + lowest);
    final high = _one(_Slot.underHighEnd);
    if (high != null) {
      final double x;
      final double nearest;
      final Size corner;
      double? inkAbove;
      if (falling) {
        x = 0;
        corner = lay(high, BoxConstraints(maxWidth: half));
        nearest = corner.width;
      } else if (_config.underHighAtEnd) {
        corner = lay(high, BoxConstraints(maxWidth: content));
        // Against the content's edge, but never far past the word.
        final edge = math.max(
          corner.width,
          math.min(content, ramp.width + KubusSpace.s89),
        );
        x = edge - corner.width;
        nearest = x;
        inkAbove = _inkBottomFrom(ramp, _config.word, x - clear);
      } else {
        x = _config.underHighInset ??
            (desktop
                ? ramp.end * 0.55
                : math.min(KubusSpace.s144, content / 2));
        corner = lay(
          high,
          BoxConstraints.tightFor(width: math.max(0, content - x)),
        );
        nearest = x;
      }
      final y = top + (inkAbove ?? ramp.bottomAt(nearest)) + clear;
      offsets[high] = Offset(x, y);
      bottom = math.max(bottom, y + corner.height);
    }

    if (!falling && cubes.isNotEmpty) {
      final last = cubes.length - 1;
      final start = bottom + KubusSpace.s34;
      for (var i = 0; i < cubes.length; i++) {
        final x = steps!.x(i);
        final double y;
        if (high != null) {
          // The corner under the high end is taken: the stair climbs below it.
          y = start + (last - i) * steps.rise;
        } else if (desktop) {
          y = top + ramp.lowest + KubusTitleRamp.stairGap - i * steps.rise;
        } else {
          // The cube's upper corners, not its box, keep the gap.
          y = top +
              lineUnder(x) +
              KubusTitleRamp.stairGap -
              KubusCube.edgeFor(steps.column) / 2;
        }
        offsets[cubes[i]] = Offset(x, y);
        bottom = math.max(bottom, y + cubeHeights[i]);
      }
    }

    if (stacked != null) {
      bottom += clear;
      offsets[beside!] = Offset(content - stacked.width, bottom);
      bottom += stacked.height;
    }
    final heading = _one(_Slot.heading)!;
    lay(heading, BoxConstraints.tight(Size(ramp.width, ramp.lowest)));
    offsets[heading] = Offset(0, top);

    return _Arrangement(
      size: Size(
        _outerWidth(content, ramp.width),
        bottom + _config.contentGap,
      ),
      ramp: ramp,
      wordTop: top,
      offsets: offsets,
    );
  }

  /// The word is too long for squares: Sofia Sans on the level, with every part
  /// still there.
  _Arrangement _arrangeFlat(double content, ChildLayouter lay) {
    const gap = KubusSpace.s13;
    final offsets = <RenderBox, Offset>{};
    final falling = _config.slant == KubusSlant.falling;
    final hang = math.min(KubusTitleRamp.clearance, _config.gutter);
    var y = 0.0;

    final low = _one(_Slot.overLowEnd);
    if (low != null) {
      final corner = lay(low, BoxConstraints(maxWidth: content / 2));
      offsets[low] = Offset(falling ? content - corner.width : -hang, 0);
      y = corner.height + gap;
    }
    final actions = _one(_Slot.besideHighEnd);
    if (actions != null) {
      final corner = lay(actions, BoxConstraints(maxWidth: content / 2 + hang));
      offsets[actions] = Offset(content + hang - corner.width, 0);
      y = math.max(y, corner.height + gap);
    }

    final text = _fallbackText(content);
    final word = text.size;
    text.dispose();
    final heading = _one(_Slot.heading)!;
    lay(heading, BoxConstraints.tight(word));
    offsets[heading] = Offset(0, y);
    final wordTop = y;
    y += word.height;

    for (final slot in const <_Slot>[_Slot.beside, _Slot.underHighEnd]) {
      final child = _one(slot);
      if (child == null) continue;
      offsets[child] = Offset(0, y + gap);
      y += gap + lay(child, BoxConstraints.tightFor(width: content)).height;
    }
    final cubes = _in(_Slot.cube).toList();
    final start = y + KubusTitleRamp.stairGap;
    for (var i = 0; i < cubes.length; i++) {
      final steps = _config.steps!;
      final at = Offset(
        steps.x(i),
        start + (falling ? i : cubes.length - 1 - i) * steps.rise,
      );
      offsets[cubes[i]] = at;
      y = math.max(y, at.dy + lay(cubes[i], const BoxConstraints()).height);
    }
    return _Arrangement(
      size: Size(_outerWidth(content, word.width), y + _config.contentGap),
      ramp: null,
      wordTop: wordTop,
      offsets: offsets,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final ramp = _ramp;
    final origin = offset + Offset(_config.gutter, _wordTop);
    if (ramp == null) {
      _text!.paint(context.canvas, origin);
    } else {
      final rising = ramp.slant == KubusSlant.rising;
      context.canvas
        ..save()
        ..translate(origin.dx, origin.dy + (rising ? ramp.drop : 0))
        ..skew(0, rising ? -KubusTitleRamp.slope : KubusTitleRamp.slope);
      _paintWord(context.canvas);
      context.canvas.restore();
    }
    defaultPaint(context, offset);
  }

  /// The word, with the stop lifted on its own while it hops.
  void _paintWord(Canvas canvas) {
    final text = _text!;
    final stop = _config.stopRaise <= 0
        ? null
        : text
            .getBoxesForSelection(TextSelection(
              baseOffset: _config.word.length,
              extentOffset: _config.word.length + 1,
            ))
            .firstOrNull
            ?.toRect();
    if (stop == null) return text.paint(canvas, Offset.zero);
    canvas
      ..save()
      ..clipRect(stop, clipOp: ui.ClipOp.difference);
    text.paint(canvas, Offset.zero);
    canvas
      ..restore()
      ..save()
      ..translate(0, -_config.stopRaise)
      ..clipRect(stop);
    text.paint(canvas, Offset.zero);
    canvas.restore();
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _Arrangement {
  const _Arrangement({
    required this.size,
    required this.ramp,
    required this.wordTop,
    required this.offsets,
  });

  final Size size;
  final KubusTitleRamp? ramp;
  final double wordTop;

  /// Where each child stands, from the content's left edge.
  final Map<RenderBox, Offset> offsets;
}
