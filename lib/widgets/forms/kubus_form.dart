import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common/kubus_date_picker.dart';
import '../common/kubus_check_square.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_focus_ring.dart';
import '../../utils/kubus_date_format.dart';
import '../common/kubus_password_visibility_toggle.dart';
import '../common/kubus_stock_icon.dart';

/// PRODUCT v5 form language.
///
/// One visual contract for every product form: a persistent label above a
/// flat field, semantic focus and error borders from [KubusColorRoles] and
/// Sofia Sans for content. Placeholder text is never the only label.
///
/// Validation is contextual: forms start with [AutovalidateMode.disabled] and
/// switch to [AutovalidateMode.onUserInteraction] after the first submit
/// attempt ([KubusFormSubmitState]), so untouched fields are never red.

/// Input kinds with their keyboard, formatter and adornment defaults.
enum KubusFieldKind {
  text,
  email,
  url,
  password,
  multiline,
  number,

  /// Decimal amount.
  currency,
}

/// Filled field decoration of the creator kit fields and the date field.
InputDecoration kubusFieldDecoration(
  BuildContext context, {
  String? hintText,
  String? helperText,
  String? errorText,
  Widget? suffixIcon,
  bool enabled = true,
}) {
  final roles = KubusColorRoles.of(context);
  final radius = BorderRadius.circular(KubusRadius.control);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    isDense: false,
    filled: true,
    fillColor: enabled ? roles.surface : roles.ground,
    hintText: hintText,
    hintStyle: KubusTypography.content(
      fontSize: 15,
      color: roles.foregroundSubtle,
    ),
    helperText: helperText,
    helperMaxLines: 3,
    helperStyle: KubusTextStyles.detailCaption.copyWith(
      color: roles.foregroundMuted,
    ),
    errorText: errorText,
    errorMaxLines: 3,
    errorStyle: KubusTextStyles.detailCaption.copyWith(color: roles.error),
    counterStyle: KubusTextStyles.machineValue.copyWith(
      color: roles.foregroundSubtle,
    ),
    suffixIcon: suffixIcon,
    suffixIconColor: roles.foregroundMuted,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: KubusSpacing.sm + KubusSpacing.xs,
      vertical: KubusSpacing.sm + KubusSpacing.xs,
    ),
    border: border(roles.rule),
    enabledBorder: border(roles.rule),
    disabledBorder: border(roles.rule.withValues(alpha: 0.5)),
    focusedBorder: border(roles.focus, 2),
    errorBorder: border(roles.error),
    focusedErrorBorder: border(roles.error, 2),
  );
}

/// The edge of the family field (draft boards: a square field with one 2 px
/// ink edge, no fill, no radius).
const double kubusFlatFieldEdgeWidth = 2;

/// How far InputDecorator indents the words of an outlined field and the line
/// under it: the content padding and the border's gap.
const double _flatFieldInset = 13 + 4;

/// The padding inside the edge of a field that is pressed instead of typed in,
/// so that its words begin where those of the typed fields beside it begin.
const double kubusPressedFieldPadding =
    _flatFieldInset - kubusFlatFieldEdgeWidth;

/// The minimum height shared by one-line fields in the creator forms.
const double kubusCreatorFieldHeight = 48;

/// Puts a line under the flat field on the field's own edge: the left one for
/// words, the right one ([end]) for a count.
Widget _onFieldEdge(BuildContext context, Widget child, {bool end = false}) {
  final rtl = Directionality.of(context) == TextDirection.rtl;
  final outwards = end == rtl ? -1.0 : 1.0;
  return Transform.translate(
    offset: Offset(outwards * _flatFieldInset, 0),
    child: child,
  );
}

/// Counter aligned with the outside edge of the shared field family.
Widget kubusFieldCharacterCounter(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
}) {
  final maximum = maxLength ?? 0;
  return _onFieldEdge(
    context,
    Text(
      '$currentLength/$maximum',
      semanticsLabel: MaterialLocalizations.of(context)
          .remainingTextFieldCharacterCount(maximum - currentLength),
      style: _flatFieldNoteStyle(context),
    ),
    end: true,
  );
}

