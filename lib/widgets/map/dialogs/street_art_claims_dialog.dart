import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/config.dart';
import '../../../features/map/shared/map_screen_shared_helpers.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/street_art_claim.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/street_art_claims_provider.dart';
import '../../../services/map_data_controller.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_family_brand.dart';
import '../../common/kubus_flat_link.dart';
import '../../common/kubus_problem_line.dart';
import '../../common/kubus_sheet.dart';
import '../../creator/flat/creator_fields.dart';
import '../../glass_components.dart';
import '../../kubus_button.dart';
import '../../kubus_snackbar.dart';
import '../../common/kubus_kind_square.dart';

class StreetArtClaimsDialog extends StatefulWidget {
  const StreetArtClaimsDialog({
    super.key,
    required this.marker,
    required this.isMarkerOwner,
  });

  final ArtMarker marker;
  final bool isMarkerOwner;

  /// Reads the marker first, for a page that knows only its id.
  static Future<void> showForId({
    required BuildContext context,
    required String markerId,
    bool Function()? stillWanted,
    void Function(Route<dynamic>?)? onRouteOpened,
  }) async {
    if (!AppConfig.isFeatureEnabled('streetArtClaims')) return;
    final unavailable = AppLocalizations.of(context)!.commonNotAvailable;
    final messenger = ScaffoldMessenger.of(context);
    final marker = await MapDataController().getArtMarkerById(markerId);
    if (!context.mounted || stillWanted?.call() == false) return;
    if (marker == null ||
        !KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker)) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(unavailable)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }
    await show(context: context, marker: marker, onRouteOpened: onRouteOpened);
  }

  static Future<void> show({
    required BuildContext context,
    required ArtMarker marker,
    void Function(Route<dynamic>?)? onRouteOpened,
  }) {
    final isMarkerOwner = KubusMarkerOverlayHelpers.markerOwnedByCurrentUser(
      marker: marker,
      profile: context.read<ProfileProvider>(),
    );
    return showKubusDialog<void>(
      context: context,
      closesWithAccount: true,
      transitionDuration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 220),
      builder: (dialogContext) {
        onRouteOpened?.call(ModalRoute.of(dialogContext));
        return StreetArtClaimsDialog(
          marker: marker,
          isMarkerOwner: isMarkerOwner,
        );
      },
    );
  }

  @override
  State<StreetArtClaimsDialog> createState() => _StreetArtClaimsDialogState();
}

class _StreetArtClaimsDialogState extends State<StreetArtClaimsDialog> {
  final TextEditingController _reasonController = TextEditingController();
  final TextEditingController _evidenceController = TextEditingController();
  final TextEditingController _profileNameController = TextEditingController();

