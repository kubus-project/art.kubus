import 'dart:async';
import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_cube.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/kubus_button.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_page_corners.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/profile/family_page_measure.dart';
import 'introduction_model_drawing.dart';

typedef IntroductionAsyncCallback = Future<String?> Function();

/// Shared shell for the presentation-only introduction pages.
///
/// Copy, page state and every action arrive from the caller. The frame only
/// lays out the family's title, Back and optional progress squares.
class IntroductionFrame extends StatelessWidget {
  const IntroductionFrame({
    super.key,
    required this.title,
    required this.child,
    this.desktopChild,
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
    this.wideContent = false,
    this.desktopFrom = KubusGrid.desktopFrom,
    this.desktopTitleTop = 250,
    this.desktopContentTop = 0,
    this.desktopContentMaxWidth = double.infinity,
    this.desktopContentX,
    this.titleAside,
    this.phoneHeadTop,
    this.centredFrom,
  });

  final String title;
  final Widget child;
  final Widget? desktopChild;
  final int? stepIndex;
  final int? stepCount;
  final String? stepAnnouncement;
  final VoidCallback? onBack;

  /// The stair, map, wallet and backup pages use the full reading area. Forms
  /// keep their 400 px column on desktop.
  final bool wideContent;
  final double desktopFrom;
  final double desktopTitleTop;
  final double desktopContentTop;
  final double desktopContentMaxWidth;
  final double? desktopContentX;

  /// A small piece of content that stands beside the rising title, such as the
  /// profile portrait and its action.
  final Widget? titleAside;

  /// Where the word's box starts on a phone, for a page without progress
  /// squares that needs the room below.
  final double Function(Size window)? phoneHeadTop;