TextStyle _flatFieldNoteStyle(BuildContext context, {bool error = false}) {
  final roles = KubusColorRoles.of(context);
  // Nothing under 15 px.
  return KubusTypography.content(
    fontSize: 15,
    height: 1.35,
    color: error ? roles.error : roles.foregroundMuted,
  );
}

/// A long message wraps instead of being cut.
Widget _flatFieldNote(BuildContext context, String text,
        {bool error = false}) =>
    _onFieldEdge(
      context,
      Text(
        text,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: _flatFieldNoteStyle(context, error: error),
      ),
    );

/// The family's flat field for a plain [TextField] on the ground (the phone
/// Feed's group search and comment field): square, no fill, one 2 px ink edge
/// that turns to the focus role with focus. The Feed's search bar draws the
/// same field through `KubusSearchBarStyle.flat`.
InputDecoration kubusFlatFieldDecoration(
  BuildContext context, {
  String? hintText,
  String? helperText,
  String? errorText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  final roles = KubusColorRoles.of(context);
  OutlineInputBorder edge(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: color, width: kubusFlatFieldEdgeWidth),
      );
  return InputDecoration(
    filled: false,
    isDense: true,
    hintText: hintText,
    helper: helperText == null ? null : _flatFieldNote(context, helperText),
    error: errorText == null
        ? null
        : _flatFieldNote(context, errorText, error: true),
    // The hint is the field's only label: at a large text size it wraps and
    // the field grows, it is not cut. "Search community groups" takes three
    // lines at 320 px and 1.8x text.
    hintMaxLines: 3,
    hintStyle: KubusTypography.content(
      fontSize: 17,
      height: 1.35,
      color: roles.foregroundMuted,
    ),
    prefixIcon: prefixIcon,
    prefixIconColor: roles.foregroundMuted,
    prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    suffixIcon: suffixIcon,
    suffixIconColor: roles.foregroundMuted,
    suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
    border: edge(roles.foreground),
    enabledBorder: edge(roles.foreground),
    disabledBorder: edge(roles.foregroundMuted),
    focusedBorder: edge(roles.focus),
    errorBorder: edge(roles.error),
    focusedErrorBorder: edge(roles.error),
  );
}

/// A flat field as its own semantics node: the node's rect is the field alone
/// (merged into the content around it, the field takes that content's whole
/// rect on the web), and it keeps its [name] once typed text hides the hint
/// that names the empty field.
class KubusFlatFieldNode extends StatelessWidget {
  const KubusFlatFieldNode({
    super.key,
    required this.controller,
    required this.name,
    required this.child,
  });

  final TextEditingController controller;

  /// The field's hint text.
  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, child) => Semantics(
          container: true,
          label: controller.text.isEmpty ? null : name,
          child: child,
        ),
        child: child,
      );
}

/// Text typed into the family's flat field.
TextStyle kubusFlatFieldTextStyle(BuildContext context) =>
    KubusTypography.content(
      fontSize: 17,
      height: 1.35,
      color: KubusColorRoles.of(context).foreground,
    );

/// Content text style for values typed into a field.
TextStyle kubusFieldTextStyle(BuildContext context, {bool enabled = true}) {
  final roles = KubusColorRoles.of(context);
  return KubusTypography.content(
    fontSize: 15,
    height: 1.35,
    color: enabled ? roles.foreground : roles.foregroundMuted,
  );
}

/// Persistent field label. The required marker is visual only; the spoken
/// label carries the localized "Required" word instead of an asterisk.
class KubusFieldLabel extends StatelessWidget {
  const KubusFieldLabel({
    super.key,
    required this.label,
    this.required = false,
    this.enabled = true,
  });

  final String label;
  final bool required;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    // The name of a field looks the same in every form (N316).
    final style = KubusFamilyType.of(context)
        .smallStrong
        .copyWith(color: KubusFamilyColors.of(context).secondary);
    final requiredWord = required
        ? (AppLocalizations.of(context)?.commonRequired ?? 'Required')
        : null;
    return Semantics(
      label: requiredWord == null ? label : '$label, $requiredWord',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: Text(label, style: style)),
            if (required)
              Text(' *', style: style.copyWith(color: roles.foregroundMuted)),
          ],
        ),
      ),
    );
  }
}

