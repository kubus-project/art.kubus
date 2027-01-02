import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../screens/desktop/desktop_shell_scope.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_family_brand.dart';
import 'common/kubus_offset_block.dart';
import 'map_overlay_blocker.dart';
import 'navigation/kubus_island.dart';
import 'navigation/kubus_island_mount.dart';

enum KubusSnackBarTone { neutral, success, warning, error }

/// The family notice: paper ground, ink text, an offset block and a 13 px
/// square in the tone colour (ruling R55.3). The tone is also spoken.
class KubusSnackBars {
  KubusSnackBars._();

  static const Duration _motion = Duration(milliseconds: 180);
  static const double _wideWidth = 390;
  static const double _edge = KubusSpace.s21;

  /// Where the notice stands in the [room] between the edges of the page that
  /// shows it: the whole room on a phone, from the reading edge on a wider
  /// page. The page may be the window, the part right of the menu or the
  /// centred columns, so it is asked and not worked out from the window.
  ///
  /// Over the map there are no columns, but parts that stand in its corners:
  /// up to a tablet the notice covers the "Nearby" bar whole, as on a phone,
  /// and on a wide window it ends before the discovery path.
  static (double start, double width) _place(
      double window, double room, bool inShell, bool overMap) {
    final width = math.min(_wideWidth, room);
    final grid = KubusGrid.forWidth(window);
    if (window < KubusGrid.tabletFrom || (overMap && !grid.isDesktop)) {
      return (0, width);
    }
    final start = grid.readingX +
        KubusIslandMetrics.pageShift(
            window: window, room: room + 2 * _edge, inShell: inShell) -
        _edge;
    // The path is 324 wide and stands 40 from the right edge.
    final last = overMap
        ? room + _edge - 40 - 324 - KubusSpace.s13 - _wideWidth
        : room - _wideWidth;
    return (start.clamp(0.0, math.max(0.0, last)).toDouble(), width);
  }

  /// Long enough to read the words and then reach the button.
  static const Duration _withAction = Duration(seconds: 8);

  static Duration normalizeDuration(Duration duration) {
    const min = Duration(seconds: 3);
    const max = Duration(seconds: 4);
    if (duration < min) return min;
    if (duration > max) return max;
    return duration;
  }

  static KubusSnackBarTone toneFromSnackBar(
    BuildContext context,
    SnackBar snackBar,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final roles = KubusColorRoles.of(context);
    final bg = snackBar.backgroundColor;
    if (bg == null) return KubusSnackBarTone.neutral;
    if (bg == scheme.error ||
        bg == scheme.errorContainer ||
        bg == roles.negativeAction ||
        bg == Colors.red) {
      return KubusSnackBarTone.error;
    }
    if (bg == roles.warningAction) return KubusSnackBarTone.warning;
    if (bg == roles.positiveAction || bg == Colors.green) {
      return KubusSnackBarTone.success;
    }
    return KubusSnackBarTone.neutral;
  }

  static Color accentForTone(BuildContext context, KubusSnackBarTone tone) {
    final roles = KubusColorRoles.of(context);
    switch (tone) {
      case KubusSnackBarTone.success:
        return roles.positiveAction;
      case KubusSnackBarTone.warning:
        return roles.warningAction;
      case KubusSnackBarTone.error:
        return roles.negativeAction;
      case KubusSnackBarTone.neutral:
        return KubusFamilyColors.of(context).ink;
    }
  }

  static String? _spokenTone(BuildContext context, KubusSnackBarTone tone) {
    final l10n = AppLocalizations.of(context);
    return switch (tone) {
      KubusSnackBarTone.success => l10n?.noticeToneSuccess,
      KubusSnackBarTone.warning => l10n?.noticeToneWarning,
      KubusSnackBarTone.error => l10n?.noticeToneError,
      KubusSnackBarTone.neutral => null,
    };
  }

  /// A notice says the family name as every page does.
  static Widget _worded(Widget content) => content is Text &&
          KubusFamilyBrandText.containsBrandToken(content.data ?? '')
      ? KubusFamilyBrandText(content.data!,
          key: content.key,
          style: content.style,
          textAlign: content.textAlign,
          maxLines: content.maxLines,
          overflow: content.overflow)
      : content;

