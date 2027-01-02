import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_family_brand.dart';
import '../../common/kubus_icon.dart';
import '../../inline_loading.dart';
import '../../common/kubus_kind_square.dart';
import '../../forms/kubus_form.dart'
    show kubusCreatorFieldHeight, kubusPressedFieldPadding;

/// The fields of the family creators: a label over a square 2 px ink box,
/// square choices, square buttons and underlined picture links.
class CreatorLabel extends StatelessWidget {
  const CreatorLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => KubusFamilyBrandText(
        text,
        style: KubusFamilyType.of(context)
            .smallStrong
            .copyWith(color: KubusFamilyColors.of(context).secondary),
      );
}

class CreatorTextBox extends StatelessWidget {
  const CreatorTextBox({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.maxLines = 1,
    this.maxLength,
    this.readOnly = false,
    this.enabled = true,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.suffix,
    this.labelTrailing,
    this.inputFormatters,
    this.fieldHeight,
  }) : assert(suffix == null || (helper == null && validator == null),
            'the suffix is laid over the box; nothing may stand under it');

  /// A control at the end of the box, such as "clear". It is spoken and
  /// focused on its own.
  final Widget? suffix;

  /// A control on the far end of the label line, such as a field search.
  final Widget? labelTrailing;
  final List<TextInputFormatter>? inputFormatters;

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int maxLines;
  final int? maxLength;
  final bool readOnly;
  final bool enabled;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;

