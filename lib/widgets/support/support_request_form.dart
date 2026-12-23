import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/settings/settings_check.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_flat_link.dart';
import 'support_parts.dart';

/// Contract limits (Support Center backend contract, endpoints 1 and 4).
const int supportMaxSubjectLength = 255;
const int supportMaxMessageLength = 5000;

/// One text of a request form, with the keys a failed send needs.
class SupportInput {
  SupportInput(this.id);

  final String id;
  final TextEditingController text = TextEditingController();
  final GlobalKey<FormFieldState<String>> field =
      GlobalKey<FormFieldState<String>>();
  final FocusNode focus = FocusNode();

  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

/// The contact form, or with [bug] the problem report. Presentation only: the
/// screen owns the texts and sending.
class SupportRequestForm extends StatelessWidget {
  const SupportRequestForm({
    super.key,
    required this.formKey,
    required this.bug,
    required this.subject,
    required this.message,
    required this.steps,
    required this.expected,
    required this.actual,
    required this.error,
    required this.invalid,
    required this.refused,
    required this.onMend,
    required this.summaryKey,
    required this.summaryFocus,
    required this.submitting,
    required this.detailsOpen,
    required this.onAddDetails,
    required this.includePlatform,
    required this.onIncludePlatform,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final bool bug;
  final SupportInput subject, message, steps, expected, actual;

  /// The summary above the button, and the fields a problem report links to.
  final String? error;
  final List<SupportInput> invalid;

  /// The field the server refused, and what changing it does.
  final SupportInput? refused;
  final VoidCallback onMend;
  final Key summaryKey;
  final FocusNode summaryFocus;
  final bool submitting;
  final bool detailsOpen;
  final VoidCallback onAddDetails;
  final bool includePlatform;
  final ValueChanged<bool> onIncludePlatform;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name;
    String label(SupportInput input) => switch (input.id) {
          'subject' => l10n.supportFormSubjectLabel,
          'message' => bug
              ? l10n.supportBugWhatHappenedLabel
              : l10n.supportFormMessageLabel,
          'steps' => l10n.supportBugStepsLabel,
          'expected' => l10n.supportBugExpectedLabel,
          _ => l10n.supportBugActualLabel,
        };
    Widget field(SupportInput input,
        {int limit = supportMaxMessageLength,
        int lines = 1,
        bool required = true}) {
      final tooLong = input.id == 'subject'
          ? l10n.supportFormSubjectTooLong
          : l10n.supportFormMessageTooLong;
      return KeyedSubtree(
        key: ValueKey<String>('support_field_${input.id}'),
        child: SupportField(
          label: label(input),
          controller: input.text,
          fieldKey: input.field,
          focusNode: input.focus,
          enabled: !submitting,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 3,
          limit: limit,
          tooLong: tooLong,
          error: input == refused ? l10n.supportErrorNotSent : null,
          onMend: input == refused ? onMend : null,
          validator: (value) {
            final text = (value ?? '').trim();
            if (required && text.isEmpty) return l10n.supportFormRequiredError;
            return text.length > limit ? tooLong : null;
          },
        ),
      );
    }

    return Form(
      key: formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field(subject, limit: supportMaxSubjectLength),
          field(message, lines: bug ? 4 : 5),
          if (bug) ...[
            if (detailsOpen) ...[
              field(steps, lines: 3, required: false),
              field(expected, lines: 2, required: false),
              field(actual, lines: 2, required: false),
            ] else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: KubusFlatLink(
                  underline: true,
                  label: l10n.helpAddDetails,
                  onPressed: onAddDetails,
                ),
              ),
            SettingsCheck(
              title: l10n.supportBugPlatformLabel,
              help: l10n.supportBugPlatformHint(platform),
              value: includePlatform,
              onChanged: submitting ? null : onIncludePlatform,
            ),
          ],
          const SizedBox(height: KubusSpace.s21),
          if (error != null)
            Focus(
              key: summaryKey,
              focusNode: summaryFocus,
              child: Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The sentence's own space stands before the links; each
                    // label sits at the top of its target, so it is 13 px.
                    SupportError(error!),
                    if (bug)
                      for (final input in invalid)
                        KubusFlatLink(
                          underline: true,
                          alignment: AlignmentDirectional.topStart,
                          key: ValueKey<String>('support_error_${input.id}'),
                          label: label(input),
                          onPressed: () {
                            input.focus.requestFocus();
                            final target = input.field.currentContext;
                            if (target != null) {
                              Scrollable.ensureVisible(target, alignment: 0.2);
                            }
                          },
                        ),
                  ],
                ),
              ),
            ),
          SupportInkButton(
            label: submitting
                ? l10n.supportFormSending
                : bug
                    ? l10n.supportFormSubmitBug
                    : l10n.supportFormSubmitContact,
            onPressed: submitting ? null : onSubmit,
          ),
        ],
      ),
    );
  }
}
