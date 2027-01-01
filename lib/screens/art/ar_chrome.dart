import 'dart:async';

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_square_button.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/common/kubus_stock_icon.dart';

/// One entry in the mode bar.
@immutable
class ArModeOption {
  const ArModeOption({
    required this.id,
    required this.icon,
    required this.label,
  });

  final String id;
  final IconData icon;
  final String label;
}

/// The single contextual action for the current mode.
@immutable
class ArPrimaryAction {
  const ArPrimaryAction({
    required this.label,
    required this.icon,
    this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
}

/// A supporting action shown beside or above the primary action.
@immutable
class ArSecondaryAction {
  const ArSecondaryAction({
    required this.label,
    required this.icon,
    this.onPressed,
    this.hideWhenUnavailable = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool hideWhenUnavailable;
}

/// Live capture readout shown inside the guidance surface.
@immutable
class ArCaptureReadout {
  const ArCaptureReadout({
    required this.coverage,
    required this.detail,
    this.animate = false,
  });

  final double coverage;
  final String detail;
  final bool animate;
}

/// Measured transfer progress, shown while a capture is streaming to a node.
@immutable
class ArTransferReadout {
  const ArTransferReadout({required this.label, this.fraction});

  final String label;
  final double? fraction;
}

/// A date or other compact one-of-several choice on the camera chrome.
@immutable
class ArTextChoice {
  const ArTextChoice({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;
}

/// Status and rare camera actions at the top edge of the live view.
class ArStatusHeader extends StatelessWidget {
  const ArStatusHeader({
    super.key,
    required this.statusLabel,
    required this.statusAccent,
    required this.onOpenMore,
    required this.moreTooltip,
    this.onBack,
    this.backTooltip,
    this.onToggleFlash,
    this.flashTooltip,
    this.flashEnabled = false,
    this.isError = false,
  });

  final String statusLabel;
  final Color statusAccent;
  final VoidCallback onOpenMore;
  final String moreTooltip;
  final VoidCallback? onBack;
  final String? backTooltip;
  final VoidCallback? onToggleFlash;
  final String? flashTooltip;
  final bool flashEnabled;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? 34 : 21,
        wide ? 34 : 21,
        wide ? 34 : 21,
        0,
      ),
      child: Row(
        children: [
          if (onBack != null) ...[
            _HeaderAction(
              glyph: KubusGlyph.back,
              label: backTooltip ?? '',
              onPressed: onBack,
            ),
            const SizedBox(width: KubusSpace.s8),
          ],
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => SizedBox(
                width: wide && constraints.maxWidth > 420
                    ? 420
                    : constraints.maxWidth,
                child: ArStatusPill(
                  label: statusLabel,
                  accent: statusAccent,
                  isError: isError,
                ),
              ),
            ),
          ),
          if (onToggleFlash != null) ...[
            _HeaderAction(
              glyph: KubusGlyph.flash,
              label: flashTooltip ?? '',
              selected: flashEnabled,
              onPressed: onToggleFlash,
            ),
            const SizedBox(width: KubusSpace.s8),
          ],
          _HeaderAction(
            glyph: KubusGlyph.more,
            label: moreTooltip,
            onPressed: onOpenMore,
          ),
        ],
      ),
    );
  }
}

class ArStatusPill extends StatelessWidget {
  const ArStatusPill({
    super.key,
    required this.label,
    required this.accent,
    this.isError = false,
  });

