import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../models/event.dart';
import '../models/exhibition.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/institution_storage.dart';
import '../services/profile_package_mutation_tracker.dart';
import '../services/public_entity_load_outcome.dart';
import '../services/telemetry/contribution_type.dart';
import '../services/telemetry/telemetry_service.dart';

enum ManagedEventsState { idle, loading, ready, failed }

class EventsProvider extends ChangeNotifier {
  final BackendApiService _api;
  final TelemetryService _telemetry;

  EventsProvider({BackendApiService? api, TelemetryService? telemetry})
      : _api = api ?? BackendApiService(),
        _telemetry = telemetry ?? TelemetryService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  // Bumped on every identity change. A load that started under an earlier
  // account is discarded when it lands, and cannot clear a newer load's flag.
  int _accountEpoch = 0;
  int _requestSequence = 0;
  int _pendingDetails = 0;
  // Reads take their sequence at dispatch. A confirmed removal invalidates
  // all reads already in flight but leaves subsequent reads eligible.
  final Map<String, _EventOrder> _eventOrders = {};

  _EventOrder _orderFor(String id) =>
      _eventOrders.putIfAbsent(id, _EventOrder.new);

  void _handleAccountIdentityChanged() => clearAccountScopedState();

  /// Drops every event this provider holds for the account that just signed
  /// out. The list endpoint is public, but create and update results went into
  /// the same cache and may be the account's own drafts, so the whole cache,
  /// the per-account POAP state and the selection are cleared. The next
  /// [initialize] reloads it for the new account.
  void clearAccountScopedState() {
    _accountEpoch += 1;
    _listedIds.clear();
    _managedIds.clear();
    _managedCreated.clear();
    _managedState = ManagedEventsState.idle;
    _managedError = null;
    _programmes.clear();
    _byId.clear();
    _eventOrders.clear();
    _pendingDetails = 0;
    _detailHydratedIds.clear();
    _exhibitionsByEventId.clear();
    _poapByEventId.clear();
    _selectedId = null;
    _initialized = false;
    _error = null;
    _isListLoading = false;
    _isDetailLoading = false;
    _isMutating = false;
    _isPoapLoading = false;
    _isPoapClaiming = false;
    _isRelationSyncing = false;
    _searchable = const <KubusEvent>[];
    // The device copy is purged on the same change: only the server is asked.
    if (_searchableLoad != null) _searchableLoad = _loadSearchable();
    notifyListeners();
  }

