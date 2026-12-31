import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../inline_loading.dart';
import '../navigation/kubus_family_header.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../kubus_snackbar.dart';
import '../../utils/kubus_color_roles.dart';

/// Shared parts of the kubus Node screens: flat on the family ground, no glass
/// and no cards. Severity is always a 13 px square with its words.

/// Maps severity to colour. Always paired with a text label at the call site —
/// no status in these screens is communicated by colour alone.
Color nodeSeverityColor(BuildContext context, NodeSeverity severity) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  switch (severity) {
    case NodeSeverity.good:
      return dark ? KubusColors.successDark : KubusColors.success;
    case NodeSeverity.attention:
      return dark ? KubusColors.warningDark : KubusColors.warning;
    case NodeSeverity.critical:
      return dark ? KubusColors.errorDark : KubusColors.error;
    case NodeSeverity.neutral:
      return KubusFamilyColors.of(context).secondary;
  }
}

/// A status dot plus its label. The dot never appears without the words.
class NodeStatusLabel extends StatelessWidget {
  const NodeStatusLabel({
    super.key,
    required this.label,
    required this.severity,
    this.dense = false,
  });

  final String label;
  final NodeSeverity severity;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final color = nodeSeverityColor(context, severity);
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ColoredBox(
            color: color,
            child: const SizedBox.square(dimension: KubusSpace.s13),
          ),
          const SizedBox(width: KubusSpace.s8),
          Flexible(
            child: KubusFamilyBrandText(
              label,
              style: dense
                  ? KubusFamilyType.of(context).small
                  : KubusFamilyType.of(context).smallStrong,
            ),
          ),
        ],
      ),
    );
  }
}

/// A technical identifier: machine type, truncated, always copyable. Peer IDs
/// and CIDs must never look like human-facing content.
class NodeIdentifierRow extends StatelessWidget {
  const NodeIdentifierRow({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return Row(
      children: [
        Expanded(child: KubusFamilyBrandText(label, style: type.small)),
        Expanded(
          child: Text(
            NodeStatePresentation.shortId(value),
            textAlign: TextAlign.end,
            style: type.machine,
          ),
        ),
        IconButton(
          tooltip: MaterialLocalizations.of(context).copyButtonLabel,
          icon: KubusIcon(KubusGlyph.copy,
              color: KubusFamilyColors.of(context).ink),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: value));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showKubusSnackBar(
              SnackBar(content: Text(l10n.kubusNodeCopiedToast)),
            );
          },
        ),
      ],
    );
  }
}

/// A plain label with what it says under it.
class NodeDetailRow extends StatelessWidget {
  const NodeDetailRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KubusFamilyBrandText(label, style: type.smallStrong),
          Text(value, style: type.small),
        ],
      ),
    );
  }
}