  /// [persist] keeps the notice until it is swiped away or replaced. A notice
  /// with an action stays eight seconds, any other three to four.
  static SnackBar wrap(
    BuildContext context,
    SnackBar snackBar, {
    KubusSnackBarTone? tone,
    bool persist = false,
    bool overMap = false,
    KubusNoticeCondition? standing,
  }) {
    final resolvedTone = tone ?? toneFromSnackBar(context, snackBar);

    var margin = snackBar.margin;
    final ownPlace = margin == null && snackBar.width == null;
    if (ownPlace) {
      margin = const EdgeInsets.symmetric(horizontal: _edge);
    }
    final place = ownPlace ? _NoticePlace() : null;

    Widget content = _KubusNotice(
      tone: resolvedTone,
      action: snackBar.action,
      place: place,
      overMap: overMap,
      child: _worded(snackBar.content),
    );
    if (standing != null) {
      content = _WhileTrue(condition: standing, child: content);
    }

    return SnackBar(
      content: content,
      duration: snackBar.action == null
          ? normalizeDuration(snackBar.duration)
          : _withAction,
      persist: persist,
      behavior: SnackBarBehavior.floating,
      margin: margin,
      padding: EdgeInsets.zero,
      elevation: 0,
      backgroundColor: Colors.transparent,
      dismissDirection: snackBar.dismissDirection,
      // Only the notice takes a tap, not the free room beside it.
      shape:
          place == null ? const RoundedRectangleBorder() : _NoticeArea(place),
      width: snackBar.width,
      onVisible: snackBar.onVisible,
      clipBehavior: Clip.none,
    );
  }
}

/// Where the notice was last laid out in its snack bar. It is written with
/// every layout, so what is drawn and what can be pressed stay one after the
/// window has changed.
class _NoticePlace {
  double start = 0;
  double width = 0;
}

/// The part of the snack bar the notice itself covers.
class _NoticeArea extends RoundedRectangleBorder {
  const _NoticeArea(this.place);

  final _NoticePlace place;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      super.getOuterPath(
          Rect.fromLTWH(
              rect.left + place.start, rect.top, place.width, rect.height),
          textDirection: textDirection);

  @override
  bool operator ==(Object other) =>
      other is _NoticeArea && identical(other.place, place);

  @override
  int get hashCode => identityHashCode(place);
}

class _KubusNotice extends StatelessWidget {
  const _KubusNotice({
    required this.tone,
    required this.action,
    required this.place,
    required this.overMap,
    required this.child,
  });

  final KubusSnackBarTone tone;
  final SnackBarAction? action;
  final bool overMap;

  /// Given where the caller set no margin or width: the notice then keeps its
  /// own distance from the island and the edge.
  final _NoticePlace? place;
  final Widget child;

  /// From the lower edge the scaffold gives a floating notice. The island slot
  /// already ends 13 above the island; another bottom bar gets the same 13.
  double _under(BuildContext context) {
    if (place == null) return 0;
    final bar = Scaffold.maybeOf(context)?.widget.bottomNavigationBar;
    if (bar == null) return KubusSpace.s21;
    return bar is KubusPhoneIsland ? 0 : KubusSpace.s13;
  }

  /// Beside the action the words would need more than three lines: the action
  /// then stands under them.
  bool _wordsNeedTheWidth(
      BuildContext context, double width, TextStyle body, TextStyle control) {
    final action = this.action;
    final words = switch (child) {
      final Text text => text.data,
      final KubusFamilyBrandText text => text.data,
      _ => null,
    };
    if (action == null || !width.isFinite) return false;
    // A message with a drawing is not measured: large letters get the width.
    if (words == null) {
      return width < 500 && MediaQuery.textScalerOf(context).scale(17) > 21;
    }
    TextPainter laid(String text, TextStyle style, double room) => TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout(maxWidth: room);
    final button = laid(action.label, control, double.infinity);
    // Edges, square, gap and the button with its own 8 on both sides.
    final room = width - 13 - 13 - 13 - 13 - button.width - 16 - 8;
    button.dispose();
    if (room < 44) return true;
    final beside = laid(words, body, room);
    final lines = beside.computeLineMetrics().length;
    beside.dispose();
    return lines > 3;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final bodyStyle = type.body.copyWith(height: 21 / 17);
    final spoken = KubusSnackBars._spokenTone(context, tone);
    final squareTop = ((scaler.scale(21) - 13) / 2).clamp(0.0, 34.0);

    final message = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: squareTop),
          child: Semantics(
            label: spoken,
            child: SizedBox.square(
              key: const ValueKey('kubus_notice_tone'),
              dimension: 13,
              child: ColoredBox(
                  color: KubusSnackBars.accentForTone(context, tone)),
            ),
          ),
        ),
        const SizedBox(width: KubusSpace.s13),
        Expanded(
          child: IconTheme.merge(
            data: IconThemeData(color: colors.ink),
            child: DefaultTextStyle(
              style: bodyStyle,
              child: child,
            ),
          ),
        ),
      ],
    );

    final originalAction = action;
    final button = originalAction == null
        ? null
        : TextButton(
            // Acting on a notice takes it away, as a Material action does.
            onPressed: () {
              ScaffoldMessenger.of(context)
                  .hideCurrentSnackBar(reason: SnackBarClosedReason.action);
              originalAction.onPressed();
            },
            style: TextButton.styleFrom(
              foregroundColor: colors.active,
              textStyle: type.control,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
              shape: const RoundedRectangleBorder(),
            ),
            child: Text(originalAction.label),
          );

    final still = MediaQuery.disableAnimationsOf(context);
    Widget notice(double width) {
      final stacked = scaler.scale(10) > 13 ||
          MediaQuery.sizeOf(context).width < 340 ||
          _wordsNeedTheWidth(context, width, bodyStyle, type.control);
      return Padding(
        padding: EdgeInsets.only(bottom: _under(context)),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 8, end: 0),
          duration: still ? Duration.zero : KubusSnackBars._motion,
          curve: Curves.easeOutCubic,
          builder: (context, rise, child) =>
              Transform.translate(offset: Offset(0, rise), child: child),
          // Over the map its action would otherwise fall through to the map.
          child: MapOverlayBlocker(
              child: DecoratedBox(
            key: const ValueKey('kubus_notice'),
            decoration: BoxDecoration(boxShadow: [
              BoxShadow(
                offset: Offset(KubusOffsetBlock.depthOf(context),
                    KubusOffsetBlock.depthOf(context)),
                color: colors.offset,
              )
            ]),
            child: ColoredBox(
              color: colors.ground,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    KubusSpace.s13,
                    button == null ? KubusSpace.s13 : KubusSpace.s8,
                    button == null ? KubusSpace.s13 : KubusSpace.s8,
                    button == null ? KubusSpace.s13 : KubusSpace.s8),
                child: button == null
                    ? message
                    : stacked
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              message,
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: button),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(child: message),
                              const SizedBox(width: KubusSpace.s13),
                              button,
                            ],
                          ),
              ),
            ),
          )),
        ),
      );
    }

    final place = this.place;
    return LayoutBuilder(builder: (context, box) {
      if (place == null) return notice(box.maxWidth);
      final (start, width) = KubusSnackBars._place(
        MediaQuery.sizeOf(context).width,
        box.maxWidth,
        KubusIslandScope.maybeOf(context) != null ||
            DesktopShellScope.of(context) != null,
        overMap,
      );
      place
        ..start = start
        ..width = width;
      return Padding(
        padding: EdgeInsets.only(
            left: start, right: math.max(0, box.maxWidth - start - width)),
        child: notice(width),
      );
    });
  }
}

