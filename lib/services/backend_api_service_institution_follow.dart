part of 'backend_api_service.dart';

enum HomeFollowingEventPeriod {
  all,
  thisWeek,
  opening,
  closing,
  ongoing,
  today,
  upcoming,
  past,
}

class HomeFollowingPageDto<T> {
  HomeFollowingPageDto(Iterable<T> items, {required this.nextCursor})
      : items = List.unmodifiable(items);

  final List<T> items;
  final String? nextCursor;
}

class FollowedInstitutionEventDto {
  FollowedInstitutionEventDto._(Map<String, dynamic> json)
      : event = KubusEvent.fromJson(json),
        startsAtHasTime = !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(
            (json['startsAt'] ?? json['starts_at'] ?? '').toString().trim()),
        followedInstitutionIds = List<String>.unmodifiable(
          (json['followedInstitutionIds'] as List).cast<String>(),
        ),
        venue = _optionalObject(json['venue']),
        organizers = List.unmodifiable(
          ((json['organizers'] as List?) ?? const []).map(
            (entry) => Map<String, dynamic>.unmodifiable(entry as Map),
          ),
        ),
        timeZone = json['timeZone'] as String?,
        scheduleStatus = (json['scheduleStatus'] ?? 'scheduled').toString(),
        sourceAttribution = _optionalObject(json['sourceAttribution']),
        locationProvenance = _optionalObject(json['locationProvenance']);

  final KubusEvent event;
  final bool startsAtHasTime;
  final List<String> followedInstitutionIds;
  final Map<String, dynamic>? venue;
  final List<Map<String, dynamic>> organizers;
  final String? timeZone;
  final String scheduleStatus;
  final Map<String, dynamic>? sourceAttribution;
  final Map<String, dynamic>? locationProvenance;

  String get id => event.id;

  static Map<String, dynamic>? _optionalObject(Object? value) =>
      value == null ? null : Map<String, dynamic>.unmodifiable(value as Map);
}

class HomeFollowingFeatureHiddenException extends BackendApiRequestException {
  const HomeFollowingFeatureHiddenException({required super.path})
      : super(statusCode: 503);
}

class HomeFollowingSessionRejectedException extends BackendApiRequestException {
  const HomeFollowingSessionRejectedException({
    required super.statusCode,
    required super.path,
  });
}

/// Private account reads never fall back to a public snapshot. A venue follow
/// belongs to the institution record, independent of any verified profile.
extension InstitutionFollowTransport on BackendApiService {
  // Keep one cancellation signal for the entire operation, including the
  // gaps between pages. Token rotation is allowed, but leaving the account
  // permanently cancels this operation even if the same account returns.
  Future<T> _withFollowingAccount<T>(String account, String path,
      Future<T> Function(Completer<void> abort) run) async {
    if (!isSessionOfAccount(account) || hasPendingAccountSwitch) {
      throw BackendApiRequestException(statusCode: 401, path: path);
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
      final result = await run(abort);
      invalidate();
      if (abort.isCompleted) throw StateError('Account changed');
      return result;
    } finally {
      AccountIdentity.removeListener(invalidate);
    }
  }

  Future<Map<String, dynamic>> _followingRequest(
      String account, String method, Uri uri, Completer<void> abort) async {
    if (abort.isCompleted ||
        !isSessionOfAccount(account) ||
        hasPendingAccountSwitch) {
      throw StateError('Account changed');
    }
    final response = await _request(method, uri,
        isIdempotent: method == 'GET',
        allowRestrictionReadRetry: false,
        abort: abort);
    final body = _backendApiDecodeJsonMap(response.body);
    if (response.statusCode != 200) {
      if (response.statusCode == 503 &&
          uri.path == '/api/institutions/following/events' &&
          const {
            'enableInstitutionEvents',
            'enableInstitutions',
            'enableEvents'
          }.contains(body?['feature'])) {
        throw HomeFollowingFeatureHiddenException(path: uri.path);
      }
      if (response.statusCode == 401 ||
          AccountInactiveSignal.isRestResponse(
            statusCode: response.statusCode,
            body: response.body,
          )) {
        throw HomeFollowingSessionRejectedException(
          statusCode: response.statusCode,
          path: uri.path,
        );
      }
      throw BackendApiRequestException(
          statusCode: response.statusCode, path: uri.path);
    }
    if (body == null || body['success'] != true) {
      throw const FormatException('Invalid follow response');
    }
    return body;
  }

  Future<bool> institutionFollowStatus(String account, String venueId,
      {bool? setFollowing}) async {
    final path = '/api/institutions/${Uri.encodeComponent(venueId)}/follow';
    final body = await _withFollowingAccount(
        account,
        path,
        (abort) => _followingRequest(
            account,
            switch (setFollowing) {
              true => 'PUT',
              false => 'DELETE',
              null => 'GET'
            },
            Uri.parse('$baseUrl$path'),
            abort));
    final data = body['data'];
    final following = data is Map ? data['following'] : null;
    if (following is! bool ||
        (setFollowing != null && following != setFollowing)) {
      throw const FormatException('Unexpected venue follow status');
    }
    return following;
  }

  Future<HomeFollowingPageDto<T>> _followingPage<T>(
    String account,
    String path,
    String key,
    T Function(Map<String, dynamic>) parse, {
    required int limit,
    required String? cursor,
    required Completer<void> abort,
    HomeFollowingEventPeriod? period,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: {
      'limit': '$limit',
      if (cursor != null) 'cursor': cursor,
      if (period != null) 'period': period.name,
    });
    final body = await _followingRequest(account, 'GET', uri, abort);
    final items = body[key];
    final pagination = body['pagination'];
    if (items is! List ||
        pagination is! Map ||
        !pagination.containsKey('nextCursor')) {
      throw const FormatException('Invalid Following page');
    }
    final nextCursor = pagination['nextCursor'];
    if (nextCursor != null &&
        (nextCursor is! String || nextCursor.isEmpty || nextCursor == cursor)) {
      throw const FormatException('Invalid Following cursor');
    }
    final validItems = filterRowsWithNonEmptyStringIds(
      items,
      key == 'events' ? 'following events' : 'following posts',
    );
    final decoded = validItems.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid Following item');
      }
      return parse(item);
    });
    return HomeFollowingPageDto(decoded, nextCursor: nextCursor as String?);
  }

  Future<HomeFollowingPageDto<CommunityPost>> getHomeFollowedPosts({
    int limit = 20,
    String? cursor,
  }) {
    const path = '/api/community/posts/following';
    final account = authAccountKey;
    return _withFollowingAccount(
      account,
      path,
      (abort) => _followingPage(
        account,
        path,
        'data',
        _communityPostFromBackendJson,
        limit: limit,
        cursor: cursor,
        abort: abort,
      ),
    );
  }

  Future<HomeFollowingPageDto<FollowedInstitutionEventDto>>
      getHomeFollowedInstitutionEvents({
    int limit = 20,
    String? cursor,
    HomeFollowingEventPeriod? period,
  }) {
    const path = '/api/institutions/following/events';
    final account = authAccountKey;
    return _withFollowingAccount(
      account,
      path,
      (abort) => _followingPage(
        account,
        path,
        'events',
        FollowedInstitutionEventDto._,
        limit: limit,
        cursor: cursor,
        abort: abort,
        period: period,
      ),
    );
  }
}
