import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../models/event.dart';
import '../models/exhibition.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/telemetry/contribution_type.dart';
import '../services/telemetry/telemetry_service.dart';

class ExhibitionsProvider extends ChangeNotifier {
  final BackendApiService _api;
  final TelemetryService _telemetry;

  ExhibitionsProvider({BackendApiService? api, TelemetryService? telemetry})
      : _api = api ?? BackendApiService(),
        _telemetry = telemetry ?? TelemetryService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  // Bumped on every identity change. A load that started under an earlier
  // account is discarded when it lands, and cannot clear the flags of a newer one.
  int _accountEpoch = 0;

  void _handleAccountIdentityChanged() => clearAccountScopedState();

  /// Drops every exhibition this provider holds for the account that just
  /// signed out: the signed-in "mine" list (drafts included), the detail
  /// cache, the selection and the per-account POAP state. The public list is
  /// cleared too, because list payloads carry the viewer's role. The next
  /// [initialize] reloads it for the new account.
  void clearAccountScopedState() {
    _accountEpoch += 1;
    _exhibitions.clear();
    _myExhibitions.clear();
    _myCurrent.clear();
    _byId.clear();
    _detailHydratedIds.clear();
    _poapByExhibitionId.clear();
    _programEventsByExhibitionId.clear();
    _selected = null;
    _initialized = false;
    _error = null;
    _myExhibitionsError = null;
    _isListLoading = false;
    _isDetailLoading = false;
    _isMyExhibitionsLoading = false;
    _isMutating = false;
    _isUploadingCover = false;
    _isPoapLoading = false;
    _isPoapClaiming = false;
    _isRelationSyncing = false;
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  final List<Exhibition> _exhibitions = <Exhibition>[];
  final List<Exhibition> _myExhibitions = <Exhibition>[];
  final List<Exhibition> _myCurrent = <Exhibition>[];
  final Map<String, Exhibition> _byId = <String, Exhibition>{};

  /// Ids whose cached entry came from a detail endpoint rather than a list
  /// page. List payloads omit detail-only fields, so callers that need the full
  /// record must still fetch even though `_byId` already has an entry.
  final Set<String> _detailHydratedIds = <String>{};
  final Map<String, ExhibitionPoapStatus> _poapByExhibitionId =
      <String, ExhibitionPoapStatus>{};
  final Map<String, List<KubusEvent>> _programEventsByExhibitionId =
      <String, List<KubusEvent>>{};

  // Operation-specific loading flags. A POAP fetch or a relation sync must
  // never look like a full-page load, and a background sync must never lock
  // the editor's save button.
  bool _isListLoading = false;
  bool _isDetailLoading = false;
  bool _isMutating = false;
  bool _isUploadingCover = false;
  bool _isRelationSyncing = false;
  bool _isPoapLoading = false;
  bool _isPoapClaiming = false;
  bool _isMyExhibitionsLoading = false;

  String? _error;
  String? _myExhibitionsError;
  bool _initialized = false;
  Exhibition? _selected;

  List<Exhibition> get exhibitions => List.unmodifiable(_exhibitions);
  List<Exhibition> get myExhibitions => List.unmodifiable(_myExhibitions);

  /// The read of [loadMyCurrentExhibitions].
  List<Exhibition> get myCurrentExhibitions => List.unmodifiable(_myCurrent);
  Exhibition? get selectedExhibition => _selected;
  Exhibition? exhibitionById(String id) => _byId[id.trim()];

  /// Adds a public SSR presentation to the existing exhibition cache without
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
    final exhibition = Exhibition.fromJson(<String, dynamic>{
      'id': presentation['id']?.toString() ?? '',
      'title': presentation['title']?.toString() ?? '',
      'description': presentation['description']?.toString() ?? '',
      'starts_at': dateMap['start'],
      'ends_at': dateMap['end'],
      'location_name': placeMap['label'],
      'lat': placeMap['latitude'],
      'lng': placeMap['longitude'],
      'cover_url': mediaMap['url'],
      'status': 'published',
    });
    if (exhibition.id.trim().isNotEmpty && exhibition.title.trim().isNotEmpty) {
      _upsert(exhibition, notify: true, detailHydrated: false);
    }
  }