  @override
  void dispose() {
    _accountEpoch += 1;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  final Set<String> _listedIds = <String>{};

  // What the last wide read found. The record shown is the one in [_byId];
  // a row read from the device stands in until the server has answered.
  List<KubusEvent> _searchable = const <KubusEvent>[];
  Future<void>? _searchableLoad;
  bool _isSearchableLoading = false;

  // The signed-in account's own events, apart from the public list.
  final Set<String> _managedIds = <String>{};
  // Id to sequence of a confirmed create, so a read sent before it keeps it.
  final Map<String, int> _managedCreated = <String, int>{};
  ManagedEventsState _managedState = ManagedEventsState.idle;
  Object? _managedError;
  int _managedRequest = 0;
  static const int _managedPageSize = 100;
  final Map<String, _InstitutionProgramme> _programmes = {};
  final Map<String, KubusEvent> _byId = <String, KubusEvent>{};

  /// Ids whose cached entry came from a detail endpoint rather than a list
  /// page. List payloads omit detail-only fields, so callers that need the full
  /// record must still fetch even though `_byId` already has an entry.
  final Set<String> _detailHydratedIds = <String>{};
  final Map<String, List<Exhibition>> _exhibitionsByEventId =
      <String, List<Exhibition>>{};
  final RecordVersions _badgeVersions = RecordVersions();
  final Map<String, EventPoapStatus> _poapByEventId =
      <String, EventPoapStatus>{};

  // Operation-specific flags so POAP/relation work never reads as a
  // page-level load and never blocks save buttons.
  bool _isListLoading = false;
  bool _isDetailLoading = false;
  bool _isMutating = false;
  bool _isRelationSyncing = false;
  bool _isPoapLoading = false;
  bool _isPoapClaiming = false;

  String? _error;
  bool _initialized = false;
  String? _selectedId;

  List<KubusEvent> get events =>
      List.unmodifiable(_listedIds.map((id) => _byId[id]!));

  /// Every public event search can find, those that are over included.
  List<KubusEvent> get searchableEvents => List.unmodifiable([
        for (final found in _searchable)
          if (!isEventConfirmedAbsent(found.id))
            if (_byId[found.id] ?? found case final event when !event.isDraft)
              event,
      ]);
  bool get isSearchableLoading => _isSearchableLoading;

  /// The events the account hosts or may edit, drafts included. After a failed
  /// read the earlier rows stay.
  List<KubusEvent> get managedEvents => List.unmodifiable([
        for (final id in _managedIds)
          if (_byId[id] case final event?) event,
      ]);
  ManagedEventsState get managedState => _managedState;

  /// Why the last [loadManaged] failed. A [BackendApiRequestException] with
  /// status 401 means there is no usable session.
  Object? get managedError => _managedError;

  KubusEvent? eventById(String id) => _byId[id.trim()];

  InstitutionProgrammeView? institutionProgramme(String institutionId) {
    final programme = _programmes[institutionId];
    if (programme == null) return null;
    return (
      events: [
        for (final id in programme.ids)
          if (_byId[id] case final event? when event.isPublished) event,
      ],
      state: programme.state,
      nextOffset: programme.nextOffset,
    );
  }

  Future<void> loadInstitutionProgramme(String institutionId,
      {int offset = 0}) async {
    final programme =
        _programmes.putIfAbsent(institutionId, _InstitutionProgramme.new);
    if (programme.state == ProgrammeLoadState.loading) return;
    if (offset != 0 && offset != programme.nextOffset) return;
    programme.state = ProgrammeLoadState.loading;
    programme.nextOffset = offset == 0 ? null : offset;
    final request = ++_requestSequence;
    notifyListeners();
    try {
      final page =
          await _api.listInstitutionProgramme(institutionId, offset: offset);
      if (_programmes[institutionId] != programme) return;
      if (offset == 0 || page == null) programme.ids.clear();
      if (page == null) {
        programme.state = ProgrammeLoadState.unavailable;
      } else {
        for (final event in page.events) {
          if (_cacheSummary(event, request)) programme.ids.add(event.id);
        }
        programme.state = ProgrammeLoadState.ready;
      }
      programme.nextOffset = page?.nextOffset;
    } catch (_) {
      if (_programmes[institutionId] != programme) return;
      programme.state = ProgrammeLoadState.failed;
    }
    notifyListeners();
  }

  /// Adds a public SSR presentation to the existing event cache without
  /// marking it detail-hydrated, so the detail endpoint still revalidates it.
  void seedPublicPresentation(Map<String, dynamic> presentation) {
    final dates = presentation['dates'];
    final dateMap = dates is Map
        ? Map<String, dynamic>.from(dates)
        : const <String, dynamic>{};
    final place = presentation['place'];
    final placeMap = place is Map
        ? Map<String, dynamic>.from(place)
        : const <String, dynamic>{};
    final media = presentation['primaryMedia'];
    final mediaMap = media is Map
        ? Map<String, dynamic>.from(media)
        : const <String, dynamic>{};
    final event = KubusEvent.fromJson(<String, dynamic>{
      'id': presentation['id']?.toString() ?? '',
      'title': presentation['title']?.toString() ?? '',
      'description': presentation['description']?.toString() ?? '',
      'starts_at': dateMap['start'],
      'ends_at': dateMap['end'],
      'location_name': placeMap['label'],
      'city': placeMap['city'],
      'country': placeMap['country'],
      'latitude': placeMap['latitude'],
      'longitude': placeMap['longitude'],
      'cover_url': mediaMap['url'],
      'status': 'published',
    });
    if (event.id.trim().isNotEmpty &&
        event.title.trim().isNotEmpty &&
        ((_eventOrders[event.id]?.removedAt ?? 0) == 0 ||
            _byId.containsKey(event.id))) {
      _listedIds.add(event.id);
      _byId.putIfAbsent(event.id, () => event);
      notifyListeners();
    }
  }

  /// Whether [eventById] would return a detail-loaded record for [id].
  bool isEventDetailHydrated(String id) =>
      _detailHydratedIds.contains(id.trim());

  /// True while the latest accepted lifecycle fact for [id] is a confirmed
  /// removal or not-found response. An accepted later record ends that absence.
  bool isEventConfirmedAbsent(String id) {
    final order = _eventOrders[id.trim()];
    return order != null &&
        order.removedAt > 0 &&
        order.removedAt >= order.factsAt;
  }

  bool get isDetailLoading => _isDetailLoading;
  bool get isRelationSyncing => _isRelationSyncing;
  bool get isPoapLoading => _isPoapLoading;
  bool get isPoapClaiming => _isPoapClaiming;

  /// Backward-compatible page-level loading (initial/detail loads only).
  bool get isLoading => _isListLoading || _isDetailLoading;

  String? get error => _error;
  bool get initialized => _initialized;

  List<Exhibition> exhibitionsForEvent(String eventId) {
    return List.unmodifiable(
      _exhibitionsByEventId[eventId] ?? const <Exhibition>[],
    );
  }

  EventPoapStatus? poapStatusFor(String eventId) => _poapByEventId[eventId];

  Future<void> initialize({bool refresh = false}) async {
    if (_initialized && !refresh) return;
    _initialized = true;
    if (_searchableLoad != null && !_isSearchableLoading) {
      _searchableLoad = _loadSearchable();
    }
    await loadEvents(refresh: true);
  }

  /// The wide read behind [searchableEvents], started now when nothing has
  /// started it yet or the last one failed.
  Future<void> ensureSearchableLoaded() =>
      _searchableLoad ??= _loadSearchable(fromDevice: true);

  Future<void> _loadSearchable({bool fromDevice = false}) async {
    final epoch = _accountEpoch;
    _isSearchableLoading = true;
    try {
      if (fromDevice) {
        final stored = await InstitutionStorage().loadEvents();
        if (epoch != _accountEpoch) return;
        _searchable = stored;
      }
      // What is on now is asked for by itself, so a long past never crowds it
      // out. Past events stay findable.
      final now = DateTime.now();
      final from =
          DateTime(now.year, now.month, now.day - 1).toUtc().toIso8601String();
      final request = ++_requestSequence;
      final pages = await Future.wait([
        _api.listEventsThrough(from: from),
        _api.listEventsThrough(to: from),
      ]);
      // A response for an account that has since signed out is not kept.
      if (epoch != _accountEpoch) return;
      final seen = <String>{};
      final found = [
        for (final event
            in pages.expand((page) => page).map(KubusEvent.fromJson))
          if (event.id.isNotEmpty && seen.add(event.id)) event,
      ];
      // An empty answer leaves the events held before.
      if (found.isEmpty) return;
      for (final event in found) {
        _cacheSummary(event, request);
      }
      _searchable = found;
      await _storeSearchable();
    } catch (e) {
      debugPrint('EventsProvider: reading the events for search failed: $e');
      if (epoch == _accountEpoch) _searchableLoad = null;
    } finally {
      if (epoch == _accountEpoch) {
        _isSearchableLoading = false;
        notifyListeners();
      }
    }
  }

  /// Keeps what search can find for a start without a network.
  Future<void> _storeSearchable() async {
    if (_searchable.isEmpty) return;
    try {
      await InstitutionStorage().saveEvents(searchableEvents);
    } catch (e) {
      debugPrint('EventsProvider: storing the events for search failed: $e');
    }
  }

  /// The published events [accountId] hosts that have not ended before [from].
  /// Held by the caller: the listed events stay as they are. Throws when the
  /// read failed.
  Future<List<KubusEvent>> readHostedEvents(String accountId,
      {required String from}) async {
    final raw = await _api.listEventsForHome(
      hostUserId: accountId,
      from: from,
      limit: 100,
    );
    final host = accountId.toLowerCase();
    // A server that ignored the filter would answer with everybody's events.
    return [
      for (final event in raw.map(KubusEvent.fromJson))
        if (event.host?.id.toLowerCase() == host) event,
    ];
  }

  Future<void> loadEvents({
    bool refresh = false,
  }) async {
    final epoch = _accountEpoch;
    final request = ++_requestSequence;
    _setFlag(_Flag.list, true);
    _error = null;
    try {
      final raw = await _api.listEvents(limit: 20);
      // The response belongs to an account that has since signed out.
      if (epoch != _accountEpoch) return;
      final next = raw.map((e) => KubusEvent.fromJson(e)).toList();
      if (refresh) _listedIds.clear();
      for (final event in next) {
        if (_cacheSummary(event, request)) _listedIds.add(event.id);
      }
      notifyListeners();
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
    } finally {
      // A stale load must not clear the flag a newer load has set.
      if (epoch == _accountEpoch) _setFlag(_Flag.list, false);
    }
  }

  /// Reads every page of the account's own events. [accountId] is the
  /// signed-in account (`ProfileProvider.currentUser?.accountId`), used only
  /// when the server does not know `mine` yet.
  Future<void> loadManaged({required String? accountId}) async {
    final epoch = _accountEpoch;
    final request = ++_requestSequence;
    _managedRequest = request;
    bool stale() => epoch != _accountEpoch || request != _managedRequest;
    _managedState = ManagedEventsState.loading;
    _managedError = null;
    notifyListeners();
    try {
      final owner = (accountId ?? '').trim();
      final rows = <Map<String, dynamic>>[];
      String? hostUserId;
      var offset = 0;
      while (true) {
        final page = await _api.listManagedEvents(
          hostUserId: hostUserId,
          limit: _managedPageSize,
          offset: offset,
        );
        if (stale()) return;
        if (hostUserId == null && !page.confirmedMine) {
          // That answer is the public list: none of it is kept.
          if (owner.isEmpty) {
            throw StateError('The server cannot list this account\'s events');
          }
          hostUserId = owner;
          rows.clear();
          offset = 0;
          continue;
        }
        rows.addAll(page.events);
        if (page.events.length < _managedPageSize) break;
        offset += page.events.length;
      }
      final next = rows.map(KubusEvent.fromJson).toList();
      _managedIds.clear();
      for (final event in next) {
        if (_cacheSummary(event, request)) _managedIds.add(event.id);
      }
      _managedCreated.forEach((id, createdAt) {
        if (createdAt > request) _managedIds.add(id);
      });
      _managedState = ManagedEventsState.ready;
    } catch (e) {
      if (stale()) return;
      _managedState = ManagedEventsState.failed;
      _managedError = e;
    }
    notifyListeners();
  }

  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async {
    // A list-cache entry is not a substitute for the detail payload: only skip
    // the request when this id was already loaded from the detail endpoint.
    if (!force && _detailHydratedIds.contains(id.trim())) {
      return _byId[id.trim()];
    }

    final epoch = _accountEpoch;
    final request = ++_requestSequence;
    _pendingDetails++;
    _setFlag(_Flag.detail, true);
    _error = null;
    try {
      final event = await _api.getEvent(id);
      if (epoch != _accountEpoch) return null;
      final order = _orderFor(id);
      if (event == null) {
        return order.supersedesAbsence(request) ? _byId[id] : null;
      }
      if (!order.accepts(event, _byId[id], _EventSource.detail, request)) {
        return _byId[id];
      }
      _cacheDetail(event, _EventSource.detail, request);
      notifyListeners();
      return event;
    } catch (e) {
      if (epoch != _accountEpoch) return null;
      if (_orderFor(id).supersedesAbsence(request)) {
        // A superseded failure must not mark the newer record unavailable.
        return _byId[id];
      }
      if (isEntityNotFoundError(e)) _forgetEvent(id);
      _error = e.toString();
      notifyListeners();
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.detail, --_pendingDetails > 0);
    }
  }

