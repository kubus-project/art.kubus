import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/kubus_family_tokens.dart';

/// The six digits of a one-time code: six square cells on one line, drawn over
/// one ordinary text field, so paste, autofill, the screen reader and
/// backspace work as in any field.
class TwoStepCodeField extends StatefulWidget {
  const TwoStepCodeField({
    super.key,
    required this.controller,
    required this.label,
    required this.onCompleted,
    this.focusNode,
    this.rejected = 0,
    this.autofocus = true,
  });

  final bool autofocus;

  final TextEditingController controller;

  /// What a screen reader calls the field.
  final String label;

  /// Called once each time the sixth digit arrives.
  final ValueChanged<String> onCompleted;
  final FocusNode? focusNode;

  /// Goes up with each refused code; the cells answer each with one shake.
  final int rejected;

  @override
  State<TwoStepCodeField> createState() => _TwoStepCodeFieldState();
}

class _TwoStepCodeFieldState extends State<TwoStepCodeField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 240));
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  String _sent = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(_redraw);
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(TwoStepCodeField old) {
    super.didUpdateWidget(old);
    if (widget.rejected != old.rejected &&
        !MediaQuery.disableAnimationsOf(context)) {
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.removeListener(_redraw);
    if (widget.focusNode == null) _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  void _changed() {
    _redraw();
    final value = widget.controller.text;
    if (value.length < 6) {
      _sent = '';
    } else if (value != _sent) {
      _sent = value;
      widget.onCompleted(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final numeral = KubusFamilyType.of(context)
        .numeral
        .copyWith(fontSize: 44, height: 1.1, fontWeight: FontWeight.w300);
    final text = widget.controller.text;
    const none = OutlineInputBorder(borderSide: BorderSide.none);
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) => Transform.translate(
        offset: Offset(
            8 * math.sin(_shake.value * math.pi * 3) * (1 - _shake.value), 0),
        child: child,
      ),
      child: Stack(
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < 6; i++) ...[
                  if (i > 0) const SizedBox(width: KubusSpace.s8),
                  Expanded(
                    child: Container(
                      key: ValueKey('two_step_cell_$i'),
                      height: 72,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        border: Border.all(
                          width: 2,
                          color:
                              _focus.hasFocus && i == math.min(text.length, 5)
                                  ? colors.active
                                  : colors.ink,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(i < text.length ? text[i] : '',
                            style: numeral),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Semantics(
              label: widget.label,
              child: TextField(
                key: const ValueKey('two_step_code_field'),
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                expands: true,
                maxLines: null,
                showCursor: false,
                // The cells draw the digits; the field only takes them.
                style: const TextStyle(color: Colors.transparent, fontSize: 17),
                decoration: const InputDecoration(
                  filled: false,
                  border: none,
                  enabledBorder: none,
                  focusedBorder: none,
                  disabledBorder: none,
                  contentPadding: EdgeInsets.zero,
                ),
                onTap: () => widget.controller.selection =
                    TextSelection.collapsed(
                        offset: widget.controller.text.length),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