  /// Whether [exhibitionById] would return a detail-loaded record for [id].
  bool isExhibitionDetailHydrated(String id) =>
      _detailHydratedIds.contains(id.trim());

  bool get isListLoading => _isListLoading;
  bool get isDetailLoading => _isDetailLoading;
  bool get isMutating => _isMutating;
  bool get isUploadingCover => _isUploadingCover;
  bool get isRelationSyncing => _isRelationSyncing;
  bool get isPoapLoading => _isPoapLoading;
  bool get isPoapClaiming => _isPoapClaiming;
  bool get isMyExhibitionsLoading => _isMyExhibitionsLoading;

  /// Backward-compatible page-level loading (initial/detail loads only).
  bool get isLoading => _isListLoading || _isDetailLoading;

  String? get error => _error;

  /// Why the account's own list is missing. [error] is whatever failed last,
  /// a detail or a save among them, and says nothing about this list.
  String? get myExhibitionsError => _myExhibitionsError;
  bool get initialized => _initialized;

  ExhibitionPoapStatus? poapStatusFor(String exhibitionId) =>
      _poapByExhibitionId[exhibitionId];

  List<KubusEvent> programEventsFor(String exhibitionId) => List.unmodifiable(
        _programEventsByExhibitionId[exhibitionId] ?? const <KubusEvent>[],
      );

  Future<void> initialize({bool refresh = false}) async {
    if (_initialized && !refresh) return;
    _initialized = true;
    await loadExhibitions(refresh: true);
  }

  /// Reads the public list when nothing stands in it: a list that failed counts
  /// as initialized, and offline the empty saved copy stands in without an
  /// error. Adds to what is held: records outside the list keep their detail.
  /// Starting the provider stays with the app's own start.
  Future<void> ensurePublicList() async {
    if (_isListLoading || (_initialized && _exhibitions.isNotEmpty)) return;
    await loadExhibitions();
  }

