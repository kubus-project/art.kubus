import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/gap_above_if_any.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_offset_block.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_rail_ground.dart';
import '../common/kubus_reading_order.dart';
import '../common/kubus_whole_words.dart';
import '../common/programme_detail_head.dart';
import '../common/programme_load_failure.dart';
import '../profile/profile_opening_geometry.dart';
import 'first_view_column.dart';
import 'place_with_map_link.dart';
import 'record_columns.dart';

part 'record_opening_artwork.dart';

enum RecordSquarePosition { overPicture, hangingUnderPicture }

class RecordOpeningPicture {
  const RecordOpeningPicture({
    required this.url,
    required this.semanticLabel,
    this.headers = const <String, String>{},
    this.onPressed,
    this.builder,
    this.fillsStage = true,
  });

  final String url;
  final Map<String, String> headers;
  final String semanticLabel;
  final VoidCallback? onPressed;

  /// Draws the photograph itself, for a page whose picture opens a viewer or
  /// is read with the account's permission. [url] then only names it. It tells
  /// the opening the file's size, and when it did not load.
  final Widget Function(BuildContext context, ValueChanged<Size> onSize,
      VoidCallback onFailed)? builder;

  /// False when [builder] shows its pictures whole, with ground beside them.
  /// Each of them then says itself where it lies ([KubusRailPicture]).
  final bool fillsStage;
}

/// Marks the square that stands alone on the page, with no picture behind it:
/// what it says then starts on the page's own edge.
class RecordSquareBare extends InheritedWidget {
  const RecordSquareBare({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RecordSquareBare>() != null;

  @override
  bool updateShouldNotify(RecordSquareBare oldWidget) => false;
}

/// Two equal opening actions. They share a row only when both labels, glyphs,
/// and button padding fit in their half of the available width.
class RecordOpeningActionPair extends StatelessWidget {
  const RecordOpeningActionPair({
    super.key,
    required this.first,
    required this.firstLabel,
    this.firstHasGlyph = true,
    this.second,
    this.secondLabel,
    this.secondHasGlyph = true,
  });

  final Widget first;
  final String firstLabel;
  final bool firstHasGlyph;
  final Widget? second;
  final String? secondLabel;
  final bool secondHasGlyph;

  double _requiredWidth(BuildContext context, String label, bool hasGlyph) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ) ??
        const TextStyle(fontSize: 17, fontWeight: FontWeight.w800);
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // A button of the pair: 8 beside its content and a 2 px side.
    final width = painter.width +
        2 * KubusSpace.s8 +
        (hasGlyph ? 24 + KubusSpace.s8 : 0) +
        4;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final secondAction = second;
    if (secondAction == null) {
      return SizedBox(width: double.infinity, child: first);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final secondText = secondLabel ?? '';
        final half = (constraints.maxWidth - KubusSpace.s13) / 2;
        final stacked =
            _requiredWidth(context, firstLabel, firstHasGlyph) > half ||
                _requiredWidth(context, secondText, secondHasGlyph) > half;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: double.infinity, child: first),
              const SizedBox(height: KubusSpace.s13),
              SizedBox(width: double.infinity, child: secondAction),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: KubusSpace.s13),
            Expanded(child: secondAction),
          ],
        );
      },
    );
  }
}

class RecordFact {
  const RecordFact({required this.label, required this.value});

  final String label;
  final Widget value;
}

/// The compact two-column fact block used in a record opening.
class RecordFactTable extends StatelessWidget {
  const RecordFactTable({super.key, required this.facts});

  final List<RecordFact> facts;

