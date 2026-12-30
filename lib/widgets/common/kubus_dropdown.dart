import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_icon.dart';

/// One choice out of a list. Open, it is the menu every other menu of the app
/// is: paper ground, the 2 px ink frame, a quiet row for what is chosen.
/// Material's own drop-down paints a soft shadow and a coloured row and lets
/// neither be changed.
class KubusDropdown<T> extends StatefulWidget {
  const KubusDropdown({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.selectedItemBuilder,
    this.hint,
    this.style,
    this.icon = const KubusIcon(KubusGlyph.chevron),
    this.menuWidth,
    this.decoration,
    this.wraps = false,
    this.focusColor,
  });

  final List<DropdownMenuItem<T>> items;
  final T? value;

  /// Null switches the choice off.
  final ValueChanged<T?>? onChanged;

  /// What stands in the closed control, one for each of [items].
  final DropdownButtonBuilder? selectedItemBuilder;

  /// Stands in the closed control while [value] is none of [items].
  final Widget? hint;
  final TextStyle? style;
  final Widget icon;

  /// The open list. The width of the closed control unless said otherwise.
  final double? menuWidth;

  /// The frame of a form field. Without it the control is only its line.
  final InputDecoration? decoration;

  /// As tall as what it shows, for a choice of several lines or a set height.
  /// Otherwise the control has the height of one line.
  final bool wraps;
  final Color? focusColor;

  @override
  State<KubusDropdown<T>> createState() => _KubusDropdownState<T>();
}

class _KubusDropdownState<T> extends State<KubusDropdown<T>> {
  bool _open = false;
  bool _focused = false;
  ModalRoute<Object?>? _menu;

  /// The list closes with the page it belongs to.
  @override
  void dispose() {
    final menu = _menu;
    if (_open && menu != null && menu.isActive) {
      menu.navigator?.removeRoute(menu);
    }
    super.dispose();
  }

  bool get _enabled => widget.onChanged != null && widget.items.isNotEmpty;

  int get _index =>
      widget.items.indexWhere((item) => item.value == widget.value);

  Future<void> _choose() async {
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final box = context.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    final width = widget.menuWidth ?? at.width;
    final items = widget.items;
    setState(() => _open = true);
    final chosen = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(at, Offset.zero & overlay.size),
      initialValue: _index < 0 ? null : _index,
      constraints: BoxConstraints(minWidth: width, maxWidth: width),
      items: [
        for (final (index, item) in items.indexed)
          PopupMenuItem<int>(
            value: index,
            enabled: item.enabled,
            child: Builder(builder: (context) {
              _menu = ModalRoute.of(context);
              return item.child;
            }),
          ),
      ],
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (chosen != null) widget.onChanged?.call(items[chosen].value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final style = widget.style ?? Theme.of(context).textTheme.titleMedium!;
    final decoration = widget.decoration;
    final index = _index;
    final shown = index < 0
        ? widget.hint
        : widget.selectedItemBuilder?.call(context)[index] ??
            widget.items[index].child;
    final lines = decoration == null || widget.wraps;

    Widget closed = Row(
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            heightFactor: 1,
            child: shown,
          ),
        ),
        widget.icon,
      ],
    );
    closed = lines
        ? ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: decoration != null
                  ? 24
                  : widget.wraps
                      ? 0
                      : kMinInteractiveDimension,
            ),
            child: closed,
          )
        : SizedBox(
            height: math.max(
              24,
              MediaQuery.textScalerOf(context)
                  .scale((style.fontSize ?? 15) * (style.height ?? 1)),
            ),
            child: closed,
          );
    closed = DefaultTextStyle(
      style: _enabled ? style : style.copyWith(color: colors.secondary),
      child: IconTheme(
        data: IconThemeData(
          color: _enabled ? colors.ink : colors.secondary,
          size: 24,
        ),
        child: closed,
      ),
    );
    if (decoration != null) {
      closed = InputDecorator(
        decoration: decoration.copyWith(enabled: _enabled),
        isEmpty: shown == null,
        isFocused: _focused || _open,
        child: closed,
      );
    }
    return Semantics(
      button: true,
      expanded: _open,
      child: InkWell(
        onTap: _enabled ? () => unawaited(_choose()) : null,
        onFocusChange: (value) {
          if (_focused != value) setState(() => _focused = value);
        },
        // The theme's strong fill would cover words in the active colour.
        focusColor: decoration == null
            ? widget.focusColor ?? colors.active.withValues(alpha: 0.16)
            : Colors.transparent,
        hoverColor: decoration == null ? null : Colors.transparent,
        child: closed,
      ),
    );
  }
}

/// [KubusDropdown] as a field of a form, with the form's own check.
class KubusDropdownField<T> extends FormField<T> {
  KubusDropdownField({
    super.key,
    super.initialValue,
    super.validator,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?>? onChanged,
    required InputDecoration decoration,
    Widget? hint,
    TextStyle? style,
    bool wraps = false,
  }) : super(
          builder: (field) => KubusDropdown<T>(
            items: items,
            value: field.value,
            hint: hint,
            style: style,
            wraps: wraps,
            decoration: decoration.copyWith(errorText: field.errorText),
            onChanged: onChanged == null
                ? null
                : (value) {
                    field.didChange(value);
                    onChanged(value);
                  },
          ),
        );

  @override
  FormFieldState<T> createState() => _KubusDropdownFieldState<T>();
}

/// The choice can also change behind the field: it follows.
class _KubusDropdownFieldState<T> extends FormFieldState<T> {
  @override
  void didUpdateWidget(KubusDropdownField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue) {
      setValue(widget.initialValue);
    }
  }
}
