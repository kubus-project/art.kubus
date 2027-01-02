import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../community/community_interactions.dart';
import '../services/contextual_auth_gate.dart';
import '../services/content_report_service.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_check_square.dart';
import 'common/kubus_inputs_while_busy.dart';
import 'common/kubus_problem_line.dart';
import 'creator/flat/creator_fields.dart';
import 'forms/kubus_form.dart';
import 'glass_components.dart';
import 'legal_document_link_action.dart';
import '../utils/auth_password_policy.dart';

/// Localized label for a report category.
String reportCategoryLabel(AppLocalizations l10n, ReportCategory category) {
  switch (category) {
    case ReportCategory.illegalContent:
      return l10n.reportCategoryIllegalContent;
    case ReportCategory.copyright:
      return l10n.reportCategoryCopyright;
    case ReportCategory.privacy:
      return l10n.reportCategoryPrivacy;
    case ReportCategory.harassment:
      return l10n.reportCategoryHarassment;
    case ReportCategory.spam:
      return l10n.reportCategorySpam;
    case ReportCategory.impersonation:
      return l10n.reportCategoryImpersonation;
    case ReportCategory.safety:
      return l10n.reportCategorySafety;
    case ReportCategory.other:
      return l10n.reportCategoryOther;
  }
}

/// Opens the report form for anything with a [targetType] and [targetId]: a
/// guest is asked for an account first, and the form sends the report itself,
/// so a refused send leaves the person's words in place for another attempt.
/// True once it was sent. [detailsFallback] stands in when nothing is written.
Future<bool?> showReportContentDialog(
  BuildContext context, {
  required String targetType,
  required String targetId,
  String? subject,
  String? detailsFallback,
  String returnRoute = '/community',
  Future<void> Function(ContentReportDraft draft)? onSubmit,
}) async {
  final l10n = AppLocalizations.of(context)!;
  // The words of the entry that opened it.
  final title = targetType == 'user'
      ? l10n.userProfileMoreOptionsReportUser
      : l10n.reportContentTitle;
  final authenticated = await const ContextualAuthGate().ensureAuthenticated(
    context,
    requirements: ProtectedActionRequirements.accountOnly,
    actionLabel: title,
    returnRoute: returnRoute,
    // What is reported stays open underneath and is there again afterwards.
    returnToOrigin: true,
    sourceScreen: 'report_content',
  );
  if (!context.mounted || !authenticated) return null;
  return showKubusDialog<bool>(
    context: context,
    builder: (_) => _ReportContentDialog(
      title: title,
      subject: subject,
      onSubmit: onSubmit ??
          (draft) => CommunityService.reportContent(
                targetType: targetType,
                targetId: targetId,
                draft: draft,
                detailsFallback: detailsFallback,
              ),
    ),
  );
}

class _ReportContentDialog extends StatefulWidget {
  const _ReportContentDialog(
      {required this.title, this.subject, required this.onSubmit});

  final String title;
  final String? subject;
  final Future<void> Function(ContentReportDraft draft) onSubmit;

  @override
  State<_ReportContentDialog> createState() => _ReportContentDialogState();
}

