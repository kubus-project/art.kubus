import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/family_picture_variant.dart';
import '../../utils/kubus_family_tokens.dart';
import '../inline_loading.dart';
import 'kubus_family_brand.dart';
import 'kubus_cached_image.dart';
import 'kubus_pressable.dart';
import 'kubus_stock_icon.dart';

enum ArtworkWallState { ready, pending, failed }

/// One work on the wall. Give only public or permitted data: a denied work is
/// left out of the list, never passed as a state.
class ArtworkWallItem {
  const ArtworkWallItem({
    required this.id,
    this.title = '',
    this.credit,
    this.imageUrl,
    this.aspectRatio,
    this.state = ArtworkWallState.ready,
    this.onOpen,
    this.onRetry,
    this.below,
    this.contentBuilder,
  });

  final String id;
  final String title;

  /// The artist or maker line. Left out when blank.
  final String? credit;

  /// Null or blank shows the work's own default drawing.
  final String? imageUrl;

  /// Width over height, when it is known.
  final double? aspectRatio;
  final ArtworkWallState state;

  /// Opens the work. In selection mode it toggles the choice.
  final VoidCallback? onOpen;

  /// For [ArtworkWallState.failed].
  final VoidCallback? onRetry;

  /// Extra controls or facts under the caption (a menu, likes).
  final Widget? below;

  /// Optional complete tile for callers that need private media or a
  /// purpose-built action tile. The wall still owns its columns and order.
  final Widget Function(BuildContext context, double width)? contentBuilder;
}

/// The wall's record-specific default picture, shared by other Studio rows.
/// The record id and the active theme choose the same family drawing wherever
/// that work appears.
class ArtworkWallDrawing extends StatelessWidget {
  const ArtworkWallDrawing({
    super.key,
    required this.recordId,
    this.width,
    this.height,
  });

  final String recordId;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).brightness.name;
    return SvgPicture.asset(
      'assets/programme_covers/artwork-${familyPictureVariant(recordId)}'
      '-gallery-$theme.svg',
      key: ValueKey<String>('artwork-wall-drawing:$recordId:$theme'),
      width: width,
      height: height,
      excludeFromSemantics: true,
    );
  }
}

/// The one staggered gallery of the family (R42): columns of works that step
/// down to the right under a falling word. On a phone the left column starts
/// lower than the right one.
///
/// It draws no heading and no empty text; those belong to the page.
///
/// The rows are not built lazily: columns of their own heights would need a
/// sliver of their own. Instead each picture is decoded no larger than shown.
/// In a lazy list the wall is kept alive, so it neither rises again nor
/// forgets how far "Show more" opened it.
class ArtworkWall extends StatefulWidget {
  const ArtworkWall({
    super.key,
    required this.items,
    this.selected,
    this.pageSize = 12,
    this.onShowMore,
    this.riseToRight = false,
    this.maxColumns,
    this.tileRatio,
    this.step = columnStep,
    this.rowGap = KubusSpace.s21,
    this.phoneFalls = false,
    this.profileLayout = false,
  }) : assert(pageSize > 0);

  /// Fewer columns than the width would hold.
  final int? maxColumns;

  /// One width over height for every picture, filled and uncapped.
  final double? tileRatio;

  /// How much lower each column starts than the one before it.
  final double step;

  /// Between a work and the next one under it.
  final double rowGap;

  /// On a phone the right column stands lower, under a word that falls to it.
  final bool phoneFalls;

  final List<ArtworkWallItem> items;

  /// Non-null turns the wall into a selection control.
  final Set<String>? selected;
  final int pageSize;

  /// Starts the left column lowest and raises each next column by 34 px.
  /// Other walls keep the shared R42 falling-word geometry by default.
  final bool riseToRight;

  /// Uses the profile drawing's equal 4:5 cells, centered rows and measured
  /// row-to-row steps.
  final bool profileLayout;

  /// Told how many works are shown after "Show more", so a caller that resolves
  /// works one by one can ask for only those.
  final ValueChanged<int>? onShowMore;