/// A notice that stands while [holds] is true: a later notice may take its
/// place for its own time, then it returns.
class KubusNoticeCondition {
  KubusNoticeCondition({required this.changes, required bool Function() holds})
      : _holds = holds {
    changes.addListener(_latch);
  }

  final Listenable changes;
  final bool Function() _holds;
  bool _ended = false;

  /// Once untrue it stays so: a notice about a failed sign-in must not come
  /// back when the person signs out later.
  bool holds() {
    _latch();
    return !_ended;
  }

  void _latch() {
    if (_ended || _holds()) return;
    _ended = true;
    changes.removeListener(_latch);
  }
}

final Expando<(SnackBar, KubusNoticeCondition)> _standingNotices =
    Expando<(SnackBar, KubusNoticeCondition)>();

/// Takes the shown notice away once its condition is no longer true.
class _WhileTrue extends StatefulWidget {
  const _WhileTrue({required this.condition, required this.child});

  final KubusNoticeCondition condition;
  final Widget child;

  @override
  State<_WhileTrue> createState() => _WhileTrueState();
}

class _WhileTrueState extends State<_WhileTrue> {
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    widget.condition.changes.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    widget.condition.changes.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_leaving || widget.condition.holds()) return;
    _leaving = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) ScaffoldMessenger.of(context).removeCurrentSnackBar();
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

extension KubusScaffoldMessengerSnackBars on ScaffoldMessengerState {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showKubusSnackBar(
    SnackBar snackBar, {
    KubusSnackBarTone? tone,
    bool clearExisting = true,
    bool persist = false,
    bool overMap = false,
    KubusNoticeCondition? standing,
  }) {
    var kept = _standingNotices[this];
    if (standing != null || (kept != null && !kept.$2.holds())) {
      _standingNotices[this] = null;
      kept = null;
    }
    // A standing notice never leaves by itself, so a later one must not wait
    // behind it.
    if (clearExisting || kept != null) {
      clearSnackBars();
      hideCurrentSnackBar();
    }
    final wrapped = KubusSnackBars.wrap(context, snackBar,
        tone: tone,
        persist: persist || standing != null,
        overMap: overMap,
        standing: standing);
    final shown = _present(wrapped);
    if (standing != null) {
      _standingNotices[this] = (wrapped, standing);
      _forgetWhenDismissed(shown);
    } else if (kept != null) {
      _forgetWhenDismissed(_present(kept.$1));
    }
    return shown;
  }

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _present(
      SnackBar wrapped) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return showSnackBar(
      wrapped,
      snackBarAnimationStyle: still
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: KubusSnackBars._motion,
              reverseDuration: KubusSnackBars._motion,
            ),
    );
  }

  void _forgetWhenDismissed(
      ScaffoldFeatureController<SnackBar, SnackBarClosedReason> shown) {
    shown.closed.then((reason) {
      if (reason == SnackBarClosedReason.action ||
          reason == SnackBarClosedReason.swipe ||
          reason == SnackBarClosedReason.dismiss) {
        _standingNotices[this] = null;
      }
    });
  }
}