/// Label + control column. [MergeSemantics] folds the label into the
/// control's own node so a screen reader announces "Username, text field".
class KubusFieldFrame extends StatelessWidget {
  const KubusFieldFrame({
    super.key,
    required this.label,
    required this.child,
    this.required = false,
    this.enabled = true,
    this.flat = false,
  });

  final String label;
  final Widget child;
  final bool required;
  final bool enabled;

  /// The family's square field on the ground; its own edge shows focus.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusFieldLabel(label: label, required: required, enabled: enabled),
          if (flat) ...[
            const SizedBox(height: KubusSpace.s8),
            child,
          ] else ...[
            const SizedBox(height: KubusSpacing.xs + KubusSpacing.xxs),
            KubusFocusRing(
              borderRadius: BorderRadius.circular(KubusRadius.control),
              enabled: enabled,
              child: child,
            ),
          ],
        ],
      ),
    );
  }
}

/// Text, password, multiline, number and currency input, drawn as the family's
/// flat field: square, no fill, one 2 px ink edge.
class KubusFormTextField extends StatefulWidget {
  const KubusFormTextField({
    super.key,
    required this.label,
    this.controller,
    this.kind = KubusFieldKind.text,
    this.hintText,
    this.helperText,
    this.errorText,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
    this.required = false,
    this.textInputAction,
    this.autofillHints,
    this.maxLength,
    this.minLines,
    this.prefixIcon,
    this.suffixIcon,
    this.inputFormatters,
    this.fieldKey,
  });

  final String label;
  final TextEditingController? controller;
  final KubusFieldKind kind;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final bool required;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final int? maxLength;
  final int? minLines;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final List<TextInputFormatter>? inputFormatters;

  /// Key applied to the inner [TextFormField] (tests, form keys).
  final Key? fieldKey;

  @override
  State<KubusFormTextField> createState() => _KubusFormTextFieldState();
}

class _KubusFormTextFieldState extends State<KubusFormTextField> {
  bool _obscured = true;

  TextInputType get _keyboardType => switch (widget.kind) {
        KubusFieldKind.email => TextInputType.emailAddress,
        KubusFieldKind.url => TextInputType.url,
        KubusFieldKind.multiline => TextInputType.multiline,
        KubusFieldKind.number => TextInputType.number,
        KubusFieldKind.currency =>
          const TextInputType.numberWithOptions(decimal: true),
        KubusFieldKind.password || KubusFieldKind.text => TextInputType.text,
      };

