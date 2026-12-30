import '../models/pending_action_intent.dart';

/// Local bindings for the new ARB copy in this lane. The generated
/// AppLocalizations classes are intentionally left for the lead to regenerate.
abstract final class PendingActionCopy {
  static String accountStep({
    required String localeName,
    required PendingActionType actionType,
    required PendingActionStatus status,
    required String beforeMethodLine,
    required String emailWaitLine,
  }) {
    if (status != PendingActionStatus.waitingForEmail) {
      return beforeMethodLine;
    }
    return afterEmail(localeName, actionType) ?? emailWaitLine;
  }

  static String? ready(String localeName, PendingActionType actionType) {
    final sl = localeName == 'sl';
    return switch (actionType) {
      PendingActionType.comment => sl
          ? 'Zdaj lahko pošlješ svoj komentar.'
          : 'You can send your comment now.',
      PendingActionType.contribute => sl
          ? 'Zdaj lahko dokončaš svoj prispevek.'
          : 'You can finish your contribution now.',
      PendingActionType.supportContact => sl
          ? 'Zdaj lahko pošlješ svoje sporočilo.'
          : 'You can send your message now.',
      PendingActionType.supportBug => sl
          ? 'Zdaj lahko pošlješ svojo prijavo.'
          : 'You can send your report now.',
      PendingActionType.supportReply => sl
          ? 'Zdaj lahko pošlješ svoj odgovor.'
          : 'You can send your reply now.',
      PendingActionType.save ||
      PendingActionType.like ||
      PendingActionType.follow ||
      PendingActionType.claimInstitution ||
      PendingActionType.claimMarker ||
      PendingActionType.addMarker =>
        null,
    };
  }

  /// Complete sentences for action entries that open a form after e‑mail
  /// confirmation. Save, like and follow use the generic ARB wait sentence.
  static String? afterEmail(String localeName, PendingActionType actionType) {
    final sl = localeName == 'sl';
    return switch (actionType) {
      PendingActionType.comment => sl
          ? 'Ko potrdiš e‑pošto, lahko pošlješ svoj komentar.'
          : 'After you confirm your e‑mail, you can send your comment.',
      PendingActionType.contribute => sl
          ? 'Ko potrdiš e‑pošto, lahko dokončaš svoj prispevek.'
          : 'After you confirm your e‑mail, you can finish your contribution.',
      PendingActionType.supportContact => sl
          ? 'Ko potrdiš e‑pošto, lahko pošlješ svoje sporočilo.'
          : 'After you confirm your e‑mail, you can send your message.',
      PendingActionType.supportBug => sl
          ? 'Ko potrdiš e‑pošto, lahko pošlješ svojo prijavo.'
          : 'After you confirm your e‑mail, you can send your report.',
      PendingActionType.supportReply => sl
          ? 'Ko potrdiš e‑pošto, lahko pošlješ svoj odgovor.'
          : 'After you confirm your e‑mail, you can send your reply.',
      PendingActionType.claimInstitution || PendingActionType.claimMarker => sl
          ? 'Ko potrdiš e‑pošto, se odpre obrazec za prevzem.'
          : 'After you confirm your e‑mail, the claim form opens.',
      PendingActionType.addMarker => sl
          ? 'Ko potrdiš e‑pošto, se odpre obrazec za nov označevalec.'
          : 'After you confirm your e‑mail, the new marker form opens.',
      PendingActionType.save ||
      PendingActionType.like ||
      PendingActionType.follow =>
        null,
    };
  }
}
