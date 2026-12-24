import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../creator/flat/creator_fields.dart';
import '../forms/kubus_form.dart';

/// The one ink action of a Help or account page. While it cannot be pressed it
/// stands on the offset colour (R63).
ButtonStyle supportInkStyle(BuildContext context) {
  final colors = KubusFamilyColors.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  return FilledButton.styleFrom(
    backgroundColor: colors.ink,
    foregroundColor: colors.ground,
    disabledBackgroundColor: colors.offset,
    disabledForegroundColor: dark ? colors.ink : colors.secondary,
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(
        horizontal: KubusSpace.s21, vertical: KubusSpace.s8),
    shape: const RoundedRectangleBorder(),
    textStyle: KubusFamilyType.of(context).control,
  );
}

/// The ink action, at the start of the column.
class SupportInkButton extends StatelessWidget {
  const SupportInkButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton(
          style: supportInkStyle(context),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}

/// A sentence that says what went wrong, announced as it appears: ink, with
/// the square in front (R68).
class SupportError extends StatelessWidget {
  const SupportError(this.text, {super.key});

  final String text;

  @override
  // The shared row is the live region; this one only keeps it a node apart.
  Widget build(BuildContext context) => Semantics(
        container: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: KubusSpace.s13),
          child: CreatorProblem(text),
        ),
      );
}

/// A label above its flat field. The label is spoken as the field's name.
class SupportField extends StatelessWidget {
  const SupportField({
    super.key,
    required this.label,
    required this.controller,
    required this.limit,
    required this.tooLong,
    this.fieldKey,
    this.focusNode,
    this.validator,
    this.error,
    this.onMend,
    this.enabled = true,
    this.minLines = 1,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;

  /// The server's limit, counted on the trimmed text in UTF-16 units.
  final int limit;

  /// Said under a field without a validator once it is over [limit].
  final String tooLong;
  final Key? fieldKey;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final bool enabled;

  /// A fault found outside the field, such as the server's, and what typing
  /// in it then does. It does not stop another send.
  final String? error;
  final VoidCallback? onMend;
  final int minLines;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final destructive = KubusColorRoles.of(context).destructive;
    Widget? counter(BuildContext context,
        {required int currentLength,
        required int? maxLength,
        required bool isFocused}) {
      final length = controller.text.trim().length;
      // A fault from outside gets the whole width: beside the counter it
      // breaks into single words at large text.
      if (error != null && length <= limit) return null;
      return Text(
        '$length/$limit',
        style: length > limit
            ? type.small.copyWith(color: destructive)
            : type.small,
      );
    }

    final shared = kubusFlatFieldDecoration(context);
    // A field with a fault says so on its frame too, here only: the shared
    // field draws its error edge in ink.
    final fault = shared.errorBorder!.copyWith(
        borderSide:
            shared.errorBorder!.borderSide.copyWith(color: destructive));
    final decoration = shared.copyWith(
      errorBorder: fault,
      focusedErrorBorder: fault,
      // The whole sentence, also beside its counter at large text.
      errorMaxLines: 10,
      errorStyle: type.small.copyWith(color: destructive),
    );
    final mended = onMend == null ? null : (String _) => onMend!();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Text(label, style: type.smallStrong)),
        const SizedBox(height: KubusSpace.s8),
        Semantics(
          label: label,
          child: validator == null
              ? ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) => TextField(
                    key: fieldKey,
                    controller: controller,
                    focusNode: focusNode,
                    onChanged: mended,
                    enabled: enabled,
                    minLines: minLines,
                    maxLines: maxLines,
                    style: kubusFlatFieldTextStyle(context),
                    buildCounter: counter,
                    decoration: decoration.copyWith(
                      errorText:
                          value.text.trim().length > limit ? tooLong : error,
                    ),
                  ),
                )
              : TextFormField(
                  key: fieldKey,
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: mended,
                  enabled: enabled,
                  minLines: minLines,
                  maxLines: maxLines,
                  style: kubusFlatFieldTextStyle(context),
                  buildCounter: counter,
                  decoration: decoration.copyWith(errorText: error),
                  validator: validator,
                ),
        ),
        const SizedBox(height: KubusSpace.s21),
      ],
    );
  }
}
