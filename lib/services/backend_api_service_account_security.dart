part of 'backend_api_service.dart';

Future<Map<String, dynamic>> _backendApiAccountSecurityRequest(
  BackendApiService service,
  String method,
  String path, {
  Map<String, dynamic>? body,
}) async {
  if (!service.hasAuthSession ||
      service.hasPendingAccountSwitch ||
      service.authAccountKey.isEmpty) {
    throw StateError('A current account session is required');
  }
  final accountId = service.authAccountKey;
  final response = await service._sendAuthRequest(
    method,
    path,
    includeAuth: true,
    headers: service._getHeaders(),
    body: body == null ? null : jsonEncode(body),
  );
  if (!service.isSessionOfAccount(accountId)) {
    throw StateError('Authentication session changed');
  }
  if (response.statusCode != 200) {
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    );
  }
  final decoded = service._decodeResponseMap(response);
  if (decoded == null) {
    throw const FormatException('Account security response was not an object');
  }
  return decoded;
}
