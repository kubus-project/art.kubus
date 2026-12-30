/// Reads the account identity carried by a mailed-link verification response.
/// A profile row ID and an account ID are distinct; userId takes precedence.
class AuthVerificationResponseReader {
  const AuthVerificationResponseReader._();

  static Map data(Map<String, dynamic> response) =>
      response['data'] is Map ? response['data'] as Map : response;

  static Map user(Map<String, dynamic> response) {
    final payload = data(response);
    return payload['user'] is Map ? payload['user'] as Map : payload;
  }

  static String email(Map<String, dynamic> response) =>
      (user(response)['email'] ?? '').toString().trim();

  static String accountKey(Map<String, dynamic> response) {
    final account = user(response);
    return (account['userId'] ?? account['user_id'] ?? account['id'] ?? '')
        .toString()
        .trim();
  }

  static String token(Map<String, dynamic> response) =>
      (data(response)['token'] ?? '').toString().trim();
}
