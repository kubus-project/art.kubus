import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The width of the longest word of [text] in the reader's own text size.
double kubusWidestWord(BuildContext context, String text, TextStyle style) {
  var widest = 0.0;
  for (final word in text.split(RegExp(r'\s+'))) {
    final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context))
      ..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  return widest;
}

/// Text so large that a value no longer has room beside its name: it goes
/// under it, on every row that carries both.
bool kubusLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(17) > 22;

/// [style] in the size at which every word of [text] is whole in [width].
TextStyle kubusWholeWordsStyle(
    BuildContext context, String text, TextStyle style, double width) {
  final word = kubusWidestWord(context, text, style);
  // One pixel of air: a word that fills the line exactly may still be broken.
  return word > width ? style.apply(fontSizeFactor: (width - 1) / word) : style;
}

final RegExp _piece = RegExp(r'\s+|[^\s-]*-+|[^\s-]+');

/// Where a syllable begins inside a word: a consonant, or two or three that
/// are said as one, before a vowel.
final RegExp _syllable = RegExp(
    r'(?:sch|ck|ch|sh|ph|qu|lj|nj|(?<![sd])th|[bcčćdđfghjklłmnñpqrřsšśtvwxzžźż])'
    r'(?=[aeiouyáàâäãåæąéèêëěęíìîïóòôöõøőúùûüůűýÿœ])',
    caseSensitive: false);

/// [text] for a column of [width]: a word that is wider than the column is
/// parted with a hyphen where a syllable begins, as in print, so that every
/// title of a row keeps one size. A word without such a place stays as it is.
String kubusHyphenated(
    BuildContext context, String text, TextStyle style, double width) {
  bool fits(String word) => kubusWidestWord(context, word, style) <= width;
  return text.replaceAllMapped(_piece, (match) {
    var rest = match[0]!;
    if (rest.trim().isEmpty) return rest;
    final parts = <String>[];
    while (!fits(rest)) {
      final word = rest;
      final cut = _syllable
          .allMatches(word)
          .map((place) => place.start)
          .where((at) =>
              at > 2 &&
              word.length - at > 2 &&
              fits('${word.substring(0, at)}-'))
          .lastOrNull;
      if (cut == null) break;
      parts.add('${word.substring(0, cut)}-');
      rest = word.substring(cut);
    }
    // The line may end after a hyphen only where a space without width says so.
    return [...parts, rest].join('\u200b');
  });
}

/// For a dialog title: no word is cut in two. Where the longest word is wider
/// than the line (a narrow phone with large text), the whole title is drawn
/// smaller until it fits, so the last sign stays with its word.
class KubusWholeWords extends SingleChildRenderObjectWidget {
  const KubusWholeWords({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeWords();
}

class _RenderWholeWords extends RenderProxyBox {
  double _scale = 1;

  /// What the child is laid out in: wider than the room when a word needs it.
  BoxConstraints _room(BoxConstraints constraints) {
    final word = child!.getMinIntrinsicWidth(double.infinity);
    if (!constraints.hasBoundedWidth || word <= constraints.maxWidth) {
      return constraints;
    }
    return BoxConstraints(minWidth: word, maxWidth: word);
  }

  Size _sized(BoxConstraints constraints, BoxConstraints room, Size content) =>
      room == constraints
          ? content
          : constraints
              .constrain(content * (constraints.maxWidth / room.maxWidth));

  @override
  void performLayout() {
    final room = _room(constraints);
    child!.layout(room, parentUsesSize: true);
    _scale = room == constraints ? 1 : constraints.maxWidth / room.maxWidth;
    size = _sized(constraints, room, child!.size);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final room = _room(constraints);
    return _sized(constraints, room, child!.getDryLayout(room));
  }

  /// It fits any width.
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
        needsCompositing, offset, _transform, super.paint,
        oldLayer: layer as TransformLayer?);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);
}