  /// The window height the desktop page was drawn for. In a higher window the
  /// word and the content move down by half of the rest.
  final double? centredFrom;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: FamilyPageMeasure(child: LayoutBuilder(
          builder: (context, constraints) {
            final desktop = constraints.maxWidth >= desktopFrom;
            final grid = KubusGrid.forWidth(constraints.maxWidth);
            final contentX = math.max(grid.readingX, desktopContentX ?? 0);
            final contentInset = contentX - grid.readingX;
            // The word keeps to the columns before the content.
            final titleRoom = math.min(420.0, contentX - 2 * 40);
            final window = MediaQuery.sizeOf(context);
            final lower = desktop && centredFrom != null
                ? math.max(0.0, (window.height - centredFrom!) / 2)
                : 0.0;
            final page = KubusPage(
              title: title,
              showTitle: !desktop,
              place: KubusPlace.map,
              island: false,
              familyHandle: false,
              showBack: false,
              headTop: desktop ? null : _headTop(context, grid, window),
              splitFrom: desktop ? desktopFrom : null,
              beside: desktop ? null : titleAside,
              contentGap: desktop ? KubusSpace.s21 : KubusSpace.s34,
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: desktop ? contentInset : 0,
                        top: desktop ? desktopContentTop + lower : 0,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: desktop
                              ? desktopContentMaxWidth
                              : wideContent
                                  ? double.infinity
                                  : 400,
                        ),
                        child: desktop ? (desktopChild ?? child) : child,
                      ),
                    ),
                  ),
                ),
              ],
            );
            if (!desktop) {
              return KubusPageCorners(
                page: page,
                corners: <Widget>[
                  PositionedDirectional(
                    end: grid.gutter,
                    top: MediaQuery.paddingOf(context).top + 22,
                    child: const _IntroductionHeadActions(),
                  ),
                  if (onBack != null ||
                      stepIndex != null &&
                          stepCount != null &&
                          stepCount! > 2 &&
                          stepAnnouncement != null)
                    Positioned(
                      left: grid.gutter,
                      top: MediaQuery.paddingOf(context).top +
                          KubusFamilySquare.top,
                      child: _mobileHead(
                        context,
                        grid,
                        _headTop(context, grid, window),
                      ),
                    ),
                ],
              );
            }

            final titleRamp = KubusSquareTitle.rampOf(
              context,
              title,
              slant: KubusSlant.rising,
              room: titleRoom,
            );

            return KubusPageCorners(
              page: page,
              still: <Widget>[
                Positioned(
                  left: 40,
                  top: desktopTitleTop + lower - (titleRamp?.drop ?? 0),
                  child: SizedBox(
                    width: titleRoom,
                    child: KubusSquareTitle(
                      title: title,
                      slant: KubusSlant.rising,
                      contentGap: 0,
                    ),
                  ),
                ),
                if (onBack != null) ...<Widget>[
                  Positioned(
                    left: 28,
                    top: 22,
                    child: HomeSquare(
                      KubusGlyph.back,
                      AppLocalizations.of(context)!.commonBack,
                      onBack!,
                    ),
                  ),
                  if (stepIndex != null && stepCount != null)
                    Positioned(
                      left: 88,
                      top: 35,
                      child: Text(
                        _stepCountLabel(context),
                        style: KubusFamilyType.of(context).small,
                      ),
                    ),
                ],
                if (stepIndex != null &&
                    stepCount != null &&
                    stepCount! > 2 &&
                    stepAnnouncement != null)
                  Positioned(
                    left: 40,
                    top: 0,
                    child: _IntroductionProgress(
                      index: stepIndex!,
                      count: stepCount!,
                      announcement: stepAnnouncement!,
                      titleTop: desktopTitleTop,
                      square: 13,
                      titleSquare: titleRamp?.square ?? 13,
                      pageTop: 0,
                    ),
                  ),
              ],
              corners: const <Widget>[
                Positioned(
                  right: 64,
                  top: 22,
                  child: _IntroductionHeadActions(desktop: true),
                ),
              ],
            );
          },
        )),
      );

  /// Where the word's left end stands under the head's row, as drawn.
  static const double _wordLeft = 158;

  KubusTitleRamp? _phoneRamp(BuildContext context, KubusGrid grid) =>
      KubusSquareTitle.rampOf(
        context,
        title,
        slant: KubusSlant.rising,
        room: grid.width - 2 * grid.gutter,
      );

  /// The word is drawn from its low left end and climbs from there, so its box
  /// starts higher by the climb. A long word stops under the two controls in
  /// the corner, or at the page's own top where it ends before them.
  double _headTop(BuildContext context, KubusGrid grid, Size window) {
    if (window.width < KubusGrid.tabletFrom && phoneHeadTop != null) {
      // What the system's own bars leave of the window.
      final bars = MediaQuery.paddingOf(context);
      return phoneHeadTop!(
          Size(window.width, window.height - bars.top - bars.bottom));
    }
    final ramp = _phoneRamp(context, grid);
    if (ramp == null) return _wordLeft;
    final controls = grid.width - 2 * grid.gutter - 2 * 48;
    final limit = ramp.end + KubusTitleRamp.clearance > controls
        ? 22.0 + 48
        : KubusFamilySquare.top;
    return math.max(
      _wordLeft - ramp.drop,
      limit - ramp.overshoot - ramp.topAt(ramp.end),
    );
  }

  Widget _mobileHead(BuildContext context, KubusGrid grid, double headTop) {
    final ramp = _phoneRamp(context, grid);
    const cornerWidth = 120.0;
    final rampX = cornerWidth - KubusSpace.s13 - 12;
    final headHeight = math.max(
        22.0 + 48,
        headTop +
            (ramp?.overshoot ?? 0) +
            (ramp?.topAt(rampX) ?? 0) -
            KubusFamilySquare.top -
            1);
    return SizedBox(
      width: cornerWidth,
      height: headHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          if (onBack != null) ...<Widget>[
            Positioned(
              left: -12,
              top: 22 - KubusFamilySquare.top,
              child: HomeSquare(
                KubusGlyph.back,
                AppLocalizations.of(context)!.commonBack,
                onBack!,
              ),
            ),
            if (stepIndex != null && stepCount != null)
              Positioned(
                left: 48,
                top: 35 - KubusFamilySquare.top,
                child: Text(
                  _stepCountLabel(context),
                  style: KubusFamilyType.of(context).small,
                ),
              ),
          ],
          if (stepIndex != null &&
              stepCount != null &&
              stepCount! > 2 &&
              stepAnnouncement != null)
            Positioned(
              left: 0,
              top: 0,
              child: _IntroductionProgress(
                index: stepIndex!,
                count: stepCount!,
                announcement: stepAnnouncement!,
                // A title too long to slant is a plain line that starts at
                // once: its squares stand one step higher.
                titleTop: ramp == null
                    ? headTop - KubusSpace.s8
                    : headTop + ramp.overshoot + ramp.drop,
                square: 13,
                titleSquare: ramp?.square ?? 10,
                pageTop: KubusFamilySquare.top,
              ),
            ),
        ],
      ),
    );
  }

  String _stepCountLabel(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    return locale == 'sl'
        ? '$stepIndex od $stepCount'
        : '$stepIndex of $stepCount';
  }
}