/// Progressive disclosure. Advanced material is available but never the
/// default view.
class NodeDisclosure extends StatefulWidget {
  const NodeDisclosure({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  State<NodeDisclosure> createState() => _NodeDisclosureState();
}

class _NodeDisclosureState extends State<NodeDisclosure> {
  bool _expanded = false;

  void _toggle() => setState(() => _expanded = !_expanded);

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final family = KubusFamilyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: widget.title,
          button: true,
          expanded: _expanded,
          onTap: _toggle,
          child: ExcludeSemantics(
            child: InkWell(
              onTap: _toggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(widget.title, style: type.control),
                      ),
                      const SizedBox(width: KubusSpace.s13),
                      KubusIcon(
                        KubusGlyph.chevron,
                        size: 16,
                        quarterTurns: _expanded ? 0 : 3,
                        color: family.secondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _expanded
              ? Padding(
                  padding: const EdgeInsets.only(bottom: KubusSpace.s8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: widget.children,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Stage-based progress. Used where the runtime cannot estimate completion, so
/// the UI shows which stage is running rather than an invented percentage.
class NodeStageProgress extends StatelessWidget {
  const NodeStageProgress({
    super.key,
    required this.stages,
    required this.currentIndex,
    this.fraction,
    this.failed = false,
  });

  final List<String> stages;
  final int currentIndex;

  /// Non-null only where the runtime reports a real fraction.
  final double? fraction;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final safeIndex = currentIndex.clamp(0, stages.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < stages.length; i++) ...[
              if (i > 0) const SizedBox(width: KubusSpacing.xs),
              Expanded(
                child: AnimatedContainer(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  height: 3,
                  decoration: BoxDecoration(
                    color: failed && i >= safeIndex
                        ? scheme.outlineVariant
                        : i <= safeIndex
                            ? scheme.primary
                            : scheme.outlineVariant,
                    borderRadius: BorderRadius.zero,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: KubusSpacing.sm),
        Text(
          stages[safeIndex],
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (fraction != null) ...[
          const SizedBox(height: KubusSpacing.sm),
          InlineLoading(
            height: 6,
            progress: fraction,
            borderRadius: BorderRadius.circular(KubusRadius.xs),
            expand: true,
          ),
        ],
      ],
    );
  }
}

/// A section heading with one fact at its far end.
class NodeHeading extends StatelessWidget {
  const NodeHeading(this.title, {super.key, this.fact});

  final String title;

  /// Left out when the node has not said.
  final String? fact;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: KubusSpace.s13,
      runSpacing: KubusSpace.s8,
      children: [
        Semantics(
          header: true,
          child: KubusFamilyBrandText(title, style: type.subheading),
        ),
        if (fact != null) Text(fact!, style: type.small),
      ],
    );
  }
}

/// A measure drawn in the family's squares. Each part takes its share of the
/// row in its own shade; what is left stays the quiet shade.
class NodeSquareBar extends StatelessWidget {
  const NodeSquareBar({super.key, required this.parts, required this.label});

  /// Share of the whole (0 to 1) and the shade it is drawn in.
  final List<(double, Color)> parts;

  /// What a screen reader hears instead of the squares.
  final String label;

  static const double square = 10;
  static const double gap = 4;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: CustomPaint(
          size: const Size(double.infinity, square),
          painter: _SquareBarPainter(
            parts: parts,
            rest: KubusFamilyColors.of(context).offset,
          ),
        ),
      );
}

class _SquareBarPainter extends CustomPainter {
  const _SquareBarPainter({required this.parts, required this.rest});

  final List<(double, Color)> parts;
  final Color rest;

  @override
  void paint(Canvas canvas, Size size) {
    const step = NodeSquareBar.square + NodeSquareBar.gap;
    final count = ((size.width + NodeSquareBar.gap) / step).floor();
    final shades = <Color>[];
    var share = 0.0;
    for (final (part, color) in parts) {
      share += part;
      // A part that is there at all keeps at least one square.
      var end = (share.clamp(0.0, 1.0) * count).round();
      if (part > 0 && end <= shades.length) end = shades.length + 1;
      while (shades.length < end && shades.length < count) {
        shades.add(color);
      }
    }
    for (var i = 0; i < count; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * step, 0, NodeSquareBar.square, NodeSquareBar.square),
        Paint()..color = i < shades.length ? shades[i] : rest,
      );
    }
  }

  @override
  bool shouldRepaint(_SquareBarPainter old) =>
      old.rest != rest || old.parts.toString() != parts.toString();
}

/// The family's flat actions: ink for the one that matters, underlined words
/// for the others.
class NodeButton extends StatelessWidget {
  const NodeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.solid = true,
    this.busy = false,
    this.destructive = false,
    this.wide = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool solid;
  final bool busy;
  final bool destructive;

  /// Fills the line, as the one action of a phone page does.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final ink =
        destructive ? KubusColorRoles.of(context).destructive : colors.ink;
    final button = TextButton(
      onPressed: busy ? null : onPressed,
      style: TextButton.styleFrom(
        minimumSize: Size(wide ? double.infinity : 44, 48),
        padding: EdgeInsets.symmetric(horizontal: solid ? KubusSpace.s21 : 0),
        shape: const RoundedRectangleBorder(),
        backgroundColor: solid ? ink : null,
        disabledBackgroundColor: solid ? colors.offset : null,
        foregroundColor: solid ? colors.ground : ink,
        disabledForegroundColor: colors.secondary,
        textStyle: type.control,
      ),
      child: busy
          ? const SizedBox(width: 48, height: 4, child: InlineLoading())
          : KubusFamilyBrandText(
              label,
              textAlign: TextAlign.center,
              style: solid
                  ? null
                  : const TextStyle(decoration: TextDecoration.underline),
            ),
    );
    return wide
        ? button
        : Align(alignment: AlignmentDirectional.centerStart, child: button);
  }
}

/// One square of a small set of numbers, such as how many jobs at once.
class NodeChoice extends StatelessWidget {
  const NodeChoice(
      {super.key,
      required this.label,
      required this.selected,
      required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 48,
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? colors.ink : colors.offset,
              width: 2,
            ),
          ),
          child: Text(label, style: type.control),
        ),
      ),
    );
  }
}

/// What stands over the camera: Back at the top, what to do at the bottom and
/// the way in without a camera. Flat family ground, square, no glass.
class NodeScannerChrome extends StatelessWidget {
  const NodeScannerChrome({
    super.key,
    required this.onBack,
    required this.onManual,
    this.message,
  });

  final VoidCallback onBack;
  final VoidCallback onManual;

  /// What went wrong with the last code, above the instruction.
  final String? message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    // On desktop Back stands where every Node sub page has it (R11).
    final grid = KubusGrid.of(context);
    Widget words(String text, {bool live = false}) => Semantics(
          liveRegion: live,
          child: ColoredBox(
            color: colors.ground,
            child: Padding(
              padding: const EdgeInsets.all(KubusSpace.s13),
              child: KubusFamilyBrandText(text, style: type.body),
            ),
          ),
        );
    return SafeArea(
      child: Padding(
        padding: grid.isDesktop
            ? EdgeInsets.fromLTRB(
                grid.gutter, KubusFamilySquare.top, grid.gutter, KubusSpace.s21)
            : const EdgeInsets.all(KubusSpace.s21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.topStart,
              child: grid.isDesktop
                  ? KubusBackSquare(onPressed: onBack)
                  : ColoredBox(
                      color: colors.ground,
                      child: IconButton(
                        tooltip:
                            MaterialLocalizations.of(context).backButtonTooltip,
                        // The arrow, not its target, starts on the margin.
                        padding: EdgeInsets.zero,
                        alignment: AlignmentDirectional.centerStart,
                        onPressed: onBack,
                        icon: KubusIcon(KubusGlyph.back, color: colors.ink),
                      ),
                    ),
            ),
            const SizedBox(height: KubusSpace.s13),
            Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (message case final fault?) ...[
                        words(fault, live: true),
                        const SizedBox(height: KubusSpace.s8),
                      ],
                      words(l10n.kubusNodeScanBody),
                      const SizedBox(height: KubusSpace.s8),
                      NodeButton(
                        label: l10n.kubusNodeScanManualAction,
                        wide: true,
                        onPressed: onManual,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