  /// Reads the member's exhibitions that have not ended before [from], as many
  /// as the server gives at once. Held apart from [myExhibitions], which other
  /// pages list and count in full. False when the read failed.
  Future<bool> loadMyCurrentExhibitions({required String from}) async {
    final epoch = _accountEpoch;
    try {
      final next =
          await _api.listExhibitions(mine: true, from: from, limit: 100);
      if (epoch != _accountEpoch) return true;
      _myCurrent
        ..clear()
        ..addAll(next);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> loadExhibitions({
    bool refresh = false,
    bool mine = false,
    String? eventId,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    int limit = 20,
    int offset = 0,
  }) async {
    final epoch = _accountEpoch;
    _setFlag(mine ? _Flag.myList : _Flag.list, true);
    _error = null;
    if (mine) _myExhibitionsError = null;
    try {
      final next = await _api.listExhibitions(
        eventId: eventId,
        mine: mine,
        from: from,
        to: to,
        lat: lat,
        lng: lng,
        radiusKm: radiusKm,
        limit: limit,
        offset: offset,
      );
      // The response belongs to an account that has since signed out.
      if (epoch != _accountEpoch) return;
      if (mine) {
        if (refresh) {
          _myExhibitions
            ..clear()
            ..addAll(next);
        } else {
          final mergedById = <String, Exhibition>{
            for (final exhibition in _myExhibitions) exhibition.id: exhibition,
          };
          for (final exhibition in next) {
            mergedById[exhibition.id] = exhibition;
          }
          _myExhibitions
            ..clear()
            ..addAll(mergedById.values);
        }
      } else if (refresh) {
        _exhibitions
          ..clear()
          ..addAll(next);
        _byId
          ..clear()
          ..addEntries(next.map((e) => MapEntry(e.id, e)));
        _detailHydratedIds.clear();
      } else {
        for (final ex in next) {
          _upsert(ex, notify: false, detailHydrated: false);
        }
      }
      notifyListeners();
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        if (mine) _myExhibitionsError = _error;
        notifyListeners();
      }
    } finally {
      // A stale load must not clear the flag a newer load has set.
      if (epoch == _accountEpoch) {
        _setFlag(mine ? _Flag.myList : _Flag.list, false);
      }
    }
  }

  /// Reads one page of the signed-in account's exhibitions for a picker.
  /// The page is also merged into the provider cache. A null result means the
  /// account changed while the request was in flight.
  Future<List<Exhibition>?> loadMyExhibitionsPage({
    required int limit,
    required int offset,
  }) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.myList, true);
    _myExhibitionsError = null;
    try {
      final page = await _api.listExhibitions(
        mine: true,
        limit: limit,
        offset: offset,
      );
      if (epoch != _accountEpoch) return null;
      final mergedById = <String, Exhibition>{};
      if (offset != 0) {
        for (final exhibition in _myExhibitions) {
          mergedById[exhibition.id] = exhibition;
        }
      }
      for (final exhibition in page) {
        mergedById[exhibition.id] = exhibition;
      }
      _myExhibitions
        ..clear()
        ..addAll(mergedById.values);
      notifyListeners();
      return page;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _myExhibitionsError = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.myList, false);
    }
  }

  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async {
    // A list-cache entry is not a substitute for the detail payload: only skip
    // the request when this id was already loaded from the detail endpoint.
    if (!force && _detailHydratedIds.contains(id.trim())) {
      return _byId[id.trim()];
    }

    final epoch = _accountEpoch;
    _setFlag(_Flag.detail, true);
    _error = null;
    try {
      final ex = await _api.getExhibition(id);
      // A detail fetched for an account that has since signed out is neither
      // cached nor handed back.
      if (epoch != _accountEpoch) return null;
      if (ex != null) {
        _upsert(ex, notify: false, detailHydrated: true);
        notifyListeners();
      }
      return ex;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.detail, false);
    }
  }

  Future<void> recordExhibitionView(String id, {String? source}) async {
    if (id.trim().isEmpty) return;
    try {
      await _api.recordExhibitionView(id, source: source);
    } catch (_) {}
  }

  void selectExhibition(String? exhibitionId) {
    if (exhibitionId == null) {
      _selected = null;
    } else {
      _selected = _byId[exhibitionId];
    }
    notifyListeners();
  }

  /// Creates an exhibition. Instrumented here, at the domain success boundary,
  /// so an institutional member's activation is measured once wherever the
  /// creation was triggered from.
  ///
  /// Cover upload, artwork/event/marker linking and POAP updates are separate
  /// operations that happen around this one; none of them creates an
  /// exhibition, so none of them emits a contribution.
  Future<Exhibition?> createExhibition(Map<String, dynamic> payload) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.mutating, true);
    _error = null;
    _noteContributionStarted();
    try {
      final created = await _api.createExhibition(payload);
      if (epoch != _accountEpoch) return null;
      if (created != null) {
        _upsert(created, notify: false, detailHydrated: true);
        _selected = created;
        _noteContributionPublished();
        notifyListeners();
      }
      return created;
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
  /// fail an exhibition the backend already created.
  void _noteContributionStarted() {
    unawaited(
      _telemetry
          .trackContributionStarted(type: ContributionType.exhibition)
          .catchError((_) {}),
    );
  }

  void _noteContributionPublished() {
    unawaited(
      _telemetry
          .trackSuccessfulContribution(ContributionType.exhibition)
          .catchError((_) {}),
    );
  }

  /// Editing an existing exhibition is not a new contribution, so it emits
  /// nothing.
  Future<Exhibition?> updateExhibition(
    String id,
    Map<String, dynamic> updates,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.mutating, true);
    _error = null;
    try {
      final updated = await _api.updateExhibition(id, updates);
      if (epoch != _accountEpoch) return null;
      if (updated != null) {
        _upsert(updated, notify: false, detailHydrated: true);
        if (_selected?.id == id) _selected = updated;
        notifyListeners();
      }
      return updated;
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

  Future<String?> uploadExhibitionCover({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.uploadingCover, true);
    _error = null;
    try {
      final result = await _api.uploadFile(
        fileBytes: bytes,
        fileName: fileName,
        fileType: 'exhibition_cover',
        metadata: const <String, String>{'folder': 'exhibitions/covers'},
      );
      if (epoch != _accountEpoch) return null;
      final url = result['uploadedUrl']?.toString();
      return (url != null && url.trim().isNotEmpty) ? url.trim() : null;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.uploadingCover, false);
    }
  }

  Future<void> deleteExhibition(String id) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.mutating, true);
    _error = null;
    try {
      await _api.deleteExhibition(id);
      if (epoch != _accountEpoch) return;
      _exhibitions.removeWhere((e) => e.id == id);
      _myExhibitions.removeWhere((e) => e.id == id);
      _myCurrent.removeWhere((e) => e.id == id);
      _byId.remove(id);
      _detailHydratedIds.remove(id.trim());
      _poapByExhibitionId.remove(id);
      _programEventsByExhibitionId.remove(id);
      if (_selected?.id == id) _selected = null;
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

  Future<void> linkExhibitionArtworks(
    String exhibitionId,
    List<String> artworkIds,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    _error = null;
    try {
      final result = await _api.linkExhibitionArtworks(
        exhibitionId,
        artworkIds,
      );
      if (epoch != _accountEpoch) return;

      // Update local exhibition immediately so the UI reflects linked artworks
      // even if the backend detail endpoint doesn't yet return artworkIds.
      final payload = (result['data'] is Map<String, dynamic>)
          ? (result['data'] as Map<String, dynamic>)
          : result;

      final addedRaw =
          payload['addedArtworkIds'] ?? payload['added_artwork_ids'];
      final requestedRaw = payload['requestedArtworkIds'] ??
          payload['requested_artwork_ids'] ??
          artworkIds;

      final added = <String>[];
      if (addedRaw is List) {
        for (final v in addedRaw) {
          final s = v?.toString().trim();
          if (s != null && s.isNotEmpty) added.add(s);
        }
      }

      final requested = <String>[];
      if (requestedRaw is List) {
        for (final v in requestedRaw) {
          final s = v?.toString().trim();
          if (s != null && s.isNotEmpty) requested.add(s);
        }
      } else if (requestedRaw is String) {
        final s = requestedRaw.trim();
        if (s.isNotEmpty) requested.add(s);
      }

      final current = _byId[exhibitionId];
      if (current != null) {
        final merged = <String>{
          ...current.artworkIds,
          ...requested,
          ...added,
        }.toList();
        final updated = current.copyWith(artworkIds: merged);
        _upsert(updated, notify: false);
        if (_selected?.id == exhibitionId) _selected = updated;
        notifyListeners();
      }
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<void> unlinkExhibitionArtwork(
    String exhibitionId,
    String artworkId,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    _error = null;
    try {
      await _api.unlinkExhibitionArtwork(exhibitionId, artworkId);
      if (epoch != _accountEpoch) return;

      // Keep UI responsive by updating local cache immediately.
      final current = _byId[exhibitionId];
      if (current != null) {
        final nextIds =
            current.artworkIds.where((id) => id != artworkId).toList();
        final updated = current.copyWith(artworkIds: nextIds);
        _upsert(updated, notify: false);
        if (_selected?.id == exhibitionId) _selected = updated;
        notifyListeners();
      }
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<void> linkExhibitionMarkers(
    String exhibitionId,
    List<String> markerIds,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    _error = null;
    try {
      await _api.linkExhibitionMarkers(exhibitionId, markerIds);
      if (epoch != _accountEpoch) return;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<void> unlinkExhibitionMarker(
    String exhibitionId,
    String markerId,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    _error = null;
    try {
      await _api.unlinkExhibitionMarker(exhibitionId, markerId);
      if (epoch != _accountEpoch) return;
    } catch (e) {
      if (epoch == _accountEpoch) {
        _error = e.toString();
        notifyListeners();
      }
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  /// Load the linked program events (exhibition_events + legacy eventId).
  Future<List<KubusEvent>> listExhibitionEvents(
    String exhibitionId, {
    bool refresh = true,
    int limit = 50,
    int offset = 0,
  }) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      final events = await _api.listExhibitionEvents(
        exhibitionId,
        limit: limit,
        offset: offset,
      );
      // Asked for an account that has since signed out: neither kept nor
      // handed back.
      if (epoch != _accountEpoch) return const <KubusEvent>[];
      if (refresh) {
        _programEventsByExhibitionId[exhibitionId] = events;
      } else {
        final existing =
            _programEventsByExhibitionId[exhibitionId] ?? <KubusEvent>[];
        _programEventsByExhibitionId[exhibitionId] = <KubusEvent>[
          ...existing,
          ...events,
        ];
      }
      notifyListeners();
      return events;
    } catch (e) {
      debugPrint('ExhibitionsProvider.listExhibitionEvents failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<void> linkExhibitionEvents(
    String exhibitionId,
    List<String> eventIds, {
    String? relationType,
    int? sortOrder,
  }) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      await _api.linkExhibitionEvents(
        exhibitionId,
        eventIds,
        relationType: relationType,
        sortOrder: sortOrder,
      );
      if (epoch != _accountEpoch) return;
      await listExhibitionEvents(exhibitionId, refresh: true);
    } catch (e) {
      debugPrint('ExhibitionsProvider.linkExhibitionEvents failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<void> unlinkExhibitionEvent(
    String exhibitionId,
    String eventId,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      await _api.unlinkExhibitionEvent(exhibitionId, eventId);
      if (epoch != _accountEpoch) return;
      final existing = _programEventsByExhibitionId[exhibitionId];
      if (existing != null) {
        _programEventsByExhibitionId[exhibitionId] =
            existing.where((e) => e.id != eventId).toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('ExhibitionsProvider.unlinkExhibitionEvent failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<ExhibitionPoapStatus?> fetchExhibitionPoap(
    String exhibitionId, {
    bool force = false,
  }) async {
    if (!force && _poapByExhibitionId.containsKey(exhibitionId)) {
      return _poapByExhibitionId[exhibitionId];
    }

    final epoch = _accountEpoch;
    _setFlag(_Flag.poapLoading, true);
    try {
      final status = await _api.getExhibitionPoap(exhibitionId);
      if (epoch != _accountEpoch) return null;
      if (status != null) {
        _poapByExhibitionId[exhibitionId] = status;
        notifyListeners();
      }
      return status;
    } catch (e) {
      debugPrint('ExhibitionsProvider.fetchExhibitionPoap failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.poapLoading, false);
    }
  }

  /// Creator-side POAP badge configuration (enable/update/disable).
  Future<void> upsertExhibitionPoap(
    String exhibitionId,
    Map<String, dynamic> payload,
  ) async {
    final epoch = _accountEpoch;
    _setFlag(_Flag.relation, true);
    try {
      await _api.upsertExhibitionPoap(exhibitionId, payload);
      if (epoch != _accountEpoch) return;
      // Refresh cached status so detail pages show the new config.
      try {
        await fetchExhibitionPoap(exhibitionId, force: true);
      } catch (_) {
        _poapByExhibitionId.remove(exhibitionId);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('ExhibitionsProvider.upsertExhibitionPoap failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.relation, false);
    }
  }

  Future<Map<String, dynamic>?> createScanClaimProof({
    required String exhibitionId,
    required String markerId,
    required String proofSource,
    required String handoffToken,
  }) async {
    try {
      final response = await _api.createScanClaimProof(
        markerId: markerId,
        subjectType: 'exhibition',
        subjectId: exhibitionId,
        proofSource: proofSource,
        handoffToken: handoffToken,
      );
      final payload = response['data'];
      if (payload is Map<String, dynamic>) return payload;
      if (payload is Map) return Map<String, dynamic>.from(payload);
      return null;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> createScanHandoffToken({
    required String exhibitionId,
    required String markerId,
    required String proofSource,
  }) async {
    try {
      final response = await _api.createScanHandoffToken(
        markerId: markerId,
        subjectType: 'exhibition',
        subjectId: exhibitionId,
        proofSource: proofSource,
      );
      final payload = response['data'];
      if (payload is Map<String, dynamic>) return payload;
      if (payload is Map) return Map<String, dynamic>.from(payload);
      return null;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<ExhibitionPoapStatus?> claimExhibitionPoap(
    String exhibitionId, {
    String? attendanceMarkerId,
    String? claimProofToken,
    String? proofSource,
  }) async {
    if (!AppConfig.web3Enabled) return null;
    final epoch = _accountEpoch;
    _setFlag(_Flag.poapClaiming, true);
    try {
      final status = await _api.claimExhibitionPoap(
        exhibitionId,
        attendanceMarkerId: attendanceMarkerId,
        claimProofToken: claimProofToken,
        proofSource: proofSource,
      );
      if (epoch != _accountEpoch) return null;
      if (status != null) {
        _poapByExhibitionId[exhibitionId] = status;
        notifyListeners();
      }
      return status;
    } catch (e) {
      debugPrint('ExhibitionsProvider.claimExhibitionPoap failed: $e');
      rethrow;
    } finally {
      if (epoch == _accountEpoch) _setFlag(_Flag.poapClaiming, false);
    }
  }

  /// [detailHydrated] records whether [exhibition] carries the detail payload.
  /// `null` keeps whatever the cached entry was already marked as, for callers
  /// that patch an existing record in place.
  void _upsert(
    Exhibition exhibition, {
    bool notify = true,
    bool? detailHydrated,
  }) {
    _byId[exhibition.id] = exhibition;
    if (detailHydrated == true) {
      _detailHydratedIds.add(exhibition.id.trim());
    } else if (detailHydrated == false) {
      _detailHydratedIds.remove(exhibition.id.trim());
    }
    final idx = _exhibitions.indexWhere((e) => e.id == exhibition.id);
    if (idx >= 0) {
      _exhibitions[idx] = exhibition;
    } else {
      _exhibitions.add(exhibition);
    }
    // Keep the "mine" list in sync when one of its entries changes, so list
    // screens reflect edits without a full reload. New entries are added via
    // an explicit mine refresh, which also resolves the caller's role.
    final myIdx = _myExhibitions.indexWhere((e) => e.id == exhibition.id);
    if (myIdx >= 0) {
      _myExhibitions[myIdx] = exhibition;
    }
    final currentIdx = _myCurrent.indexWhere((e) => e.id == exhibition.id);
    if (currentIdx >= 0) {
      _myCurrent[currentIdx] = exhibition;
    }
    if (notify) notifyListeners();
  }

  void _setFlag(_Flag flag, bool next) {
    bool changed = false;
    switch (flag) {
      case _Flag.list:
        changed = _isListLoading != next;
        _isListLoading = next;
        break;
      case _Flag.myList:
        changed = _isMyExhibitionsLoading != next;
        _isMyExhibitionsLoading = next;
        break;
      case _Flag.detail:
        changed = _isDetailLoading != next;
        _isDetailLoading = next;
        break;
      case _Flag.mutating:
        changed = _isMutating != next;
        _isMutating = next;
        break;
      case _Flag.uploadingCover:
        changed = _isUploadingCover != next;
        _isUploadingCover = next;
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

enum _Flag {
  list,
  myList,
  detail,
  mutating,
  uploadingCover,
  relation,
  poapLoading,
  poapClaiming,
}