  /// The minimum height of the input box, without its label or helper text.
  final double? fieldHeight;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final error = KubusColorRoles.of(context).destructive;
    final fieldHeight =
        this.fieldHeight ?? (maxLines == 1 ? kubusCreatorFieldHeight : null);
    // A least height on the decoration does not stretch the outline, so the
    // lines are brought to it by the room above and below the words.
    final fontSize = MediaQuery.textScalerOf(context).scale(
      type.body.fontSize ?? 17,
    );
    final line = (fontSize * (type.body.height ?? 1)).ceilToDouble();
    final vertical = fieldHeight == null
        ? KubusSpace.s13
        : math.max(KubusSpace.s8, (fieldHeight - line * maxLines) / 2);
    // No gap: it would indent the helper and the error from the field's edge.
    OutlineInputBorder box(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          gapPadding: 0,
          borderSide: BorderSide(color: color, width: 2),
        );
    final field = MergeSemantics(
      child: Semantics(
          label: label,
          child: TextFormField(
            inputFormatters: inputFormatters,
            controller: controller,
            validator: validator,
            onChanged: onChanged,
            onFieldSubmitted: onSubmitted,
            minLines: maxLines > 1 ? maxLines : null,
            maxLines: maxLines,
            maxLength: maxLength,
            readOnly: readOnly,
            enabled: enabled,
            keyboardType: keyboardType,
            textCapitalization: textCapitalization,
            textInputAction: textInputAction,
            style: type.body,
            cursorColor: colors.active,
            decoration: InputDecoration(
              filled: true,
              fillColor: colors.ground,
              hoverColor: colors.ground,
              isDense: true,
              // The inner room stands as an empty box at each side, so that the
              // helper, the error and the counter start on the field's edge.
              contentPadding: EdgeInsets.symmetric(vertical: vertical),
              constraints: fieldHeight == null
                  ? null
                  : BoxConstraints(minHeight: fieldHeight),
              prefixIcon: const SizedBox(width: KubusSpace.s13),
              prefixIconConstraints: const BoxConstraints(),
              suffixIcon: SizedBox(
                  width: suffix == null
                      ? KubusSpace.s13
                      : kMinInteractiveDimension),
              suffixIconConstraints: const BoxConstraints(),
              hintText: hint,
              // A hint is read whole, however large the text.
              hintMaxLines: 12,
              hintStyle: type.body.copyWith(color: colors.secondary),
              helperText: helper,
              helperMaxLines: 6,
              helperStyle: type.small,
              errorMaxLines: 4,
              errorStyle: type.small.copyWith(color: error),
              // The limit is enforced; the running count is noise.
              counterText: '',
              enabledBorder: box(colors.ink),
              disabledBorder: box(colors.offset),
              focusedBorder: box(colors.active),
              errorBorder: box(error),
              focusedErrorBorder: box(error),
            ),
          )),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The box carries one label for a screen reader. A label-line action
        // remains a separate control beside the visible words.
        if (labelTrailing == null)
          ExcludeSemantics(child: CreatorLabel(label))
        else
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: KubusSpace.s13,
            children: [
              ExcludeSemantics(child: CreatorLabel(label)),
              labelTrailing!,
            ],
          ),
        const SizedBox(height: KubusSpace.s8),
        Stack(
          children: [
            field,
            if (suffix != null)
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                child: Center(
                  child: SizedBox.square(
                    dimension: kMinInteractiveDimension,
                    child: suffix,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

enum CreatorChoiceStyle { standard, markerLayer }

/// One radio choice row, moved through with the arrow keys. [visible] options
/// stand open; the rest wait under [moreLabel] until asked for, or until one of
/// them is the choice. [CreatorChoiceStyle.markerLayer] keeps the map editor's
/// Layer drawing.
class CreatorChoice<T> extends StatefulWidget {
  const CreatorChoice({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.onSelectedAgain,
    this.visible,
    this.moreLabel,
    this.help,
    this.style = CreatorChoiceStyle.standard,
    this.wide = false,
    this.trailing,
  });

  final String label;
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T>? onSelected;

  /// A press on the word that is already chosen, where that means something,
  /// such as reading it once more.
  final VoidCallback? onSelectedAgain;
  final int? visible;
  final String? moreLabel;

  /// A sentence about the chosen one, under the row.
  final String? help;
  final CreatorChoiceStyle style;
  final bool wide;
  final Widget? trailing;

  @override
  State<CreatorChoice<T>> createState() => _CreatorChoiceState<T>();
}

class _CreatorChoiceState<T> extends State<CreatorChoice<T>> {
  bool _open = false;

  /// Nothing is chosen when the row first stands there: frames say that these
  /// words can be chosen, begin on the edge, and stay after the choice.
  late final bool _framed =
      widget.options.every((option) => option.$1 != widget.selected);

  @override
  Widget build(BuildContext context) {
    final count = widget.visible ?? widget.options.length;
    final all = _open ||
        count >= widget.options.length ||
        widget.options.skip(count).any((o) => o.$1 == widget.selected);
    final shown = all ? widget.options : widget.options.take(count).toList();
    final help = widget.help;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CreatorLabel(widget.label),
        const SizedBox(height: KubusSpace.s8),
        RadioGroup<T>(
          groupValue: widget.selected,
          onChanged: (value) {
            if (value == null && widget.onSelectedAgain != null) {
              widget.onSelectedAgain!();
            } else if (value != null || null is T) {
              widget.onSelected?.call(value as T);
            }
          },
          child: Builder(
            builder: (context) => Wrap(
              spacing: KubusSpace.s8,
              runSpacing: KubusSpace.s8,
              children: [
                for (var i = 0; i < shown.length; i++)
                  _Tile<T>(
                    key: Key('choice_$i'),
                    value: shown[i].$1,
                    label: shown[i].$2,
                    enabled: widget.onSelected != null,
                    again: widget.onSelectedAgain != null,
                    style: widget.style,
                    wide: widget.wide,
                    framed: _framed,
                    group: RadioGroup.maybeOf<T>(context)!,
                  ),
                if (widget.trailing != null) widget.trailing!,
                if (!all && widget.moreLabel != null)
                  InkWell(
                    onTap: () => setState(() => _open = true),
                    child: _Word(
                      label: widget.moreLabel!,
                      framed: _framed,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (help != null) ...[
          const SizedBox(height: KubusSpace.s8),
          KubusFamilyBrandText(help, style: KubusFamilyType.of(context).small),
        ],
      ],
    );
  }
}

class _Tile<T> extends StatefulWidget {
  const _Tile({
    super.key,
    required this.value,
    required this.label,
    required this.enabled,
    required this.again,
    required this.style,
    required this.wide,
    required this.framed,
    required this.group,
  });

  final T value;
  final String label;
  final bool enabled;
  final bool again;
  final CreatorChoiceStyle style;
  final bool wide, framed;
  final RadioGroupRegistry<T> group;

  @override
  State<_Tile<T>> createState() => _TileState<T>();
}

class _TileState<T> extends State<_Tile<T>> {
  final _focus = FocusNode();

  /// Focus that came with a tap or click: the arrow keys start from here, and
  /// no ring is drawn around the word that was just pressed.
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _pressed = false;
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return Listener(
      onPointerDown: (_) {
        if (!widget.enabled) return;
        _pressed = true;
        _focus.requestFocus();
      },
      child: MergeSemantics(
        child: RawRadio<T>(
          value: widget.value,
          focusNode: _focus,
          autofocus: false,
          toggleable: widget.again,
          enabled: widget.enabled,
          groupRegistry: widget.group,
          mouseCursor: WidgetStatePropertyAll(
            widget.enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
          ),
          builder: (context, state) {
            final chosen = state.value == true;
            return _Word(
              label: widget.label,
              selected: chosen,
              style: widget.style,
              wide: widget.wide,
              framed: widget.framed,
              fill: !chosen
                  ? null
                  : widget.enabled
                      ? colors.ink
                      : colors.secondary,
              color: chosen
                  ? colors.ground
                  : widget.enabled
                      ? colors.ink
                      : colors.secondary,
              focused: state.states.contains(WidgetState.focused) && !_pressed,
            );
          },
        ),
      ),
    );
  }
}

/// The words of one choice, 44 px to touch.
class _Word extends StatelessWidget {
  const _Word({
    required this.label,
    required this.color,
    this.selected = false,
    this.style = CreatorChoiceStyle.standard,
    this.wide = false,
    this.framed = false,
    this.fill,
    this.focused = false,
  });

  final String label;
  final Color color;
  final bool selected;
  final CreatorChoiceStyle style;
  final bool wide, framed;
  final Color? fill;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final family = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    if (style == CreatorChoiceStyle.markerLayer) {
      final selectedColor = !wide && selected;
      return Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        // With the frame 13 and 9 from the words on a phone, 15 and 11 wide.
        padding: EdgeInsets.symmetric(
          horizontal: wide ? 13 : 11,
          vertical: wide ? 9 : 7,
        ),
        decoration: BoxDecoration(
          color: selectedColor ? family.ink : family.ground,
          // The keyboard ring stands on either width and moves nothing.
          border: Border.all(
            color: focused
                ? family.active
                : !wide
                    ? Colors.transparent
                    : selected
                        ? family.ink
                        : family.offset,
            width: 2,
          ),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            label,
            style: (selected || wide ? type.control : type.body).copyWith(
              color: selectedColor
                  ? family.ground
                  : selected || wide
                      ? family.ink
                      : family.secondary,
            ),
          ),
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
      padding: const EdgeInsets.symmetric(
        horizontal: KubusSpace.s13,
        vertical: KubusSpace.s8,
      ),
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(
          color: focused
              ? family.active
              : framed
                  ? fill ?? family.offset
                  : Colors.transparent,
          width: 2,
        ),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: KubusFamilyBrandText(
          label,
          style: type.smallStrong.copyWith(color: color),
        ),
      ),
    );
  }
}

/// The square action of a creator: ink filled, or a 2 px ink outline.
class CreatorButton extends StatelessWidget {
  const CreatorButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = true,
    this.busy = false,
    this.destructive = false,
    this.icon,
    this.minWidth = 0,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final bool busy;

  /// For an outlined button that removes something.
  final bool destructive;
  final KubusGlyph? icon;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final enabled = onPressed != null && !busy;
    final foreground = !enabled
        ? colors.secondary
        : filled
            ? colors.ground
            : destructive
                ? KubusColorRoles.of(context).destructive
                : colors.ink;
    final control = KubusFamilyType.of(context)
        .control
        .copyWith(color: foreground, decoration: TextDecoration.none);
    final style = ButtonStyle(
      shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
      minimumSize: WidgetStatePropertyAll(Size(minWidth, 55)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: KubusSpace.s21,
          vertical: KubusSpace.s8,
        ),
      ),
      backgroundColor: WidgetStatePropertyAll(
        !filled
            ? colors.ground
            : enabled
                ? colors.ink
                : colors.offset,
      ),
      foregroundColor: WidgetStatePropertyAll(foreground),
      // The theme underlines text buttons, which are links; this is a block.
      textStyle: WidgetStatePropertyAll(control),
      side: filled
          ? null
          : WidgetStatePropertyAll(
              BorderSide(
                color: enabled ? foreground : colors.offset,
                width: 2,
              ),
            ),
      elevation: const WidgetStatePropertyAll(0),
    );
    final text = KubusFamilyBrandText(
      label,
      textAlign: TextAlign.center,
      style: control,
    );
    return TextButton(
      style: style,
      onPressed: enabled ? onPressed : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) ...[
            const SizedBox(
              width: 18,
              height: 18,
              child: InlineLoading(tileSize: 4),
            ),
            const SizedBox(width: KubusSpace.s8),
          ] else if (icon != null) ...[
            KubusIcon(icon!, size: 20, color: foreground),
            const SizedBox(width: KubusSpace.s8),
          ],
          Flexible(child: text),
        ],
      ),
    );
  }
}

/// A text action in a creator. Most links use the family's blue link role;
/// [isInkAction] is reserved for the approved picture-adjacent and Back actions.
class CreatorLink extends StatelessWidget {
  const CreatorLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.semanticLabel,
    this.isInkAction = false,
    this.isDestructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final KubusGlyph? icon;
  final String? semanticLabel;
  final bool isInkAction;