  List<TextInputFormatter>? get _formatters {
    if (widget.inputFormatters != null) return widget.inputFormatters;
    return switch (widget.kind) {
      KubusFieldKind.number => [FilteringTextInputFormatter.digitsOnly],
      KubusFieldKind.currency => [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final isPassword = widget.kind == KubusFieldKind.password;
    final isMultiline = widget.kind == KubusFieldKind.multiline;

    Widget? suffixIcon = widget.suffixIcon;
    if (isPassword) {
      suffixIcon = KubusPasswordVisibilityToggle(
        obscured: _obscured,
        onPressed: () => setState(() => _obscured = !_obscured),
      );
    }

    final field = TextFormField(
      key: widget.fieldKey,
      controller: widget.controller,
      obscureText: isPassword && _obscured,
      enableSuggestions: !isPassword,
      autocorrect: !isPassword && widget.kind == KubusFieldKind.multiline,
      keyboardType: _keyboardType,
      textInputAction: widget.textInputAction ??
          (isMultiline ? TextInputAction.newline : null),
      autofillHints: widget.autofillHints,
      inputFormatters: _formatters,
      maxLength: widget.maxLength,
      buildCounter: widget.maxLength != null
          ? (context,
                  {required currentLength,
                  required isFocused,
                  required maxLength}) =>
              kubusFieldCharacterCounter(
                context,
                currentLength: currentLength,
                maxLength: maxLength,
              )
          : null,
      errorBuilder: (context, message) =>
          _flatFieldNote(context, message, error: true),
      minLines: widget.minLines ?? (isMultiline ? 3 : null),
      maxLines: isPassword ? 1 : (isMultiline ? 8 : 1),
      validator: widget.validator,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onFieldSubmitted,
      style: kubusFlatFieldTextStyle(context),
      cursorColor: roles.focus,
      decoration: kubusFlatFieldDecoration(
        context,
        hintText: widget.hintText,
        helperText: widget.helperText,
        errorText: widget.errorText,
        prefixIcon: widget.prefixIcon,
        suffixIcon: suffixIcon,
        // The label above names the field: an example never makes it
        // taller than what is typed in it.
      ).copyWith(hintMaxLines: 1),
    );

    return KubusFieldFrame(
      label: widget.label,
      required: widget.required,
      flat: true,
      child: field,
    );
  }
}

/// Row with title, optional description and a trailing control. The whole
/// row is the target (48 px minimum) and the control keeps its own focus.
class _KubusChoiceRow extends StatelessWidget {
  const _KubusChoiceRow({
    required this.title,
    required this.control,
    required this.onTap,
    this.description,
    this.enabled = true,
    this.flat = false,
  });

  final bool flat;
  final String title;
  final String? description;
  final Widget control;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return MergeSemantics(
      child: KubusFocusRing(
        borderRadius: BorderRadius.circular(KubusRadius.control),
        enabled: enabled,
        child: InkWell(
          onTap: enabled ? onTap : null,
          focusColor: roles.focus.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(flat ? 0 : KubusRadius.control),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: flat ? 69 : 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: (flat
                                  ? KubusFamilyType.of(context).rowTitle
                                  : KubusTextStyles.detailBody
                                      .copyWith(fontWeight: FontWeight.w600))
                              .copyWith(
                            color: enabled
                                ? roles.foreground
                                : roles.foregroundMuted,
                          ),
                        ),
                        if (description != null &&
                            description!.trim().isNotEmpty) ...[
                          const SizedBox(height: KubusSpacing.xxs),
                          Text(
                            description!,
                            style: flat
                                ? KubusFamilyType.of(context).small
                                : KubusTextStyles.detailCaption.copyWith(
                                    color: roles.foregroundMuted,
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: KubusSpacing.md),
                  control,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Boolean setting: the family square, with on/off (toggled) semantics.
class KubusFormSwitchRow extends StatelessWidget {
  const KubusFormSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    this.switchKey,
    this.flat = false,
  });

  final bool flat;
  final String title;
  final String? description;
  final bool value;

  /// Null disables the row.
  final ValueChanged<bool>? onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return _KubusChoiceRow(
      title: title,
      description: description,
      enabled: enabled,
      flat: flat,
      onTap: enabled ? () => onChanged!(!value) : null,
      // The settings square (the same drawing as in Settings), spoken as an
      // on/off switch.
      control: Semantics(
        key: switchKey,
        toggled: value,
        enabled: enabled,
        child: KubusCheckSquare(value: value, enabled: enabled),
      ),
    );
  }
}

/// Boolean agreement / inclusion. Checkbox semantics (checked/unchecked).
class KubusFormCheckboxRow extends StatelessWidget {
  const KubusFormCheckboxRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
  });

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return _KubusChoiceRow(
      title: title,
      description: description,
      enabled: enabled,
      onTap: enabled ? () => onChanged!(!value) : null,
      control: Semantics(
        checked: value,
        enabled: enabled,
        child: KubusCheckSquare(value: value, enabled: enabled),
      ),
    );
  }
}

class SpatialReviewChoice extends StatelessWidget {
  const SpatialReviewChoice({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.detail,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final enabled = onChanged != null;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(type.body.fontSize ?? 17) *
            (type.body.height ?? 1);
    return Semantics(
      checked: value,
      enabled: enabled,
      label: label,
      onTap: enabled ? () => onChanged!(!value) : null,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: enabled ? () => onChanged!(!value) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      top: math.max(0, (lineHeight - 24) / 2),
                    ),
                    child: KubusCheckSquare(value: value, enabled: enabled),
                  ),
                  const SizedBox(width: KubusSpace.s13),
                  Expanded(
                    child: detail == null
                        ? Text(label)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Text(label), detail!],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One option of a [KubusFormRadioGroup].
class KubusRadioOption<T> {
  const KubusRadioOption({
    required this.value,
    required this.title,
    this.description,
  });

  final T value;
  final String title;
  final String? description;
}

/// Mutually exclusive choice with a persistent group label.
class KubusFormRadioGroup<T> extends StatelessWidget {
  const KubusFormRadioGroup({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.required = false,
    this.helperText,
  });

  final String label;
  final List<KubusRadioOption<T>> options;
  final T? value;
  final ValueChanged<T?>? onChanged;
  final bool required;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final enabled = onChanged != null;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusFieldLabel(label: label, required: required, enabled: enabled),
          if (helperText != null) ...[
            const SizedBox(height: KubusSpacing.xxs),
            Text(
              helperText!,
              style: KubusTextStyles.detailCaption.copyWith(
                color: roles.foregroundMuted,
              ),
            ),
          ],
          const SizedBox(height: KubusSpacing.xs),
          RadioGroup<T>(
            groupValue: value,
            onChanged: enabled ? onChanged! : (_) {},
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in options)
                  _KubusChoiceRow(
                    title: option.title,
                    description: option.description,
                    enabled: enabled,
                    onTap: enabled ? () => onChanged!(option.value) : null,
                    control: Radio<T>(
                      value: option.value,
                      enabled: enabled,
                      activeColor: roles.active,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Which picker a [KubusFormDateField] opens.
enum KubusDateFieldMode { date, time }

/// Read-only field that opens the family's date or time window. The value is
/// formatted with the active locale's [MaterialLocalizations].
class KubusFormDateField extends StatelessWidget {
  const KubusFormDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.mode = KubusDateFieldMode.date,
    this.firstDate,
    this.lastDate,
    this.helperText,
    this.validator,
    this.required = false,
    this.enabled = true,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final KubusDateFieldMode mode;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? helperText;
  final FormFieldValidator<DateTime>? validator;
  final bool required;
  final bool enabled;

  String _format(BuildContext context, DateTime? date) {
    if (date == null) return '';
    return mode == KubusDateFieldMode.date
        ? MaterialLocalizations.of(context).formatMediumDate(date)
        : KubusDateFormat.wallClock(context, date);
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    if (mode == KubusDateFieldMode.date) {
      final picked = await showKubusDatePicker(
        context: context,
        title: label,
        initialDate: value ?? now,
        firstDate: firstDate ?? DateTime(now.year - 100),
        lastDate: lastDate ?? DateTime(now.year + 10),
      );
      if (picked != null) onChanged(picked);
      return;
    }
    final base = value ?? now;
    final picked = await showKubusTimePicker(
      context: context,
      title: label,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (picked != null) {
      onChanged(
        DateTime(base.year, base.month, base.day, picked.hour, picked.minute),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusFieldFrame(
      label: label,
      required: required,
      enabled: enabled,
      child: FormField<DateTime>(
        initialValue: value,
        validator: validator,
        builder: (state) {
          final text = _format(context, value);
          return Semantics(
            button: true,
            enabled: enabled,
            value: text.isEmpty ? l10n.formNoValueSelected : text,
            child: InkWell(
              onTap: enabled ? () => _pick(context) : null,
              borderRadius: BorderRadius.circular(KubusRadius.control),
              child: InputDecorator(
                isEmpty: text.isEmpty,
                decoration: kubusFieldDecoration(
                  context,
                  hintText: mode == KubusDateFieldMode.date
                      ? l10n.formSelectDate
                      : l10n.formSelectTime,
                  helperText: helperText,
                  errorText: state.errorText,
                  enabled: enabled,
                  suffixIcon: KubusStockIcon(
                    mode == KubusDateFieldMode.date
                        ? Icons.calendar_today_outlined
                        : Icons.schedule_outlined,
                    size: 20,
                  ),
                ),
                child: Text(
                  text,
                  style: kubusFieldTextStyle(context, enabled: enabled),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Tracks whether the viewer has tried to submit, so errors only appear
/// after interaction. Usage:
///
/// ```dart
/// Form(key: _formKey, autovalidateMode: _submit.autovalidateMode, ...)
/// if (!_submit.validate(_formKey)) { setState(() {}); return; }
/// ```
class KubusFormSubmitState {
  bool _attempted = false;

  AutovalidateMode get autovalidateMode => _attempted
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  /// Marks the attempt and validates. Returns true when the form is valid.
  bool validate(GlobalKey<FormState> formKey) {
    _attempted = true;
    return formKey.currentState?.validate() ?? false;
  }
}