  /// The left column's lead on a phone: its top is that much under the right's.
  static const double phoneStep = 55;
  static const double columnStep = KubusSpace.s21;

  /// With large letters a column needs as much more room as its words do: one
  /// column on a phone, two on a wide page.
  static int columnsFor(double width, {double textScale = 1}) {
    if (textScale >= 1.5) return columnsFor(width / textScale);
    if (width >= 740) return 4;
    if (width >= 530) return 3;
    if (width >= 260) return 2;
    return 1;
  }

  /// How far under the wall's top column [column] starts.
  static double offsetFor(
    int column, {
    required int columns,
    double step = columnStep,
    bool phoneFalls = false,
  }) {
    if (columns < 2) return 0;
    if (columns == 2) return (column == 0) == phoneFalls ? 0 : phoneStep;
    return column * step;
  }

  @override
  State<ArtworkWall> createState() => _ArtworkWallState();
}

class _ArtworkWallState extends State<ArtworkWall>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late int _limit = widget.pageSize;

  /// Works that have already arrived: a new column count does not replay it.
  final Set<String> _arrived = <String>{};

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final shown = math.min(_limit, widget.items.length).toInt();
    return LayoutBuilder(builder: (context, constraints) {
      if (widget.profileLayout) {
        return _profileLayout(context, constraints, shown);
      }
      final fitting = ArtworkWall.columnsFor(
        constraints.maxWidth,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      );
      final columns = math.min(fitting, widget.maxColumns ?? fitting);
      final gap = constraints.maxWidth >= 530 ? KubusSpace.s21 : KubusSpace.s13;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      // A single work stands at the top, with no step for a missing neighbour.
      final stepped = shown > 1 ? columns : 1;
      final risingColumns = math.min(shown, columns).toInt();
      final wall = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var column = 0; column < columns; column++) ...[
            if (column > 0) SizedBox(width: gap),
            SizedBox(
              key: ValueKey<String>('artwork-wall-column-$column'),
              width: width,
              child: Padding(
                padding: EdgeInsets.only(
                  top: widget.riseToRight
                      ? math.max(0, risingColumns - column - 1).toDouble() *
                          KubusSpace.s34
                      : ArtworkWall.offsetFor(
                          column,
                          columns: stepped,
                          step: widget.step,
                          phoneFalls: widget.phoneFalls,
                        ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = column; i < shown; i += columns)
                      Padding(
                        key: ValueKey('wall:${widget.items[i].id}'),
                        padding: EdgeInsets.only(
                            top: i == column ? 0 : widget.rowGap),
                        // Read and tabbed in the order given, not by column.
                        child: FocusTraversalOrder(
                          order: NumericFocusOrder(i.toDouble()),
                          child: Semantics(
                            container: true,
                            explicitChildNodes: true,
                            sortKey: OrdinalSortKey(i.toDouble()),
                            child: _Arrive(
                              // The first screen is about two rows.
                              order: i < columns * 2 ? i : null,
                              id: widget.items[i].id,
                              arrived: _arrived,
                              child: _WallTile(
                                item: widget.items[i],
                                width: width,
                                ratio: widget.tileRatio,
                                selected: widget.selected
                                    ?.contains(widget.items[i].id),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Semantics(
                container: true, explicitChildNodes: true, child: wall),
          ),
          if (widget.items.length > shown) ...[
            const SizedBox(height: KubusSpace.s21),
            _WallLink(
              label: AppLocalizations.of(context)!.galleryMore,
              onPressed: () {
                setState(() => _limit += widget.pageSize);
                widget.onShowMore?.call(math.min(_limit, widget.items.length));
              },
            ),
          ],
        ],
      );
    });
  }

  Widget _profileLayout(
    BuildContext context,
    BoxConstraints constraints,
    int shown,
  ) {
    // The profile wall receives only its content column. Wide R76 boards give
    // this column at least 700 px; below the page breakpoint it is capped at
    // 492 px inside the 534 px reading measure.
    final desktop = constraints.maxWidth >= 600;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    var columns = profileColumnsFor(shown, desktop: desktop);
    if (textScale >= 1.5) {
      columns = math.min(
        columns,
        ArtworkWall.columnsFor(constraints.maxWidth, textScale: textScale),
      );
    }
    // R76.4: four beside each other only where four columns fit.
    if (columns == 4 && shown > 4) {
      columns = math.min(columns, ArtworkWall.columnsFor(constraints.maxWidth));
    }
    final l10n = AppLocalizations.of(context)!;
    final availableWidth = constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : MediaQuery.sizeOf(context).width;
    final tileWidth = (availableWidth -
            (desktop ? KubusSpace.s21 : KubusSpace.s13) * (columns - 1)) /
        columns;
    final items = <Widget>[
      for (var index = 0; index < shown; index++)
        KeyedSubtree(
          key: ValueKey<String>('wall:${widget.items[index].id}'),
          child: FocusTraversalOrder(
            order: NumericFocusOrder(index.toDouble()),
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: OrdinalSortKey(index.toDouble()),
              child: _Arrive(
                order: index < columns * 2 ? index : null,
                id: widget.items[index].id,
                arrived: _arrived,
                child: _WallTile(
                  item: widget.items[index],
                  width: tileWidth,
                  ratio: 4 / 5,
                  selected: widget.selected?.contains(widget.items[index].id),
                ),
              ),
            ),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: _ProfileArtworkLayout(
            desktop: desktop,
            columns: columns,
            children: items,
          ),
        ),
        if (widget.items.length > shown) ...[
          const SizedBox(height: KubusSpace.s21),
          _WallLink(
            label: l10n.galleryMore,
            onPressed: () {
              setState(() => _limit += widget.pageSize);
              widget.onShowMore?.call(math.min(_limit, widget.items.length));
            },
          ),
        ],
      ],
    );
  }
}

int profileColumnsFor(int count, {required bool desktop}) {
  if (!desktop) return 2;
  if (count <= 4) return count < 2 ? 2 : count;
  if (count == 7) return 4;
  return 3;
}

class _ProfileArtworkLayout extends MultiChildRenderObjectWidget {
  const _ProfileArtworkLayout({
    required this.desktop,
    required this.columns,
    required super.children,
  });

  final bool desktop;
  final int columns;

  @override
  _RenderProfileArtworkLayout createRenderObject(BuildContext context) =>
      _RenderProfileArtworkLayout(desktop: desktop, columns: columns);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderProfileArtworkLayout renderObject,
  ) {
    renderObject
      ..desktop = desktop
      ..columns = columns;
  }
}

class _ProfileArtworkParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderProfileArtworkLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ProfileArtworkParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ProfileArtworkParentData> {
  _RenderProfileArtworkLayout({required bool desktop, required int columns})
      : _desktop = desktop,
        _columns = columns;

  bool _desktop;
  int _columns;

  bool get desktop => _desktop;
  set desktop(bool value) {
    if (_desktop == value) return;
    _desktop = value;
    markNeedsLayout();
  }

  int get columns => _columns;
  set columns(int value) {
    if (_columns == value) return;
    _columns = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ProfileArtworkParentData) {
      child.parentData = _ProfileArtworkParentData();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = constraints.maxWidth;
    if (!width.isFinite) return constraints.constrain(Size.zero);
    final gap = _desktop ? KubusSpace.s21 : KubusSpace.s13;
    final tileWidth = (width - gap * (_columns - 1)) / _columns;
    final heights = <double>[];
    RenderBox? child = firstChild;
    while (child != null) {
      heights.add(
        child.getDryLayout(BoxConstraints.tightFor(width: tileWidth)).height,
      );
      child = childAfter(child);
    }
    return constraints.constrain(
      Size(width, _profileLayoutHeight(heights, _desktop, _columns)),
    );
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    if (!width.isFinite) {
      size = constraints.constrain(Size.zero);
      return;
    }
    final gap = _desktop ? KubusSpace.s21 : KubusSpace.s13;
    final tileWidth = (width - gap * (_columns - 1)) / _columns;
    final heights = <double>[];
    RenderBox? child = firstChild;
    while (child != null) {
      child.layout(BoxConstraints.tightFor(width: tileWidth),
          parentUsesSize: true);
      heights.add(child.size.height);
      child = childAfter(child);
    }
    child = firstChild;
    var rowStart = 0;
    var end = 0.0;
    var previous = <double>[];
    while (child != null) {
      final rowCount = math.min(_columns, heights.length - rowStart).toInt();
      final shift = (_columns - rowCount) / 2;
      final rowBottoms = <double>[];
      for (var column = 0; column < rowCount; column++) {
        final k = column + shift;
        final top = (rowStart == 0
                ? (_desktop ? 34.0 : 55.0) * k
                : math.max(previous[k.floor()], previous[k.ceil()]) +
                    (_desktop ? 34 : 21))
            .toDouble();
        final tile = child!;
        final data = tile.parentData! as _ProfileArtworkParentData;
        data.offset = Offset(k * (tileWidth + gap), top);
        final bottom = top + tile.size.height;
        rowBottoms.add(bottom);
        end = math.max(end, bottom).toDouble();
        child = childAfter(tile);
      }
      rowStart += _columns;
      previous = rowBottoms;
    }
    size = constraints.constrain(Size(width, end));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

double _profileLayoutHeight(List<double> heights, bool desktop, int columns) {
  var rowStart = 0;
  var end = 0.0;
  var previous = <double>[];
  while (rowStart < heights.length) {
    final rowCount = math.min(columns, heights.length - rowStart).toInt();
    final shift = (columns - rowCount) / 2;
    final rowBottoms = <double>[];
    for (var column = 0; column < rowCount; column++) {
      final k = column + shift;
      final top = (rowStart == 0
              ? (desktop ? 34.0 : 55.0) * k
              : math.max(previous[k.floor()], previous[k.ceil()]) +
                  (desktop ? 34 : 21))
          .toDouble();
      final bottom = top + heights[rowStart + column];
      rowBottoms.add(bottom);
      end = math.max(end, bottom).toDouble();
    }
    rowStart += columns;
    previous = rowBottoms;
  }
  return end;
}

/// An 8 px rise in 180 ms, once per work, each 40 ms after the one before.
/// With reduced motion the work simply stands there.
class _Arrive extends StatefulWidget {
  const _Arrive(
      {required this.order,
      required this.id,
      required this.arrived,
      required this.child});

  /// Null does not move.
  final int? order;
  final String id;
  final Set<String> arrived;
  final Widget child;

  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> {
  static const int _step = 40;
  static const int _rise = 180;

  late final int? _order = widget.arrived.add(widget.id) ? widget.order : null;

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final moves = order != null && !MediaQuery.disableAnimationsOf(context);
    final total = moves ? order * _step + _rise : _rise;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: moves ? 0 : 1, end: 1),
      duration: moves ? Duration(milliseconds: total) : Duration.zero,
      curve: moves
          ? Interval(order * _step / total, 1, curve: Curves.easeOut)
          : Curves.linear,
      child: widget.child,
      builder: (context, v, child) =>
          Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child),
    );
  }
}