  /// Removes something for good: red, underlined like every other link.
  final bool isDestructive;

  static Widget leading(
    String label,
    KubusGlyph icon,
    VoidCallback onPressed,
  ) =>
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: CreatorLink(label: label, icon: icon, onPressed: onPressed),
      );

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final enabled = onPressed != null;
    final color = !enabled
        ? colors.secondary
        : isDestructive
            ? KubusColorRoles.of(context).destructive
            : isInkAction
                ? colors.ink
                : colors.active;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      onTap: semanticLabel == null ? null : onPressed,
      child: InkWell(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                KubusIcon(icon!, size: 20, color: color),
                const SizedBox(width: KubusSpace.s8),
              ],
              Flexible(
                child: Text(
                  label,
                  style: KubusFamilyType.of(context).control.copyWith(
                        color: color,
                        decoration: enabled
                            ? TextDecoration.underline
                            : TextDecoration.none,
                        decorationColor: enabled ? color : null,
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

class CreatorFieldPair extends StatelessWidget {
  const CreatorFieldPair(this.first, this.second, {super.key});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(300)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      first,
                      const SizedBox(height: KubusSpace.s21),
                      second,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: first),
                      const SizedBox(width: KubusSpace.s13),
                      Expanded(child: second),
                    ],
                  ),
      );
}

