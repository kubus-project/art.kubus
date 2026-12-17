part of 'backend_api_service.dart';

/// Private account reads never fall back to a public snapshot. A venue follow
/// belongs to the institution record, independent of any verified profile.
extension InstitutionFollowTransport on BackendApiService {
  Future<Map<String, dynamic>> _followingRequest(
      String account, String method, Uri uri) async {
    if (!isSessionOfAccount(account) || hasPendingAccountSwitch) {
      throw BackendApiRequestException(statusCode: 401, path: uri.path);
    }
    final abort = Completer<void>();
    void invalidate() {
      if (!abort.isCompleted &&
          (!isSessionOfAccount(account) || hasPendingAccountSwitch)) {
        abort.complete();
      }
    }

    AccountIdentity.addListener(invalidate);
    try {
      final response = await _request(method, uri,
          expectedSessionEpoch: authSessionEpoch,
          allowRestrictionReadRetry: false,
          abort: abort);
      invalidate();
      if (abort.isCompleted) throw StateError('Account changed');
      final body = _backendApiDecodeJsonMap(response.body);
      if (response.statusCode != 200) {
        if (response.statusCode == 503 &&
            uri.path == '/api/institutions/following/events' &&
            const {
              'enableInstitutionEvents',
              'enableInstitutions',
              'enableEvents'
            }.contains(body?['feature'])) {
          return {
            'events': [],
            'pagination': {'nextCursor': null}
          };
        }
        throw BackendApiRequestException(
            statusCode: response.statusCode, path: uri.path);
      }
      if (body == null || body['success'] != true) {
        throw const FormatException('Invalid follow response');
      }
      return body;
    } finally {
      AccountIdentity.removeListener(invalidate);
    }
  }

  Future<bool> institutionFollowStatus(String account, String venueId,
      {bool? setFollowing}) async {
    final path = '/api/institutions/${Uri.encodeComponent(venueId)}/follow';
    final body = await _followingRequest(
        account,
        switch (setFollowing) {
          true => 'PUT',
          false => 'DELETE',
          null => 'GET'
        },
        Uri.parse('$baseUrl$path'));
    final data = body['data'];
    final following = data is Map ? data['following'] : null;
    if (following is! bool ||
        (setFollowing != null && following != setFollowing)) {
      throw const FormatException('Unexpected venue follow status');
    }
    return following;
  }

  Future<({List<T> rows, bool hasMore})> _followingPages<T>(String account,
      String path, String key, T Function(Map<String, dynamic>) parse,
      {required int maxPages}) async {
    final rows = <String, T>{};
    final cursors = <String>{};
    String? cursor;
    final epoch = authSessionEpoch;
    for (var page = 0; page < maxPages; page++) {
      if (epoch != authSessionEpoch) {
        throw StateError('Session changed between pages');
      }
      final uri = Uri.parse('$baseUrl$path').replace(queryParameters: {
        'limit': '100',
        if (cursor != null) 'cursor': cursor
      });
      final body = await _followingRequest(account, 'GET', uri);
      final items = body[key];
      final pagination = body['pagination'];
      if (items is! List ||
          pagination is! Map ||
          !pagination.containsKey('nextCursor')) {
        throw const FormatException('Invalid Following page');
      }
      for (final item in items) {
        if (item is! Map<String, dynamic> ||
            item['id'] is! String ||
            (item['id'] as String).trim().isEmpty) {
          throw const FormatException('Invalid Following item');
        }
        rows[item['id'] as String] = parse(item);
      }
      final next = pagination['nextCursor'];
      if (next == null) return (rows: rows.values.toList(), hasMore: false);
      if (next is! String || next.isEmpty || !cursors.add(next)) {
        throw const FormatException('Invalid Following cursor');
      }
      cursor = next;
    }
    return (rows: rows.values.toList(), hasMore: true);
  }

  Future<({List<CommunityPost> rows, bool hasMore})> followedHomePosts(
          String account,
          {required int maxPages}) =>
      _followingPages(account, '/api/community/posts/following', 'data',
          _communityPostFromBackendJson,
          maxPages: maxPages);

  Future<({List<KubusEvent> rows, bool hasMore})> followedVenueEvents(
          String account,
          {required int maxPages}) =>
      _followingPages(account, '/api/institutions/following/events', 'events',
          (item) {
        final ids = item['followedInstitutionIds'];
        if (ids is! List ||
            ids.isEmpty ||
            ids.any((id) => id is! String || id.trim().isEmpty)) {
          throw const FormatException('Missing followed venue');
        }
        return KubusEvent.fromJson(item);
      }, maxPages: maxPages);
}
