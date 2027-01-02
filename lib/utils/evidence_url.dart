import '../l10n/app_localizations.dart';

/// Why [value] cannot stand as the web address of evidence, or null when it
/// can or is empty.
String? validateEvidenceUrl(String? value, AppLocalizations l10n) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  final ok = uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.contains('.') &&
      text.length <= 2000;
  return ok ? null : l10n.institutionClaimEvidenceInvalid;
}
