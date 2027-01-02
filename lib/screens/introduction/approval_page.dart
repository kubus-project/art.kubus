import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/verification/artist_verification_panel.dart'
    show normalizeArtistPortfolioUrl;
import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'introduction_frame.dart';
import 'introduction_field.dart';

enum IntroductionApprovalRole { artist, institution }

enum IntroductionApprovalState {
  loading,
  unavailable,
  needsReview,
  pending,
  approved,
}

@immutable
class IntroductionApprovalDraft {
  const IntroductionApprovalDraft({
    required this.portfolio,
    required this.focus,
    required this.statement,
  });

  final String portfolio;
  final String focus;
  final String statement;
}

/// Artist review form or the already-owned institution claim panel. Pending
/// and approved states are supplied as plain status values by the flow owner.
class ApprovalPage extends StatefulWidget {
  const ApprovalPage({
    super.key,
    required this.title,
    required this.role,
    required this.state,
    required this.statusSentence,
    required this.portfolioLabel,
    required this.focusLabel,
    required this.focusHint,
    required this.statementLabel,
    required this.sendLabel,
    required this.continueLabel,
    required this.laterLabel,
    required this.failureFallback,
    required this.retryLabel,
    required this.onSend,
    required this.onContinue,
    required this.onLater,
    this.onRetry,
    this.institutionClaimPanel,
    this.initialPortfolio = '',
    this.initialFocus = '',
    this.initialStatement = '',
    this.draft,
    this.onChanged,
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
  });

  final String title;
  final IntroductionApprovalRole role;
  final IntroductionApprovalState state;
  final String statusSentence;
  final String portfolioLabel;
  final String focusLabel;
  final String focusHint;
  final String statementLabel;
  final String sendLabel;
  final String continueLabel;
  final String laterLabel;
  final String failureFallback;
  final String retryLabel;
  final Future<String?> Function(IntroductionApprovalDraft draft) onSend;
  final IntroductionAsyncCallback onContinue;
  final IntroductionAsyncCallback onLater;
  final IntroductionAsyncCallback? onRetry;
  final Widget? institutionClaimPanel;
  final String initialPortfolio;
  final String initialFocus;
  final String initialStatement;

  /// What was typed before this page was left. It stands instead of the
  /// initial words and is never replaced by them.
  final IntroductionApprovalDraft? draft;
  final ValueChanged<IntroductionApprovalDraft>? onChanged;
  final int? stepIndex;
  final int? stepCount;
  final String? stepAnnouncement;
  final VoidCallback? onBack;

  @override
  State<ApprovalPage> createState() => _ApprovalPageState();
}

class _ApprovalPageState extends State<ApprovalPage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _portfolio;
  late final TextEditingController _focus;
  late final TextEditingController _statement;

  @override
  void initState() {
    super.initState();
    _portfolio = TextEditingController(
        text: widget.draft?.portfolio ?? widget.initialPortfolio);
    _focus =
        TextEditingController(text: widget.draft?.focus ?? widget.initialFocus);
    _statement = TextEditingController(
        text: widget.draft?.statement ?? widget.initialStatement);
    _portfolio.addListener(_notifyChanged);
    _focus.addListener(_notifyChanged);
    _statement.addListener(_notifyChanged);
  }

  @override
  void didUpdateWidget(ApprovalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    syncIntroductionField(
        _portfolio, oldWidget.initialPortfolio, widget.initialPortfolio,
        hasDraft: widget.draft != null);
    syncIntroductionField(_focus, oldWidget.initialFocus, widget.initialFocus,
        hasDraft: widget.draft != null);
    syncIntroductionField(
        _statement, oldWidget.initialStatement, widget.initialStatement,
        hasDraft: widget.draft != null);
  }

  @override
  void dispose() {
    _portfolio.dispose();
    _focus.dispose();
    _statement.dispose();
    super.dispose();
  }

  Future<String?> _send() async {
    if (!(_form.currentState?.validate() ?? false)) return null;
    return widget.onSend(_draft());
  }

  IntroductionApprovalDraft _draft() => IntroductionApprovalDraft(
        portfolio: _portfolio.text,
        focus: _focus.text,
        statement: _statement.text,
      );

  void _notifyChanged() {
    widget.onChanged?.call(_draft());
  }

  @override
  Widget build(BuildContext context) => IntroductionFrame(
        title: widget.title,
        stepIndex: widget.stepIndex,
        stepCount: widget.stepCount,
        stepAnnouncement: widget.stepAnnouncement,
        onBack: widget.onBack,
        desktopFrom: 900,
        desktopContentTop: 120,
        desktopContentMaxWidth: 610,
        desktopContentX: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.state == IntroductionApprovalState.loading)
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: InlineLoading(width: 24, height: 24, tileSize: 6),
              )
            else if (widget.state == IntroductionApprovalState.needsReview &&
                widget.role == IntroductionApprovalRole.artist)
              _artistForm(context)
            else if (widget.state == IntroductionApprovalState.needsReview &&
                widget.role == IntroductionApprovalRole.institution)
              widget.institutionClaimPanel ?? const SizedBox.shrink()
            else
              Text(widget.statusSentence,
                  style: KubusFamilyType.of(context).lede),
            const SizedBox(height: KubusSpace.s21),
            if (widget.state == IntroductionApprovalState.needsReview &&
                widget.role == IntroductionApprovalRole.artist)
              IntroductionAsyncButton(
                key: const Key('introduction-approval-send'),
                label: widget.sendLabel,
                failureFallback: widget.failureFallback,
                onPressed: _send,
              )
            else if (widget.state == IntroductionApprovalState.unavailable)
              IntroductionAsyncButton(
                key: const Key('introduction-approval-retry'),
                label: widget.retryLabel,
                failureFallback: widget.failureFallback,
                onPressed: widget.onRetry,
                variant: KubusButtonVariant.secondary,
              )
            else if (widget.state != IntroductionApprovalState.needsReview &&
                widget.state != IntroductionApprovalState.loading)
              IntroductionAsyncButton(
                key: const Key('introduction-approval-continue'),
                label: widget.continueLabel,
                failureFallback: widget.failureFallback,
                onPressed: widget.onContinue,
              ),
            if (widget.state == IntroductionApprovalState.needsReview &&
                widget.role == IntroductionApprovalRole.institution)
              const SizedBox(height: KubusSpace.s8),
            IntroductionAsyncTextAction(
              key: const Key('introduction-approval-later'),
              label: widget.laterLabel,
              failureFallback: widget.failureFallback,
              onPressed: widget.onLater,
            ),
          ],
        ),
      );

  Widget _artistForm(BuildContext context) => Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              AppLocalizations.of(context)!.introApprovalBody,
              style: KubusFamilyType.of(context).body,
            ),
            const SizedBox(height: KubusSpace.s21),
            IntroductionField(
              label: widget.portfolioLabel,
              controller: _portfolio,
              kind: KubusFieldKind.url,
              hintText: 'https://',
              validator: (value) => (value ?? '').trim().isNotEmpty &&
                      normalizeArtistPortfolioUrl(value!) == null
                  ? AppLocalizations.of(context)!
                      .artistStudioAccountPortfolioInvalid
                  : null,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: KubusSpace.s13),
            IntroductionField(
              label: widget.focusLabel,
              controller: _focus,
              hintText: widget.focusHint,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: KubusSpace.s13),
            IntroductionField(
              label: widget.statementLabel,
              controller: _statement,
              kind: KubusFieldKind.multiline,
              minLines: 3,
              maxLines: 5,
            ),
          ],
        ),
      );
}
