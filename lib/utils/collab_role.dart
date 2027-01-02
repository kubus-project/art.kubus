import '../l10n/app_localizations.dart';
import '../models/collab_member.dart';

const _ranks = <String, int>{
  'viewer': 0,
  'curator': 1,
  'editor': 2,
  'publisher': 3,
  'admin': 4,
  'owner': 5,
  // Some backends use synonyms for the top role.
  'author': 5,
  'creator': 5,
};

/// Whether [role] stands at least as high as [least] in the server's order of
/// roles. A role without a place in it is never high enough.
bool collabRoleAtLeast(String? role, String least) {
  final has = _ranks[(role ?? '').trim().toLowerCase()];
  final needs = _ranks[least.trim().toLowerCase()];
  return has != null && needs != null && has >= needs;
}

/// The role among [members] of the person [isMe] knows by account or wallet.
String? collabRoleOf(
  Iterable<CollabMember> members,
  bool Function(String? id) isMe,
) =>
    members
        .where((m) => isMe(m.userId) || isMe(m.user?.walletAddress))
        .firstOrNull
        ?.role;

/// What a collaboration role is called. An unknown role is shown as the server
/// wrote it: it is never passed off as a role it is not.
String collabRoleLabel(AppLocalizations l10n, String raw) =>
    switch (raw.trim().toLowerCase()) {
      'owner' || 'author' || 'creator' => l10n.commonOwner,
      'admin' => l10n.collabRoleAdmin,
      'publisher' => l10n.collabRolePublisher,
      'editor' => l10n.collabRoleEditor,
      'curator' => l10n.collabRoleCurator,
      'viewer' => l10n.collabRoleViewer,
      _ => raw.trim(),
    };