class _IntroductionProgress extends StatelessWidget {
  const _IntroductionProgress({
    required this.index,
    required this.count,
    required this.announcement,
    required this.titleTop,
    required this.square,
    required this.titleSquare,
    required this.pageTop,
  });

  final int index;
  final int count;
  final String announcement;
  final double titleTop;
  final double square;
  final double titleSquare;
  final double pageTop;

  @override
  Widget build(BuildContext context) {
    final height = titleTop + 22 * titleSquare / 10 - 34 + KubusSpace.s8;
    return Semantics(
      key: const Key('introduction_progress_semantics'),
      container: true,
      liveRegion: true,
      label: announcement,
      child: ExcludeSemantics(
        child: SizedBox(
          width: 13 + (count - 1) * 26 + square,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              for (var i = 0; i < count; i++)
                Positioned(
                  left: i * 26.0,
                  top: titleTop +
                      22 * titleSquare / 10 -
                      34 -
                      0.5774 * i * 26 -
                      0.5774 * 6.5 -
                      pageTop,
                  child: _IntroductionProgressSquare(
                    key: ValueKey<String>('introduction_progress_square_$i'),
                    size: square,
                    state: i + 1 < index
                        ? _IntroductionProgressState.done
                        : i + 1 == index
                            ? _IntroductionProgressState.current
                            : _IntroductionProgressState.coming,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _IntroductionProgressState { done, current, coming }

class _IntroductionProgressSquare extends StatelessWidget {
  const _IntroductionProgressSquare({
    super.key,
    required this.size,
    required this.state,
  });

  final double size;
  final _IntroductionProgressState state;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final fill = switch (state) {
      _IntroductionProgressState.done => colors.ink,
      _IntroductionProgressState.current => colors.stop,
      _IntroductionProgressState.coming => null,
    };
    final border = state == _IntroductionProgressState.coming
        ? Border.all(color: colors.secondary, width: 2)
        : null;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.skewY(-math.pi / 6),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: fill, border: border),
      ),
    );
  }
}

class _IntroductionHeadActions extends StatelessWidget {
  const _IntroductionHeadActions({this.desktop = false});

  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider?>();
    final theme = context.watch<ThemeProvider?>();
    if (locale == null || theme == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final languageKey = GlobalKey();
    final themeKey = GlobalKey();
    void openMenu<T>(GlobalKey key, List<PopupMenuEntry<T>> items,
        ValueChanged<T> onSelected) {
      final box = key.currentContext?.findRenderObject();
      final overlay = Overlay.of(context).context.findRenderObject();
      if (box is! RenderBox || overlay is! RenderBox || !box.hasSize) return;
      final rect = Rect.fromPoints(
        box.localToGlobal(Offset.zero, ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      );
      unawaited(showMenu<T>(
        context: context,
        position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
        items: items,
      ).then((value) {
        if (value != null) onSelected(value);
      }));
    }

    final language = HomeSquare(
      KubusGlyph.globe,
      l10n.settingsLanguageTitle,
      () => openMenu<String>(
        languageKey,
        <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'sl',
            child: Text(l10n.languageSlovenian),
          ),
          PopupMenuItem<String>(
            value: 'en',
            child: Text(l10n.languageEnglish),
          ),
        ],
        (value) => unawaited(locale.setLanguageCode(value)),
      ),
      key: languageKey,
    );
    final appearance = HomeSquare(
      KubusGlyph.dark,
      l10n.settingsThemeModeTitle,
      () => openMenu<ThemeMode>(
        themeKey,
        <PopupMenuEntry<ThemeMode>>[
          PopupMenuItem<ThemeMode>(
            value: ThemeMode.system,
            child: Text(l10n.settingsThemeModeSystem),
          ),
          PopupMenuItem<ThemeMode>(
            value: ThemeMode.light,
            child: Text(l10n.settingsThemeModeLight),
          ),
          PopupMenuItem<ThemeMode>(
            value: ThemeMode.dark,
            child: Text(l10n.settingsThemeModeDark),
          ),
        ],
        (value) => unawaited(theme.setThemeMode(value)),
      ),
      key: themeKey,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        language,
        if (desktop)
          Text(
            Localizations.localeOf(context).languageCode.toUpperCase(),
            style: KubusFamilyType.of(context).small,
          ),
        appearance,
      ],
    );
  }
}

/// Filled primary action that guards duplicate taps and keeps a safe failure
/// sentence in the page when the callback cannot complete.
class IntroductionAsyncButton extends StatefulWidget {
  const IntroductionAsyncButton({
    super.key,
    required this.label,
    required this.failureFallback,
    required this.onPressed,
    this.disabledReason,
    this.variant = KubusButtonVariant.primary,
    this.isFullWidth = true,
    this.semanticsKey = const Key('introduction-async-button-semantics'),
  });

