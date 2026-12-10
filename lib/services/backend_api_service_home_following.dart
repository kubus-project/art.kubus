part of 'backend_api_service.dart';

enum HomeFollowingEventPeriod {
  all,
  thisWeek,
  opening,
  closing,
  ongoing,
  onNow,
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
        followedInstitutionIds =
            List<String>.unmodifiable(json['followedInstitutionIds'] as List),
        venue = _optionalObject(json['venue']),
        organizers = List.unmodifiable(
          (json['organizers'] as List).map(
            (entry) => Map<String, dynamic>.unmodifiable(entry as Map),
          ),
        ),
        timeZone = json['timeZone'] as String?,
        scheduleStatus = json['scheduleStatus'] as String,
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

/// The private feed endpoints share the same strict account authentication.
class HomeFollowingSessionRejectedException extends BackendApiRequestException {
  const HomeFollowingSessionRejectedException({
    required super.statusCode,
    required super.path,
  });
}

extension HomeFollowingTransport on BackendApiService {
  Future<bool> readInstitutionFollowing(String institutionId) =>
      _institutionFollowing('GET', institutionId);

  Future<bool> setInstitutionFollowing(String institutionId, bool following) =>
      _institutionFollowing(following ? 'PUT' : 'DELETE', institutionId);

  Future<bool> _institutionFollowing(
      String method, String institutionId) async {
    final path =
        '/api/institutions/${Uri.encodeComponent(institutionId)}/follow';
    final account = authAccountKey;
    if (account.isEmpty || hasPendingAccountSwitch) {
      throw BackendApiRequestException(statusCode: 401, path: path);
    }

    final epoch = authSessionEpoch;
    final abort = Completer<void>();
    void onAccountChanged() {
      if (!abort.isCompleted && !isSessionOfAccount(account)) abort.complete();
    }

    AccountIdentity.addListener(onAccountChanged);
    try {
      final response = await _request(
        method,
        Uri.parse('$baseUrl$path'),
        expectedSessionEpoch: epoch,
        allowRestrictionReadRetry: false,
        abort: abort,
      );
      if (abort.isCompleted || !isSessionOfAccount(account)) {
        throw StateError('Authentication session changed');
      }
      if (response.statusCode != 200) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: path,
        );
      }
      final body = _backendApiDecodeJsonMap(response.body);
      final data = body?['data'];
      final following = data is Map ? data['following'] : null;
      if (body?['success'] != true || following is! bool) {
        throw const FormatException('Invalid institution follow status');
      }
      if (method != 'GET' && following != (method == 'PUT')) {
        throw const FormatException(
          'Institution follow status did not match the request',
        );
      }
      if (method != 'GET') _homeFollowChanges.add(account);
      return following;
    } finally {
      AccountIdentity.removeListener(onAccountChanged);
    }
  }

  Future<HomeFollowingPageDto<CommunityPost>> getHomeFollowedPosts({
    int limit = 20,
    String? cursor,
  }) =>
      _readHomeFollowingPage(
        '/api/community/posts/following',
        'data',
        _communityPostFromBackendJson,
        limit: limit,
        cursor: cursor,
      );

  Future<HomeFollowingPageDto<FollowedInstitutionEventDto>>
      getHomeFollowedInstitutionEvents({
    int limit = 20,
    String? cursor,
    HomeFollowingEventPeriod? period,
  }) =>
          _readHomeFollowingPage(
            '/api/institutions/following/events',
            'events',
            FollowedInstitutionEventDto._,
            limit: limit,
            cursor: cursor,
            period: period,
          );

  Future<HomeFollowingPageDto<T>> _readHomeFollowingPage<T>(
    String path,
    String collection,
    T Function(Map<String, dynamic>) decodeItem, {
    required int limit,
    required String? cursor,
    HomeFollowingEventPeriod? period,
  }) async {
    final account = authAccountKey;
    if (account.isEmpty || hasPendingAccountSwitch) {
      throw HomeFollowingSessionRejectedException(statusCode: 401, path: path);
    }

    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: {
      'limit': '$limit',
      if (cursor != null) 'cursor': cursor,
      if (period != null) 'period': period.name,
    });
    final abort = Completer<void>();
    void onAccountChanged() {
      if (!abort.isCompleted && !isSessionOfAccount(account)) abort.complete();
    }

    AccountIdentity.addListener(onAccountChanged);
    try {
      final response = await _request(
        'GET',
        uri,
        isIdempotent: true,
        allowRestrictionReadRetry: false,
        abort: abort,
      );
      if (abort.isCompleted || !isSessionOfAccount(account)) {
        throw StateError('Authentication session changed');
      }

      final body = _backendApiDecodeJsonMap(response.body);
      if (response.statusCode != 200) {
        if (response.statusCode == 401 ||
            AccountInactiveSignal.isRestResponse(
              statusCode: response.statusCode,
              body: response.body,
            )) {
          throw HomeFollowingSessionRejectedException(
            statusCode: response.statusCode,
            path: path,
          );
        }
        if (response.statusCode == 503 &&
            const {
              'enableInstitutionEvents',
              'enableInstitutions',
              'enableEvents'
            }.contains(body?['feature'])) {
          throw HomeFollowingFeatureHiddenException(path: path);
        }
        throw BackendApiRequestException(
            statusCode: response.statusCode, path: path);
      }
      final items = body?[collection];
      final pagination = body?['pagination'];
      if (body?['success'] != true ||
          items is! List ||
          pagination is! Map ||
          !pagination.containsKey('nextCursor')) {
        throw const FormatException('Invalid Following page');
      }
      final nextCursor = pagination['nextCursor'];
      if (nextCursor != null &&
          (nextCursor is! String ||
              nextCursor.isEmpty ||
              nextCursor == cursor)) {
        throw const FormatException('Invalid Following cursor');
      }
      final decoded = items.map((item) {
        if (item is! Map<String, dynamic> ||
            item['id'] is! String ||
            (item['id'] as String).trim().isEmpty) {
          throw const FormatException('Invalid Following item id');
        }
        return decodeItem(item);
      });
      return HomeFollowingPageDto(decoded, nextCursor: nextCursor as String?);
    } finally {
      AccountIdentity.removeListener(onAccountChanged);
    }
  }
}
