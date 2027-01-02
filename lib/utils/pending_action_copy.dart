import 'package:art_kubus/l10n/app_localizations.dart';

import '../models/pending_action_intent.dart';

/// What the account step and the welcome say about an action that waits for an
/// account.
abstract final class PendingActionCopy {
  /// The account step says e-mail only while the action waits for e-mail.
  static String accountStep(
    AppLocalizations l10n,
    PendingActionIntent action, {
    required String emailWaitLine,
  }) =>
      action.status == PendingActionStatus.waitingForEmail
          ? afterEmail(l10n, action.actionType) ?? emailWaitLine
          : l10n.introActionBeforeMethod;

  /// A form that can be sent now; null where the action itself is done.
  static String? ready(AppLocalizations l10n, PendingActionType actionType) =>
      switch (actionType) {
        PendingActionType.comment => l10n.introHelloActionCommented,
        PendingActionType.contribute => l10n.introHelloActionContributed,
        PendingActionType.supportContact => l10n.introHelloActionContact,
        PendingActionType.supportBug => l10n.introHelloActionBug,
        PendingActionType.supportReply => l10n.introHelloActionReply,
        _ => null,
      };

  /// For actions that open a form after the e-mail is confirmed; null for
  /// save, like and follow, which are finished then.
  static String? afterEmail(
    AppLocalizations l10n,
    PendingActionType actionType,
  ) =>
      switch (actionType) {
        PendingActionType.comment => l10n.introActionWaitComment,
        PendingActionType.contribute => l10n.introActionWaitContribute,
        PendingActionType.supportContact => l10n.introActionWaitSupportContact,
        PendingActionType.supportBug => l10n.introActionWaitSupportBug,
        PendingActionType.supportReply => l10n.introActionWaitSupportReply,
        PendingActionType.claimInstitution ||
        PendingActionType.claimMarker =>
          l10n.introActionWaitClaimInstitution,
        PendingActionType.addMarker => l10n.introActionWaitAddMarker,
        PendingActionType.save ||
        PendingActionType.like ||
        PendingActionType.follow =>
          null,
      };
}
