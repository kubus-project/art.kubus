import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/kubus_family_tokens.dart';

void syncIntroductionField(
  TextEditingController controller,
  String oldValue,
  String value, {
  required bool hasDraft,
}) {
  if (oldValue == value || controller.text == value) return;
  if (hasDraft && controller.text != oldValue) return;
  controller.value = TextEditingValue(
    text: value,
    selection: TextSelection.collapsed(offset: value.length),
  );
}

/// A persistent introduction form label and the family's square field.
///
/// The intro drawing uses a regular 15 px label, while the general product
/// form labels are stronger. This keeps the shared flat field chrome and
/// keyboard behavior with the quieter introduction label.
class IntroductionField extends StatelessWidget {
  const IntroductionField({
    super.key,
    required this.label,
    required this.controller,
    this.kind = KubusFieldKind.text,
    this.hintText,
    this.validator,
    this.textInputAction,
    this.minLines,
    this.maxLines,
  });

  final String label;
  final TextEditingController controller;
  final KubusFieldKind kind;
  final String? hintText;
  final FormFieldValidator<String>? validator;
  final TextInputAction? textInputAction;
  final int? minLines;
  final int? maxLines;

  TextInputType get _keyboardType => switch (kind) {
        KubusFieldKind.email => TextInputType.emailAddress,
        KubusFieldKind.url => TextInputType.url,
        KubusFieldKind.multiline => TextInputType.multiline,
        KubusFieldKind.number => TextInputType.number,
        KubusFieldKind.currency =>
          const TextInputType.numberWithOptions(decimal: true),
        KubusFieldKind.password || KubusFieldKind.text => TextInputType.text
      };

  List<TextInputFormatter>? get _inputFormatters => switch (kind) {
        KubusFieldKind.number => <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
        KubusFieldKind.currency => <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
        _ => null
      };

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              label: label,
              child: ExcludeSemantics(
                child: Text(label, style: KubusFamilyType.of(context).small),
              ),
            ),
            const SizedBox(height: 5),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: kind == KubusFieldKind.multiline ? 89 : 55,
              ),
              child: TextFormField(
                controller: controller,
                validator: validator,
                keyboardType: _keyboardType,
                inputFormatters: _inputFormatters,
                textInputAction: textInputAction,
                minLines: minLines,
                maxLines: maxLines,
                style: kubusFlatFieldTextStyle(context),
                decoration: kubusFlatFieldDecoration(
                  context,
                  hintText: hintText,
                ),
              ),
            ),
          ],
        ),
      );
}