  final String label;
  final String failureFallback;
  final IntroductionAsyncCallback? onPressed;
  final String? disabledReason;
  final KubusButtonVariant variant;
  final bool isFullWidth;
  final Key semanticsKey;

  @override
  State<IntroductionAsyncButton> createState() =>
      _IntroductionAsyncButtonState();
}

class _IntroductionAsyncButtonState extends State<IntroductionAsyncButton> {
  bool _busy = false;
  String? _failure;

  Future<void> _run() async {
    final action = widget.onPressed;
    if (_busy || action == null) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    String? failure;
    try {
      failure = await action();
    } catch (_) {
      failure = widget.failureFallback;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
    if (failure != null) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await Scrollable.ensureVisible(
        context,
        alignment: 1,
        duration: Duration.zero,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !_busy;
    final button = KubusButton(
      form: true,
      isFullWidth: widget.isFullWidth,
      label: widget.label,
      variant: widget.variant,
      isLoading: _busy,
      onPressed: enabled ? _run : null,
    );
    final action = widget.variant == KubusButtonVariant.primary
        ? KubusOffsetBlock(depth: KubusSpace.s8, child: button)
        : button;
    return Column(
      crossAxisAlignment: widget.isFullWidth
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (_failure != null) ...<Widget>[
          KubusProblemLine(_failure!),
          const SizedBox(height: KubusSpace.s13),
        ],
        if (widget.disabledReason != null) ...<Widget>[
          Text(
            widget.disabledReason!,
            style: KubusFamilyType.of(context).small.copyWith(
                  color: KubusFamilyColors.of(context).secondary,
                ),
          ),
          const SizedBox(height: KubusSpace.s13),
        ],
        Semantics(
          key: widget.semanticsKey,
          hint: enabled ? null : widget.disabledReason,
          child: widget.isFullWidth
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final desktop = MediaQuery.sizeOf(context).width >= 900;
                    final width = desktop
                        ? math.min(400.0, constraints.maxWidth).toDouble()
                        : constraints.maxWidth;
                    return Align(
                      alignment: AlignmentDirectional.topStart,
                      child: SizedBox(width: width, child: action),
                    );
                  },
                )
              : action,
        ),
      ],
    );
  }
}

/// Text action with the same busy, duplicate-tap and safe-error behavior as a
/// primary introduction action.
class IntroductionAsyncTextAction extends StatefulWidget {
  const IntroductionAsyncTextAction({
    super.key,
    required this.label,
    required this.failureFallback,
    required this.onPressed,
  });

  final String label;
  final String failureFallback;
  final IntroductionAsyncCallback? onPressed;

  @override
  State<IntroductionAsyncTextAction> createState() =>
      _IntroductionAsyncTextActionState();
}

