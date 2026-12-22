import 'package:art_kubus/utils/poap_eligibility.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PoapEligibility', () {
    test('claimed wins in every context and has no hint or claim action', () {
      for (final context in PoapEligibilityContext.values) {
        final result = PoapEligibility.decide(
          context: context,
          claimed: true,
          canClaim: true,
          reason: 'marker_attendance_required',
          isSignedIn: false,
        );

        expect(result.state, PoapEligibilityState.claimed, reason: '$context');
        expect(result.label, PoapEligibilityCopy.claimed, reason: '$context');
        expect(result.hint, isNull, reason: '$context');
        expect(result.canClaim, isFalse, reason: '$context');
      }
    });

    test('a direct ready badge can be claimed and uses the ready hint', () {
      for (final context in [
        PoapEligibilityContext.eventPage,
        PoapEligibilityContext.exhibitionPage,
      ]) {
        final result = PoapEligibility.decide(
          context: context,
          claimed: false,
          canClaim: true,
          reason: null,
          isSignedIn: true,
        );

        expect(result.state, PoapEligibilityState.ready, reason: '$context');
        expect(result.label, PoapEligibilityCopy.verified, reason: '$context');
        expect(result.hint, PoapEligibilityCopy.claimReadyHint,
            reason: '$context');
        expect(result.canClaim, isTrue, reason: '$context');
      }
    });

    test('linked ready badge gives exhibition guidance but stays read-only',
        () {
      final result = PoapEligibility.decide(
        context: PoapEligibilityContext.linkedExhibitionOnEventPage,
        claimed: false,
        canClaim: true,
        reason: null,
        isSignedIn: true,
      );

      expect(result.state, PoapEligibilityState.ready);
      expect(result.label, PoapEligibilityCopy.verified);
      expect(result.hint, PoapEligibilityCopy.aggregationHint);
      expect(result.canClaim, isFalse);
    });

    test('signed out direct badges always show sign in once and cannot claim',
        () {
      for (final context in [
        PoapEligibilityContext.eventPage,
        PoapEligibilityContext.exhibitionPage,
        PoapEligibilityContext.linkedExhibitionOnEventPage,
      ]) {
        final result = PoapEligibility.decide(
          context: context,
          claimed: false,
          canClaim: true,
          reason: 'sign_in_required',
          isSignedIn: false,
        );

        expect(result.state, PoapEligibilityState.signedOut,
            reason: '$context');
        expect(result.label, PoapEligibilityCopy.signedOut, reason: '$context');
        expect(result.hint, PoapEligibilityCopy.signedOutHint,
            reason: '$context');
        expect(result.canClaim, isFalse, reason: '$context');
      }
    });

    test('signed in sign_in_required stays signed out in every context', () {
      for (final context in PoapEligibilityContext.values) {
        final result = PoapEligibility.decide(
          context: context,
          claimed: false,
          canClaim: false,
          reason: 'sign_in_required',
          isSignedIn: true,
        );

        expect(result.state, PoapEligibilityState.signedOut,
            reason: '$context');
        expect(result.label, PoapEligibilityCopy.signedOut, reason: '$context');
        expect(result.hint, PoapEligibilityCopy.signedOutHint,
            reason: '$context');
        expect(result.canClaim, isFalse, reason: '$context');
      }
    });

    test('unpublished reason uses the entity in the active context', () {
      final cases = <(
        PoapEligibilityContext,
        String,
        PoapEligibilityCopy,
        PoapEligibilityCopy,
      )>[
        (
          PoapEligibilityContext.eventPage,
          'event_not_published',
          PoapEligibilityCopy.eventNotPublished,
          PoapEligibilityCopy.eventNotPublishedHint,
        ),
        (
          PoapEligibilityContext.exhibitionPage,
          'exhibition_not_published',
          PoapEligibilityCopy.exhibitionNotPublished,
          PoapEligibilityCopy.exhibitionNotPublishedHint,
        ),
        (
          PoapEligibilityContext.linkedExhibitionOnEventPage,
          'exhibition_not_published',
          PoapEligibilityCopy.exhibitionNotPublished,
          PoapEligibilityCopy.exhibitionNotPublishedHint,
        ),
      ];

      for (final (context, reason, copy, hint) in cases) {
        final result = PoapEligibility.decide(
          context: context,
          claimed: false,
          canClaim: false,
          reason: reason,
          isSignedIn: true,
        );
        expect(result.state, PoapEligibilityState.notPublished,
            reason: '$context');
        expect(result.label, copy, reason: '$context');
        expect(result.hint, hint, reason: '$context');
        expect(result.canClaim, isFalse, reason: '$context');
      }
    });

    test('scan proof is specific to an event badge', () {
      final result = PoapEligibility.decide(
        context: PoapEligibilityContext.eventPage,
        claimed: false,
        canClaim: false,
        reason: 'scan_proof_required',
        isSignedIn: true,
      );

      expect(result.state, PoapEligibilityState.scanProofRequired);
      expect(result.label, PoapEligibilityCopy.scanProofRequired);
      expect(result.hint, PoapEligibilityCopy.scanProofRequiredHint);
      expect(result.canClaim, isFalse);
    });

    test('marker link reason uses its marker guidance', () {
      final result = PoapEligibility.decide(
        context: PoapEligibilityContext.exhibitionPage,
        claimed: false,
        canClaim: false,
        reason: 'marker_link_required',
        isSignedIn: true,
      );

      expect(result.state, PoapEligibilityState.markerLinkRequired);
      expect(result.label, PoapEligibilityCopy.markerLinkRequired);
      expect(result.hint, PoapEligibilityCopy.markerLinkHint);
      expect(result.canClaim, isFalse);
    });

    test('attendance reason keeps event and exhibition copy distinct', () {
      final event = PoapEligibility.decide(
        context: PoapEligibilityContext.eventPage,
        claimed: false,
        canClaim: false,
        reason: 'marker_attendance_required',
        isSignedIn: true,
      );
      final exhibition = PoapEligibility.decide(
        context: PoapEligibilityContext.exhibitionPage,
        claimed: false,
        canClaim: false,
        reason: 'marker_attendance_required',
        isSignedIn: true,
      );

      expect(event.state, PoapEligibilityState.attendanceRequired);
      expect(event.label, PoapEligibilityCopy.attendanceRequired);
      expect(event.hint, PoapEligibilityCopy.eventCheckInFirstHint);
      expect(exhibition.state, PoapEligibilityState.attendanceRequired);
      expect(exhibition.label, PoapEligibilityCopy.attendanceRequired);
      expect(exhibition.hint,
          PoapEligibilityCopy.exhibitionEligibilityAttendanceHint);
    });

    test('a linked exhibition keeps its attendance hint and is not claimed',
        () {
      final linked = PoapEligibility.decide(
        context: PoapEligibilityContext.linkedExhibitionOnEventPage,
        claimed: false,
        canClaim: false,
        reason: 'marker_attendance_required',
        isSignedIn: true,
      );

      expect(linked.state, PoapEligibilityState.attendanceRequired);
      expect(linked.label, PoapEligibilityCopy.attendanceRequired);
      expect(
          linked.hint, PoapEligibilityCopy.exhibitionEligibilityAttendanceHint);
      expect(linked.canClaim, isFalse);
    });

    test('unknown reason remains context-sensitive', () {
      final event = PoapEligibility.decide(
        context: PoapEligibilityContext.eventPage,
        claimed: false,
        canClaim: false,
        reason: 'future_reason',
        isSignedIn: true,
      );
      final exhibitionWithoutMarker = PoapEligibility.decide(
        context: PoapEligibilityContext.exhibitionPage,
        claimed: false,
        canClaim: false,
        reason: 'future_reason',
        isSignedIn: true,
      );
      final exhibitionWithMarker = PoapEligibility.decide(
        context: PoapEligibilityContext.exhibitionPage,
        claimed: false,
        canClaim: false,
        reason: 'future_reason',
        isSignedIn: true,
        showAttendanceHint: true,
      );
      final linked = PoapEligibility.decide(
        context: PoapEligibilityContext.linkedExhibitionOnEventPage,
        claimed: false,
        canClaim: false,
        reason: 'future_reason',
        isSignedIn: true,
      );

      expect(event.state, PoapEligibilityState.visitRequired);
      expect(event.label, PoapEligibilityCopy.visitRequired);
      expect(event.hint, PoapEligibilityCopy.eventCheckInFirstHint);
      expect(exhibitionWithoutMarker.state, PoapEligibilityState.visitRequired);
      expect(exhibitionWithoutMarker.hint, isNull);
      expect(exhibitionWithMarker.hint,
          PoapEligibilityCopy.exhibitionAttendanceHint);
      expect(linked.state, PoapEligibilityState.visitRequired);
      expect(linked.hint, PoapEligibilityCopy.aggregationHint);
      expect(linked.canClaim, isFalse);
    });

    test('reason matching trims and ignores case', () {
      final result = PoapEligibility.decide(
        context: PoapEligibilityContext.eventPage,
        claimed: false,
        canClaim: false,
        reason: '  SCAN_PROOF_REQUIRED  ',
        isSignedIn: true,
      );

      expect(result.state, PoapEligibilityState.scanProofRequired);
    });
  });
}
