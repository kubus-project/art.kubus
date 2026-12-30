import 'package:flutter/foundation.dart';

enum AuthDeepLinkType {
  signIn,
  register,
  verifyEmail,
  resetPassword,
}

@immutable
class AuthDeepLinkTarget {
  const AuthDeepLinkTarget._({
    required this.type,
    required this.token,
  });

  const AuthDeepLinkTarget.verifyEmail({
    required String token,
  }) : this._(
          type: AuthDeepLinkType.verifyEmail,
          token: token,
        );

  const AuthDeepLinkTarget.resetPassword({
    required String token,
  }) : this._(
          type: AuthDeepLinkType.resetPassword,
          token: token,
        );

  const AuthDeepLinkTarget.signIn()
      : this._(type: AuthDeepLinkType.signIn, token: '');
  const AuthDeepLinkTarget.register()
      : this._(type: AuthDeepLinkType.register, token: '');

  final AuthDeepLinkType type;
  final String token;

  Map<String, Object?> get routeArguments => switch (type) {
        AuthDeepLinkType.verifyEmail || AuthDeepLinkType.resetPassword => {
            'token': token
          },
        AuthDeepLinkType.signIn ||
        AuthDeepLinkType.register =>
          const <String, Object?>{},
      };

  String signature() => '${type.name}:$token';
}

class AuthDeepLinkParser {
  const AuthDeepLinkParser();

  AuthDeepLinkTarget? parse(Uri uri) {
    final path = (uri.path).trim();
    if (path.isEmpty) return null;

    final normalizedPath = path.toLowerCase();
    if (normalizedPath == '/sign-in') {
      return const AuthDeepLinkTarget.signIn();
    }
    if (normalizedPath == '/register') {
      return const AuthDeepLinkTarget.register();
    }
    if (normalizedPath == '/verify-email') {
      final token = (uri.queryParameters['token'] ?? '').trim();
      if (token.isEmpty) return null;
      // The token is the only confirmation input carried by the link.
      return AuthDeepLinkTarget.verifyEmail(
        token: token,
      );
    }

    if (normalizedPath == '/reset-password') {
      final token = (uri.queryParameters['token'] ?? '').trim();
      if (token.isEmpty) return null;
      return AuthDeepLinkTarget.resetPassword(token: token);
    }

    return null;
  }
}
