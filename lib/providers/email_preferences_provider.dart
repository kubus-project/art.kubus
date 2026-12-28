import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../models/email_preferences.dart';
import '../services/backend_api_service.dart';

class EmailPreferencesProvider extends ChangeNotifier {
  EmailPreferencesProvider({BackendApiService? backendApi})
      : _backendApi = backendApi ?? BackendApiService();

  final BackendApiService _backendApi;

  EmailPreferences _preferences = EmailPreferences.defaults();
  bool _initialized = false;
  bool _isLoading = false;
  bool _isUpdating = false;
  Object? _lastError;

  Completer<void>? _initializeCompleter;
  bool _sessionActive = false;
  String _sessionAccountKey = '';
  int _bindingGeneration = 0;

  EmailPreferences get preferences => _preferences;
  bool get initialized => _initialized;
  bool get isLoading => _isLoading;
  bool get isUpdating => _isUpdating;
  String? get lastErrorMessage => _lastError?.toString();

  bool get featureEnabled => AppConfig.isFeatureEnabled('emailAuth');

  bool get canManage => featureEnabled && _isBoundSessionCurrent();

  /// Not while another account's sign-in is being stored: what is shown still
  /// belongs to the account that is leaving.
  bool get canEdit =>
      canManage &&
      _initialized &&
      !_isLoading &&
      !_isUpdating &&
      !_backendApi.hasPendingAccountSwitch;

  void bindSession({
    required bool hasSession,
    required String accountKey,
  }) {
    final nextAccountKey = hasSession ? accountKey : '';
    if (_sessionActive == hasSession && _sessionAccountKey == nextAccountKey) {
      return;
    }

    _sessionActive = hasSession;
    _sessionAccountKey = nextAccountKey;
    _bindingGeneration += 1;
    _preferences = EmailPreferences.defaults();
    _initialized = false;
    _isLoading = false;
    _isUpdating = false;
    _lastError = null;
    _initializeCompleter = null;
    // Schedule notifyListeners in microtask to avoid synchronous notification
    // during ProxyProvider update callback, which would cause infinite recursion.
    Future.microtask(notifyListeners);

    // When a session becomes active, initialize lazily outside the ProxyProvider
    // update/build phase. This avoids triggering notifyListeners while widgets
    // are building (and keeps init in provider-land, not screen-land).
    if (hasSession &&
        canManage &&
        !_initialized &&
        !_isLoading &&
        _initializeCompleter == null) {
      Future.microtask(() {
        if (!canManage ||
            _initialized ||
            _isLoading ||
            _initializeCompleter != null) {
          return;
        }
        initialize();
      });
    }
  }

  bool _isBoundSessionCurrent([int? generation]) =>
      _sessionActive &&
      (generation == null || generation == _bindingGeneration) &&
      _backendApi.hasAuthSession &&
      _backendApi.authAccountKey == _sessionAccountKey;

  Future<void> initialize({bool forceRefresh = false}) {
    if (!featureEnabled) {
      _initialized = true;
      return Future.value();
    }
    if (!_isBoundSessionCurrent()) {
      _initialized = false;
      return Future.value();
    }

    if (_isUpdating) return Future.value();

    if (_initialized && !forceRefresh) return Future.value();

    final existing = _initializeCompleter;
    if (existing != null) return existing.future;

    final completer = Completer<void>();
    _initializeCompleter = completer;
    _isLoading = true;
    _lastError = null;
    final generation = _bindingGeneration;
    notifyListeners();

    () async {
      try {
        final payload = await _backendApi.getMyEmailPreferences();
        if (!_isBoundSessionCurrent(generation)) return;
        final preferences = _parsePreferences(payload);
        if (preferences == null) {
          throw const FormatException(
              'The answer carries no email preferences');
        }
        _preferences = preferences;
        _initialized = true;
      } catch (e) {
        if (_isBoundSessionCurrent(generation)) _lastError = e;
      } finally {
        if (_isBoundSessionCurrent(generation)) {
          _isLoading = false;
          _initializeCompleter = null;
          notifyListeners();
        }
        if (!completer.isCompleted) completer.complete();
      }
    }();

    return completer.future;
  }

  Future<bool> updatePreferences(EmailPreferences next) async {
    if (!canEdit) return false;

    final generation = _bindingGeneration;
    final previous = _preferences;
    _preferences = next.copyWith(
      criticalAccountSecurity: true,
      criticalWalletSecurity: true,
      criticalTransactional: true,
    );
    _isUpdating = true;
    _lastError = null;
    notifyListeners();

    try {
      final payload = await _backendApi.updateMyEmailPreferences(next.toJson());
      if (!_isBoundSessionCurrent(generation)) return false;
      // Accepted without an echo: what was sent is what holds.
      _preferences = _parsePreferences(payload) ?? _preferences;
      _initialized = true;
      return true;
    } catch (e) {
      if (!_isBoundSessionCurrent(generation)) return false;
      _lastError = e;
      _preferences = previous;
      return false;
    } finally {
      if (_isBoundSessionCurrent(generation)) {
        _isUpdating = false;
        notifyListeners();
      }
    }
  }

  /// The preferences the server named, or null when the answer carries none.
  /// Never the defaults: a write sends the whole set, so assumed values would
  /// replace what the person had chosen.
  EmailPreferences? _parsePreferences(Map<String, dynamic> payload) {
    final data = payload['data'];
    if (data is Map<String, dynamic>) {
      final raw = data['emailPreferences'];
      if (raw is Map<String, dynamic>) return EmailPreferences.fromJson(raw);
      if (raw is Map) {
        return EmailPreferences.fromJson(raw.cast<String, dynamic>());
      }
    }

    final raw = payload['emailPreferences'];
    if (raw is Map<String, dynamic>) return EmailPreferences.fromJson(raw);
    if (raw is Map) {
      return EmailPreferences.fromJson(raw.cast<String, dynamic>());
    }
    return null;
  }
}
