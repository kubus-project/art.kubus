import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../screens/desktop/desktop_shell_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_family_brand.dart';
import '../../common/kubus_icon.dart';
import '../../navigation/kubus_island.dart';
import '../../navigation/kubus_page.dart';
import '../../navigation/kubus_place.dart';

/// One step of a creator: its name and what waits in it.
@immutable
class CreatorStep {
  const CreatorStep(this.name, this.hint);

  final String name;
  final String hint;
}

/// The frame of a family creator on [KubusPage]: the rising word with close in
/// its corner, step bars under the word, the step list beside it on desktop,
/// and the step's content with its actions under it.
///
/// On a wide page [aside] stands in a second column; on a narrow one it follows
/// [children]. [steps] is empty once the thing is made.
class CreatorFrame extends StatefulWidget {
  const CreatorFrame({
    super.key,
    required this.title,
    required this.steps,
    required this.current,
    required this.onStep,
    required this.onBack,
    required this.children,
    required this.closeLabel,
    this.aside,
    this.footer,
    this.hosted = false,
    this.fullWidth = false,
    this.onClose,
    this.onHelp,
    this.helpLabel,
    this.reveal = 0,
  });

  /// Counted up each time something went wrong; the foot is then brought above
  /// the island with the button the words belong to.
  final int reveal;

  final String title;
  final List<CreatorStep> steps;
  final int current;
  final ValueChanged<int> onStep;

  /// The page's own Back. Close always leaves the creator.
  final VoidCallback onBack;

  /// Instead of leaving straight away, for a page whose system Back takes a
  /// step first.
  final VoidCallback? onClose;
  final String closeLabel;
  final List<Widget> children;
  final Widget? aside;
  final Widget? footer;

  /// The creator stands inside another page's tab: that page owns Back and
  /// the island, and there is nothing to close.
  final bool hosted;

  /// The fields stand in pairs of their own and take the whole column.
  final bool fullWidth;
  final VoidCallback? onHelp;
  final String? helpLabel;

  @override
  State<CreatorFrame> createState() => _CreatorFrameState();
}

class _CreatorFrameState extends State<CreatorFrame> {
  final _scroll = ScrollController();
  final _foot = GlobalKey();

  static const double _besideFrom = 900;

  @override
  void didUpdateWidget(CreatorFrame old) {
    super.didUpdateWidget(old);
    // A new step, and the finished state, start at the top of the page.
    if ((old.current != widget.current ||
            old.steps.length != widget.steps.length) &&
        _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
    if (old.reveal != widget.reveal) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showFoot());
    }
  }

  void _showFoot() {
    final box = _foot.currentContext?.findRenderObject();
    if (box == null || !mounted || !_scroll.hasClients) return;
    final phoneIsland = !widget.hosted &&
        !_inNarrowShell(context) &&
        MediaQuery.sizeOf(context).width < KubusIslandMetrics.uprightFrom;
    final room = phoneIsland
        ? KubusIslandMetrics.contentClearance(context)
        : KubusSpace.s55;
    final position = _scroll.position;
    final target =
        (RenderAbstractViewport.of(box).getOffsetToReveal(box, 1).offset + room)
            .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target > position.pixels) _scroll.jumpTo(target);
  }

  /// A window narrowed under the phone split while the desktop shell is kept
  /// for unsaved input.
  bool _inNarrowShell(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DesktopShellScope>() != null &&
      MediaQuery.sizeOf(context).width < KubusIslandMetrics.uprightFrom;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _besideFrom;
          final steps = widget.steps;
          final current = widget.current;
          // With large text on a narrow page the step's words do not fit under
          // the title: they take the whole line under the bars.
          final large = !wide &&
              steps.isNotEmpty &&
              MediaQuery.textScalerOf(context).scale(10) >= 15;
          return KubusPage(
            title: widget.title,
            controller: _scroll,
            splitFrom: _besideFrom,
            place: KubusPlace.profile,
            onBack: widget.onBack,
            embedded: widget.hosted,
            shellMenu: _inNarrowShell(context),
            actions: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.onHelp != null)
                  IconButton(
                    key: const Key('creator_help'),
                    tooltip: widget.helpLabel,
                    onPressed: widget.onHelp,
                    icon: KubusIcon(
                      KubusGlyph.info,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                  ),
                // On the first step Back already leaves the form.
                if (!widget.hosted && current > 0)
                  IconButton(
                    key: const Key('creator_close'),
                    tooltip: widget.closeLabel,
                    onPressed: widget.onClose ??
                        () => Navigator.of(context).maybePop(),
                    icon: KubusIcon(
                      KubusGlyph.close,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                  ),
              ],
            ),
            underHighEnd: steps.isEmpty
                ? null
                : _StepBars(
                    steps: steps,
                    current: current,
                    end: !wide,
                    words: !large,
                  ),
            side: wide && steps.isNotEmpty
                ? [
                    _StepList(
                      steps: steps,
                      current: current,
                      onStep: widget.onStep,
                    ),
                  ]
                : const [],
            slivers: [
              if (large)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: KubusSpace.s21),
                    child: _StepLine(steps: steps, current: current),
                  ),
                ),
              SliverToBoxAdapter(child: _content()),
            ],
          );
        },
      );

  Widget _content() => LayoutBuilder(
        builder: (context, constraints) {
          final aside = widget.aside;
          final footer = widget.footer;
          final two = aside != null && constraints.maxWidth >= 700;
          Widget column(List<Widget> items) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items,
              );
          // A field is never wider than 620, unless the page pairs its own.
          Widget measure(Widget child) => Align(
                alignment: AlignmentDirectional.topStart,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: widget.fullWidth ? double.infinity : 620,
                  ),
                  child: child,
                ),
              );
          final mainChildren = <Widget>[...widget.children];
          if (two && footer != null) {
            mainChildren.addAll([
              const SizedBox(height: KubusSpace.s34),
              measure(KeyedSubtree(key: _foot, child: footer)),
            ]);
          }
          final main = measure(column(mainChildren));
          return _Arrive(
            key: ValueKey<int>(widget.steps.isEmpty ? -1 : widget.current),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 921),
              child: column([
                if (two)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: main),
                      const SizedBox(width: KubusSpace.s21),
                      Expanded(child: measure(aside)),
                    ],
                  )
                else ...[
                  main,
                  if (aside != null) ...[
                    const SizedBox(height: KubusSpace.s21),
                    measure(aside),
                  ],
                ],
                if (!two && footer != null) ...[
                  const SizedBox(height: KubusSpace.s34),
                  measure(KeyedSubtree(key: _foot, child: footer)),
                ],
              ]),
            ),
          );
        },
      );
}

