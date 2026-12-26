import 'package:art_kubus/l10n/app_localizations.dart';

import 'username_policy.dart';
import 'username_policy_messages.dart';

class ProfileEditFormUtils {
  /// Kept as the historical name for [UsernamePolicy.minLength]; the policy is
  /// the single source of truth.
  static const int usernameMinLength = UsernamePolicy.minLength;
  static const int bioMaxLength = 500;

  /// Validates a username against the canonical [UsernamePolicy], the same
  /// contract that decides whether the resulting handle is displayed.
  static String? validateUsername(
    AppLocalizations l10n,
    String? value,
  ) =>
      usernameRejectionMessage(l10n, UsernamePolicy.rejectionFor(value));

  static String? validateDisplayName(
    AppLocalizations l10n,
    String? value,
  ) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return l10n.profileEditDisplayNameRequiredError;
    }
    return null;
  }

  static String? validateYearsActive(
    AppLocalizations l10n,
    String? value,
  ) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final years = int.tryParse(trimmed);
    if (years == null || years < 0) {
      return l10n.profileEditArtistYearsActiveInvalidError;
    }
    return null;
  }

  /// What the field shows: nothing stored is an empty field, not "0".
  static String yearsActiveText(int? stored) =>
      stored == null || stored <= 0 ? '' : '$stored';

  /// What a save sends. An empty field that had nothing stored sends nothing;
  /// clearing a stored number stores zero.
  static int? yearsActiveForSave(String text, int? stored) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return (stored ?? 0) > 0 ? 0 : null;
    return int.tryParse(trimmed);
  }

  static List<String> fieldOfWorkForSave(String text) => text
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList(growable: false);

  static bool sameFieldOfWork(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index += 1) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }

  static String normalizeWebsiteForSave(String rawValue) {
    final normalized = normalizeWebsite(rawValue);
    return normalized ?? rawValue.trim();
  }

  static String? validateWebsite(
    AppLocalizations l10n,
    String? value,
  ) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return normalizeWebsite(trimmed) == null
        ? l10n.profileEditSocialUrlInvalidError
        : null;
  }

  static String? normalizeWebsite(String? rawValue) {
    final trimmed = rawValue?.trim() ?? '';
    if (trimmed.isEmpty) return '';
    if (trimmed.contains(RegExp(r'\s'))) {
      return null;
    }

    final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(trimmed);
    final withScheme = hasScheme
        ? trimmed
        : (trimmed.startsWith('//') ? 'https:$trimmed' : 'https://$trimmed');
    final parsed = Uri.tryParse(withScheme);
    if (parsed == null) return null;

    final scheme = parsed.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return null;
    }
    if (parsed.host.trim().isEmpty) {
      return null;
    }
    return parsed.toString();
  }
}