class _WallTile extends StatefulWidget {
  const _WallTile(
      {required this.item,
      required this.width,
      required this.selected,
      this.ratio});

  final double? ratio;
  final ArtworkWallItem item;
  final double width;
  final bool? selected;

  @override
  State<_WallTile> createState() => _WallTileState();
}

class _WallTileState extends State<_WallTile> {
  bool _mediaFailed = false;
  int _attempt = 0;

  static const double _maxHeight = 360;

  @override
  void didUpdateWidget(covariant _WallTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.imageUrl != widget.item.imageUrl) _mediaFailed = false;
  }

  double get _height {
    final fixed = widget.ratio;
    if (fixed != null) return widget.width / fixed;
    final ratio = widget.item.aspectRatio;
    return math.min(
      _maxHeight,
      ratio != null && ratio.isFinite && ratio > 0
          ? widget.width / ratio
          : widget.width * 1.2,
    );
  }

  Widget _drawing(BuildContext context) => ArtworkWallDrawing(
        recordId: widget.item.id,
        width: widget.width,
        height: _height,
      );

  Widget _picture(BuildContext context) {
    final url = widget.item.imageUrl?.trim() ?? '';
    if (url.isEmpty) return _drawing(context);
    final ground = ColoredBox(color: KubusFamilyColors.of(context).panel);
    return KubusCachedImage(
      key: ValueKey('$url#$_attempt'),
      imageUrl: url,
      width: widget.width,
      height: _height,
      fit: widget.ratio == null ? BoxFit.contain : BoxFit.cover,
      // A narrower picture keeps the column's edge and stands on its caption;
      // one that fills its cell is cut evenly.
      alignment: widget.ratio == null ? Alignment.bottomLeft : Alignment.center,
      decodeToDisplaySize: true,
      excludeFromSemantics: true,
      placeholderBuilder: (_) => ground,
      errorBuilder: (context, _, __) {
        if (!_mediaFailed) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _mediaFailed = true);
          });
        }
        return _drawing(context);
      },
    );
  }

  Widget _state(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final failed = widget.item.state == ArtworkWallState.failed;
    return Container(
      width: widget.width,
      constraints: BoxConstraints(minHeight: _height),
      color: KubusFamilyColors.of(context).panel,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(KubusSpace.s13),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Loading is only the small bar; the word is spoken.
          if (!failed)
            Semantics(
              label: l10n.commonLoading,
              child: InlineLoading(
                width: 34,
                height: 4,
                color: KubusFamilyColors.of(context).secondary,
                highlight: KubusFamilyColors.of(context).secondary,
              ),
            )
          else
            Text(l10n.commonFailedToLoadLabel,
                style: type.small, textAlign: TextAlign.center),
          if (failed && widget.item.onRetry != null)
            _WallLink(label: l10n.commonRetry, onPressed: widget.item.onRetry!),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final contentBuilder = item.contentBuilder;
    if (contentBuilder != null) return contentBuilder(context, widget.width);
    if (item.state != ArtworkWallState.ready) return _state(context);
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final title = item.title.trim();
    final credit = item.credit?.trim() ?? '';
    final selected = widget.selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusPressable(
          label: [
            title.isEmpty ? AppLocalizations.of(context)!.commonArtwork : title,
            if (credit.isNotEmpty) credit,
          ].join(', '),
          selected: selected,
          onPressed: item.onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: widget.width,
                height: _height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _picture(context),
                    if (selected != null)
                      Positioned.directional(
                        textDirection: Directionality.of(context),
                        top: KubusSpace.s8,
                        end: KubusSpace.s8,
                        width: KubusSpace.s21,
                        height: KubusSpace.s21,
                        child: DecoratedBox(
                          key: ValueKey('wall-choice:${item.id}:$selected'),
                          decoration: BoxDecoration(
                            color: selected ? colors.ink : colors.ground,
                            border: Border.all(color: colors.ink, width: 2),
                          ),
                          child: selected
                              ? KubusStockIcon(Icons.check,
                                  size: 15, color: colors.ground)
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
              if (title.isNotEmpty) ...[
                const SizedBox(height: KubusSpace.s8),
                KubusFamilyBrandText(title, style: type.rowTitle),
              ],
              if (credit.isNotEmpty)
                KubusFamilyBrandText(credit, style: type.small),
            ],
          ),
        ),
        if (_mediaFailed)
          _WallLink(
            label: AppLocalizations.of(context)!.commonRetry,
            onPressed: () => setState(() {
              _mediaFailed = false;
              _attempt++;
            }),
          ),
        if (item.below != null) item.below!,
      ],
    );
  }
}

class _WallLink extends StatelessWidget {
  const _WallLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => KubusPressable(
        label: label,
        onPressed: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(label, style: KubusFamilyType.of(context).link),
          ),
        ),
      );
}
