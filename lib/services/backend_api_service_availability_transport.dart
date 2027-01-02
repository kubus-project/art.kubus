part of 'backend_api_service.dart';

/// A path as it may be logged or carried by an error: a Node's setup code is
/// cut from it.
String _loggablePath(String path) =>
    path.replaceFirst(RegExp(r'(?<=/by-code/)[^/?]+'), '-');

extension BackendApiAvailabilityNetworkAccess on BackendApiService {
  /// What the signed-in account is being asked to approve for a Node setup.
  ///
  /// The code is short and human-transcribable on purpose: it lets the Node's
  /// own setup page hand off to a signed-in account without ever putting a
  /// secret in a URL or in browser history.
  Future<Map<String, dynamic>> getNodeInstallationByCode(String code) async {
    final path =
        '/api/availability/account/node-installations/by-code/${Uri.encodeComponent(code)}';
    // Sent directly so that the caller learns which status answered.
    final response = await _request(
      'GET',
      Uri.parse('$baseUrl$path'),
      includeAuth: true,
      headers: _getHeaders(),
      isIdempotent: true,
    );
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: _loggablePath(path),
          body: response.body);
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return RecordValues.mapOrNull(payload['data']) ?? const {};
  }

  /// The explicit account decision that lets a Node credential be minted.
  Future<Map<String, dynamic>> authorizeNodeInstallation(
      String installationId) async {
    return _postNodeInstallation(installationId, 'authorize');
  }

  Future<Map<String, dynamic>> declineNodeInstallation(
      String installationId) async {
    return _postNodeInstallation(installationId, 'decline');
  }

  Future<Map<String, dynamic>> _postNodeInstallation(
      String installationId, String action) async {
    final path =
        '/api/availability/account/node-installations/${Uri.encodeComponent(installationId)}/$action';
    final response = await _post(Uri.parse('$baseUrl$path'),
        headers: _getHeaders(), body: jsonEncode(const <String, dynamic>{}));
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
          statusCode: response.statusCode, path: path, body: response.body);
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return RecordValues.mapOrNull(payload['data']) ?? payload;
  }

  Future<Map<String, dynamic>> createNodeAttachAuthorization({
    required String nodeId,
    required String sessionId,
    required String deviceId,
    required String verifierHash,
  }) async {
    final path =
        '/api/availability/account/nodes/${Uri.encodeComponent(nodeId)}/attach-authorizations';
    final response = await _post(Uri.parse('$baseUrl$path'),
        headers: _getHeaders(),
        body: jsonEncode({
          'sessionId': sessionId,
          'deviceId': deviceId,
          'verifierHash': verifierHash
        }));
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
          statusCode: response.statusCode, path: path, body: response.body);
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return RecordValues.mapOrNull(payload['data']) ?? payload;
  }

  Future<Map<String, dynamic>> createAvailabilityOperatorToken({
    required String label,
    required String walletAddress,
    int expiresInDays = 90,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/api/availability/operator-tokens'),
      headers: _getHeaders(),
      body: jsonEncode(<String, dynamic>{
        'label': label.trim(),
        'walletAddress': walletAddress.trim(),
        'expiresInDays': expiresInDays.clamp(1, 365),
      }),
    );
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: '/api/availability/operator-tokens',
        body: response.body,
      );
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return RecordValues.mapOrNull(payload['data']) ?? payload;
  }

  Future<List<Map<String, dynamic>>> listAvailabilityOperatorTokens({
    String? walletAddress,
  }) async {
    final uri = Uri.parse('$baseUrl/api/availability/operator-tokens').replace(
      queryParameters: <String, String>{
        if (walletAddress != null && walletAddress.trim().isNotEmpty)
          'walletAddress': walletAddress.trim(),
      },
    );
    final response = await _fetchJson(
      uri,
      includeAuth: true,
      allowOrbitFallback: false,
    );
    final data = RecordValues.mapOrNull(response['data']);
    return RecordValues.maps(data?['tokens']);
  }

  Future<Map<String, dynamic>> revokeAvailabilityOperatorToken(
    String tokenId,
  ) async {
    final response = await _delete(
      Uri.parse(
        '$baseUrl/api/availability/operator-tokens/${Uri.encodeComponent(tokenId)}',
      ),
      headers: _getHeaders(),
      body: jsonEncode(<String, dynamic>{'reason': 'user_revoked'}),
    );
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: '/api/availability/operator-tokens/$tokenId',
        body: response.body,
      );
    }
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return RecordValues.mapOrNull(payload['data']) ?? payload;
  }

  Future<List<Map<String, dynamic>>> getMyAvailabilityNodes() async {
    try {
      final response = await _fetchJson(
        Uri.parse('$baseUrl/api/availability/account/nodes'),
        includeAuth: true,
        allowOrbitFallback: false,
      );
      final data = RecordValues.mapOrNull(response['data']);
      return RecordValues.maps(data?['nodes']);
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getMyAvailabilityNodes failed: $e',
      );
      rethrow;
    }
  }

  Future<Map<String, dynamic>?>
      getAvailabilityAccountOperatorDashboard() async {
    try {
      final response = await _fetchJson(
        Uri.parse('$baseUrl/api/availability/account/operator-dashboard'),
        includeAuth: true,
        allowOrbitFallback: false,
      );
      return RecordValues.mapOrNull(response['data']) ?? response;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getAvailabilityAccountOperatorDashboard failed: $e',
      );
      return null;
    }
  }
}
