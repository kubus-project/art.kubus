import 'dart:async';

import 'package:flutter/foundation.dart';
import '../models/institution.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/institution_storage.dart';
import '../services/profile_package_mutation_tracker.dart';

enum VenueFollowState { loading, followed, notFollowed, failed }

class InstitutionProvider extends ChangeNotifier {
  final InstitutionStorage _storage = InstitutionStorage();

  List<Institution> _institutions = [];
  final Map<String, Future<Institution?>> _institutionLoads =
      <String, Future<Institution?>>{};
  bool _isLoading = false;
  bool _initialized = false;
  Future<void>? _firstLoad;

  // Private to the live account. Never persist venue subscriptions with
  // public institution records, nor apply them to linked profile counts.
  final _subscriptions = <(String, String), VenueFollowState>{};

  VenueFollowState? venueFollowState(String account, String venue) =>
      _subscriptions[(account, venue)];

  /// Reads whether [account] follows [venue], or with [following] changes it.
  /// False when a change did not arrive: what was known before still holds.
  Future<bool> refreshVenueFollow(String account, String venue,
      {bool? following}) async {
    final key = (account, venue);
    final api = BackendApiService();
    final epoch = _accountEpoch;
    if (_subscriptions[key] == VenueFollowState.loading ||
        !api.isSessionOfAccount(account) ||
        api.hasPendingAccountSwitch) {
      return true;
    }
    final before = _subscriptions[key];
    _subscriptions[key] = VenueFollowState.loading;
    notifyListeners();
    try {
      final status = await api.institutionFollowStatus(account, venue,
          setFollowing: following);
      if (epoch != _accountEpoch || !api.isSessionOfAccount(account)) {
        return true;
      }
      _subscriptions[key] =
          status ? VenueFollowState.followed : VenueFollowState.notFollowed;
      if (following != null) ProfilePackageMutationTracker.venueFollowChanged();
    } catch (_) {
      if (epoch != _accountEpoch) return true;
      final known = following != null &&
          (before == VenueFollowState.followed ||
              before == VenueFollowState.notFollowed);
      _subscriptions[key] = known ? before! : VenueFollowState.failed;
      notifyListeners();
      return !known;
    }
    notifyListeners();
    return true;
  }

  InstitutionProvider() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  // Bumped on every identity change, so a load that started under an earlier
  // account is discarded when it lands.
  int _accountEpoch = 0;

  void _handleAccountIdentityChanged() => clearAccountScopedState();

  /// Drops the institutions held in memory for the account that just signed
  /// out. The device storage they came from is purged on the same change, and
  /// the next [initialize] rebuilds the list from the public read.
  void clearAccountScopedState() {
    final wasInitialized = _initialized;
    _institutionsReadFailed = false;
    _accountEpoch += 1;
    _subscriptions.clear();
    final epoch = _accountEpoch;
    _institutions = [];
    _askedFor.clear();
    _isLoading = false;
    notifyListeners();
    if (wasInitialized) {
      // Screens read this list without loading it, so the public list is
      // requested again for the account now in use.
      unawaited(_reloadPublicList(epoch));
    }
  }

  /// Institutions a page asked for by id. The general list holds only its
  /// first hundred and must not drop them.
  final _askedFor = <String>{};

  /// [list] plus every record a page asked for that is not in it.
  List<Institution> _withAskedFor(List<Institution> list) {
    final held = {for (final institution in list) institution.id};
    return [
      ...list,
      ..._institutions
          .where((i) => _askedFor.contains(i.id) && !held.contains(i.id)),
    ];
  }

  /// Requests the public institution list again. The device storage is not
  /// read here: it is purged on the same identity change and may still hold
  /// the previous account's records when this runs.
  Future<void> _reloadPublicList(int epoch) async {
    await _tryLoadFromBackendAndPersist(epoch);
    if (epoch == _accountEpoch) notifyListeners();
  }

  // Getters
  List<Institution> get institutions =>
      List.unmodifiable(_mergedInstitutions());

  bool get isLoading => _isLoading;
  bool get initialized => _initialized;

  Institution? getInstitutionById(String id) {
    final target = id.trim();
    if (target.isEmpty) return null;
    try {
      return institutions.firstWhere((i) => i.id == target);
    } catch (_) {
      return null;
    }
  }

  Future<Institution?> fetchInstitution(String id) {
    final normalizedId = id.trim();
    if (normalizedId.isEmpty) return Future<Institution?>.value();
    final existing = getInstitutionById(normalizedId);
    if (existing != null) return Future<Institution?>.value(existing);

    final pending = _institutionLoads[normalizedId];
    if (pending != null) return pending;

    late final Future<Institution?> request;
    request = _fetchInstitution(normalizedId).whenComplete(() {
      if (identical(_institutionLoads[normalizedId], request)) {
        _institutionLoads.remove(normalizedId);
      }
    });
    _institutionLoads[normalizedId] = request;
    return request;
  }

