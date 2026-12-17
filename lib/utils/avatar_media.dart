import '../config/config.dart';

/// Provenance at the media boundary. The avatar proxy can serve a real upload,
/// so a proxy URL alone never establishes that an account has no photograph.
abstract final class AvatarMedia {
  static bool generated(Map<String, dynamic> profile) =>
      (profile['avatarSource'] ?? profile['avatar_source']) == 'generated';

  static final _systemPath = RegExp(
    r'^/?uploads/avatars/(?:generated|system)/'
    r'(?:[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}_)?'
    r'(?:identicon|register|login|email-register|google-login|google-code-login|google-wallet-bind)'
    r'_[0-9a-f]{16}\.(?:png|svg)$',
  );

  static bool isSystemPicture(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || !_systemPath.hasMatch(uri.path)) return false;
    if (!uri.hasAuthority) return !uri.hasScheme;
    final api = Uri.parse(AppConfig.baseApiUrl);
    return uri.host == api.host &&
        uri.port == api.port &&
        uri.scheme == api.scheme;
  }

  /// Legacy Home responses also put the editorial logo in the avatar field.
  /// Only an independent, explicit manager picture can occupy the portrait.
  static String? managerPicture(Map<String, dynamic> row) {
    if (generated(row)) return null;
    final picture = (row['avatarUrl'] ?? row['avatar_url'])?.toString().trim();
    final logo = (row['logoUrl'] ?? row['logo_url'])?.toString().trim();
    if (picture == null ||
        picture.isEmpty ||
        picture == logo ||
        isSystemPicture(picture)) {
      return null;
    }
    return picture;
  }
}
