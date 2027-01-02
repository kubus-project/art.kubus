import '../l10n/app_localizations.dart';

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
