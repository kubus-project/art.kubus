import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../models/pending_action_intent.dart';

/// Resolves value-first copy for the activation surfaces.
///
/// The wording always names the concrete benefit of the action the visitor
/// just attempted ("Save this artwork to your collection"), never a generic
/// "sign-in required" demand. An action without a line of its own is named by
/// its label.
class ActivationCopy {
  const ActivationCopy._();

  /// Headline for the pre-authentication activation sheet.
  static String gateTitle(
    AppLocalizations l10n, {
    required PendingActionType? actionType,
    required PendingActionTargetType? targetType,
    required String fallbackActionLabel,
  }) {
    switch (actionType) {
      case PendingActionType.save:
        switch (targetType) {
          case PendingActionTargetType.event:
            return l10n.activationGateSaveEventTitle;
          case PendingActionTargetType.exhibition:
            return l10n.activationGateSaveExhibitionTitle;
          case PendingActionTargetType.collection:
            return l10n.activationGateSaveCollectionTitle;
          case PendingActionTargetType.institution:
            return l10n.activationGateSaveInstitutionTitle;
          case PendingActionTargetType.post:
            return l10n.activationGateSavePostTitle;
          case PendingActionTargetType.artwork:
          case PendingActionTargetType.user:
          case PendingActionTargetType.marker:
          case PendingActionTargetType.supportRequest:
          case null:
            return l10n.activationGateSaveArtworkTitle;
        }
      case PendingActionType.like:
        return targetType == PendingActionTargetType.post
            ? l10n.activationGateLikePostTitle
            : l10n.activationGateLikeArtworkTitle;
      case PendingActionType.follow:
        return targetType == PendingActionTargetType.institution
            ? l10n.activationGateFollowVenueTitle
            : l10n.activationGateFollowTitle;
      case PendingActionType.comment:
        return l10n.activationGateCommentTitle;
      case PendingActionType.contribute:
        return l10n.activationGateContributeTitle;
      case PendingActionType.claimInstitution:
        return l10n.activationGateClaimInstitutionTitle;
      case PendingActionType.claimMarker:
        return l10n.activationGateClaimMarkerTitle;
      case PendingActionType.addMarker:
        return l10n.activationGateAddMarkerTitle;
      case PendingActionType.supportContact:
      case PendingActionType.supportBug:
      case PendingActionType.supportReply:
      case null:
        return _sentence(fallbackActionLabel);
    }
  }

  /// The action itself, as the other titles name it; the body speaks of the
  /// account.
  static String _sentence(String action) => action.isEmpty
      ? action
      : action.characters.first.toUpperCase() +
          action.characters.skip(1).toString();

  static String gateBody(AppLocalizations l10n) => l10n.activationGateBody;

  /// Question shown after authentication, before the action is replayed.
  static String confirmationQuestion(
    AppLocalizations l10n,
    PendingActionIntent intent,
  ) {
    switch (intent.actionType) {
      case PendingActionType.save:
        switch (intent.targetType) {
          case PendingActionTargetType.event:
            return l10n.activationConfirmSaveEvent;
          case PendingActionTargetType.exhibition:
            return l10n.activationConfirmSaveExhibition;
          case PendingActionTargetType.collection:
            return l10n.activationConfirmSaveCollection;
          case PendingActionTargetType.institution:
            return l10n.activationConfirmSaveInstitution;
          case PendingActionTargetType.post:
            return l10n.activationConfirmSavePost;
          case PendingActionTargetType.artwork:
          case PendingActionTargetType.user:
          case PendingActionTargetType.marker:
          case PendingActionTargetType.supportRequest:
            return l10n.activationConfirmSaveArtwork;
        }
      case PendingActionType.like:
        return intent.targetType == PendingActionTargetType.post
            ? l10n.activationConfirmLikePost
            : l10n.activationConfirmLikeArtwork;
      case PendingActionType.follow:
        return l10n.activationConfirmFollow;
      case PendingActionType.comment:
        return l10n.activationConfirmComment;
      case PendingActionType.contribute:
        return l10n.activationConfirmContribute;
      case PendingActionType.claimInstitution:
        return l10n.activationConfirmClaimInstitution;
      case PendingActionType.claimMarker:
        return l10n.activationConfirmClaimMarker;
      case PendingActionType.addMarker:
        return l10n.activationConfirmAddMarker;
      case PendingActionType.supportContact:
        return l10n.activationConfirmSupportRequest;
      case PendingActionType.supportBug:
        return l10n.activationConfirmSupportBug;
      case PendingActionType.supportReply:
        return l10n.activationConfirmSupportReply;
    }
  }

  /// Label of the button that actually performs the action.
  static String confirmationCta(
    AppLocalizations l10n,
    PendingActionIntent intent,
  ) {
    switch (intent.actionType) {
      case PendingActionType.save:
        return l10n.commonSave;
      case PendingActionType.like:
        return l10n.activationConfirmLikeCta;
      case PendingActionType.follow:
        return l10n.commonFollow;
      case PendingActionType.comment:
      case PendingActionType.contribute:
      case PendingActionType.claimInstitution:
      case PendingActionType.claimMarker:
      case PendingActionType.addMarker:
      case PendingActionType.supportContact:
      case PendingActionType.supportBug:
      case PendingActionType.supportReply:
        return l10n.activationConfirmContinueCta;
    }
  }

  /// Confirmation feedback after the action succeeded.
  static String successToast(
    AppLocalizations l10n,
    PendingActionIntent intent,
  ) {
    switch (intent.actionType) {
      case PendingActionType.save:
        return l10n.activationActionSavedToast;
      case PendingActionType.like:
        return l10n.activationActionLikedToast;
      case PendingActionType.follow:
        return l10n.activationActionFollowedToast;
      case PendingActionType.comment:
      case PendingActionType.contribute:
      case PendingActionType.claimInstitution:
      case PendingActionType.claimMarker:
      case PendingActionType.addMarker:
      case PendingActionType.supportContact:
      case PendingActionType.supportBug:
      case PendingActionType.supportReply:
        return l10n.activationConfirmHeading;
    }
  }
}