  Future<Institution?> _fetchInstitution(String id) async {
    final epoch = _accountEpoch;
    final data = await BackendApiService().getInstitution(id);
    if (data == null || epoch != _accountEpoch) return null;

    final institution = Institution.fromJson(data);
    if (institution.id.trim().isEmpty || epoch != _accountEpoch) return null;

    _askedFor.add(institution.id);
    final existingIndex = _institutions.indexWhere(
      (existing) => existing.id == institution.id,
    );
    if (existingIndex < 0) {
      _institutions.add(institution);
    } else {
      _institutions[existingIndex] = institution;
    }
    await _persist();
    if (epoch != _accountEpoch) return null;
    notifyListeners();
    return institution;
  }

  /// The first load, started now when nothing has started it yet.
  Future<void> ensureLoaded() => _firstLoad ?? initialize();

  // Institution methods
  Future<void> initialize({bool seedMockIfEmpty = false}) async {
    if (_initialized) return;
    _initialized = true;
    await (_firstLoad =
        _loadData(seedMockIfEmpty: seedMockIfEmpty, tryBackend: true));
  }

  Future<void> _loadData(
      {required bool seedMockIfEmpty, required bool tryBackend}) async {
    final epoch = _accountEpoch;
    _isLoading = true;
    notifyListeners();

    try {
      // Load local cache first for instant UI and offline mode.
      final localInstitutions = await _storage.loadInstitutions();
      // Read for an account that has since signed out: nothing is kept.
      if (epoch != _accountEpoch) return;
      _institutions = _withAskedFor(localInstitutions);

      if (_institutions.isEmpty && seedMockIfEmpty) {
        _seedMockData();
        await _persist();
      }

      if (tryBackend) {
        await _tryLoadFromBackendAndPersist(epoch);
      }
      if (epoch != _accountEpoch) return;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('InstitutionProvider: Error loading institution data: $e');
      }
    } finally {
      // A stale load must not clear the loading flag of a newer one.
      if (epoch == _accountEpoch) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// The last read from the server failed: an empty list then says nothing
  /// about whether there are institutions.
  bool get institutionsReadFailed => _institutionsReadFailed;
  bool _institutionsReadFailed = false;

  Future<void> _tryLoadFromBackendAndPersist(int epoch) async {
    _institutionsReadFailed = false;
    try {
      final api = BackendApiService();

      final institutionsJson =
          await api.listInstitutions(limit: 100, offset: 0);
      final nextInstitutions =
          institutionsJson.map((e) => Institution.fromJson(e)).toList();

      // A response for an account that has since signed out is not kept.
      if (epoch != _accountEpoch) return;

      // An unanswered read leaves an empty list here.
      // Only overwrite local state when the backend returns real data.
      if (nextInstitutions.isNotEmpty) {
        _institutions = _withAskedFor(nextInstitutions);
        await _persist();
      }
    } catch (e) {
      if (epoch == _accountEpoch) _institutionsReadFailed = true;
      if (kDebugMode) {
        debugPrint('InstitutionProvider: backend load failed (ignored): $e');
      }
    }
  }

  void _seedMockData() {
    final now = DateTime.now();

    _institutions = [
      Institution(
        id: 'inst_demo_1',
        name: 'kubus Contemporary',
        description:
            'A digital-first gallery exploring AR-native installations and generative work.',
        type: 'gallery',
        address: 'Central District',
        latitude: 52.2297,
        longitude: 21.0122,
        contactEmail: 'hello@kubus.site',
        website: 'https://art.kubus.site',
        stats: InstitutionStats(
          totalVisitors: 1200,
          activeEvents: 1,
          artworkViews: 8450,
          revenue: 12500,
          visitorGrowth: 0.12,
          revenueGrowth: 0.08,
        ),
        isVerified: true,
        createdAt: now.subtract(const Duration(days: 180)),
      ),
    ];
  }

  Future<void> _persist() => _storage.saveInstitutions(_institutions);

  // Institutions come only from the backend (and its device cache). A listing is
  // never fabricated from a wallet or a profile flag: authority over a listing is
  // an institution membership, read from AccountVerificationProvider.
  List<Institution> _mergedInstitutions() =>
      List<Institution>.from(_institutions);

  // Institution management

  Future<void> refreshData() async {
    await _loadData(seedMockIfEmpty: false, tryBackend: true);
  }

  @override
  void dispose() {
    _accountEpoch++;
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }
}