  Future<void> recordEventView(String id, {String? source}) async {
    if (id.trim().isEmpty) return;
    try {
      await _api.recordEventView(id, source: source);
    } catch (_) {
      // View counting is best effort and does not change the opened page.
    }
  }

  /// Creates an event. This is the domain success boundary for the contribution
  /// funnel, instrumented here rather than in `EventCreator` so every caller is
  /// measured and the UI keeps no telemetry knowledge.
  ///
  /// Exhibition links and POAP synchronisation run after this returns and are
  /// explicitly not required for the event to count as created — an event with
  /// a failed POAP sync is still an event the member published.
  Future<KubusEvent?> createEvent(Map<String, dynamic> payload) async {
    final epoch = _accountEpoch;
    final request = ++_requestSequence;
    _setFlag(_Flag.mutating, true);
    _error = null;
    _noteContributionStarted();
    try {
      final created = await _api.createEvent(payload);
      if (epoch != _accountEpoch) return null;
      // A successful envelope without an event identity is not a confirmed
      // durable creation. In particular, it must not advance campaign
      // activation while an API rollout or malformed response is investigated.
      if (created != null && created.id.trim().isNotEmpty) {
        if (!_orderFor(created.id)
            .accepts(created, _byId[created.id], _EventSource.write, request)) {
          return _byId[created.id];
        }
        _cacheDetail(created, _EventSource.write, request,
            committedAt: ++_requestSequence);
        _managedIds.add(created.id);
        _managedCreated[created.id] = _requestSequence;
        _selectedId = created.id;
        ProfilePackageMutationTracker.eventChanged(
          created,
          kind: ProfilePackageMutationKind.eventCreated,
        );
        _noteContributionPublished();
        notifyListeners();
      }
      return created?.id.trim().isNotEmpty == true ? created : null;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.mutating, false);
    }
  }

  /// Telemetry is fire-and-forget so an unavailable queue or sender can never
  /// fail an event the backend already created.
  void _noteContributionStarted() {
    unawaited(
      _telemetry
          .trackContributionStarted(type: ContributionType.event)
          .catchError((_) {}),
    );
  }

  void _noteContributionPublished() {
    unawaited(
      _telemetry
          .trackSuccessfulContribution(ContributionType.event)
          .catchError((_) {}),
    );
  }

  /// Editing an existing event is not a new contribution, so it emits nothing:
  /// activation counts things brought into existence, and a member who renames
  /// last month's opening has not activated again.
  Future<KubusEvent?> updateEvent(
    String id,
    Map<String, dynamic> updates,
  ) async {
    final epoch = _accountEpoch;
    final request = ++_requestSequence;
    _setFlag(_Flag.mutating, true);
    _error = null;
    try {
      final updated = await _api.updateEvent(id, updates);
      if (epoch != _accountEpoch) return null;
      if (updated != null) {
        // The edit endpoint returns the edited row without the singleton's
        // institution or source projection.
        final previous = _byId[id];
        final order = _orderFor(id);
        if (!order.accepts(updated, previous, _EventSource.write, request)) {
          return previous;
        }
        final canonical =
            previous == null ? updated : updated.mergePublicSummary(previous);
        _byId[id] = canonical;
        order.record(_EventSource.write, updated.updatedAt, request,
            committedAt: ++_requestSequence);
        _listedIds.add(id);
        unawaited(_storeSearchable());
        ProfilePackageMutationTracker.eventChanged(canonical);
        notifyListeners();
        return canonical;
      }
      return null;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.mutating, false);
    }
  }

  Future<void> deleteEvent(String id) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.mutating, true);
    _error = null;
    try {
      await _api.deleteEvent(id);
      if (epoch != _accountEpoch) return;
      final previous = _byId[id];
      _forgetEvent(id);
      if (previous != null) {
        ProfilePackageMutationTracker.eventChanged(
          previous,
          kind: ProfilePackageMutationKind.eventDeleted,
        );
      }
      notifyListeners();
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.mutating, false);
    }
  }

  Future<List<Exhibition>> loadEventExhibitions(String eventId) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      final list = await _api.listEventExhibitions(eventId);
      // Asked for an account that has since signed out: neither kept nor
      // handed back.
      if (epoch != _accountEpoch) return const <Exhibition>[];
      _exhibitionsByEventId[eventId] = list;
      notifyListeners();
      return list;
    } catch (e) {
      debugPrint('EventsProvider.loadEventExhibitions failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<void> linkEventExhibitions(
    String eventId,
    List<String> exhibitionIds, {
    String? relationType,
  }) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      await _api.linkEventExhibitions(
        eventId,
        exhibitionIds,
        relationType: relationType,
      );
      if (epoch != _accountEpoch) return;
      await loadEventExhibitions(eventId);
    } catch (e) {
      debugPrint('EventsProvider.linkEventExhibitions failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<void> unlinkEventExhibition(
    String eventId,
    String exhibitionId,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      await _api.unlinkEventExhibition(eventId, exhibitionId);
      if (epoch != _accountEpoch) return;
      final existing = _exhibitionsByEventId[eventId];
      if (existing != null) {
        _exhibitionsByEventId[eventId] =
            existing.where((e) => e.id != exhibitionId).toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('EventsProvider.unlinkEventExhibition failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<EventPoapStatus?> fetchEventPoap(String eventId) async {
    final epoch = _accountEpoch;
    final version = _badgeVersions.of(eventId);
    _setFlag(_Flag.poapLoading, true);
    try {
      final status = await _api.getEventPoap(eventId);
      if (epoch != _accountEpoch) return null;
      if (version != _badgeVersions.of(eventId)) {
        return _poapByEventId[eventId];
      }
      if (status != null) {
        _poapByEventId[eventId] = status;
        notifyListeners();
      }
      return status;
    } catch (e) {
      debugPrint('EventsProvider.fetchEventPoap failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.poapLoading, false);
    }
  }

  Future<EventPoapStatus?> claimEventPoap(
    String eventId, {
    String? attendanceMarkerId,
    String? claimProofToken,
    String? proofSource,
  }) async {
    if (!AppConfig.web3Enabled) return null;
    final epoch = _accountEpoch;
    _setFlag(_Flag.poapClaiming, true);
    try {
      final status = await _api.claimEventPoap(
        eventId,
        attendanceMarkerId: attendanceMarkerId,
        claimProofToken: claimProofToken,
        proofSource: proofSource,
      );
      if (epoch != _accountEpoch) return null;
      if (status != null) {
        _badgeVersions.advance(eventId);
        _poapByEventId[eventId] = status;
        notifyListeners();
      }
      return status;
    } catch (e) {
      debugPrint('EventsProvider.claimEventPoap failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.poapClaiming, false);
    }
  }

  /// Creator-side POAP badge configuration (enable/update/disable).
  Future<void> upsertEventPoap(
    String eventId,
    Map<String, dynamic> payload,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      await _api.upsertEventPoap(eventId, payload);
      if (epoch != _accountEpoch) return;
      _badgeVersions.advance(eventId);
      final version = _badgeVersions.of(eventId);
      try {
        await fetchEventPoap(eventId);
      } catch (_) {
        if (epoch != _accountEpoch || version != _badgeVersions.of(eventId)) {
          return;
        }
        _poapByEventId.remove(eventId);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('EventsProvider.upsertEventPoap failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  // The public relation omits member fields. An overlapping page cannot
  // replace a hydrated singleton or a more recent event mutation. A newer
  // public revision can update the schedule while the detail is revalidated.
  bool _cacheSummary(KubusEvent summary, int request) {
    final id = summary.id;
    // A previous page can still arrive after deletion or a confirmed 404,
    // even after a later request legitimately recreated this ID elsewhere.
    final order = _orderFor(id);
    if (request < order.removedAt) return false;
    final cached = _byId[id];
    if (!order.accepts(summary, cached, _EventSource.summary, request)) {
      return true;
    }
    final next = cached == null ? summary : summary.mergePublicSummary(cached);
    if (!identical(next, cached)) {
      _byId[id] = next;
      order.record(_EventSource.summary, summary.updatedAt, request);
      _detailHydratedIds.remove(id);
    }
    return true;
  }

  void _cacheDetail(KubusEvent event, _EventSource source, int request,
      {int? committedAt}) {
    _byId[event.id] = event;
    _orderFor(event.id)
        .record(source, event.updatedAt, request, committedAt: committedAt);
    _listedIds.add(event.id);
    _detailHydratedIds.add(event.id);
  }

  void _forgetEvent(String id) {
    _eventOrders[id] = _EventOrder(removedAt: ++_requestSequence);
    _listedIds.remove(id);
    _managedIds.remove(id);
    _managedCreated.remove(id);
    _byId.remove(id);
    _detailHydratedIds.remove(id);
    for (final programme in _programmes.values) {
      programme.ids.remove(id);
    }
    _exhibitionsByEventId.remove(id);
    _poapByEventId.remove(id);
    if (_selectedId == id) _selectedId = null;
    unawaited(_storeSearchable());
  }

  void _setFlag(_Flag flag, bool next) {
    bool changed = false;
    switch (flag) {
      case _Flag.list:
        changed = _isListLoading != next;
        _isListLoading = next;
        break;
      case _Flag.detail:
        changed = _isDetailLoading != next;
        _isDetailLoading = next;
        break;
      case _Flag.mutating:
        changed = _isMutating != next;
        _isMutating = next;
        break;
      case _Flag.relation:
        changed = _isRelationSyncing != next;
        _isRelationSyncing = next;
        break;
      case _Flag.poapLoading:
        changed = _isPoapLoading != next;
        _isPoapLoading = next;
        break;
      case _Flag.poapClaiming:
        changed = _isPoapClaiming != next;
        _isPoapClaiming = next;
        break;
    }
    if (changed) notifyListeners();
  }
}

enum _Flag { list, detail, mutating, relation, poapLoading, poapClaiming }

enum _EventSource { summary, detail, write }

/// Removal starts a new lifetime for this ID. Within that lifetime, a server
/// revision orders facts. Dispatch order breaks ambiguous ties between reads;
/// a successful write protects its changes from reads already in flight.
class _EventOrder {
  _EventOrder({this.removedAt = 0});
  final int removedAt;
  int get factsAt => _factsAt;
  int _factsAt = 0;
  int _lastWriteRequest = 0;
  DateTime? _revision;
  _EventSource? _source;

  bool supersedesAbsence(int request) =>
      request < removedAt || request < _factsAt;

  bool accepts(KubusEvent incoming, KubusEvent? cached, _EventSource source,
      int request) {
    if (request < removedAt) return false;
    if (cached == null) return true;
    final stamp = incoming.updatedAt;
    final prior = _revision;
    final knownFloor = cached.updatedAt;
    if (stamp != null && knownFloor != null && stamp.isBefore(knownFloor)) {
      return false;
    }
    final comparison =
        stamp != null && prior != null ? stamp.compareTo(prior) : null;
    if (comparison != null && comparison != 0) return comparison > 0;

    switch (source) {
      case _EventSource.summary:
        // A sparse read at an equal or unknown revision cannot undo a detail
        // or a write, including a write to an event first seen on a list.
        return (_source == null || _source == _EventSource.summary) &&
            request >= _factsAt;
      case _EventSource.detail:
        return request >= _factsAt;
      case _EventSource.write:
        return request >= _lastWriteRequest;
    }
  }

  void record(_EventSource source, DateTime? revision, int request,
      {int? committedAt}) {
    _source = source;
    _revision = revision;
    _factsAt = math.max(_factsAt, committedAt ?? request);
    if (source == _EventSource.write) {
      _lastWriteRequest = math.max(_lastWriteRequest, request);
    }
  }
}

enum ProgrammeLoadState { loading, ready, failed, unavailable }

typedef InstitutionProgrammeView = ({
  List<KubusEvent> events,
  ProgrammeLoadState state,
  int? nextOffset,
});

class _InstitutionProgramme {
  final Set<String> ids = {};
  ProgrammeLoadState state = ProgrammeLoadState.ready;
  int? nextOffset;
}
