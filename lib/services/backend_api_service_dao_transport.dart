part of 'backend_api_service.dart';

Future<List<Map<String, dynamic>>> _backendApiGetDAOProposals(
  BackendApiService service,
) async {
  try {
    final uri = Uri.parse('${service.baseUrl}/api/dao/proposals').replace(
      queryParameters: <String, String>{
        'limit': '50',
        'offset': '0',
      },
    );
    final response = await service._get(
      uri,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return RecordValues.maps(data['data'] ?? data['proposals']);
    } else if (response.statusCode == 404) {
      return const <Map<String, dynamic>>[];
    } else {
      throw Exception('Failed to get DAO proposals: ${response.statusCode}');
    }
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.getDAOProposals failed: $e');
    rethrow;
  }
}

Future<Map<String, dynamic>?> _backendApiCreateDAOProposal(
  BackendApiService service, {
  required Map<String, dynamic> envelope,
}) async {
  try {
    final walletAddress = (envelope['walletAddress'] ?? '').toString().trim();
    await service._ensureAuthBeforeWrite(walletAddress: walletAddress);
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/dao/proposals'),
      headers: service._getHeaders(),
      body: jsonEncode(<String, dynamic>{'envelope': envelope}),
    );

    if (response.statusCode == 201 || response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final payload = data['data'] ?? data['proposal'] ?? data;
      return payload is Map<String, dynamic> ? payload : null;
    } else {
      throw Exception(
        'Failed to create proposal: ${response.statusCode} ${response.body}',
      );
    }
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.createDAOProposal failed: $e');
    rethrow;
  }
}

Future<List<Map<String, dynamic>>> _backendApiGetDAOVotes(
  BackendApiService service,
) async {
  try {
    final uri = Uri.parse('${service.baseUrl}/api/dao/votes').replace(
      queryParameters: const <String, String>{
        'limit': '100',
        'offset': '0',
      },
    );
    final response = await service._get(
      uri,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return RecordValues.maps(data['votes'] ?? data['data']);
    } else if (response.statusCode == 404) {
      return const <Map<String, dynamic>>[];
    } else {
      throw Exception('Failed to get DAO votes: ${response.statusCode}');
    }
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.getDAOVotes failed: $e');
    rethrow;
  }
}

Future<Map<String, dynamic>?> _backendApiSubmitDAOVote(
  BackendApiService service, {
  required String proposalId,
  required Map<String, dynamic> envelope,
}) async {
  try {
    final walletAddress = (envelope['walletAddress'] ?? '').toString().trim();
    await service._ensureAuthBeforeWrite(walletAddress: walletAddress);
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/dao/proposals/$proposalId/votes'),
      headers: service._getHeaders(),
      body: jsonEncode(<String, dynamic>{'envelope': envelope}),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['data'] as Map<String, dynamic>? ?? data;
    } else {
      throw Exception('Failed to submit DAO vote: ${response.statusCode}');
    }
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.submitDAOVote failed: $e');
    rethrow;
  }
}

Future<List<Map<String, dynamic>>> _backendApiGetDAODelegates(
  BackendApiService service,
) async {
  try {
    final response = await service._get(
      Uri.parse('${service.baseUrl}/api/dao/delegates'),
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return RecordValues.maps(data['delegates'] ?? data['data']);
    } else if (response.statusCode == 404) {
      return const <Map<String, dynamic>>[];
    } else {
      throw Exception('Failed to get DAO delegates: ${response.statusCode}');
    }
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.getDAODelegates failed: $e');
    rethrow;
  }
}

Future<Map<String, dynamic>?> _backendApiDelegateVotingPower(
  BackendApiService service, {
  required String delegateId,
  required Map<String, dynamic> envelope,
}) async {
  try {
    final walletAddress = (envelope['walletAddress'] ?? '').toString().trim();
    await service._ensureAuthBeforeWrite(walletAddress: walletAddress);
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/dao/delegations'),
      headers: service._getHeaders(),
      body: jsonEncode(<String, dynamic>{
        'delegateId': delegateId,
        'envelope': envelope,
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['data'] as Map<String, dynamic>? ?? data;
    } else {
      throw Exception(
        'Failed to delegate voting power: ${response.statusCode}',
      );
    }
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.delegateVotingPower failed: $e');
    rethrow;
  }
}

Future<List<Map<String, dynamic>>> _backendApiGetDAOTransactions(
  BackendApiService service,
) async {
  try {
    final response = await service._get(
      Uri.parse('${service.baseUrl}/api/dao/transactions'),
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return RecordValues.maps(data['data'] ?? data['transactions']);
    } else if (response.statusCode == 404) {
      return const <Map<String, dynamic>>[];
    } else {
      throw Exception(
        'Failed to get DAO transactions: ${response.statusCode}',
      );
    }
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.getDAOTransactions failed: $e');
    rethrow;
  }
}
