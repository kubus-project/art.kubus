part of 'backend_api_service.dart';

Future<Map<String, dynamic>> _backendApiUpdateProfileImpl(
  BackendApiService service,
  String walletAddress,
  Map<String, dynamic> updates,
) async {
  service._throwIfIpfsFallbackUnavailable('Profile editing');
  try {
    await service._ensureAuthBeforeWrite(walletAddress: walletAddress);
    final payload = {'walletAddress': walletAddress, ...updates};
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/profiles'),
      headers: service._getHeaders(),
      body: jsonEncode(payload),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw Exception('Failed to update profile: ${response.statusCode}');
    }
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.updateProfile failed: ${e.runtimeType}');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetProfileByWalletImpl(
  BackendApiService service,
  String identifier,
) async {
  try {
    // Public read: do NOT attempt to auto-issue/auth-switch for the wallet
    // being viewed.
    // Avoid making pointless network calls when wallet is a known placeholder
    final normalized = WalletUtils.normalize(identifier);
    if (normalized.isEmpty ||
        [
          'unknown',
          'anonymous',
          'n/a',
          'none',
        ].contains(normalized.toLowerCase())) {
      throw Exception('Profile not found');
    }
    // URL-encode the identifier for a safe path segment.
    final encodedIdentifier = Uri.encodeComponent(normalized);
    return await service._performPublicRead<Map<String, dynamic>>(
      liveRead: (candidateBaseUrl) async {
        final data = await service._fetchJsonFromBaseUrl(
          candidateBaseUrl,
          '/api/profiles/$encodedIdentifier',
          includeAuth: false,
          allowOrbitFallback: true,
        );
        final raw = data['data'] ?? data;
        if (raw is Map<String, dynamic>) {
          return raw;
        }
        throw Exception('Invalid profile payload');
      },
      snapshotRead: () async {
        final profiles = await service._loadSnapshotDatasetMaps('profiles');
        for (final profile in profiles) {
          final candidates = <dynamic>[
            profile['walletAddress'],
            profile['wallet_address'],
            profile['wallet'],
            profile['profileId'],
            profile['profile_id'],
            profile['userId'],
            profile['user_id'],
            profile['publicActorId'],
            profile['public_actor_id'],
            profile['username'],
            profile['id'],
          ]
              .map((value) => WalletUtils.normalize(value?.toString()))
              .where((value) => value.isNotEmpty);
          if (candidates.any(
            (candidate) =>
                candidate == normalized ||
                candidate.toLowerCase() == normalized.toLowerCase(),
          )) {
            return profile;
          }
        }
        throw Exception('Profile not found');
      },
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.getProfileByWallet failed: ${e.runtimeType}');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiGetProfilesBatchImpl(
  BackendApiService service,
  List<String> wallets,
) async {
  try {
    if (wallets.isEmpty) return {'success': true, 'data': <dynamic>[]};
    Future<Map<String, dynamic>> snapshotRead() async {
      final requested = wallets
          .map(WalletUtils.normalize)
          .where((wallet) => wallet.isNotEmpty)
          .toSet();
      final profiles = await service._loadSnapshotDatasetMaps('profiles');
      final matches = profiles.where((profile) {
        final candidates = <dynamic>[
          profile['walletAddress'],
          profile['wallet_address'],
          profile['wallet'],
          profile['publicActorId'],
          profile['public_actor_id'],
        ]
            .map((value) => WalletUtils.normalize(value?.toString()))
            .where((value) => value.isNotEmpty);
        return candidates.any(requested.contains);
      }).toList(growable: false);
      return {'success': true, 'data': matches, 'source': 'ipfs_snapshot'};
    }

    return await service._performPublicRead<Map<String, dynamic>>(
      liveRead: (candidateBaseUrl) async {
        final response = await service._request(
          'POST',
          service._buildApiUri(candidateBaseUrl, '/api/profiles/batch'),
          includeAuth: false,
          headers: service._getHeaders(includeAuth: false),
          body: jsonEncode({'wallets': wallets}),
          isIdempotent: true,
        );
        if (response.statusCode != 200) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: '/api/profiles/batch',
            body: response.body,
          );
        }
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {'success': true, 'data': data['data'] ?? data};
      },
      snapshotRead: snapshotRead,
    );
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.getProfilesBatch failed: ${e.runtimeType}');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiGetPresenceBatchImpl(
  BackendApiService service,
  List<String> wallets,
) async {
  try {
    if (wallets.isEmpty) return {'success': true, 'data': <dynamic>[]};
    return await service._readWithOptionalSession((includeAuth) async {
      final path = '/api/presence/batch';
      final response = await service._post(
        Uri.parse('${service.baseUrl}$path'),
        includeAuth: includeAuth,
        headers: service._getHeaders(includeAuth: includeAuth),
        body: jsonEncode({'wallets': wallets}),
        timeout: const Duration(seconds: 8),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {'success': true, 'data': data['data'] ?? data};
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: path,
          body: response.body,
        );
      }
      return {
        'success': false,
        'status': response.statusCode,
        'body': response.body,
      };
    });
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.getPresenceBatch failed: ${e.runtimeType}');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiRecordPresenceVisitImpl(
  BackendApiService service, {
  required String type,
  required String id,
  String? walletAddress,
}) async {
  try {
    await service._ensureAuthBeforeWrite(walletAddress: walletAddress);
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/presence/visit'),
      headers: service._getHeaders(includeAuth: true),
      body: jsonEncode({'type': type, 'id': id}),
      timeout: const Duration(seconds: 8),
    );

    if (response.statusCode == 204) {
      return {'success': true, 'stored': false};
    }
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return {'success': true, 'stored': true, 'data': data['data'] ?? data};
    }
    return {
      'success': false,
      'status': response.statusCode,
      'body': response.body,
    };
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.recordPresenceVisit failed: ${e.runtimeType}');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiPingPresenceImpl(
  BackendApiService service, {
  String? walletAddress,
}) async {
  try {
    await service._ensureAuthBeforeWrite(walletAddress: walletAddress);
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/presence/ping'),
      headers: service._getHeaders(includeAuth: true),
      timeout: const Duration(seconds: 8),
    );

    if (response.statusCode == 204) {
      return {'success': true};
    }
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return {'success': true, 'data': data['data'] ?? data};
    }
    return {
      'success': false,
      'status': response.statusCode,
      'body': response.body,
    };
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.pingPresence failed: ${e.runtimeType}');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>?> _backendApiFindProfileByUsernameImpl(
  BackendApiService service,
  String username,
) async {
  final sanitized = username.trim().replaceFirst(RegExp(r'^@+'), '');
  if (sanitized.isEmpty) return null;
  try {
    final response = await service.search(
      query: sanitized,
      type: 'profiles',
      limit: 10,
      page: 1,
    );
    if (response['success'] != true) {
      throw StateError('Profile search did not complete successfully.');
    }
    final normalizedTarget = sanitized.toLowerCase();
    final resultsPayload = response['results'];
    List<dynamic> profiles = const [];
    if (resultsPayload is Map<String, dynamic>) {
      profiles = (resultsPayload['profiles'] as List<dynamic>? ?? const []);
    } else if (response['profiles'] is List) {
      profiles = response['profiles'] as List<dynamic>;
    }
    if (profiles.isEmpty && response['data'] is List) {
      profiles = response['data'] as List<dynamic>;
    }
    for (final entry in profiles) {
      if (entry is! Map<String, dynamic>) continue;
      final rawUsername = entry['username']?.toString() ?? '';
      if (rawUsername.isEmpty) continue;
      final normalized =
          rawUsername.replaceFirst(RegExp(r'^@+'), '').toLowerCase();
      if (normalized == normalizedTarget) {
        return entry;
      }
    }
    return null;
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.findProfileByUsername failed: ${e.runtimeType}');
    rethrow;
  }
}