  @override
  Widget build(BuildContext context) {
    if (facts.isEmpty) return const SizedBox.shrink();
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final labelStyle = type.small.copyWith(color: colors.secondary);
    var labelWidth = 0.0;
    var widestWord = 0.0;
    for (final fact in facts) {
      widestWord = math.max(
          widestWord, kubusWidestWord(context, fact.label, labelStyle));
      final painter = TextPainter(
        text: TextSpan(text: fact.label, style: labelStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      labelWidth = math.max(labelWidth, painter.width).toDouble();
      painter.dispose();
    }
    // With large text on a narrow window the labels wrap, not the row; a
    // single word stays whole.
    final window = MediaQuery.sizeOf(context).width;
    if (window > 0) {
      labelWidth = math.min(labelWidth,
          math.max(window * .4, math.min(widestWord + 1, window * .6)));
    }
    final line = TextPainter(
      text: TextSpan(text: ' ', style: type.body),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final ascent =
        line.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    line.dispose();
    return _FactRows(
      gap: KubusSpace.s8,
      ascent: ascent,
      children: [
        for (final fact in facts)
          // Label and value stand on one baseline.
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                width: labelWidth,
                child: Text(fact.label, style: labelStyle),
              ),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: DefaultTextStyle(
                  style: type.body.copyWith(color: colors.ink),
                  child: fact.value,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Rows whose words stand evenly under each other. A link is taller than its
/// words (its target); the empty room above them reaches into the row before
/// instead of pushing the words down.
class _FactRows extends MultiChildRenderObjectWidget {
  const _FactRows({
    required this.gap,
    required this.ascent,
    required super.children,
  });

  final double gap;
  final double ascent;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFactRows(gap, ascent);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) =>
      (renderObject as _RenderFactRows).setMeasures(gap, ascent);
}

class _FactRowsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFactRows extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FactRowsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FactRowsParentData> {
  _RenderFactRows(this._gap, this._ascent);

  double _gap;
  double _ascent;

  void setMeasures(double gap, double ascent) {
    if (gap == _gap && ascent == _ascent) return;
    _gap = gap;
    _ascent = ascent;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FactRowsParentData) {
      child.parentData = _FactRowsParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final inner = BoxConstraints(minWidth: width, maxWidth: width);
    var wordsEnd = 0.0;
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(inner, parentUsesSize: true);
      final baseline =
          child.getDistanceToBaseline(TextBaseline.alphabetic) ?? _ascent;
      final room = math.max(0.0, baseline - _ascent);
      final top = child == firstChild ? 0.0 : wordsEnd + _gap - room;
      (child.parentData! as _FactRowsParentData).offset =
          Offset(0, math.max(0, top));
      height = math.max(height, math.max(0, top) + child.size.height);
      wordsEnd = math.max(0, top) + child.size.height - room;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeMaxIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) {
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      height += child.getMaxIntrinsicHeight(width);
      if (child != firstChild) height += _gap;
    }
    return height;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToFirstActualBaseline(baseline);

  /// Where a link's empty room lies over the row above, the words of that row
  /// answer first.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as _FactRowsParentData).offset,
        position: position,
        hitTest: (result, transformed) =>
            child!.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// A record's place and the way to the map, written the same on every page:
/// beside each other where both fit on one line, else under each other.
class RecordPlace extends StatelessWidget {
  const RecordPlace({
    super.key,
    required this.label,
    this.onOpenPlace,
    this.onOpenPlaceKey,
    this.mapLink,
    this.asFact = false,
  });

  /// In the table of facts the place is written like the other facts; beside
  /// the square it is the quieter line under the time.
  final bool asFact;

  final String label;
  final VoidCallback? onOpenPlace;
  final Key? onOpenPlaceKey;
  final Widget Function(bool beside)? mapLink;

  @override
  Widget build(BuildContext context) {
    final value = label.trim();
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final link = mapLink;
    final place = value.isEmpty
        ? null
        : onOpenPlace == null
            ? Text(
                value,
                style: asFact
                    ? type.body.copyWith(color: colors.ink)
                    : type.small.copyWith(color: colors.secondary),
              )
            : TextButton(
                key: onOpenPlaceKey,
                onPressed: onOpenPlace,
                style: TextButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 44),
                  textStyle: (asFact ? type.body : type.small).copyWith(
                    decoration: TextDecoration.underline,
                  ),
                  foregroundColor: colors.active,
                ),
                child: Text(value),
              );
    if (place != null && link != null) {
      return PlaceWithMapLink(
        words: value,
        small: !asFact,
        place: place,
        link: link,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (place != null) place,
        if (link != null) link(false),
      ],
    );
  }
}

/// Shared record opening measures. Profile columns and the regular square come
/// from [ProfileOpeningGeometry]; artwork keeps its uncropped picture widths.
class RecordOpeningGeometry {
  const RecordOpeningGeometry._({
    required this.pageWidth,
    required this.pictureLeft,
    required this.pictureWidth,
    required this.pictureHeight,
    required this.squareLeft,
    required this.squareSize,
    required this.squareTop,
    required this.contentLeft,
    required this.personLeft,
    required this.floorHeight,
  });

  factory RecordOpeningGeometry.desktop({
    required double width,
    required double aspectRatio,
    required bool artwork,
  }) {
    final base = ProfileOpeningGeometry.desktop(
      width: width,
      coverRatio: artwork ? 16 / 9 : aspectRatio,
    );
    final ratio = _safeRatio(aspectRatio);
    final scale = base.coverWidth / ProfileOpeningGeometry.masterWidth;
    // A narrower picture keeps the right edge of the wide one: an upright one
    // starts beside the square, a nearly square one above it. On a tablet
    // those columns would leave a work smaller than on a phone, so there every
    // work starts at the window's edge.
    final tablet = width < KubusGrid.desktopFrom;
    final pictureLeft = !artwork || tablet || ratio >= 1.2
        ? 0.0
        : ratio < .9
            ? base.contentLeft
            : base.plateLeft;
    final pictureWidth = base.coverWidth - pictureLeft;
    final pictureHeight = artwork
        ? math
            .min(pictureWidth / ratio,
                ratio < .9 ? pictureWidth * 3 / 2 : double.infinity)
            .toDouble()
        : base.coverHeight;
    final floor = math.max(506 * scale, pictureHeight).toDouble();
    final squareSize = base.plate;
    final squareTop = !artwork
        ? pictureHeight - squareSize / 2
        : ratio < .9 && !tablet
            ? pictureHeight - squareSize
            : pictureHeight;
    return RecordOpeningGeometry._(
      pageWidth: base.pageWidth,
      pictureLeft: pictureLeft,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
      squareLeft: base.plateLeft,
      squareSize: squareSize,
      squareTop: squareTop,
      contentLeft: base.contentLeft,
      personLeft: base.personLeft,
      floorHeight: floor,
    );
  }

  factory RecordOpeningGeometry.phone({
    required double width,
    required double aspectRatio,
    required bool artwork,
  }) {
    final ratio = _safeRatio(aspectRatio);
    final base = ProfileOpeningGeometry.phone(
      width: width,
      coverRatio: artwork ? 16 / 9 : ratio,
    );
    // R77: a record keeps its file's shape, held between 4:3 and 16:9; the
    // taller window of a profile is not used.
    // A tall work is shown whole, 520 px high at most; it fills the width
    // instead where that would leave less than the page's margin beside it.
    final besideTall = (width - 520 * ratio) / 2;
    final pictureHeight = artwork
        ? (besideTall < KubusSpace.s21 ? width / ratio : 520.0)
        : width /
            ratio.clamp(ProfileOpeningGeometry.narrowestRatio,
                ProfileOpeningGeometry.widestRatio);
    return RecordOpeningGeometry._(
      pageWidth: width,
      pictureLeft: 0,
      pictureWidth: width,
      pictureHeight: pictureHeight,
      squareLeft: base.plateLeft,
      squareSize: base.plate,
      squareTop: artwork ? pictureHeight : pictureHeight - base.plate / 2,
      contentLeft: base.plateLeft,
      personLeft: base.plateLeft + base.plate + 13,
      floorHeight: pictureHeight,
    );
  }

  static double _safeRatio(double value) =>
      value.isFinite && value > 0 ? value : 16 / 9;

  final double pageWidth;
  final double pictureLeft;
  final double pictureWidth;
  final double pictureHeight;
  final double squareLeft;
  final double squareSize;
  final double squareTop;
  final double contentLeft;
  final double personLeft;
  final double floorHeight;

  /// From this width the record page has its desktop columns.
  static const double desktopFrom = 760;

  /// Room the desktop columns keep right of the side column and the content.
  double get endMargin =>
      40 * pictureRight / ProfileOpeningGeometry.masterWidth;

  double get pictureRight => pictureLeft + pictureWidth;
  double get pictureBottom => pictureHeight;
}

class RecordOpening extends StatefulWidget {
  const RecordOpening({
    super.key,
    this.picture,
    this.initialAspectRatio = 16 / 9,
    this.keepsShape = false,
    this.pictureFallback,
    this.square,
    this.showBareSquare = true,
    this.squareCaption = false,
    this.pictureFrame,
    this.beside,
    this.squarePosition = RecordSquarePosition.overPicture,
    this.artwork = false,
    this.artworkFallback,
    required this.kindLine,
    required this.name,
    this.nameTextKey,
    this.nameSemanticsKey,
    this.lineUnderName,
    this.lineUnderNameForPhoto,
    this.actions = const <Widget>[],
    this.description,
    this.facts = const <Widget>[],
    this.phoneFacts,
    this.phoneBareFacts,
    this.headTools = const <Widget>[],
    this.desktopTopContent,
    this.desktopBottomContent,
    this.balanceDesktopColumn = true,
    this.desktopFloorInset = 0,
    this.phoneHeadTools,
    this.phoneTextBesideSquare,
    this.phoneBareText,
    this.pictureCaption,
    this.captionCreditsRecord = false,
    this.below,
  });

  final RecordOpeningPicture? picture;
  final double initialAspectRatio;

  /// The frame stays [initialAspectRatio] whatever the file's own shape.
  final bool keepsShape;

  /// Drawn in the picture's frame when its address is absent or fails.
  final Widget? pictureFallback;

  /// Null only on an artwork without a place.
  final Widget? square;

  /// A desktop word post has no hanging square when it has no picture.
  final bool showBareSquare;

  /// The artwork's square carries its own words under it, so only its width
  /// is set.
  final bool squareCaption;

  /// Artwork only: what stands around the picture, or around its drawing, and
  /// may grow under it.
  final Widget Function(Widget picture)? pictureFrame;

  /// Artwork, desktop: what stands beside the square, from the content edge.
  final Widget? beside;
  final RecordSquarePosition squarePosition;
  final bool artwork;
  final Widget? artworkFallback;
  final Widget kindLine;
  final String name;
  final Key? nameTextKey;
  final Key? nameSemanticsKey;
  final Widget? lineUnderName;
  final Widget? Function(bool phonePlaceIsShown)? lineUnderNameForPhoto;
  final List<Widget> actions;
  final Widget? description;
  final List<Widget> facts;
  final List<Widget>? phoneFacts;

  /// Set on a page whose [phoneTextBesideSquare] only repeats what follows:
  /// on a phone without a photograph the name then comes right under the
  /// square, and these facts replace that text.
  final List<Widget>? phoneBareFacts;
  final List<Widget> headTools;
  final Widget? desktopTopContent;
  final Widget? desktopBottomContent;
  final bool balanceDesktopColumn;
  final double desktopFloorInset;
  final List<Widget>? phoneHeadTools;
  final Widget? phoneTextBesideSquare;

  /// On a phone without a photograph, or with one that failed: what stands
  /// under the square in place of [phoneTextBesideSquare].
  final Widget? phoneBareText;
  final Widget? pictureCaption;

  /// The caption names the source of the whole record, not of the picture
  /// alone, so it stays when the picture fails.
  final bool captionCreditsRecord;
  final Widget? below;

  @override
  State<RecordOpening> createState() => _RecordOpeningState();
}

class _RecordOpeningState extends State<RecordOpening> with FirstHeightAtWidth {
  double _ratio = 16 / 9;
  bool _failed = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _ratio = widget.initialAspectRatio;
  }

  @override
  void didUpdateWidget(covariant RecordOpening oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.picture?.url != widget.picture?.url ||
        oldWidget.initialAspectRatio != widget.initialAspectRatio ||
        !mapEquals(oldWidget.picture?.headers, widget.picture?.headers)) {
      _ratio = widget.initialAspectRatio;
      _failed = false;
      _attempt = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _tellPage());
    }
  }

  void _tellPage() {
    if (!mounted) return;
    RecordColumns.pictureFailedOf(context)?.value = _failed;
  }

  void _reportSize(Size size) {
    if (!mounted || _failed || size.width <= 0 || size.height <= 0) return;
    if (widget.keepsShape) return;
    final ratio = size.width / size.height;
    if (!ratio.isFinite || (_ratio - ratio).abs() < .001) return;
    setState(() => _ratio = ratio);
  }

  void _reportFailure(int attempt) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && attempt == _attempt && !_failed) {
        setState(() => _failed = true);
        _tellPage();
      }
    });
  }

  void _retryPicture() {
    setState(() {
      _failed = false;
      _ratio = widget.initialAspectRatio;
      _attempt++;
    });
    _tellPage();
  }

  bool get _showsCaption =>
      widget.pictureCaption != null &&
      (_hasPicture || (_failed && widget.captionCreditsRecord));

  bool get _hasPicture =>
      widget.picture != null &&
      widget.picture!.url.trim().isNotEmpty &&
      !_failed;

  bool get _hasOpeningArt => _hasPicture || widget.pictureFallback != null;

  RecordOpeningGeometry _geometry(double width) =>
      width >= RecordOpeningGeometry.desktopFrom
          ? RecordOpeningGeometry.desktop(
              width: width,
              aspectRatio: _ratio,
              artwork: widget.artwork,
            )
          : RecordOpeningGeometry.phone(
              width: width,
              aspectRatio: _ratio,
              artwork: widget.artwork,
            );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (width >= RecordOpeningGeometry.desktopFrom) {
            return widget.artwork
                ? _artworkDesktop(context, _geometry(width))
                : _desktop(context, _geometry(width));
          }
          return widget.artwork
              ? _artworkPhone(context, width, _geometry(width))
              : _phone(context, width, _geometry(width));
        },
      );

  Widget _picture(BuildContext context, RecordOpeningGeometry geometry) {
    final picture = widget.picture!;
    final attempt = _attempt;
    final colors = KubusFamilyColors.of(context);
    if (picture.builder case final builder?) {
      const key = ValueKey<String>('record-opening-picture');
      final child = KeyedSubtree(
        key: ValueKey<int>(attempt),
        child: builder(context, _reportSize, () => _reportFailure(attempt)),
      );
      return picture.fillsStage
          ? KubusRailPicture(key: key, child: child)
          : KeyedSubtree(key: key, child: child);
    }
    Widget image = KubusCachedImage(
      key: ValueKey<int>(attempt),
      imageUrl: picture.url,
      headers: picture.headers,
      width: geometry.pictureWidth,
      height: geometry.pictureHeight,
      fit: widget.artwork ? BoxFit.contain : BoxFit.cover,
      alignment: widget.artwork ? Alignment.center : const Alignment(0, -.3),
      semanticLabel: picture.semanticLabel,
      onImageDimensions: _reportSize,
      placeholderBuilder: (_) => ColoredBox(color: colors.ground),
      errorBuilder: (_, __, ___) {
        _reportFailure(attempt);
        return const SizedBox.shrink();
      },
    );
    if (picture.onPressed != null) {
      image = Semantics(
        button: true,
        label: picture.semanticLabel,
        child: GestureDetector(onTap: picture.onPressed, child: image),
      );
    }
    return KubusRailPicture(
      key: const ValueKey<String>('record-opening-picture'),
      child: image,
    );
  }

  Widget _openingPicture(BuildContext context, RecordOpeningGeometry geometry) {
    if (_hasPicture) return _picture(context, geometry);
    return KubusRailPicture(
      key: const ValueKey<String>('record-opening-picture'),
      photograph: false,
      child: Semantics(
        image: true,
        label: widget.picture?.semanticLabel ?? widget.name,
        child: widget.pictureFallback!,
      ),
    );
  }

  Widget _square(BuildContext context, double side,
      {required Key key, bool overlapsPicture = false}) {
    final child = ColoredBox(
      color: KubusFamilyColors.of(context).ground,
      child: widget.squareCaption
          ? SizedBox(width: side, child: widget.square)
          : SizedBox.square(dimension: side, child: widget.square),
    );
    if (!overlapsPicture) return KeyedSubtree(key: key, child: child);
    return SizedBox.square(
      key: key,
      dimension: side,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _RecordSquareKeyline(
                  KubusFamilyColors.of(context).ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _failedPhotoMessage(BuildContext context) {
    if (!_failed) return const SizedBox.shrink();
    return ProgrammeLoadFailure(
      message: AppLocalizations.of(context)!.stateReadFailedTitle,
      onRetry: _retryPicture,
    );
  }

  Widget _topHeader(BuildContext context, {required bool desktop}) {
    final onPhone = widget.lineUnderNameForPhoto;
    final lineUnderName = desktop || onPhone == null
        ? widget.lineUnderName
        : onPhone(_hasOpeningArt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        widget.kindLine,
        const SizedBox(height: KubusSpace.s8),
        ProgrammeRecordName(
          widget.name,
          desktop: desktop,
          textKey: widget.nameTextKey,
          semanticsKey: widget.nameSemanticsKey,
          size: desktop ? 44 : 34,
        ),
        if (lineUnderName != null) ...[
          const SizedBox(height: KubusSpace.s8),
          lineUnderName,
        ],
        if (widget.actions.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < widget.actions.length; index++) ...[
                if (index > 0) const SizedBox(height: KubusSpace.s13),
                widget.actions[index],
              ],
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> get _phoneFacts =>
      (_hasOpeningArt ? null : widget.phoneBareFacts) ??
      widget.phoneFacts ??
      widget.facts;

  Widget _lowerHeader(BuildContext context, {bool phone = false}) {
    final type = KubusFamilyType.of(context);
    final facts = phone ? _phoneFacts : widget.facts;
    if (widget.description == null && facts.isEmpty && !_failed) {
      return const SizedBox.shrink();
    }
    return Column(
      key: const ValueKey<String>('record-opening-lower-details'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.description != null)
          DefaultTextStyle(style: type.lede, child: widget.description!),
        if (facts.isNotEmpty) ...[
          if (widget.description != null)
            SizedBox(height: phone ? KubusSpace.s13 : KubusSpace.s21),
          Column(
            key: const ValueKey<String>('record-opening-facts'),
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: facts,
          ),
        ],
        if (_failed) ...[
          if (widget.description != null || facts.isNotEmpty)
            const SizedBox(height: KubusSpace.s13),
          _failedPhotoMessage(context),
        ],
      ],
    );
  }

  Widget _phoneHeader(BuildContext context, {bool withTop = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (withTop) _topHeader(context, desktop: false),
        if (widget.description != null ||
            _phoneFacts.isNotEmpty ||
            _failed) ...[
          const SizedBox(height: KubusSpace.s21),
          _lowerHeader(context, phone: true),
        ],
      ],
    );
  }

  Widget _desktop(BuildContext context, RecordOpeningGeometry geometry) {
    final scale = geometry.squareSize / 254;
    final hasPicture = _hasOpeningArt;
    final floor = geometry.floorHeight + widget.desktopFloorInset * scale;
    // Without a photograph the square takes the large place, but never the
    // side column's room.
    final emptySide = math
        .min(437 * scale,
            geometry.personLeft - geometry.contentLeft - KubusSpace.s21)
        .toDouble();
    // On the page's own ground the tools are flat: no block.
    final head = _headTools(context, onPicture: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: EdgeInsets.only(
                left: geometry.personLeft,
                right: 40 * scale,
              ),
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
                balance: widget.balanceDesktopColumn,
                children: [
                  widget.desktopTopContent ??
                      _topHeader(context, desktop: true),
                  widget.desktopBottomContent ?? _lowerHeader(context),
                ],
              ),
            ),
            if (hasPicture)
              Positioned(
                left: geometry.pictureLeft,
                top: 0,
                width: geometry.pictureWidth,
                height: geometry.pictureHeight,
                child: _openingPicture(context, geometry),
              ),
            if (hasPicture && widget.square != null)
              Positioned(
                left: geometry.squareLeft,
                top: geometry.squareTop,
                // Chapter words under the opening keep clear of it.
                child: KeyedSubtree(
                  key: RecordColumns.maybeOf(context)?.squareKey,
                  child: _square(
                    context,
                    geometry.squareSize,
                    key: const ValueKey<String>('record-opening-square'),
                    overlapsPicture: widget.squarePosition ==
                        RecordSquarePosition.overPicture,
                  ),
                ),
              ),
            if (!hasPicture && widget.showBareSquare)
              Positioned(
                left: geometry.contentLeft,
                top: floor - 34 * scale - emptySide,
                child: RecordSquareBare(
                  child: _square(
                    context,
                    emptySide,
                    key: const ValueKey<String>('record-opening-square'),
                  ),
                ),
              ),
            if (head != null)
              Positioned(
                top: KubusStatusGround.clear(context, 34 * scale),
                right: 40 * scale,
                child: head,
              ),
          ],
        ),
        if (_showsCaption)
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              geometry.contentLeft,
              KubusSpace.s13,
              40 * scale,
              0,
            ),
            child: widget.pictureCaption,
          ),
        if (widget.below != null)
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              geometry.contentLeft,
              0,
              40 * scale,
              0,
            ),
            child: GapAboveIfAny(
              gap: KubusSpace.s55 * scale,
              child: widget.below,
            ),
          ),
      ],
    );
  }

  /// The smallest square that stands alone in the large place.
  static const double _leastBareSide = 200;

  /// The large drawing of an artwork without a photograph: as wide as the page,
  /// but in a low window no larger than leaves the kind and the name above the
  /// island.
  double _bareSide(double width, double gutter, {required double under}) {
    final full = math.max(0.0, width - 2 * gutter);
    return math.min(
        full, math.max(_leastBareSide, firstHeightAt(width) - under));
  }

  Widget _phone(
      BuildContext context, double width, RecordOpeningGeometry geometry) {
    final hasPicture = _hasOpeningArt;
    final gutter = math.min(21.0, width / 2).toDouble();
    final toolsTop = KubusStatusGround.clear(context, KubusSpace.s34);
    final head = _headTools(
      context,
      onPicture: hasPicture,
      tools: widget.phoneHeadTools,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            if (hasPicture)
              ..._phonePicture(context, gutter, geometry)
            else
              _phoneBare(
                  context, width, gutter, toolsTop + 48 + KubusSpace.s21),
            if (head != null)
              // In one line with Back.
              Positioned(
                top: toolsTop,
                right: gutter,
                child: head,
              ),
          ],
        ),
        if (hasPicture) ...[
          if (_showsCaption)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: widget.pictureCaption,
            ),
          const SizedBox(height: KubusSpace.s34),
        ],
        Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: _phoneHeader(context, withTop: hasPicture),
        ),
        if (widget.below != null)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: GapAboveIfAny(gap: KubusSpace.s55, child: widget.below),
          ),
      ],
    );
  }

  /// Without a photograph the square takes the large place: as wide as the
  /// page, but no larger than leaves the name and the actions above the island.
  Widget _phoneBare(
      BuildContext context, double width, double gutter, double top) {
    final column = math.max(0.0, width - 2 * gutter);
    final least = math.min(_leastBareSide, column);
    return FirstViewColumn(
      top: top,
      end: firstHeightAt(width) - KubusIslandMetrics.slot(context),
      inset: gutter,
      steps: [
        (gaps: const [0, KubusSpace.s21], least: least, most: column),
      ],
      square: RecordSquareBare(
        child: LayoutBuilder(
          builder: (context, square) => _square(
            context,
            square.maxWidth,
            key: const ValueKey<String>('record-opening-square'),
          ),
        ),
      ),
      parts: [
        GapAboveIfAny(
          gap: KubusSpace.s13,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.phoneBareText case final text?)
                text
              else if (widget.phoneTextBesideSquare case final text?
                  when widget.phoneBareFacts == null)
                text,
              if (_showsCaption) widget.pictureCaption!,
            ],
          ),
        ),
        _topHeader(context, desktop: false),
      ],
    );
  }

  List<Widget> _phonePicture(BuildContext context, double gutter,
          RecordOpeningGeometry geometry) =>
      [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: geometry.squareLeft + geometry.squareSize,
              height: math.max(geometry.pictureBottom,
                  geometry.squareTop + geometry.squareSize),
            ),
            Expanded(
              child: widget.phoneTextBesideSquare == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: KubusSpace.s13,
                        end: gutter,
                        top: geometry.pictureBottom + KubusSpace.s13,
                      ),
                      child: widget.phoneTextBesideSquare!,
                    ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          top: 0,
          width: geometry.pictureWidth,
          height: geometry.pictureHeight,
          child: _openingPicture(context, geometry),
        ),
        Positioned(
          left: geometry.squareLeft,
          top: geometry.squareTop,
          child: _square(
            context,
            geometry.squareSize,
            key: const ValueKey<String>('record-opening-square'),
            overlapsPicture:
                widget.squarePosition == RecordSquarePosition.overPicture,
          ),
        ),
      ];

  Widget? _headTools(
    BuildContext context, {
    required bool onPicture,
    List<Widget>? tools,
  }) {
    final children = tools ?? widget.headTools;
    if (children.isEmpty) return null;
    // One size for every tool: a menu button is only 40 px in a desktop
    // browser, and its plate would be smaller than the one beside it.
    Widget tool(Widget child) => ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(widthFactor: 1, heightFactor: 1, child: child),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < children.length; index++) ...[
          // Two plates with their blocks stand as far apart as on a profile.
          if (index > 0)
            SizedBox(width: onPicture ? KubusSpace.s21 : KubusSpace.s8),
          if (onPicture)
            KubusOffsetBlock(child: tool(children[index]))
          else
            tool(children[index]),
        ],
      ],
    );
  }
}