  final String label;
  final Color accent;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Semantics(
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 44),
          color: colors.ground,
          padding: const EdgeInsets.symmetric(
            horizontal: KubusSpace.s13,
            vertical: KubusSpace.s8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.max,
            children: [
              if (isError) ...[
                Container(width: 13, height: 13, color: accent),
                const SizedBox(width: KubusSpace.s8),
              ],
              Flexible(
                child: Text(
                  label,
                  softWrap: true,
                  style: type.body.copyWith(
                    color: colors.ink,
                    fontSize: 17,
                    height: 24 / 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final KubusGlyph glyph;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final foreground = selected
        ? colors.ground
        : onPressed == null
            ? colors.secondary
            : colors.ink;
    return KubusPressable(
      label: label,
      tooltip: label,
      onPressed: onPressed,
      selected: selected,
      child: Container(
        width: 44,
        height: 44,
        color: selected ? colors.ink : colors.ground,
        alignment: Alignment.center,
        child: KubusIcon(
          glyph,
          size: 24,
          color: foreground,
        ),
      ),
    );
  }
}

/// Guidance, capture coverage and transfer progress share one ground plate.
class ArContextualGuidance extends StatefulWidget {
  const ArContextualGuidance({
    super.key,
    this.message,
    this.capture,
    this.transfer,
    this.modeLabel,
    this.linkLabel,
    this.onLink,
    this.liveRegion = false,
  });

  final String? message;
  final ArCaptureReadout? capture;
  final ArTransferReadout? transfer;
  final String? modeLabel;
  final String? linkLabel;
  final VoidCallback? onLink;
  final bool liveRegion;

  bool get isEmpty =>
      message == null &&
      capture == null &&
      transfer == null &&
      modeLabel == null &&
      linkLabel == null;

  @override
  State<ArContextualGuidance> createState() => _ArContextualGuidanceState();
}

class _ArContextualGuidanceState extends State<ArContextualGuidance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _offset;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 180),
      vsync: this,
    );
    _offset = Tween<double>(begin: 8, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_started) {
      _started = true;
      unawaited(_controller.forward());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEmpty) return const SizedBox.shrink();
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final content = Container(
      width: double.infinity,
      color: colors.ground,
      padding: const EdgeInsets.all(KubusSpace.s13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.modeLabel != null)
            Padding(
              padding: EdgeInsets.only(
                bottom: widget.message == null ? 0 : KubusSpace.s8,
              ),
              child: Text(
                widget.modeLabel!,
                style: type.body.copyWith(
                  color: colors.ink,
                  fontSize: 17,
                  height: 24 / 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          if (widget.message != null)
            Semantics(
              liveRegion: widget.liveRegion,
              label: widget.message,
              child: ExcludeSemantics(
                child: Text(
                  widget.message!,
                  style: type.body.copyWith(
                    color: colors.ink,
                    fontSize: 17,
                    height: 24 / 17,
                  ),
                ),
              ),
            ),
          if (widget.capture != null) ...[
            const SizedBox(height: KubusSpace.s8),
            InlineLoading(
              height: 8,
              progress: widget.capture!.coverage,
              color: colors.ink,
              animate: widget.capture!.animate,
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(
              widget.capture!.detail,
              style: type.body.copyWith(
                color: colors.ink,
                fontSize: 17,
                height: 24 / 17,
              ),
            ),
          ],
          if (widget.transfer != null) ...[
            const SizedBox(height: KubusSpace.s8),
            InlineLoading(
              height: 8,
              progress: widget.transfer!.fraction,
              color: colors.ink,
              animate: widget.transfer!.fraction == null,
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(
              widget.transfer!.label,
              style: type.body.copyWith(
                color: colors.ink,
                fontSize: 17,
                height: 24 / 17,
              ),
            ),
          ],
          if (widget.linkLabel != null && widget.onLink != null) ...[
            if (widget.message != null ||
                widget.modeLabel != null ||
                widget.capture != null ||
                widget.transfer != null)
              const SizedBox(height: KubusSpace.s8),
            KubusPressable(
              label: widget.linkLabel!,
              onPressed: widget.onLink,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
                child: Text(
                  widget.linkLabel!,
                  style: type.link.copyWith(
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return AnimatedBuilder(
      animation: _controller,
      child: content,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _offset.value),
        child: child,
      ),
    );
  }
}

/// The live mode bar replaces the family island over the camera.
class ArModeDock extends StatelessWidget {
  const ArModeDock({
    super.key,
    required this.modes,
    required this.selectedModeId,
    required this.onSelect,
    required this.onBackToMap,
    required this.backToMapLabel,
  });

  final List<ArModeOption> modes;
  final String selectedModeId;
  final ValueChanged<String> onSelect;
  final VoidCallback onBackToMap;
  final String backToMapLabel;

  KubusGlyph? _glyph(String id) => switch (id) {
        'scan' => KubusGlyph.scan,
        'place' => KubusGlyph.locate,
        'view' => KubusGlyph.layers,
        'create' => KubusGlyph.camera,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final textStyle = type.body.copyWith(
      color: colors.ground,
      fontSize: 15,
      height: 1,
      fontWeight: FontWeight.w800,
    );
    final current =
        modes.where((mode) => mode.id == selectedModeId).firstOrNull;
    var labelWidth = 0.0;
    if (current != null) {
      final painter = TextPainter(
        text: TextSpan(text: current.label, style: textStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      labelWidth = painter.width;
      painter.dispose();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const cell = 44.0;
        const gap = 8.0;
        final baseWidth = cell * (modes.length + 1) + gap * modes.length + 8;
        // The selected cell needs its glyph, gap and side padding as well as
        // the measured word. Hiding the word below this threshold keeps every
        // camera-mode square at 44 px on narrow screens with enlarged text.
        final requiredLabelWidth = labelWidth + 46;
        final showLabel = constraints.maxWidth >=
            baseWidth +
                (requiredLabelWidth > cell ? requiredLabelWidth - cell : 0);
        final children = <Widget>[
          _mapCell(context, colors),
          for (var index = 0; index < modes.length; index++) ...[
            const SizedBox(width: gap),
            if (modes[index].id == selectedModeId && showLabel)
              Expanded(child: _modeCell(context, modes[index], true, textStyle))
            else
              SizedBox(
                width: cell,
                child: _modeCell(context, modes[index], false, textStyle),
              ),
          ],
        ];
        return KubusOffsetBlock(
          color: colors.ink,
          offsetColor: colors.offset,
          child: Container(
            height: 56,
            padding: const EdgeInsets.all(4),
            color: colors.ink,
            child: Row(children: children),
          ),
        );
      },
    );
  }

  Widget _mapCell(BuildContext context, KubusFamilyColors colors) =>
      KubusPressable(
        label: backToMapLabel,
        tooltip: backToMapLabel,
        onPressed: onBackToMap,
        child: Container(
          width: 44,
          height: 48,
          color: colors.ink,
          alignment: Alignment.center,
          child: KubusIcon(KubusGlyph.map, size: 22, color: colors.ground),
        ),
      );

  Widget _modeCell(
    BuildContext context,
    ArModeOption mode,
    bool showLabel,
    TextStyle textStyle,
  ) {
    final colors = KubusFamilyColors.of(context);
    final selected = mode.id == selectedModeId;
    final foreground = selected ? colors.ink : colors.ground;
    final glyph = _glyph(mode.id);
    return KubusPressable(
      label: mode.label,
      tooltip: showLabel ? null : mode.label,
      selected: selected,
      onPressed: () => onSelect(mode.id),
      child: Container(
        height: 48,
        padding:
            EdgeInsets.symmetric(horizontal: showLabel ? KubusSpace.s8 : 0),
        color: selected ? colors.ground : colors.ink,
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (glyph != null)
              KubusIcon(glyph, size: 22, color: foreground)
            else
              KubusStockIcon(mode.icon, size: 22, color: foreground),
            if (showLabel) ...[
              const SizedBox(width: KubusSpace.s8),
              Text(
                mode.label,
                maxLines: 1,
                style: textStyle.copyWith(color: foreground),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Contextual actions above the mode bar.
class ArControlsRegion extends StatelessWidget {
  const ArControlsRegion({
    super.key,
    this.primaryAction,
    this.secondaryActions = const <ArSecondaryAction>[],
    this.choices = const <ArTextChoice>[],
  });

  final ArPrimaryAction? primaryAction;
  final List<ArSecondaryAction> secondaryActions;
  final List<ArTextChoice> choices;

  KubusGlyph? _glyphFor(IconData icon) {
    if (icon == Icons.close) return KubusGlyph.close;
    if (icon == Icons.rotate_right) return KubusGlyph.rotate;
    if (icon == Icons.zoom_in || icon == Icons.add) return KubusGlyph.add;
    if (icon == Icons.zoom_out || icon == Icons.remove) return KubusGlyph.minus;
    if (icon == Icons.check) return KubusGlyph.check;
    if (icon == Icons.qr_code_scanner) return KubusGlyph.scan;
    if (icon == Icons.add_location) return KubusGlyph.locate;
    return null;
  }

  Widget _secondaryButton(BuildContext context, ArSecondaryAction item) {
    final colors = KubusFamilyColors.of(context);
    final glyph = _glyphFor(item.icon);
    return KubusPressable(
      label: item.label,
      tooltip: item.label,
      onPressed: item.onPressed,
      child: Container(
        width: 48,
        height: 48,
        color: colors.ground,
        alignment: Alignment.center,
        child: glyph == null
            ? KubusStockIcon(
                item.icon,
                size: 22,
                color: item.onPressed == null ? colors.secondary : colors.ink,
              )
            : KubusIcon(
                glyph,
                size: 22,
                color: item.onPressed == null ? colors.secondary : colors.ink,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => buildActions(context);

  Widget buildActions(BuildContext context) {
    final action = primaryAction;
    if (action == null && secondaryActions.isEmpty && choices.isEmpty) {
      return const SizedBox.shrink();
    }
    final secondary = <Widget>[
      for (final item in secondaryActions)
        if (!item.hideWhenUnavailable || item.onPressed != null)
          _secondaryButton(context, item),
    ];

    Widget primary(double width) => KubusOffsetBlock(
          child: SizedBox(
            width: width,
            child: KubusSquareButton(
              label: action!.label,
              onPressed: action.onPressed,
              icon: _glyphFor(action.icon),
            ),
          ),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final secondaryWidth = secondary.isEmpty
            ? 0.0
            : secondary.length * 48 + (secondary.length - 1) * KubusSpace.s8;
        if (action == null) return _choicesAndSecondary(context, secondary);
        final actionWidth =
            constraints.maxWidth - secondaryWidth - KubusSpace.s8;
        final inline =
            secondary.isNotEmpty && secondary.length < 4 && actionWidth >= 116;
        if (inline) {
          return Row(
            children: [
              for (var index = 0; index < secondary.length; index++) ...[
                if (index > 0) const SizedBox(width: KubusSpace.s8),
                secondary[index],
              ],
              const SizedBox(width: KubusSpace.s8),
              Expanded(child: primary(actionWidth)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (choices.isNotEmpty) _choiceRow(context),
            if (choices.isNotEmpty && secondary.isNotEmpty)
              const SizedBox(height: KubusSpace.s8),
            if (secondary.isNotEmpty)
              Wrap(
                spacing: KubusSpace.s8,
                runSpacing: KubusSpace.s8,
                children: secondary,
              ),
            if (secondary.isNotEmpty) const SizedBox(height: KubusSpace.s8),
            primary(constraints.maxWidth),
          ],
        );
      },
    );
  }

  Widget _choicesAndSecondary(
    BuildContext context,
    List<Widget> secondary,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (choices.isNotEmpty) _choiceRow(context),
          if (choices.isNotEmpty && secondary.isNotEmpty)
            const SizedBox(height: KubusSpace.s8),
          if (secondary.isNotEmpty)
            Wrap(
              spacing: KubusSpace.s8,
              runSpacing: KubusSpace.s8,
              children: secondary,
            ),
        ],
      );

  Widget _choiceRow(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var index = 0; index < choices.length; index++) ...[
              if (index > 0) const SizedBox(width: KubusSpace.s8),
              _choiceButton(context, choices[index]),
            ],
          ],
        ),
      );

  Widget _choiceButton(BuildContext context, ArTextChoice choice) {
    final colors = KubusFamilyColors.of(context);
    return KubusPressable(
      label: choice.label,
      selected: choice.selected,
      onPressed: choice.onSelected,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
        alignment: Alignment.center,
        color: choice.selected ? colors.ink : colors.ground,
        child: Text(
          choice.label,
          style: KubusFamilyType.of(context)
              .control
              .copyWith(color: choice.selected ? colors.ground : colors.ink),
        ),
      ),
    );
  }
}

/// The camera remains the full view; chrome sits on its edges and leaves the
/// middle clear for tracking and placement.
class ArScreenChrome extends StatelessWidget {
  const ArScreenChrome({
    super.key,
    required this.cameraSurface,
    required this.controls,
    required this.modeDock,
    this.cameraLabel,
    this.header,
    this.guidance,
    this.guidanceChanges,
    this.overlay,
  });

  final Widget cameraSurface;
  final Widget controls;
  final Widget modeDock;
  final String? cameraLabel;
  final Widget? header;

  /// Asked for its words again at every [guidanceChanges], so that they never
  /// tell an older state than the header and the controls beside them.
  final ArContextualGuidance? Function()? guidance;
  final Listenable? guidanceChanges;
  final Widget? overlay;

  Widget _guidance({double side = 0}) {
    Widget build() {
      final current = guidance?.call();
      if (current == null || current.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.fromLTRB(side, 0, side, KubusSpace.s21),
        child: current,
      );
    }

    final changes = guidanceChanges;
    return changes == null
        ? build()
        : ListenableBuilder(listenable: changes, builder: (_, __) => build());
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final safeTop = MediaQuery.paddingOf(context).top;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final wide = size.width >= 1024;
    final camera = cameraLabel == null
        ? cameraSurface
        : Semantics(label: cameraLabel, image: true, child: cameraSurface);
    return Stack(
      children: [
        Positioned.fill(child: camera),
        if (overlay != null) Positioned.fill(child: overlay!),
        if (wide)
          ..._wideLayout(safeTop, safeBottom)
        else
          _phoneLayout(context, safeBottom),
      ],
    );
  }

  List<Widget> _wideLayout(
    double safeTop,
    double safeBottom,
  ) =>
      [
        if (header != null)
          Positioned(top: safeTop, left: 0, right: 0, child: header!),
        Positioned(
          right: KubusSpace.s34,
          bottom: safeBottom + 98,
          width: 377,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _guidance(),
              controls,
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: safeBottom + KubusSpace.s21,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 377),
              child: modeDock,
            ),
          ),
        ),
      ];

  Widget _phoneLayout(BuildContext context, double safeBottom) => SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            primary: false,
            hitTestBehavior: HitTestBehavior.deferToChild,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: EdgeInsets.only(bottom: safeBottom + KubusSpace.s21),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header ?? const SizedBox.shrink(),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _guidance(side: KubusSpace.s21),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KubusSpace.s21,
                          ),
                          child: controls,
                        ),
                        const SizedBox(height: KubusSpace.s21),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KubusSpace.s21,
                          ),
                          child: modeDock,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