  @override
  void initState() {
    super.initState();

    final profileProvider = context.read<ProfileProvider>();
    final fallbackProfileName =
        profileProvider.currentUser?.displayName.trim() ?? '';
    if (fallbackProfileName.isNotEmpty) {
      _profileNameController.text = fallbackProfileName;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadClaims();
    });
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _evidenceController.dispose();
    _profileNameController.dispose();
    super.dispose();
  }

  Future<void> _loadClaims() async {
    final provider = context.read<StreetArtClaimsProvider>();
    await provider.loadClaims(widget.marker.id, force: true);
  }

  Future<void> _submitClaim() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final reason = _reasonController.text.trim();
    if (reason.length < 10) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerClaimReasonMinError(10))),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    final provider = context.read<StreetArtClaimsProvider>();
    final mutationEpoch = provider.accountEpoch;
    final claim = await provider.submitClaim(
      markerId: widget.marker.id,
      reason: reason,
      evidenceUrl: _emptyToNull(_evidenceController.text),
      claimantProfileName: _emptyToNull(_profileNameController.text),
    );

    if (!mounted || mutationEpoch != provider.accountEpoch) return;

    if (claim != null) {
      _reasonController.clear();
      _evidenceController.clear();
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerClaimSubmittedToast)),
        tone: KubusSnackBarTone.success,
      );
      return;
    }

    final error = provider.errorForMarker(widget.marker.id) ?? '';
    final normalized = error.toLowerCase();
    if (normalized.contains('verified artists')) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerClaimNotEligibleToast)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }
    if (normalized.contains('active claim')) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerClaimAlreadyActiveToast)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.commonActionFailedToast)),
      tone: KubusSnackBarTone.error,
    );
  }

  Future<void> _reviewClaim(
    StreetArtClaim claim,
    StreetArtClaimReviewAction action,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final note = await _promptReviewNote(action);
    if (!mounted) return;
    if (note == null) return;

    final provider = context.read<StreetArtClaimsProvider>();
    final mutationEpoch = provider.accountEpoch;
    final updated = await provider.reviewClaim(
      markerId: widget.marker.id,
      claimId: claim.id,
      action: action,
      note: note.isEmpty ? null : note,
    );

    if (!mounted || mutationEpoch != provider.accountEpoch) return;
    if (updated != null) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerClaimActionSuccessToast)),
        tone: KubusSnackBarTone.success,
      );
      return;
    }

    messenger.showKubusSnackBar(
      SnackBar(content: Text(l10n.commonActionFailedToast)),
      tone: KubusSnackBarTone.error,
    );
  }

  Future<String?> _promptReviewNote(StreetArtClaimReviewAction action) async {
    final l10n = AppLocalizations.of(context)!;
    var noteText = '';
    final note = TextEditingController();

    String actionLabel(StreetArtClaimReviewAction value) {
      switch (value) {
        case StreetArtClaimReviewAction.approve:
          return l10n.mapMarkerClaimActionApprove;
        case StreetArtClaimReviewAction.reject:
          return l10n.mapMarkerClaimActionReject;
        case StreetArtClaimReviewAction.escalate:
          return l10n.mapMarkerClaimActionEscalate;
      }
    }

    return showKubusDialog<String?>(
      context: context,
      transitionDuration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 220),
      builder: (dialogContext) => KubusAlertDialog(
        title: Text(actionLabel(action)),
        content: SizedBox(
          width: 420,
          child: KubusDisposedWithSheet(
            onDispose: note.dispose,
            child: CreatorTextBox(
              label: l10n.mapMarkerClaimNoteLabel,
              controller: note,
              maxLines: 3,
              onChanged: (value) => noteText = value,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(noteText.trim()),
            child: Text(actionLabel(action)),
          ),
        ],
      ),
    );
  }

  String? _emptyToNull(String? input) {
    final value = (input ?? '').trim();
    return value.isEmpty ? null : value;
  }

  String _shortWallet(String value) {
    final trimmed = value.trim();
    if (trimmed.length <= 12) return trimmed;
    return '${trimmed.substring(0, 6)}…${trimmed.substring(trimmed.length - 4)}';
  }

  String _statusLabel(AppLocalizations l10n, StreetArtClaimStatus status) {
    switch (status) {
      case StreetArtClaimStatus.pendingOwnerReview:
        return l10n.mapMarkerClaimStatusPendingOwnerReview;
      case StreetArtClaimStatus.pendingDaoReview:
        return l10n.mapMarkerClaimStatusPendingDaoReview;
      case StreetArtClaimStatus.approved:
        return l10n.mapMarkerClaimStatusApproved;
      case StreetArtClaimStatus.rejectedOwner:
        return l10n.mapMarkerClaimStatusRejectedOwner;
      case StreetArtClaimStatus.rejectedDao:
        return l10n.mapMarkerClaimStatusRejectedDao;
      case StreetArtClaimStatus.unknown:
        return l10n.commonUnknown;
    }
  }

  String _stageLabel(AppLocalizations l10n, StreetArtClaimStage stage) {
    switch (stage) {
      case StreetArtClaimStage.ownerReview:
        return l10n.mapMarkerClaimStageOwnerReview;
      case StreetArtClaimStage.daoReview:
        return l10n.mapMarkerClaimStageDaoReview;
      case StreetArtClaimStage.resolved:
        return l10n.mapMarkerClaimStageResolved;
      case StreetArtClaimStage.unknown:
        return l10n.commonUnknown;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final roles = KubusColorRoles.of(context);
    Color stateColor(StreetArtClaimStatus status) => switch (status) {
          StreetArtClaimStatus.approved => roles.positiveAction,
          StreetArtClaimStatus.rejectedOwner ||
          StreetArtClaimStatus.rejectedDao =>
            roles.destructive,
          _ => roles.warningAction,
        };
    Widget review(StreetArtClaim claim, StreetArtClaimReviewAction action,
            String label) =>
        KubusFlatLink(
          onPressed: () => unawaited(_reviewClaim(claim, action)),
          label: label,
        );

    return Consumer<StreetArtClaimsProvider>(
      builder: (context, provider, _) {
        final claims = provider.claimsForMarker(widget.marker.id);
        final isLoading = provider.isLoading(widget.marker.id);
        final isSubmitting = provider.isSubmitting(widget.marker.id);
        final error = provider.errorForMarker(widget.marker.id);
        final hasError = error != null && error.trim().isNotEmpty;

        return KubusAlertDialog(
          title: Text(l10n.mapMarkerClaimsDialogTitle),
          content: SizedBox(
            width: 640,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.isMarkerOwner) ...[
                  Text(l10n.mapMarkerClaimSubmitTitle, style: type.rowTitle),
                  const SizedBox(height: KubusSpace.s13),
                  CreatorTextBox(
                    controller: _reasonController,
                    maxLines: 2,
                    label: l10n.mapMarkerClaimReasonLabel,
                  ),
                  const SizedBox(height: KubusSpace.s13),
                  CreatorTextBox(
                    controller: _evidenceController,
                    label: l10n.mapMarkerClaimEvidenceUrlLabel,
                    fieldHeight: 55,
                  ),
                  const SizedBox(height: KubusSpace.s13),
                  CreatorTextBox(
                    controller: _profileNameController,
                    label: l10n.mapMarkerClaimProfileNameLabel,
                    fieldHeight: 55,
                  ),
                  const SizedBox(height: KubusSpace.s21),
                  KubusButton(
                    form: true,
                    isFullWidth: true,
                    isLoading: isSubmitting,
                    onPressed: isSubmitting ? null : _submitClaim,
                    label: l10n.mapMarkerClaimSubmitButton,
                  ),
                  const SizedBox(height: KubusSpace.s21),
                ],
                if (hasError) ...[
                  KubusProblemLine(l10n.commonActionFailedToast),
                  const SizedBox(height: KubusSpace.s8),
                ],
                if (isLoading)
                  SizedBox(
                    height: 120,
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: Text(l10n.mapMarkerClaimLoading, style: type.body),
                    ),
                  )
                else if (claims.isEmpty) ...[
                  if (!hasError)
                    SizedBox(
                      height: 120,
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child:
                            Text(l10n.mapMarkerClaimNoClaims, style: type.body),
                      ),
                    ),
                ] else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: claims.length,
                      separatorBuilder: (_, __) => Divider(
                          color: colors.offset, thickness: 2, height: 2),
                      itemBuilder: (context, index) {
                        final claim = claims[index];
                        final claimant =
                            (claim.claimantProfileName ?? '').trim().isNotEmpty
                                ? claim.claimantProfileName!.trim()
                                : AppConfig.web3Enabled
                                    ? _shortWallet(claim.claimantWallet)
                                    : l10n.commonUnknown;

                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: KubusSpace.s8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              KubusFamilyBrandText(claimant,
                                  style: type.rowTitle),
                              const SizedBox(height: KubusSpace.s8),
                              KubusSquareLine(
                                color: stateColor(claim.status),
                                style: type.small,
                                child: Text(
                                  '${_statusLabel(l10n, claim.status)} · ${_stageLabel(l10n, claim.reviewStage)}',
                                  style: type.small,
                                ),
                              ),
                              const SizedBox(height: KubusSpace.s8),
                              KubusFamilyBrandText(claim.reason,
                                  style: type.body),
                              if ((claim.evidenceUrl ?? '').trim().isNotEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.only(top: KubusSpace.s8),
                                  child: Text(
                                    claim.evidenceUrl!,
                                    style: type.small
                                        .copyWith(color: colors.secondary),
                                  ),
                                ),
                              if (widget.isMarkerOwner && claim.isOpen)
                                Wrap(
                                  spacing: KubusSpace.s13,
                                  children: [
                                    review(
                                        claim,
                                        StreetArtClaimReviewAction.approve,
                                        l10n.mapMarkerClaimActionApprove),
                                    review(
                                        claim,
                                        StreetArtClaimReviewAction.reject,
                                        l10n.mapMarkerClaimActionReject),
                                    // A claim passed on waits for nobody who could
                                    // answer it in the app, so its owner still can.
                                    if (claim.reviewStage ==
                                        StreetArtClaimStage.ownerReview)
                                      review(
                                          claim,
                                          StreetArtClaimReviewAction.escalate,
                                          l10n.mapMarkerClaimActionEscalate),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(l10n.commonClose),
            ),
          ],
        );
      },
    );
  }
}