/// What went wrong, in words, beside a 13 px square in the error colour.
class CreatorProblem extends StatelessWidget {
  const CreatorProblem(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(
                  top: KubusKindSquare.topBeside(
                      context, KubusFamilyType.of(context).body)),
              child: ColoredBox(
                color: KubusColorRoles.of(context).destructive,
                child: const SizedBox.square(dimension: KubusSpace.s13),
              ),
            ),
            const SizedBox(width: KubusSpace.s8),
            Expanded(
              child: KubusFamilyBrandText(
                text,
                style: KubusFamilyType.of(context).body,
              ),
            ),
          ],
        ),
      );
}

/// A value that is picked, not typed: the label over a square ink box that
/// opens the picker, with a way to clear it.
class CreatorPickBox<T> extends StatelessWidget {
  const CreatorPickBox({
    super.key,
    required this.label,
    required this.value,
    required this.text,
    required this.onPick,
    this.onClear,
    this.clearLabel,
    this.named = false,
  });

  final String label;
  final T? value;

  /// The value in words, or what to choose while there is none.
  final String text;
  final VoidCallback onPick;
  final VoidCallback? onClear;
  final String? clearLabel;

  /// Something is chosen and [text] names it, though its record is not here.
  final bool named;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        CreatorLabel(label),
        const SizedBox(height: KubusSpace.s8),
        Semantics(
          button: true,
          label: '$label, $text',
          excludeSemantics: true,
          onTap: onPick,
          child: InkWell(
            onTap: onPick,
            child: Container(
              constraints:
                  const BoxConstraints(minHeight: kubusCreatorFieldHeight),
              padding: const EdgeInsets.symmetric(
                horizontal: kubusPressedFieldPadding,
                vertical: KubusSpace.s8,
              ),
              decoration: BoxDecoration(
                border: Border.all(color: colors.ink, width: 2),
              ),
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                text,
                style: value == null && !named
                    ? type.body.copyWith(color: colors.secondary)
                    : type.body,
              ),
            ),
          ),
        ),
        if (onClear != null && (value != null || named) && clearLabel != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CreatorLink(label: clearLabel!, onPressed: onClear),
          ),
      ],
    );
  }
}
