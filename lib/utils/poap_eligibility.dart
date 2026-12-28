import '../config/config.dart';
import '../l10n/app_localizations.dart';

enum PoapEligibilityContext {
  eventPage,
  exhibitionPage,
  linkedExhibitionOnEventPage,
}

enum PoapEligibilityState {
  claimed,
  ready,
  signedOut,
  notPublished,
  scanProofRequired,
  markerLinkRequired,
  attendanceRequired,
  visitRequired,
}

enum PoapEligibilityCopy {
  claimed,
  verified,
  signedOut,
  eventNotPublished,
  exhibitionNotPublished,
  scanProofRequired,
  markerLinkRequired,
  attendanceRequired,
  visitRequired,
  claimReadyHint,
  aggregationHint,
  signedOutHint,
  eventNotPublishedHint,
  exhibitionNotPublishedHint,
  scanProofRequiredHint,
  markerLinkHint,
  eventCheckInFirstHint,
  exhibitionAttendanceHint,
  exhibitionEligibilityAttendanceHint,
}

class PoapEligibilityDecision {
  const PoapEligibilityDecision({
    required this.state,
    required this.label,
    required this.hint,
    required this.canClaim,
  });

  final PoapEligibilityState state;
  final PoapEligibilityCopy label;
  final PoapEligibilityCopy? hint;
  final bool canClaim;
}

/// Maps an API eligibility result to the badge state and copy for its page.
///
/// This function has no widget, provider, or identity lookup. The caller passes
/// the current signed-in state and the explicit display context.
class PoapEligibility {
  const PoapEligibility._();

  static bool canClaimReward({
    required bool claimed,
    required bool eligible,
  }) {
    return AppConfig.web3Enabled && !claimed && eligible;
  }

  static PoapEligibilityDecision decide({
    required PoapEligibilityContext context,
    required bool claimed,
    required bool canClaim,
    required String? reason,
    required bool isSignedIn,
    bool showAttendanceHint = false,
  }) {
    if (claimed) {
      return const PoapEligibilityDecision(
        state: PoapEligibilityState.claimed,
        label: PoapEligibilityCopy.claimed,
        hint: null,
        canClaim: false,
      );
    }

    if (!isSignedIn) {
      return const PoapEligibilityDecision(
        state: PoapEligibilityState.signedOut,
        label: PoapEligibilityCopy.signedOut,
        hint: PoapEligibilityCopy.signedOutHint,
        canClaim: false,
      );
    }

    final isLinked =
        context == PoapEligibilityContext.linkedExhibitionOnEventPage;
    if (canClaim) {
      return PoapEligibilityDecision(
        state: PoapEligibilityState.ready,
        label: PoapEligibilityCopy.verified,
        hint: isLinked
            ? PoapEligibilityCopy.aggregationHint
            : PoapEligibilityCopy.claimReadyHint,
        canClaim:
            !isLinked && canClaimReward(claimed: claimed, eligible: canClaim),
      );
    }

    final normalizedReason = (reason ?? '').trim().toLowerCase();
    switch (normalizedReason) {
      case 'sign_in_required':
        return const PoapEligibilityDecision(
          state: PoapEligibilityState.signedOut,
          label: PoapEligibilityCopy.signedOut,
          hint: PoapEligibilityCopy.signedOutHint,
          canClaim: false,
        );
      case 'event_not_published':
        if (context == PoapEligibilityContext.eventPage) {
          return const PoapEligibilityDecision(
            state: PoapEligibilityState.notPublished,
            label: PoapEligibilityCopy.eventNotPublished,
            hint: PoapEligibilityCopy.eventNotPublishedHint,
            canClaim: false,
          );
        }
        break;
      case 'exhibition_not_published':
        if (context != PoapEligibilityContext.eventPage) {
          return const PoapEligibilityDecision(
            state: PoapEligibilityState.notPublished,
            label: PoapEligibilityCopy.exhibitionNotPublished,
            hint: PoapEligibilityCopy.exhibitionNotPublishedHint,
            canClaim: false,
          );
        }
        break;
      case 'scan_proof_required':
        if (context == PoapEligibilityContext.eventPage) {
          return const PoapEligibilityDecision(
            state: PoapEligibilityState.scanProofRequired,
            label: PoapEligibilityCopy.scanProofRequired,
            hint: PoapEligibilityCopy.scanProofRequiredHint,
            canClaim: false,
          );
        }
        break;
      case 'marker_link_required':
        return const PoapEligibilityDecision(
          state: PoapEligibilityState.markerLinkRequired,
          label: PoapEligibilityCopy.markerLinkRequired,
          hint: PoapEligibilityCopy.markerLinkHint,
          canClaim: false,
        );
      case 'marker_attendance_required':
        return PoapEligibilityDecision(
          state: PoapEligibilityState.attendanceRequired,
          label: PoapEligibilityCopy.attendanceRequired,
          hint: context == PoapEligibilityContext.eventPage
              ? PoapEligibilityCopy.eventCheckInFirstHint
              : PoapEligibilityCopy.exhibitionEligibilityAttendanceHint,
          canClaim: false,
        );
    }

    return PoapEligibilityDecision(
      state: PoapEligibilityState.visitRequired,
      label: PoapEligibilityCopy.visitRequired,
      hint: switch (context) {
        PoapEligibilityContext.eventPage =>
          PoapEligibilityCopy.eventCheckInFirstHint,
        PoapEligibilityContext.exhibitionPage => showAttendanceHint
            ? PoapEligibilityCopy.exhibitionAttendanceHint
            : null,
        PoapEligibilityContext.linkedExhibitionOnEventPage =>
          PoapEligibilityCopy.aggregationHint,
      },
      canClaim: false,
    );
  }
}