/// The side column: the name group and the group of words share the free height,
/// so that the last line stands on the picture's lower edge. The two are never
/// closer than 34, and half of a large free height goes above the name. It asks
/// no intrinsic sizes, which a folded description cannot give.
class _OpeningColumn extends MultiChildRenderObjectWidget {
  const _OpeningColumn({
    required this.floor,
    required this.top,
    this.balance = true,
    required super.children,
  });

  final double floor;
  final double top;
  final bool balance;

  @override
  _RenderOpeningColumn createRenderObject(BuildContext context) =>
      _RenderOpeningColumn(floor, top, balance);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderOpeningColumn renderObject,
  ) =>
      renderObject.update(floor, top, balance);
}

class _OpeningColumnParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderOpeningColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _OpeningColumnParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _OpeningColumnParentData> {
  _RenderOpeningColumn(this._floor, this._top, this._balance);

  double _floor;
  double _top;
  bool _balance;

  static const double _minGap = KubusSpace.s34;

  void update(double floor, double top, bool balance) {
    if (floor == _floor && top == _top && balance == _balance) return;
    _floor = floor;
    _top = top;
    _balance = balance;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _OpeningColumnParentData) {
      child.parentData = _OpeningColumnParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final inner = BoxConstraints(maxWidth: width);
    final head = firstChild!..layout(inner, parentUsesSize: true);
    final words = lastChild!..layout(inner, parentUsesSize: true);
    final free = _floor - _top - head.size.height - words.size.height;
    var headTop = _top;
    var wordsTop = _floor - words.size.height;
    if (free < _minGap) {
      wordsTop = headTop + head.size.height + _minGap;
    } else if (_balance && free > 120) {
      headTop += (free - 89) / 2;
    }
    (head.parentData! as _OpeningColumnParentData).offset = Offset(0, headTop);
    (words.parentData! as _OpeningColumnParentData).offset =
        Offset(0, wordsTop);
    size = constraints.constrain(
      Size(width, math.max(_floor, wordsTop + words.size.height)),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

class _RecordSquareKeyline extends CustomPainter {
  const _RecordSquareKeyline(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    // Open below: a closed rectangle would rule a line through the square.
    canvas.drawPath(
      Path()
        ..moveTo(0.5, size.height / 2)
        ..lineTo(0.5, 0.5)
        ..lineTo(size.width - 0.5, 0.5)
        ..lineTo(size.width - 0.5, size.height / 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RecordSquareKeyline oldDelegate) =>
      oldDelegate.color != color;
}