class _IntroductionAsyncTextActionState
    extends State<IntroductionAsyncTextAction> {
  bool _busy = false;
  String? _failure;

  Future<void> _run() async {
    final action = widget.onPressed;
    if (_busy || action == null) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    String? failure;
    try {
      failure = await action();
    } catch (_) {
      failure = widget.failureFallback;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final link = KubusFamilyType.of(context).link.copyWith(
          decoration: TextDecoration.underline,
          decorationColor: KubusFamilyColors.of(context).active,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (_failure != null) ...<Widget>[
          KubusProblemLine(_failure!),
          const SizedBox(height: KubusSpace.s8),
        ],
        Semantics(
          button: true,
          enabled: !_busy && widget.onPressed != null,
          label: widget.label,
          child: ExcludeSemantics(
            child: TextButton(
              onPressed: _busy || widget.onPressed == null ? null : _run,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 44),
                alignment: AlignmentDirectional.centerStart,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_busy) ...<Widget>[
                    const InlineLoading.square(size: 16, tileSize: 2),
                    const SizedBox(width: KubusSpace.s8),
                  ],
                  Flexible(
                    child: Text(widget.label, style: link, softWrap: true),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The nine by nine tiled ground shared by both Hello-after-action and Allow.
class IntroductionMapGround extends StatelessWidget {
  const IntroductionMapGround({
    super.key,
    required this.unit,
    required this.child,
  });

  final double unit;
  final Widget child;

  static const int tileCount = 9;
  static const double _halfRootThree = 0.8660254037844386;

  static Offset point(double x, double y, double unit) => Offset(
        (x - y) * _halfRootThree * unit,
        (x + y) * 0.5 * unit,
      );

  double get width => 2 * tileCount * _halfRootThree * unit;
  double get height => (tileCount + 2) * unit;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          CustomPaint(
            size: Size(width, height),
            painter: _IntroductionGroundPainter(
              unit: unit,
              line: colors.offset,
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _IntroductionGroundPainter extends CustomPainter {
  const _IntroductionGroundPainter({required this.unit, required this.line});

  final double unit;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path();
    for (var i = 0; i <= IntroductionMapGround.tileCount; i++) {
      final a = IntroductionMapGround.point(i.toDouble(), 0, unit);
      final b = IntroductionMapGround.point(
        i.toDouble(),
        IntroductionMapGround.tileCount.toDouble(),
        unit,
      );
      final c = IntroductionMapGround.point(0, i.toDouble(), unit);
      final d = IntroductionMapGround.point(
        IntroductionMapGround.tileCount.toDouble(),
        i.toDouble(),
        unit,
      );
      path
        ..moveTo(size.width / 2 + a.dx, 2 * unit + a.dy)
        ..lineTo(size.width / 2 + b.dx, 2 * unit + b.dy)
        ..moveTo(size.width / 2 + c.dx, 2 * unit + c.dy)
        ..lineTo(size.width / 2 + d.dx, 2 * unit + d.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_IntroductionGroundPainter oldDelegate) =>
      oldDelegate.unit != unit || oldDelegate.line != line;
}

@immutable
class IntroductionPersonaChoice {
  const IntroductionPersonaChoice({
    required this.id,
    required this.modelCode,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.description,
    this.steps = 1,
  });

  final String id;
  final String modelCode;
  final String category;
  final String title;
  final String subtitle;
  final String description;
  final int steps;
}

@immutable
class IntroductionMapModel {
  const IntroductionMapModel({
    required this.id,
    required this.modelCode,
    required this.category,
    this.steps = 1,
  });

  final String id;
  final String modelCode;
  final String category;
  final int steps;
}

/// Three family model drawings placed on the nine by nine ground.
class IntroductionModelMap extends StatelessWidget {
  const IntroductionModelMap({
    super.key,
    required this.models,
    required this.paintedModelIds,
    required this.unit,
  }) : assert(models.length == 3);

  final List<IntroductionMapModel> models;
  final Set<String> paintedModelIds;
  final double unit;

  static const List<(double, double)> _positions = [
    (2, 5),
    (6.3, 6.3),
    (5, 2),
  ];

  @override
  Widget build(BuildContext context) {
    final width =
        2 * IntroductionMapGround.tileCount * 0.8660254037844386 * unit;
    return IntroductionMapGround(
      unit: unit,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          for (final (index, model) in models.indexed)
            _model(context, model, _positions[index], width, index),
        ],
      ),
    );
  }

  Widget _model(
    BuildContext context,
    IntroductionMapModel model,
    (double, double) tile,
    double width,
    int index,
  ) {
    final earned = paintedModelIds.contains(model.id);
    final modelUnit = unit * (index == 2 ? 0.62 : 0.8);
    final size = IntroductionModelDrawing.sizeFor(
      model.id,
      model.modelCode,
      model.steps,
      modelUnit,
      earned,
    );
    final point = IntroductionMapGround.point(tile.$1, tile.$2, unit);
    return Positioned(
      left: width / 2 + point.dx - size.width / 2,
      top: 2 * unit + point.dy - size.height + unit * 0.75,
      child: IntroductionModelDrawing(
        key: ValueKey<String>('introduction-map-model:${model.id}'),
        id: model.id,
        code: model.modelCode,
        category: model.category,
        steps: model.steps,
        unit: modelUnit,
        earned: earned,
      ),
    );
  }
}

/// The four by four tile cube used after a protected action.
class IntroductionWorkCube extends StatefulWidget {
  const IntroductionWorkCube({
    super.key,
    required this.unit,
    required this.picture,
    required this.waiting,
  });

  final double unit;
  final Widget picture;
  final bool waiting;

  @override
  State<IntroductionWorkCube> createState() => _IntroductionWorkCubeState();
}

class _IntroductionWorkCubeState extends State<IntroductionWorkCube>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drop;

  @override
  void initState() {
    super.initState();
    _drop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: 0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _drop.value = 1;
    } else if (!_drop.isAnimating && _drop.value == 0) {
      _drop.forward();
    }
  }

  @override
  void dispose() {
    _drop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final family = KubusFamilyColors.of(context);
    final edge = 4 * widget.unit;
    final cubeWidth = math.sqrt(3) * edge;
    final cubeHeight = 2 * edge;
    final cube = SizedBox(
      width: cubeWidth,
      height: cubeHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          if (widget.waiting)
            CustomPaint(
              size: Size(cubeWidth, cubeHeight),
              painter: _IntroductionCubePaperPainter(family.ground),
            ),
          CustomPaint(
            size: Size(cubeWidth, cubeHeight),
            painter: KubusCubePainter(
              top: widget.waiting ? null : family.offset,
              left: widget.waiting ? null : family.secondary,
              right: widget.waiting ? null : family.ground,
              openEdge: family.secondary,
            ),
          ),
          if (!widget.waiting)
            Positioned(
              left: cubeWidth / 2,
              top: edge,
              width: cubeWidth / 2,
              height: edge,
              child: Transform(
                alignment: Alignment.topLeft,
                transform: Matrix4.skewY(-math.pi / 6),
                child: ClipRect(
                  child: SizedBox.expand(child: widget.picture),
                ),
              ),
            ),
          if (!widget.waiting)
            CustomPaint(
              size: Size(cubeWidth, cubeHeight),
              painter: _IntroductionCubeRightOutlinePainter(family.ink),
            ),
        ],
      ),
    );
    return AnimatedBuilder(
      animation: _drop,
      child: cube,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, -KubusSpace.s8 * (1 - _drop.value)),
        child: child,
      ),
    );
  }
}

/// Shadow placed on the ground using the approved projection from hello-2.
class IntroductionWorkGroundShadow extends CustomPainter {
  const IntroductionWorkGroundShadow({required this.unit, required this.color});

  final double unit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    Offset point(double x, double y) =>
        Offset(size.width / 2, 2 * unit) +
        IntroductionMapGround.point(x, y, unit);
    final path = Path()
      ..addPolygon(<Offset>[
        point(3, 6) + const Offset(8, 8),
        point(7, 6) + const Offset(8, 8),
        point(7, 2) + const Offset(8, 8),
        point(7, 2),
        point(7, 6),
        point(3, 6),
      ], true);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(IntroductionWorkGroundShadow oldDelegate) =>
      oldDelegate.unit != unit || oldDelegate.color != color;
}

class _IntroductionCubePaperPainter extends CustomPainter {
  const _IntroductionCubePaperPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = size.height / 2;
    final middle = Offset(size.width / 2, edge);
    final fill = Paint()..color = color;
    canvas
      ..drawPath(
        Path()
          ..addPolygon(<Offset>[
            Offset(size.width / 2, 0),
            Offset(size.width, edge / 2),
            middle,
            Offset(0, edge / 2),
          ], true),
        fill,
      )
      ..drawPath(
        Path()
          ..addPolygon(<Offset>[
            Offset(0, edge / 2),
            middle,
            Offset(size.width / 2, size.height),
            Offset(0, edge * 1.5),
          ], true),
        fill,
      )
      ..drawPath(
        Path()
          ..addPolygon(<Offset>[
            middle,
            Offset(size.width, edge / 2),
            Offset(size.width, edge * 1.5),
            Offset(size.width / 2, size.height),
          ], true),
        fill,
      );
  }

  @override
  bool shouldRepaint(_IntroductionCubePaperPainter old) => old.color != color;
}

class _IntroductionCubeRightOutlinePainter extends CustomPainter {
  const _IntroductionCubeRightOutlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = size.height / 2;
    final path = Path()
      ..addPolygon(<Offset>[
        Offset(size.width / 2, edge),
        Offset(size.width, edge / 2),
        Offset(size.width, edge * 1.5),
        Offset(size.width / 2, size.height),
      ], true);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_IntroductionCubeRightOutlinePainter old) =>
      old.color != color;
}