extension PoapEligibilityCopyLocalization on PoapEligibilityCopy {
  String localized(AppLocalizations l10n) => switch (this) {
        PoapEligibilityCopy.claimed =>
          l10n.exhibitionDetailPoapEligibilityClaimed,
        PoapEligibilityCopy.verified =>
          l10n.exhibitionDetailPoapEligibilityVerified,
        PoapEligibilityCopy.signedOut =>
          l10n.exhibitionDetailPoapEligibilitySignedOut,
        PoapEligibilityCopy.eventNotPublished =>
          l10n.eventDetailPoapEligibilityNotPublished,
        PoapEligibilityCopy.exhibitionNotPublished =>
          l10n.exhibitionDetailPoapEligibilityNotPublished,
        PoapEligibilityCopy.scanProofRequired =>
          l10n.eventDetailPoapScanProofRequired,
        PoapEligibilityCopy.markerLinkRequired =>
          l10n.exhibitionDetailPoapEligibilityMarkerLinkRequired,
        PoapEligibilityCopy.attendanceRequired =>
          l10n.exhibitionDetailPoapEligibilityAttendanceRequired,
        PoapEligibilityCopy.visitRequired =>
          l10n.exhibitionDetailPoapEligibilityVisitRequired,
        PoapEligibilityCopy.claimReadyHint =>
          l10n.exhibitionDetailPoapEligibilityClaimReadyHint,
        PoapEligibilityCopy.aggregationHint =>
          l10n.eventDetailPoapAggregationHint,
        PoapEligibilityCopy.signedOutHint =>
          l10n.exhibitionDetailPoapSignedOutHint,
        PoapEligibilityCopy.eventNotPublishedHint =>
          l10n.eventDetailPoapEligibilityNotPublishedHint,
        PoapEligibilityCopy.exhibitionNotPublishedHint =>
          l10n.exhibitionDetailPoapEligibilityNotPublishedHint,
        PoapEligibilityCopy.scanProofRequiredHint =>
          l10n.eventDetailPoapScanProofRequiredHint,
        PoapEligibilityCopy.markerLinkHint =>
          l10n.exhibitionDetailPoapEligibilityMarkerLinkHint,
        PoapEligibilityCopy.eventCheckInFirstHint =>
          l10n.eventDetailPoapCheckInFirstHint,
        PoapEligibilityCopy.exhibitionAttendanceHint =>
          l10n.exhibitionDetailPoapAttendanceHint,
        PoapEligibilityCopy.exhibitionEligibilityAttendanceHint =>
          l10n.exhibitionDetailPoapEligibilityAttendanceHint,
      };
}