Future<Map<String, dynamic>> _backendApiSaveProfileImpl(
  BackendApiService service,
  Map<String, dynamic> profileData,
) async {
  service._throwIfIpfsFallbackUnavailable('Profile editing');
  // Backend requires authentication (verifyToken). Make sure we have a token
  // available before attempting to save.
  final walletAddress =
      (profileData['walletAddress'] ?? profileData['wallet_address'])
          ?.toString();
  final owner = AuthAttempt.active;
  owner?.check();
  await service._ensureAuthBeforeWrite(walletAddress: walletAddress);
  owner?.check();

  // Waiting for the next attempt takes time: the profile stays this account's.
  final writerToken = service._authToken;
  final sessionEpoch = service.authSessionEpoch;
  const int maxRetries = 3;
  int attempt = 0;
  while (true) {
    owner?.check();
    service._throwIfWriterChanged(writerToken);
    attempt++;
    try {
      AppConfig.debugPrint(
        'BackendApiService.saveProfile: POST /api/profiles attempt=$attempt keys=${profileData.keys.toList()}',
      );
      final uri = Uri.parse('${service.baseUrl}/api/profiles');
      final response = await service._post(
        uri,
        headers: service._getHeaders(includeAuth: true),
        body: jsonEncode(profileData),
        timeout: AppConfig.profileSaveTimeout,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        // Some legacy backends used to return a token. Keep support.
        owner?.check();
        if (data['token'] is String &&
            (data['token'] as String).isNotEmpty &&
            data['token'] != service.getAuthToken()) {
          final replacement = data['token'] as String;
          final bound = service.browserSessionBearerActive;
          if (owner != null &&
              (owner.account.isEmpty ||
                  service._tokenAccountId(replacement) != owner.account ||
                  (bound &&
                      !_browserSessionSameIdentity(
                          service, service.getAuthToken()!, replacement)))) {
            throw const DifferentAccountException();
          }
          final committed = await service._commitAuthSession(replacement,
              expectedEpoch: sessionEpoch,
              attempt: owner,
              renewal: bound && owner != null);
          if (bound && owner != null && committed == service.authSessionEpoch) {
            service._browserBoundToken = replacement;
          }
          AppConfig.debugPrint(
            'BackendApiService.saveProfile: token received and stored from profile creation',
          );
        }

        final payload = data['data'] ?? data;
        if (payload is Map<String, dynamic>) {
          return payload;
        }
        // Defensive: sometimes data can be wrapped differently.
        return Map<String, dynamic>.from(payload as dynamic);
      }

      if (response.statusCode == 429) {
        // Too many requests - check Retry-After header
        final retryAfter = response.headers['retry-after'];
        final waitSeconds =
            int.tryParse(retryAfter ?? '') ?? (2 << (attempt - 1));
        if (attempt < maxRetries) {
          AppConfig.debugPrint(
            'BackendApiService.saveProfile: 429 retry in $waitSeconds seconds (attempt $attempt)',
          );
          await Future.delayed(Duration(seconds: waitSeconds));
          continue;
        } else {
          throw Exception(
            'Too many requests (429). Please wait and try again later.',
          );
        }
      }

      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      if (e is DifferentAccountException) rethrow;
      if (e is TimeoutException) {
        AppConfig.debugPrint(
            'BackendApiService.saveProfile timed out: ${e.runtimeType}');
        rethrow;
      }
      if (e is BackendApiRequestException &&
          (e.statusCode == 401 || e.statusCode == 403)) {
        rethrow;
      }
      owner?.check();
      // Another account is signed in now: there is nothing left to repeat.
      service._throwIfWriterChanged(writerToken);
      // If we've exhausted retries, rethrow
      if (attempt >= maxRetries) {
        AppConfig.debugPrint(
          'BackendApiService.saveProfile failed (final): ${e.runtimeType}',
        );
        rethrow;
      }

      // If this was a transient error, wait briefly and retry
      final backoff = 1 << (attempt - 1);
      AppConfig.debugPrint(
        'BackendApiService.saveProfile transient error, retrying in $backoff seconds: ${e.runtimeType}',
      );
      await Future.delayed(Duration(seconds: backoff));
    }
  }
}

Future<List<Map<String, dynamic>>> _backendApiListArtistsImpl(
  BackendApiService service, {
  bool? verified,
  int limit = 50,
  int offset = 0,
}) async {
  try {
    final queryParams = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    if (verified != null) queryParams['verified'] = verified.toString();

    final uri = Uri.parse(
      '${service.baseUrl}/api/profiles/artists/list',
    ).replace(queryParameters: queryParams);
    final response = await service._get(
      uri,
      includeAuth: false,
      headers: service._getHeaders(includeAuth: false),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return List<Map<String, dynamic>>.from(data['data'] as List);
    } else {
      throw Exception('Failed to list artists: ${response.statusCode}');
    }
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.listArtists failed: ${e.runtimeType}');
    rethrow;
  }
}