class _ReportContentDialogState extends State<_ReportContentDialog> {
  ReportCategory? _category;
  bool _goodFaith = false;
  bool _sending = false;
  bool _sendFailed = false;
  final _problem = GlobalKey();
  final _detailsField = GlobalKey();
  final TextEditingController _details = TextEditingController();
  final TextEditingController _email = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    _email.dispose();
    super.dispose();
  }

  ContentReportDraft? get _draft {
    final category = _category;
    if (category == null) return null;
    final details = _details.text.trim();
    final email = _email.text.trim();
    final draft = ContentReportDraft(
      category: category,
      details: details.isEmpty ? null : details,
      goodFaithStatement: category.needsGoodFaithStatement && _goodFaith,
      contactEmail: email.isEmpty ? null : email,
    );
    return draft.isComplete ? draft : null;
  }

  void _bringIntoView(GlobalKey key) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = key.currentContext;
        if (target != null && target.mounted) {
          unawaited(Scrollable.ensureVisible(target,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
        }
      });

  Future<void> _submit(ContentReportDraft draft) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _sendFailed = false;
    });
    var sent = false;
    try {
      await widget.onSubmit(draft);
      sent = true;
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendFailed = true);
      // The button stays in view, so its answer has to come into view too.
      _bringIntoView(_problem);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    if (sent && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final category = _category;
    final needsStatement = category?.needsGoodFaithStatement ?? false;
    final email = _email.text.trim();
    final emailInvalid =
        email.isNotEmpty && !AuthPasswordPolicy.isValidEmail(email);
    final draft = _draft;

    // Closing while the report is on its way would lose the words unseen.
    return PopScope(
      canPop: !_sending,
      child: KubusAlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: KubusInputsWhileBusy(
          busy: _sending,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if ((widget.subject ?? '').trim().isNotEmpty) ...[
                Text(widget.subject!.trim(), style: type.body),
                const SizedBox(height: KubusSpace.s21),
              ],
              CreatorChoice<ReportCategory?>(
                label: l10n.reportContentCategoryLabel,
                options: [
                  for (final option in ReportCategory.values)
                    (option, reportCategoryLabel(l10n, option)),
                ],
                selected: category,
                onSelected: (value) {
                  setState(() {
                    _category = value;
                    _sendFailed = false;
                  });
                  // On a small phone what this reason still asks for stands
                  // under the edge.
                  if (value?.needsGoodFaithStatement ?? false) {
                    _bringIntoView(_detailsField);
                  }
                },
              ),
              const SizedBox(height: KubusSpace.s21),
              KeyedSubtree(
                key: _detailsField,
                child: TextField(
                  key: const ValueKey<String>('report-details'),
                  controller: _details,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 5000,
                  buildCounter: (context,
                          {required currentLength,
                          required isFocused,
                          required maxLength}) =>
                      kubusFieldCharacterCounter(
                    context,
                    currentLength: currentLength,
                    maxLength: maxLength,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    // The sides of the family's fields: the count ends on the
                    // edge.
                    contentPadding: const EdgeInsets.fromLTRB(
                        KubusSpace.s13, 20, KubusSpace.s13, 12),
                    labelText: l10n.reportContentDetailsLabel,
                    helperText: needsStatement
                        ? l10n.reportContentDetailsRequired
                        : null,
                    helperMaxLines: 3,
                  ),
                ),
              ),
              if (needsStatement)
                KubusCheckRow(
                  key: const ValueKey<String>('report-good-faith'),
                  label: l10n.reportContentGoodFaith,
                  title: Text(l10n.reportContentGoodFaith),
                  value: _goodFaith,
                  onChanged: (value) => setState(() => _goodFaith = value),
                ),
              const SizedBox(height: KubusSpacing.sm),
              TextField(
                key: const ValueKey<String>('report-contact-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.fromLTRB(
                      KubusSpace.s13, 20, KubusSpace.s13, 12),
                  labelText: l10n.reportContentContactLabel,
                  errorText:
                      emailInvalid ? l10n.reportContentContactInvalid : null,
                ),
              ),
              if (category?.isRightsOrLegal ?? false) ...[
                const SizedBox(height: KubusSpacing.sm),
                Text(l10n.reportContentRightsNote,
                    key: const ValueKey<String>('report-rights-note'),
                    style: type.small),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: LegalDocumentLinkAction(
                      document: LegalDocument.takedownNotice),
                ),
              ],
              const SizedBox(height: KubusSpacing.sm),
              Text(l10n.reportContentAccountNote, style: type.small),
              if (_sendFailed) ...[
                const SizedBox(height: KubusSpacing.sm),
                KeyedSubtree(
                  key: _problem,
                  child: KubusProblemLine(
                    l10n.reportContentNotSent,
                    key: const ValueKey<String>('report-not-sent'),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _sending ? null : () => Navigator.pop(context),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey<String>('report-submit'),
            onPressed: draft == null || _sending ? null : () => _submit(draft),
            child: Text(l10n.reportContentSubmit),
          ),
        ],
      ),
    );
  }
}
