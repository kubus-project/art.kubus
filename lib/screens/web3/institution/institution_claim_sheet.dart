import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../models/institution.dart';
import '../../../models/institution_claim.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_sheet.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/creator/flat/creator_fields.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/common/kubus_account_watch.dart';

/// How the claim sheet ended when it was closed by a decision.
enum InstitutionClaimSheetResult {
  /// The request was sent.
  submitted,

  /// The account already had an open request for this profile.
  alreadyOpen,
}

/// Sends the request. Defaults to the backend; tests substitute their own.
typedef InstitutionClaimSubmit = Future<InstitutionClaimSummary> Function({
  required String institutionId,
  required String message,
  String? claimantTitle,
  String? evidenceUrl,
});

/// Shortest message the form accepts. The backend only caps the length; a
/// sentence of context is what lets an administrator decide.
const int kInstitutionClaimMessageMinLength = 10;

/// Opens the claim request sheet for an imported, unclaimed [institution].
Future<InstitutionClaimSheetResult?> showInstitutionClaimSheet(
  BuildContext context, {
  required Institution institution,
  InstitutionClaimSubmit? submit,
}) {
  final title = AppLocalizations.of(context)!
      .institutionClaimSheetTitle(institution.name.trim());
  return showKubusSheet<InstitutionClaimSheetResult>(
    context: context,
    title: title,
    titleContent: Builder(
      builder: (context) => KubusFamilyBrandText(
        title,
        style: KubusFamilyType.of(context).subheading,
      ),
    ),
    builder: (sheetContext) => InstitutionClaimSheet(
      institution: institution,
      submit: submit,
    ),
  );
}

class InstitutionClaimSheet extends StatefulWidget {
  const InstitutionClaimSheet({
    super.key,
    required this.institution,
    this.submit,
  });

  final Institution institution;
  final InstitutionClaimSubmit? submit;

  @override
  State<InstitutionClaimSheet> createState() => _InstitutionClaimSheetState();
}

class _InstitutionClaimSheetState extends State<InstitutionClaimSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();
  final _evidenceController = TextEditingController();

  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    _evidenceController.dispose();
    super.dispose();
  }

  InstitutionClaimSubmit get _submit =>
      widget.submit ?? BackendApiService().submitInstitutionClaim;

  String? _validateEvidence(String? value, AppLocalizations l10n) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    final ok = uri != null &&
        uri.scheme == 'https' &&
        uri.host.contains('.') &&
        text.length <= 2000;
    return ok ? null : l10n.institutionClaimEvidenceInvalid;
  }

  Future<void> _send() async {
    if (_sending) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _submit(
        institutionId: widget.institution.id,
        message: _messageController.text,
        claimantTitle: _titleController.text,
        evidenceUrl: _evidenceController.text,
      );
      if (!mounted) return;
      closeKubusRoute(context, InstitutionClaimSheetResult.submitted);
    } on BackendApiRequestException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 409) {
        closeKubusRoute(context, InstitutionClaimSheetResult.alreadyOpen);
        return;
      }
      setState(() {
        _sending = false;
        // 503 is the backend feature gate: claims are not switched on yet.
        _error = error.statusCode == 503
            ? l10n.institutionClaimUnavailableToast
            : l10n.institutionClaimFailedToast;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = l10n.institutionClaimFailedToast;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KubusFamilyBrandText(
            l10n.institutionClaimSheetIntro,
            style: type.body.copyWith(
              color: KubusFamilyColors.of(context).secondary,
            ),
          ),
          const SizedBox(height: KubusSpace.s21),
          CreatorTextBox(
            key: const ValueKey('institution-claim-title'),
            controller: _titleController,
            enabled: !_sending,
            maxLength: 255,
            textInputAction: TextInputAction.next,
            label: l10n.institutionClaimTitleLabel,
            fieldHeight: 55,
          ),
          const SizedBox(height: KubusSpace.s21),
          CreatorTextBox(
            key: const ValueKey('institution-claim-message'),
            controller: _messageController,
            enabled: !_sending,
            maxLines: 4,
            maxLength: 4000,
            textInputAction: TextInputAction.newline,
            keyboardType: TextInputType.multiline,
            label: l10n.institutionClaimMessageLabel,
            validator: (value) =>
                (value?.trim().length ?? 0) < kInstitutionClaimMessageMinLength
                    ? l10n.institutionClaimMessageMinError(
                        kInstitutionClaimMessageMinLength)
                    : null,
          ),
          const SizedBox(height: KubusSpace.s21),
          CreatorTextBox(
            key: const ValueKey('institution-claim-evidence'),
            controller: _evidenceController,
            enabled: !_sending,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            label: l10n.institutionClaimEvidenceLabel,
            fieldHeight: 55,
            validator: (value) => _validateEvidence(value, l10n),
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: KubusSpace.s34),
          if (_error != null) ...[
            KubusProblemLine(
              _error!,
              key: const ValueKey('institution-claim-error'),
            ),
            const SizedBox(height: KubusSpace.s13),
          ],
          KubusButton(
            key: const ValueKey('institution-claim-submit'),
            form: true,
            isFullWidth: true,
            isLoading: _sending,
            onPressed: _sending ? null : _send,
            label: l10n.institutionClaimSubmit,
          ),
          const SizedBox(height: KubusSpace.s8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: KubusFlatLink(
              onPressed: _sending ? null : () => Navigator.of(context).pop(),
              label: l10n.commonCancel,
            ),
          ),
        ],
      ),
    );
  }
}