/// Arriving content rises 8 px once. With reduced motion it simply stands.
class _Arrive extends StatelessWidget {
  const _Arrive({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: KubusSpace.s8, end: 0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (context, offset, child) =>
          Transform.translate(offset: Offset(0, offset), child: child),
      child: child,
    );
  }
}

String _stepLabel(BuildContext context, List<CreatorStep> steps, int current) =>
    AppLocalizations.of(context)!.creatorStepCount(
      current + 1,
      steps.length,
      steps[current].name,
    );

class _StepBars extends StatelessWidget {
  const _StepBars({
    required this.steps,
    required this.current,
    required this.end,
    required this.words,
  });

  final List<CreatorStep> steps;
  final int current;
  final bool end;

  /// The count and name stand under the bars.
  final bool words;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final label = _stepLabel(context, steps, current);
    final bars = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(width: KubusSpace.s8),
          // The header slot can be narrower than all the bars at 34.
          Flexible(
            child: ColoredBox(
              color: i <= current ? colors.ink : colors.offset,
              child: const SizedBox(width: 34, height: 8),
            ),
          ),
        ],
      ],
    );
    if (!words) return ExcludeSemantics(child: bars);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          bars,
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(
            label,
            textAlign: end ? TextAlign.right : TextAlign.left,
            style: KubusFamilyType.of(context).smallStrong,
          ),
        ],
      ),
    );
  }
}

/// The step in two lines, the count and the name, without the dot.
class _StepLine extends StatelessWidget {
  const _StepLine({required this.steps, required this.current});

  final List<CreatorStep> steps;
  final int current;

  @override
  Widget build(BuildContext context) {
    final style = KubusFamilyType.of(context).smallStrong;
    return Semantics(
      key: const Key('creator_step_line'),
      container: true,
      label: _stepLabel(context, steps, current),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusFamilyBrandText(
            AppLocalizations.of(context)!
                .creatorStepNumber(current + 1, steps.length),
            style: style,
          ),
          KubusFamilyBrandText(steps[current].name, style: style),
        ],
      ),
    );
  }
}

class _StepList extends StatelessWidget {
  const _StepList({
    required this.steps,
    required this.current,
    required this.onStep,
  });

  final List<CreatorStep> steps;
  final int current;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Semantics(
            button: true,
            selected: i == current,
            child: InkWell(
              key: Key('creator_step_$i'),
              onTap: () => onStep(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 21,
                      height: 21,
                      decoration: BoxDecoration(
                        color: i == current
                            ? colors.active
                            : i < current
                                ? colors.ink
                                : null,
                        border: i > current
                            ? Border.all(color: colors.secondary, width: 2)
                            : null,
                      ),
                      child: i < current
                          ? KubusIcon(
                              KubusGlyph.check,
                              size: 17,
                              color: colors.ground,
                            )
                          : null,
                    ),
                    const SizedBox(width: KubusSpace.s13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(steps[i].name, style: type.rowTitle),
                          Text(steps[i].hint, style: type.small),
                        ],
                      ),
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
