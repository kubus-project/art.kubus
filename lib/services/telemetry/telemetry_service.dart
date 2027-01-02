import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/config.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../guest_session_service.dart';
import '../backend_api_service.dart';
import '../account_identity.dart';
import 'contribution_type.dart';
import 'kubus_client_context.dart';
import 'telemetry_config.dart';
import 'browser_privacy_signal.dart';
import 'optional_analytics_consent.dart';
import 'telemetry_event.dart';
import 'telemetry_event_queue.dart';
import 'telemetry_sender.dart';
import 'telemetry_uuid.dart';

/// A grant and what was true at the moment it was given.
typedef _ObservedGrant = ({Uri? url, String? revision, String accountKey});

class TelemetryService {
  static TelemetryService? _instance;
  factory TelemetryService() => _instance ??= TelemetryService._internal();

  /// A test runs in its own zone; work queued by the test before it would
  /// never finish there.
  @visibleForTesting
  static void resetForTesting() {
    _instance?.dispose();
    _instance = null;
  }

  TelemetryService._internal()
      : _queue = SharedPreferencesTelemetryEventQueue(),
        _sender = BackendTelemetrySender();

  final TelemetryEventQueue _queue;
  final TelemetrySender _sender;

  bool _initialized = false;
  Future<void>? _initializationFuture;
  int _privacyEpoch = 0;
  Future<void>? _privacyCleanup;
  Future<void>? _measurementWrites;
  static const sessionRecordPrefsKey = 'app_telemetry_session_record_v3';
  bool _consentListenerAttached = false;
  bool _privacyBlocked = false;
  bool _enabled = false;
  bool? _enabledByBuildFlagOverride;
  bool _observedConsentGranted = false;
  String? _observedConsentRevision;
  _ObservedGrant? _grantToStart;
  Future<void>? _consentedStart;

  String? _actorUserId;
  late String _sessionId;
  DateTime _sessionStartUtc = DateTime.now().toUtc();
  String? _locale;

  String _flowStage = 'main';

  String _screenName = 'unknown';
  String? _screenRoute;

  // The screen on display, kept in memory only and never stored or sent while
  // optional analytics is off. It lets a grant made on this screen start the
  // consented session from the current state (see
  // [_startConsentedSessionFromCurrentState]) instead of waiting for the next
  // navigation; nothing observed before the grant is replayed.
  String? _displayedScreenName;
  String? _displayedScreenRoute;
  DateTime? _screenEnteredAtUtc;

  Timer? _flushTimer;
  DateTime? _flushScheduledForUtc;
  bool _flushing = false;
  int _consecutiveFailures = 0;
  Timer? _backoffTimer;
  final Random _rand = Random.secure();

  final Set<String> _onceKeys = <String>{};

  // First-touch campaign attribution is independent of guest mode and is
  // attached to every event so both direct registration and map discovery can
  // be tied to later account and contribution milestones.
  Map<String, Object?> _entryAttribution = const <String, Object?>{};

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  String? get currentSessionId {
    if (!_initialized || !_enabled) return null;
    final value = _sessionId.trim();
    if (!_uuidRegex.hasMatch(value)) return null;
    return value;
  }

  @visibleForTesting
  static TelemetryService createForTest({
    required TelemetryEventQueue queue,
    required TelemetrySender sender,
    bool analyticsEnabledByBuildFlag = true,
    bool analyticsPreferenceEnabled = true,
  }) {
    final svc = TelemetryService._test(queue: queue, sender: sender);
    svc._enabledByBuildFlagOverride = analyticsEnabledByBuildFlag;
    svc._enabled = analyticsEnabledByBuildFlag && analyticsPreferenceEnabled;
    KubusClientContext.instance.setEnabled(svc._enabled);
    return svc;
  }

  TelemetryService._test({
    required TelemetryEventQueue queue,
    required TelemetrySender sender,
  })  : _queue = queue,
        _sender = sender;

  Future<void> ensureInitialized() async {
    if (_initialized) return;

    final inFlight = _initializationFuture;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final initialization = _initialize();
    _initializationFuture = initialization;
    try {
      await initialization;
    } finally {
      if (!_initialized) _initializationFuture = null;
    }
  }

  Future<void> _initialize() async {
    KubusClientContext.instance.setEnabled(false);
    _sessionId = '';
    _sessionStartUtc = DateTime.now().toUtc();
    final consent = OptionalAnalyticsConsent.instance;
    await GuestSessionService.waitForLaunchAttributionCapture();
    await consent.refresh();
    if (!_consentListenerAttached) {
      consent.addListener(_consentChanged);
      _consentListenerAttached = true;
      if (_sender is BackendTelemetrySender) {
        AccountIdentity.addListener(_accountChanged);
      }
    }
    await _queue.init();
    await consent.refresh();
    if (!consent.granted || isPrivacySignalActive()) {
      await _clearOptionalData();
    }
    await _privacyCleanup;
    final prefs = await SharedPreferences.getInstance();
    await consent.refresh();
    await _privacyCleanup;
    // From this permission snapshot through context activation there is no await.
    _enabled = !_privacyBlocked &&
        !isPrivacySignalActive() &&
        (_enabledByBuildFlagOverride ??
            AppTelemetryConfig.enabledByBuildFlag) &&
        consent.granted;
    _observedConsentGeneration = consent.generation;
    _observedConsentGranted = consent.granted;
    _observedConsentRevision = consent.revision;
    _initialized = true;
    if (!_enabled) return;
    _sessionId = TelemetryUuid.v4();
    _actorUserId = _actorFromSource(prefs);
    _entryAttribution = _loadEntryAttribution(prefs);
    _restoreSession(prefs);
    _syncClientContext();
    _scheduleFlush(AppTelemetryConfig.flushOnEnqueueDelay);
    final grant = _grantToStart;
    _grantToStart = null;
    if (grant != null && grant.revision == consent.revision) {
      _startConsentedSession(grant);
    }
  }

  /// The signed-in actor as the active sender defines it: the authenticated
  /// token claims for the backend transport, the stored user id otherwise.
  String? _actorFromSource(SharedPreferences? prefs) {
    if (_sender is BackendTelemetrySender) {
      final claims = BackendApiService().getCurrentAuthTokenClaims();
      return _normalizeUuid((claims?['id'] ?? claims?['sub'])?.toString());
    }
    // Actor tag for the non-backend sender only; not an identity source.
    return _normalizeUuid(prefs?.getString('user_id'));
  }

  /// Analytics can be enabled after startup (consent granted later). Startup
  /// only reads the actor while enabled, and a restored credential does not
  /// notify [AccountIdentity], so without this every later event would carry a
  /// null actor and be rejected against the authenticated claims.
  void _refreshActorOnEnable() {
    if (_sender is BackendTelemetrySender) {
      _actorUserId = _actorFromSource(null);
      return;
    }
    final epoch = _privacyEpoch;
    unawaited(SharedPreferences.getInstance().then((prefs) {
      if (epoch != _privacyEpoch || !_enabled) return;
      _actorUserId = _actorFromSource(prefs);
    }).catchError((Object _) {}));
  }

  void _accountChanged() {
    final claims = BackendApiService().getCurrentAuthTokenClaims();
    setActorUserId((claims?['id'] ?? claims?['sub'])?.toString());
  }

  String _measurementScope(SharedPreferences prefs) =>
      '${_actorUserId ?? 'guest'}:${OptionalAnalyticsConsent.storedRevision(prefs)}';

  int? _observedConsentGeneration;
  @visibleForTesting
  void dispose() {
    _enabled = false;
    _cancelBackoffTimer();
    _cancelFlushTimer();
    if (_consentListenerAttached) {
      OptionalAnalyticsConsent.instance.removeListener(_consentChanged);
    }
    if (_sender is BackendTelemetrySender) {
      AccountIdentity.removeListener(_accountChanged);
    }
    _consentListenerAttached = false;
  }

  void _consentChanged() {
    final consent = OptionalAnalyticsConsent.instance;
    final generation = consent.generation;
    final freshGrant = consent.granted &&
        !_observedConsentGranted &&
        consent.revision != _observedConsentRevision;
    _observedConsentGranted = consent.granted;
    _observedConsentRevision = consent.revision;
    if (generation != _observedConsentGeneration && _enabled) {
      setAnalyticsPreferenceEnabled(false);
    }
    _observedConsentGeneration = generation;
    // Read now: a grant made while the service is still starting is acted on
    // when it has started, and the address may have changed by then.
    if (freshGrant) {
      _grantToStart = (
        url: GuestSessionService.currentEntryUrl,
        revision: consent.revision,
        accountKey: AccountIdentity.accountKey,
      );
    } else if (_grantToStart?.revision != consent.revision ||
        !consent.granted) {
      _grantToStart = null;
    }
    setAnalyticsPreferenceEnabled(consent.granted);
    if (_initialized) _grantToStart = null;
  }

  /// Whether optional analytics could be collected at all on this device: the
  /// build enables it and no browser privacy signal (DNT/GPC) or failed privacy
  /// cleanup blocks it. The consent prompt is shown only when this is true, so
  /// a visitor is never asked a question whose answer cannot take effect.
  bool get optionalCollectionPossible =>
      !_privacyBlocked &&
      !isPrivacySignalActive() &&
      (_enabledByBuildFlagOverride ?? AppTelemetryConfig.enabledByBuildFlag);

  void setAnalyticsPreferenceEnabled(bool enabled) {
    final next = enabled &&
        OptionalAnalyticsConsent.instance.granted &&
        !_privacyBlocked &&
        !isPrivacySignalActive();
    final previous = _enabled;
    _enabled = _initialized &&
        (_enabledByBuildFlagOverride ??
            AppTelemetryConfig.enabledByBuildFlag) &&
        next;
    KubusClientContext.instance.setEnabled(_enabled);
    if (!next || previous != _enabled) {
      _privacyEpoch += 1;
      _cancelBackoffTimer();
      _cancelFlushTimer();
      _privacyCleanup = (_privacyCleanup ?? Future<void>.value())
          .then((_) => _clearOptionalData())
          .catchError((Object _) {
        _privacyBlocked = true;
        _enabled = false;
        KubusClientContext.instance.setEnabled(false);
      });
    }
    if (_initialized && _enabled) {
      // Only a disabled -> enabled transition starts a session. The config
      // provider re-asserts the preference on unrelated notifications (crash
      // reporting, server version); rotating then would split an active
      // session and let once-per-session events fire again.
      if (!previous) {
        _sessionId = TelemetryUuid.v4();
        _sessionStartUtc = DateTime.now().toUtc();
        _refreshActorOnEnable();
        _startConsentedSession(_grantToStart);
      }
      _syncClientContext();
    }
  }

  void _startConsentedSession(_ObservedGrant? grant) {
    late final Future<void> start;
    start = _startConsentedSessionFromCurrentState(grant)
        .catchError((Object _) {})
        .whenComplete(() {
      if (identical(_consentedStart, start)) _consentedStart = null;
    });
    _consentedStart = start;
    unawaited(start);
  }

  /// A grant made after launch (the consent prompt or Settings) starts a new
  /// consented session from the current app entry and screen on display.
  ///
  /// Before 2026-11-05 analytics was on by default, so every launch sent its
  /// entry and screens. With explicit choice, a grant starts measurement from
  /// the current app state, while anything observed before the grant stays
  /// discarded. A withdrawal or account change (new privacy epoch) stops this
  /// midway.
  Future<void> _startConsentedSessionFromCurrentState(
    _ObservedGrant? grant,
  ) async {
    final epoch = _privacyEpoch;
    final accountKey = grant?.accountKey ?? AccountIdentity.accountKey;
    bool stillCurrent() => epoch == _privacyEpoch && _enabled;
    try {
      await _privacyCleanup;
    } catch (_) {}
    if (!stillCurrent()) return;
    Map<String, Object?>? appEntryAttribution;
    if (grant != null) {
      try {
        appEntryAttribution =
            await GuestSessionService.captureAttributionAtConsent(
          currentUrl: grant.url,
          expectedAccountKey: accountKey,
          expectedRevision: grant.revision,
        );
      } catch (_) {
        // A current-address read or storage failure must not block telemetry.
        appEntryAttribution = const <String, Object?>{};
      }
      if (!stillCurrent() || AccountIdentity.accountKey != accountKey) return;
    }
    await refreshEntryAttribution();
    if (!stillCurrent()) return;
    await _emitAppEntry(appEntryAttribution);
    final displayedName = _displayedScreenName;
    if (!stillCurrent() || displayedName == null) return;
    // A navigation during this sequence has already emitted the screen on
    // display (as ordinary consented measurement): do not emit it twice.
    if (_screenEnteredAtUtc != null &&
        _screenName == displayedName &&
        (_screenRoute ?? '') == (_displayedScreenRoute ?? '')) {
      return;
    }
    _screenName = 'unknown';
    _screenRoute = null;
    _screenEnteredAtUtc = null;
    await _setActiveScreenAsync(
        screenName: displayedName, screenRoute: _displayedScreenRoute);
  }

  Future<void> _clearOptionalData() async {
    Object? failure;
    try {
      await _queue.clear();
    } catch (error) {
      failure = error;
    }
    await _measurementWrites;
    _entryAttribution = const {};
    _onceKeys.clear();
    _screenEnteredAtUtc = null;
    final prefs = await SharedPreferences.getInstance();
    for (final key in [
      AppTelemetryConfig.sessionIdPrefsKey,
      AppTelemetryConfig.sessionStartPrefsKey,
      AppTelemetryConfig.onceKeysPrefsKey,
      'app_telemetry_session_scope_v2',
      sessionRecordPrefsKey
    ]) {
      try {
        if (!await prefs.remove(key)) {
          failure ??= StateError('Optional storage removal failed');
        }
      } catch (error) {
        failure ??= error;
      }
    }
    for (final key in prefs
        .getKeys()
        .where((key) => key.startsWith('app_telemetry_first_'))
        .toList()) {
      try {
        if (!await prefs.remove(key)) {
          failure ??= StateError('Optional storage removal failed');
        }
      } catch (error) {
        failure ??= error;
      }
    }
    try {
      await GuestSessionService.clearAcquisitionAttribution(
        prefs: prefs,
      );
    } catch (error) {
      failure ??= error;
    }
    if (failure != null) throw failure;
  }

  void setActorUserId(String? userId) {
    final next = _normalizeUuid(userId);
    if (next == _actorUserId) return;
    _privacyEpoch += 1;
    _actorUserId = next;
    _cancelBackoffTimer();
    _cancelFlushTimer();
    _privacyCleanup = (_privacyCleanup ?? Future<void>.value())
        .then((_) => _clearOptionalData())
        .catchError((Object _) {
      _privacyBlocked = true;
      _enabled = false;
      KubusClientContext.instance.setEnabled(false);
    });
    if (_initialized) {
      _sessionId = TelemetryUuid.v4();
      _sessionStartUtc = DateTime.now().toUtc();
      if (_enabled) _syncClientContext();
    }
  }

  Future<bool> _permissionStillCurrent(int epoch) async {
    if (isPrivacySignalActive()) {
      _blockForPrivacySignal();
      await _privacyCleanup;
      return false;
    }
    if (!_enabled || epoch != _privacyEpoch) return false;
    await _privacyCleanup;
    if (isPrivacySignalActive()) {
      _blockForPrivacySignal();
      await _privacyCleanup;
      return false;
    }
    final allowed = await OptionalAnalyticsConsent.instance.refresh();
    if (isPrivacySignalActive()) {
      _blockForPrivacySignal();
      await _privacyCleanup;
      return false;
    }
    return allowed && _enabled && epoch == _privacyEpoch;
  }

  void _blockForPrivacySignal() {
    if (_enabled) setAnalyticsPreferenceEnabled(false);
  }

  /// Records the active UI locale so funnel reporting can compare the English
  /// and Slovenian experiences. Language tag only — never a region-precise or
  /// user-identifying value.
  void setLocale(String? languageTag) {
    _locale = _clampText(languageTag, 16);
  }

  void notifyRoute(PageRoute<dynamic> route) {
    unawaited(_handleRoute(route));
  }

  Future<void> _handleRoute(PageRoute<dynamic> route) async {
    await ensureInitialized();
    // No early return while optional analytics is off: setActiveScreen sends
    // nothing then, it only remembers the screen on display (in memory) so a
    // grant made on it starts from it. Returning here lost exactly the landing
    // that matters most: a campaign visitor who accepts on /register never
    // produced signup_view (found by the 2026-11-09 app E2E, scenario C).

    final rawRouteName = (route.settings.name ?? '').trim();

    // Match on the PATH, not the raw route name.
    //
    // A campaign landing arrives as `/register?utm_source=meta&...`, and the
    // raw name is what `onGenerateInitialRoutes` passes through verbatim. Exact
    // comparisons like `name == '/register'` therefore failed for precisely the
    // entries we most need to measure, so `signup_view` never fired for a
    // direct ad landing. Stripping the query also keeps `screen_name` /
    // `screen_route` low-cardinality — otherwise every distinct utm_* triple
    // minted a new screen value and blew up the grouping dimensions.
    final routeName = _routePathOf(rawRouteName);
    final screenRoute = routeName.isNotEmpty ? routeName : null;

    final screenName = _screenNameForRouteName(routeName) ??
        screenRoute ??
        route.runtimeType.toString();

    setActiveScreen(screenName: screenName, screenRoute: screenRoute);
  }

  void setActiveScreen({required String screenName, String? screenRoute}) {
    unawaited(
      _setActiveScreenAsync(screenName: screenName, screenRoute: screenRoute),
    );
  }

  Future<void> _setActiveScreenAsync({
    required String screenName,
    String? screenRoute,
  }) async {
    await ensureInitialized();
    final normalizedName =
        screenName.trim().isEmpty ? 'unknown' : screenName.trim();
    final normalizedRoute = (screenRoute ?? '').trim();
    final routeOrNull = normalizedRoute.isEmpty ? null : normalizedRoute;
    _displayedScreenName = normalizedName;
    _displayedScreenRoute = routeOrNull;
    if (!_enabled) return;

    _rotateSessionIfNeeded();

    if (_screenName == normalizedName &&
        (_screenRoute ?? '') == (routeOrNull ?? '')) {
      return;
    }

    await _emitScreenDurationIfNeeded();

    _screenName = normalizedName;
    _screenRoute = routeOrNull;
    _screenEnteredAtUtc = DateTime.now().toUtc();

    _updateFlowStageFromScreen();
    _syncClientContext();

    await trackEvent(AppTelemetryEventTypes.screenView);

    if (_isOnboardingScreen(_screenName, _screenRoute)) {
      await _trackOncePerSession(AppTelemetryEventTypes.onboardingEnter);
    }

    if (_isSignInViewScreen(_screenName, _screenRoute)) {
      await trackEvent(AppTelemetryEventTypes.signInView);
    }

    if (_isSignUpViewScreen(_screenName, _screenRoute)) {
      await trackEvent(AppTelemetryEventTypes.signUpView);
    }
  }

  Future<void> trackOnboardingComplete({required String reason}) async {
    await ensureInitialized();
    if (!_enabled) return;
    await _trackOncePerSession(
      AppTelemetryEventTypes.onboardingComplete,
      extra: {'success': true, 'onboarding_reason': _clampText(reason, 64)},
    );
  }

  Future<void> trackSignInAttempt({required String method}) async {
    await trackEvent(
      AppTelemetryEventTypes.signInAttempt,
      extra: {'method': _clampText(method, 32), 'success': false},
    );
  }

  Future<void> trackSignInSuccess({required String method}) async {
    await trackEvent(
      AppTelemetryEventTypes.signInSuccess,
      extra: {'method': _clampText(method, 32), 'success': true},
    );
  }

  Future<void> trackSignInFailure({
    required String method,
    required String errorClass,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.signInFailure,
      extra: {
        'method': _clampText(method, 32),
        'success': false,
        'error_class': _clampText(errorClass, 64),
      },
    );
  }

  Future<void> trackSignUpAttempt({required String method}) async {
    await trackEvent(
      AppTelemetryEventTypes.signUpAttempt,
      extra: {'method': _clampText(method, 32), 'success': false},
    );
  }

  Future<void> trackSignUpSuccess({required String method}) async {
    await trackEvent(
      AppTelemetryEventTypes.signUpSuccess,
      extra: {'method': _clampText(method, 32), 'success': true},
    );
  }

  Future<void> trackSignUpFailure({
    required String method,
    required String errorClass,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.signUpFailure,
      extra: {
        'method': _clampText(method, 32),
        'success': false,
        'error_class': _clampText(errorClass, 64),
      },
    );
  }

  Future<void> trackArSessionStart() async {
    await trackEvent(AppTelemetryEventTypes.arSessionStart);
  }

  /// Guest-first funnel events. Fired once per session so acquisition analytics
  /// can attribute ad clicks to guest app/map usage. Campaign attribution
  /// (utm_*, entry_intent) is attached automatically via `_buildMetadata`.
  Future<void> trackGuestAppLoaded() async {
    await _trackOncePerSession(AppTelemetryEventTypes.guestAppLoaded);
  }

  Future<void> trackGuestMapLoaded() async {
    await _trackOncePerSession(AppTelemetryEventTypes.guestMapLoaded);
  }

  /// Public discovery funnel. These power institutional pilot reporting (how
  /// visitors discover and engage with a programme). Pass only ids / coarse
  /// context — never precise location history.
  Future<void> trackMapOpened() async {
    await _trackOncePerSession(AppTelemetryEventTypes.mapOpened);
  }

  /// First deliberate map interaction of the session (see
  /// [AppTelemetryEventTypes.mapEngaged]). Callers decide what counts as
  /// deliberate; this only guarantees the once-per-session bound.
  Future<void> trackMapEngaged({required String kind}) async {
    await _trackOncePerSession(
      AppTelemetryEventTypes.mapEngaged,
      extra: {'kind': _clampText(kind, 32)},
    );
  }

  Future<void> trackNearbyDiscoveryUsed() async {
    await trackEvent(AppTelemetryEventTypes.nearbyDiscoveryUsed);
  }

  Future<void> trackArtworkViewed(
    String artworkId, {
    String? institutionId,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.artworkViewed,
      extra: {
        'artwork_id': artworkId,
        if (institutionId != null) 'institution_id': institutionId,
      },
    );
  }

  Future<void> trackEventViewed(String eventId, {String? institutionId}) async {
    await trackEvent(
      AppTelemetryEventTypes.eventViewed,
      extra: {
        'event_id': eventId,
        if (institutionId != null) 'institution_id': institutionId,
      },
    );
  }

  Future<void> trackInstitutionViewed(String institutionId) async {
    await trackEvent(
      AppTelemetryEventTypes.institutionViewed,
      extra: {'institution_id': institutionId},
    );
  }

  Future<void> trackRouteOpened(String routeId) async {
    await trackEvent(
      AppTelemetryEventTypes.routeOpened,
      extra: {'route_id': routeId},
    );
  }

  Future<void> trackRouteStarted(String routeId) async {
    await trackEvent(
      AppTelemetryEventTypes.routeStarted,
      extra: {'route_id': routeId},
    );
  }

  Future<void> trackRouteCompleted(String routeId) async {
    await trackEvent(
      AppTelemetryEventTypes.routeCompleted,
      extra: {'route_id': routeId},
    );
  }

  Future<void> trackQrOpened({
    String? campaign,
    String? targetType,
    String? targetId,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.qrOpened,
      extra: {
        if (campaign != null) 'campaign': campaign,
        if (targetType != null) 'target_type': targetType,
        if (targetId != null) 'target_id': targetId,
      },
    );
  }

  /// A durable contribution attempt has actually begun.
  ///
  /// "Begun" means the submission operation is running — not that a creator
  /// screen opened, a draft was made or a field was typed into. Those are not
  /// attempts and counting them would make the started -> submitted ratio
  /// describe UI curiosity rather than publishing.
  Future<void> trackContributionStarted({
    required ContributionType type,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.contributionStarted,
      extra: _contributionDimensions(type),
    );
  }

  /// A durable contribution now exists, confirmed by the backend.
  ///
  /// Never called on validation failure, a failed API call, media upload alone,
  /// or an update to something that already existed.
  Future<void> trackContributionSubmitted({
    required ContributionType type,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.contributionSubmitted,
      extra: _contributionDimensions(type),
    );
  }

  /// Emits everything a confirmed contribution owes analytics, in one call.
  ///
  /// The four creation paths otherwise each repeated the same sequence —
  /// submitted event, first-contribution milestone, canonical type, swallow
  /// telemetry errors — and three of them would have had to grow it from
  /// scratch. Divergence there is invisible: the funnel simply under-reports
  /// whichever path forgot a step.
  ///
  /// Returns normally on any telemetry failure. Callers invoke this *after*
  /// their product transaction has succeeded, so there is nothing left for an
  /// exception here to protect.
  Future<void> trackSuccessfulContribution(ContributionType type) async {
    try {
      await trackContributionSubmitted(type: type);
      await trackFirstEngagement(
        milestone: PendingActionMilestone.contribution,
        targetType: type.wireValue,
      );
    } catch (_) {
      // Observability is not transaction logic.
    }
  }

  /// `contribution_type` is the canonical key. `kind` is still sent with the
  /// same value so a backend that predates the enum keeps recording these
  /// events exactly as it does today — during a rollout the app can be ahead of
  /// the API, and an activation must not depend on which shipped first.
  Map<String, Object?> _contributionDimensions(ContributionType type) => {
        'contribution_type': type.wireValue,
        'kind': type.wireValue,
      };

  /// Reserved for a genuine one-time public artist-identity creation or claim.
  ///
  /// Intentionally has no call site: artist standing in this product is derived
  /// from profile fields and DAO review, so there is no moment to fire it at.
  /// See `docs/analytics/campaign-activation-contract.md`.
  @visibleForTesting
  Future<void> trackArtistProfileCreated({bool claimed = false}) async {
    await trackEvent(
      AppTelemetryEventTypes.artistProfileCreated,
      extra: {'claimed': claimed},
    );
  }

  Future<void> trackInstitutionalCtaClicked(String cta) async {
    await trackEvent(
      AppTelemetryEventTypes.institutionalCtaClicked,
      extra: {'cta': cta},
    );
  }

  Future<void> trackExhibitionViewed(
    String exhibitionId, {
    String? institutionId,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.exhibitionViewed,
      extra: {
        'exhibition_id': exhibitionId,
        if (institutionId != null) 'institution_id': institutionId,
      },
    );
  }

  // ===========================================================================
  // Guest -> account activation funnel
  //
  // Every stage below reports only what has actually happened. In particular
  // `registrationSubmitted` is not `accountSessionCreated`, and neither implies
  // the visitor completed the action that motivated the account.
  // ===========================================================================

  /// A guest tapped an identity-dependent action.
  Future<void> trackProtectedActionClicked({
    required String actionType,
    required String targetType,
    String? sourceScreen,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.protectedActionClicked,
      extra: {
        'action_type': actionType,
        'target_type': targetType,
        if (sourceScreen != null) 'source_screen': sourceScreen,
      },
    );
  }

  /// The contextual activation surface was shown. Deduped per attempted
  /// action+target so a rebuild cannot inflate the stage.
  Future<void> trackAuthGateViewed({
    required String actionType,
    required String targetType,
    String? sourceScreen,
  }) async {
    await _trackOnceWithKey(
      AppTelemetryEventTypes.authGateViewed,
      dedupeKey: '$actionType:$targetType',
      extra: {
        'action_type': actionType,
        'target_type': targetType,
        if (sourceScreen != null) 'source_screen': sourceScreen,
      },
    );
  }

  Future<void> trackAuthGateDismissed({
    required String actionType,
    required String targetType,
    String? sourceScreen,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.authGateDismissed,
      extra: {
        'action_type': actionType,
        'target_type': targetType,
        if (sourceScreen != null) 'source_screen': sourceScreen,
      },
    );
  }

  Future<void> trackAuthMethodSelected({
    required String method,
    String? actionType,
    String? targetType,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.authMethodSelected,
      extra: {
        'auth_method': _clampText(method, 32),
        if (actionType != null) 'action_type': actionType,
        if (targetType != null) 'target_type': targetType,
      },
    );
  }

  /// A registration request was accepted by the backend. This is explicitly
  /// NOT an activated account: for email the visitor still has to verify.
  Future<void> trackRegistrationSubmitted({
    required String method,
    bool requiresEmailVerification = false,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.registrationSubmitted,
      extra: {
        'auth_method': _clampText(method, 32),
        'method': _clampText(method, 32),
        'requires_email_verification': requiresEmailVerification,
      },
    );
  }

  Future<void> trackEmailVerificationSent() async {
    await trackEvent(
      AppTelemetryEventTypes.emailVerificationSent,
      extra: {'auth_method': 'email'},
    );
  }

  Future<void> trackEmailVerificationViewed() async {
    await _trackOncePerSession(
      AppTelemetryEventTypes.emailVerificationViewed,
      extra: {'auth_method': 'email'},
    );
  }

  Future<void> trackEmailVerified() async {
    await _trackOncePerSession(
      AppTelemetryEventTypes.emailVerified,
      extra: {'auth_method': 'email', 'success': true},
    );
  }

  /// A usable authenticated session now exists. This is the only event that
  /// may be read as "the visitor has an account they can act with".
  Future<void> trackAccountSessionCreated({
    required String method,
    required bool isNewAccount,
  }) async {
    await _trackOnceWithKey(
      AppTelemetryEventTypes.accountSessionCreated,
      dedupeKey: method,
      extra: {
        'auth_method': _clampText(method, 32),
        'method': _clampText(method, 32),
        'is_new_account': isNewAccount,
        'success': true,
      },
    );
  }

  Future<void> trackPendingActionRestored({
    required String actionType,
    required String targetType,
    String? sourceScreen,
  }) async {
    await _trackOnceWithKey(
      AppTelemetryEventTypes.pendingActionRestored,
      dedupeKey: '$actionType:$targetType',
      extra: {
        'action_type': actionType,
        'target_type': targetType,
        'continuation_status': 'restored',
        if (sourceScreen != null) 'source_screen': sourceScreen,
      },
    );
  }

  Future<void> trackPendingActionConfirmationViewed({
    required String actionType,
    required String targetType,
  }) async {
    await _trackOnceWithKey(
      AppTelemetryEventTypes.pendingActionConfirmationViewed,
      dedupeKey: '$actionType:$targetType',
      extra: {
        'action_type': actionType,
        'target_type': targetType,
        'continuation_status': 'awaiting_confirmation',
      },
    );
  }

  Future<void> trackPendingActionCompleted({
    required String actionType,
    required String targetType,
  }) async {
    await _trackOnceWithKey(
      AppTelemetryEventTypes.pendingActionCompleted,
      dedupeKey: '$actionType:$targetType',
      extra: {
        'action_type': actionType,
        'target_type': targetType,
        'continuation_status': 'completed',
        'success': true,
      },
    );
  }

  /// [failureStage] is a coarse machine label such as `target_missing`,
  /// `unauthorized`, `expired` or `network` — never a raw error message.
  Future<void> trackPendingActionFailed({
    required String actionType,
    required String targetType,
    required String failureStage,
  }) async {
    await trackEvent(
      AppTelemetryEventTypes.pendingActionFailed,
      extra: {
        'action_type': actionType,
        'target_type': targetType,
        'continuation_status': 'failed',
        'failure_stage': _clampText(failureStage, 48),
        'success': false,
      },
    );
  }

  /// Account-scoped first-engagement key.
  ///
  /// Keyed by the canonical `user_id` UUID the service already normalises —
  /// never email, display name or wallet address, none of which belong in
  /// analytics storage keys, and the last of which is not even stable per
  /// account.
  ///
  /// An unauthenticated contribution has no account to scope to. That flow does
  /// not currently exist — every creation path requires a session — but if one
  /// appears it falls back to the session id, which is honest about being
  /// session-scoped instead of pretending install state is account state.
  @visibleForTesting
  String firstEngagementKey(PendingActionMilestone milestone) {
    final actor = (_actorUserId ?? '').trim();
    final scope = actor.isNotEmpty ? 'user_$actor' : 'session_$_sessionId';
    return 'app_telemetry_first_${milestone.name}_${scope}_v2';
  }

  /// Emits the "first meaningful engagement" milestone for an account.
  ///
  /// Persisted per account, so a second artwork by the same artist does not
  /// fire it again and a different account on the same device still can.
  Future<void> trackFirstEngagement({
    required PendingActionMilestone milestone,
    required String targetType,
  }) async {
    final epoch = _privacyEpoch;
    await ensureInitialized();
    if (!await _permissionStillCurrent(epoch)) return;

    final eventType = switch (milestone) {
      PendingActionMilestone.save => AppTelemetryEventTypes.firstSaveCompleted,
      PendingActionMilestone.follow =>
        AppTelemetryEventTypes.firstFollowCompleted,
      PendingActionMilestone.contribution =>
        AppTelemetryEventTypes.firstContributionCompleted,
    };

    final prefsKey = firstEngagementKey(milestone);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _permissionStillCurrent(epoch)) return;
      if (prefs.getBool(prefsKey) ?? false) return;

      await prefs.setBool(prefsKey, true);
      if (!await _permissionStillCurrent(epoch)) {
        await prefs.remove(prefsKey);
        return;
      }
    } catch (_) {
      // Storage unavailable: fall through and emit at most once per session.
      if (_onceKeys.contains('$_sessionId::$eventType')) return;
      _onceKeys.add('$_sessionId::$eventType');
    }

    if (!await _permissionStillCurrent(epoch)) return;
    await trackEvent(
      eventType,
      extra: {'target_type': targetType, 'success': true},
    );
  }

  Future<void> trackActivationPromptViewed({required String trigger}) async {
    await _trackOncePerSession(
      AppTelemetryEventTypes.activationPromptViewed,
      extra: {'prompt_trigger': _clampText(trigger, 32)},
    );
  }

  Future<void> trackActivationPromptDismissed({required String trigger}) async {
    await trackEvent(
      AppTelemetryEventTypes.activationPromptDismissed,
      extra: {'prompt_trigger': _clampText(trigger, 32)},
    );
  }

  Future<void> trackActivationPromptAccepted({required String trigger}) async {
    await trackEvent(
      AppTelemetryEventTypes.activationPromptAccepted,
      extra: {'prompt_trigger': _clampText(trigger, 32)},
    );
  }

  Map<String, Object?> _loadEntryAttribution(SharedPreferences prefs) {
    try {
      if (prefs.getString('kubus_entry_attribution_scope_v2') !=
          '${prefs.getString(OptionalAnalyticsConsent.prefsKey)}:${AccountIdentity.accountKey}') {
        return const {};
      }
      final attribution = <String, Object?>{};
      GuestSessionService.entryUtmSync(prefs).forEach((key, value) {
        attribution[key] = value;
      });
      final intent = GuestSessionService.measuredEntryIntentSync(prefs);
      if (intent != null) attribution['entry_intent'] = intent;
      // Landing surface for this visitor — path only, never the query string.
      // Answers "did this campaign land on /register or /map?" without storing
      // arbitrary parameter values.
      final entryRoute = GuestSessionService.entryRouteSync(prefs);
      if (entryRoute != null) attribution['entry_route'] = entryRoute;
      if (GuestSessionService.isGuestActiveSync(prefs)) {
        attribution['guest'] = true;
      }
      return attribution;
    } catch (_) {
      return const <String, Object?>{};
    }
  }

  /// Re-read entry attribution after it may have changed.
  ///
  /// `_entryAttribution` is snapshotted once during [ensureInitialized], so a
  /// capture or `activateGuestMode` that lands afterwards would otherwise be
  /// invisible to every later event in the process.
  Future<void> refreshEntryAttribution({SharedPreferences? prefs}) async {
    if (!_initialized) return;
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      _entryAttribution = _loadEntryAttribution(p);
    } catch (_) {
      // Attribution refresh must never break the app.
    }
  }

  /// First-touch app entry for every visitor, once per session.
  ///
  /// This is the denominator for direct-acquisition campaigns, which never
  /// emit [AppTelemetryEventTypes.guestAppLoaded] because they land straight on
  /// `/register` rather than through the guest map.
  Future<void> trackAppEntry({
    Map<String, Object?>? entryAttribution,
  }) async {
    final epoch = _privacyEpoch;
    // A grant being acted on emits this session's entry with the address it was
    // made under; the ordinary entry must not get in before it.
    if (entryAttribution == null && _consentedStart != null) {
      await _consentedStart;
      if (epoch != _privacyEpoch) return;
    }
    await _emitAppEntry(entryAttribution);
  }

  Future<void> _emitAppEntry(Map<String, Object?>? entryAttribution) async {
    final epoch = _privacyEpoch;
    final prefs = await SharedPreferences.getInstance();
    // Account, consent or privacy transitions during preference IO invalidate
    // this entry snapshot before it can be attributed to the next actor.
    if (epoch != _privacyEpoch) return;
    final currentEntry =
        entryAttribution ?? GuestSessionService.appEntryMetadataSync(prefs);
    final extra = <String, Object?>{
      // `_entryAttribution` remains available to later conversion stages, but
      // this denominator describes only the current app entry. Null overrides
      // prevent a valid earlier touch from bleeding onto a bare new entry.
      for (final key in <String>[
        ...GuestSessionService.utmKeys,
        'entry_intent',
        'entry_route',
        'guest',
      ])
        key: null,
      ...currentEntry,
    };
    await _trackOncePerSession(
      AppTelemetryEventTypes.appEntry,
      extra: extra,
    );
  }

  Future<void> trackEvent(
    String eventType, {
    Map<String, Object?> extra = const {},
  }) async {
    final epoch = _privacyEpoch;
    final wasEnabled = _enabled;
    await ensureInitialized();
    if (!wasEnabled || !await _permissionStillCurrent(epoch)) return;
    final normalizedEventType = eventType.trim();
    if (!AppTelemetryEventTypes.allowed.contains(normalizedEventType)) return;

    _rotateSessionIfNeeded();
    await _refreshEntryAttributionForEmission();
    if (!await _permissionStillCurrent(epoch)) return;

    final metadata = _buildMetadata(extra: extra);
    final payload = AppTelemetryEvent(
      eventId: TelemetryUuid.v4(),
      eventTimeUtc: DateTime.now().toUtc(),
      eventType: normalizedEventType,
      sessionId: _sessionId,
      actorUserId: _actorUserId,
      metadata: metadata,
    );

    final encodedBytes = utf8.encode(payload.toJsonString()).length;
    if (encodedBytes > AppTelemetryConfig.maxEventBytes) {
      final clipped = Map<String, Object?>.from(metadata);
      clipped['truncated'] = true;
      clipped.removeWhere((k, _) {
        return k != 'property' &&
            k != 'screen_name' &&
            k != 'screen_route' &&
            k != 'flow_stage' &&
            k != 'app_version' &&
            k != 'build_number' &&
            k != 'platform' &&
            k != 'env' &&
            k != 'truncated';
      });
      final clippedEvent = AppTelemetryEvent(
        eventId: payload.eventId,
        eventTimeUtc: payload.eventTimeUtc,
        eventType: payload.eventType,
        sessionId: payload.sessionId,
        actorUserId: payload.actorUserId,
        metadata: clipped,
      );
      if (!await _permissionStillCurrent(epoch)) return;
      await _queue.enqueue(clippedEvent);
    } else {
      if (!await _permissionStillCurrent(epoch)) return;
      await _queue.enqueue(payload);
    }

    // Queue writes can await storage. Recheck after the await so a signal
    // enabled during persistence clears the just-written event and stops the
    // scheduled send.
    if (!await _permissionStillCurrent(epoch)) return;

    _scheduleFlush(AppTelemetryConfig.flushOnEnqueueDelay);
  }

  void onAppLifecycleChanged(AppLifecycleState state) {
    unawaited(_handleLifecycle(state));
  }

  Future<void> _handleLifecycle(AppLifecycleState state) async {
    await ensureInitialized();
    if (!_enabled) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      await _emitScreenDurationIfNeeded();
      _screenEnteredAtUtc = null;
      _scheduleFlush(const Duration(milliseconds: 250));
      return;
    }

    if (state == AppLifecycleState.resumed) {
      _screenEnteredAtUtc ??= DateTime.now().toUtc();
      _scheduleFlush(const Duration(milliseconds: 250));
    }
  }

  Future<void> flushNow() async {
    await ensureInitialized();
    if (!_enabled) return;
    await _flush();
  }

  Future<void> _emitScreenDurationIfNeeded() async {
    final epoch = _privacyEpoch;
    if (!_enabled) return;
    final enteredAt = _screenEnteredAtUtc;
    if (enteredAt == null) return;
    final now = DateTime.now().toUtc();
    final durationMs = now.difference(enteredAt).inMilliseconds;
    if (durationMs <= 0) return;

    await _refreshEntryAttributionForEmission();

    final metadata = _buildMetadata(
      extra: {'duration_ms': durationMs},
      screenOverride: _screenName,
      screenRouteOverride: _screenRoute,
    );

    final event = AppTelemetryEvent(
      eventId: TelemetryUuid.v4(),
      eventTimeUtc: now,
      eventType: AppTelemetryEventTypes.screenDuration,
      sessionId: _sessionId,
      actorUserId: _actorUserId,
      metadata: metadata,
    );

    if (!await _permissionStillCurrent(epoch)) return;
    await _queue.enqueue(event);
    if (!await _permissionStillCurrent(epoch)) return;
  }

  Future<void> _trackOncePerSession(
    String eventType, {
    Map<String, Object?> extra = const {},
  }) async {
    final epoch = _privacyEpoch;
    final wasEnabled = _enabled;
    await ensureInitialized();
    if (!wasEnabled || !await _permissionStillCurrent(epoch)) return;
    _rotateSessionIfNeeded();

    final key = '$_sessionId::$eventType';
    if (_onceKeys.contains(key)) return;
    _onceKeys.add(key);
    unawaited(_persistOnceKeys());
    await trackEvent(eventType, extra: extra);
  }

  /// Emits [eventType] at most once per session per [dedupeKey].
  ///
  /// Funnel stages are driven by navigation and rebuilds, so the same stage can
  /// legitimately be reached several times for the same target. Keying the
  /// guard by target keeps counts honest without suppressing a genuinely
  /// different attempt later in the session.
  Future<void> _trackOnceWithKey(
    String eventType, {
    required String dedupeKey,
    Map<String, Object?> extra = const {},
  }) async {
    final epoch = _privacyEpoch;
    final wasEnabled = _enabled;
    await ensureInitialized();
    if (!wasEnabled || !await _permissionStillCurrent(epoch)) return;
    _rotateSessionIfNeeded();

    final key = '$_sessionId::$eventType::$dedupeKey';
    if (_onceKeys.contains(key)) return;
    _onceKeys.add(key);
    unawaited(_persistOnceKeys());
    await trackEvent(eventType, extra: extra);
  }

  Map<String, Object?> _buildMetadata({
    required Map<String, Object?> extra,
    String? screenOverride,
    String? screenRouteOverride,
  }) {
    final base = <String, Object?>{
      'property': AppTelemetryConfig.property,
      'screen_name': _clampText(screenOverride ?? _screenName, 64) ?? 'unknown',
      'screen_route': _clampText(screenRouteOverride ?? _screenRoute, 160),
      'flow_stage': _clampText(_flowStage, 32) ?? 'main',
      'app_version': AppInfo.version,
      'build_number': AppInfo.buildNumber,
      'platform': _platformName(),
      'env': AppTelemetryConfig.env,
      'locale': _locale ?? _platformLocale(),
    };

    // Campaign attribution (utm_*, entry_intent, guest) from the marketing
    // funnel. Added before `extra` so explicit per-event values still win.
    base.addAll(_entryAttribution);

    for (final entry in extra.entries) {
      final key = entry.key.toString();
      if (key.isEmpty) continue;
      // Structural, not exact-match: `user_email` and `wallet_address` used to
      // pass a name-equality check. The backend sanitiser is the authoritative
      // allowlist; this is defence in depth at the point of capture.
      if (_looksSensitive(key)) continue;
      base[key] = entry.value;
    }

    // Every telemetry entry point converges here, including callers that pass
    // attribution in an explicit event map rather than the stored snapshot.
    for (final key in GuestSessionService.utmKeys) {
      final value =
          GuestSessionService.normalizeUtmValue(base[key]?.toString());
      if (value == null) {
        base.remove(key);
      } else {
        base[key] = value;
      }
    }

    base.removeWhere((_, v) => v == null);
    return base;
  }

  /// A process can outlive the attribution window (a background mobile app or
  /// an open web tab). Re-read the expiry-aware source immediately before an
  /// emission so the cached initialization snapshot cannot keep attaching a
  /// stale campaign after seven days.
  Future<void> _refreshEntryAttributionForEmission() async {
    if (_entryAttribution.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await GuestSessionService.pruneExpiredAttribution(prefs: prefs);
      _entryAttribution = _loadEntryAttribution(prefs);
    } catch (_) {
      // Telemetry must remain non-blocking if attribution storage is absent.
    }
  }

  /// Nouns that, as a whole key or as a trailing segment, mean the value is
  /// the sensitive thing itself.
  ///
  /// Matched on the whole key or on a `_`-delimited suffix rather than by
  /// substring: `requires_email_verification` is a boolean flag, not an
  /// address, and a plain `contains('email')` would have silently dropped it.
  static const List<String> _sensitiveKeyNouns = <String>[
    'email',
    'wallet',
    'password',
    'secret',
    'token',
    'latitude',
    'longitude',
    'address',
    'phone',
  ];

  /// Substrings that are never acceptable anywhere in a key.
  static const List<String> _forbiddenKeyFragments = <String>[
    'mnemonic',
    'private_key',
    'privatekey',
  ];

  static bool _looksSensitive(String key) {
    final normalized = key.toLowerCase();
    for (final fragment in _forbiddenKeyFragments) {
      if (normalized.contains(fragment)) return true;
    }
    for (final noun in _sensitiveKeyNouns) {
      if (normalized == noun || normalized.endsWith('_$noun')) return true;
    }
    return false;
  }

  /// Language subtag of the device locale, used until the app locale is known.
  /// Deliberately drops the region so the value stays non-identifying.
  String _platformLocale() {
    try {
      final tag = ui.PlatformDispatcher.instance.locale.languageCode.trim();
      return tag.isEmpty ? 'und' : tag;
    } catch (_) {
      return 'und';
    }
  }

  String _platformName() {
    // Avoid early returns + exhaustive switches that can trigger DDC
    // "unreachable code" warnings in debug JS builds.
    String platform = 'web';
    if (!kIsWeb) {
      final target = defaultTargetPlatform;
      if (target == TargetPlatform.android) {
        platform = 'android';
      } else if (target == TargetPlatform.iOS) {
        platform = 'ios';
      } else if (target == TargetPlatform.macOS) {
        platform = 'macos';
      } else if (target == TargetPlatform.windows) {
        platform = 'windows';
      } else if (target == TargetPlatform.linux) {
        platform = 'linux';
      } else if (target == TargetPlatform.fuchsia) {
        platform = 'fuchsia';
      }
    }
    return platform;
  }

  /// Starts a new telemetry session immediately.
  ///
  /// Called on sign-out: the persisted session id would otherwise keep the
  /// departing account's events and the next visitor's events on one chain.
  Future<void> rotateSession() async {
    _privacyEpoch += 1;
    await _privacyCleanup;
    await _queue.clear();
    _sessionId = TelemetryUuid.v4();
    _sessionStartUtc = DateTime.now().toUtc();
    _onceKeys.clear();
    if (!_enabled) return;
    _syncClientContext();
    await _persistSession();
    await _persistOnceKeys();
  }

  void _rotateSessionIfNeeded() {
    final now = DateTime.now().toUtc();
    if (now.difference(_sessionStartUtc) < AppTelemetryConfig.sessionRotation) {
      return;
    }
    _sessionId = TelemetryUuid.v4();
    _sessionStartUtc = now;
    _onceKeys.clear();
    _syncClientContext();
    unawaited(_persistSession());
    unawaited(_persistOnceKeys());
  }

  /// Reuses the previous session when it is still inside the rotation window.
  ///
  /// Activation spans app restarts — a visitor can leave to open a verification
  /// email and come back. Without this, the guest half and the account half of
  /// the funnel land in different `session_id`s and never join.
  void _restoreSession(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(sessionRecordPrefsKey);
      final record = raw == null ? null : jsonDecode(raw);
      if (record is! Map || record['scope'] != _measurementScope(prefs)) {
        unawaited(_persistSession());
        return;
      }
      final id = record['id'];
      final start = DateTime.tryParse('${record['start']}');
      final age =
          start == null ? null : DateTime.now().toUtc().difference(start);
      if (id is! String ||
          !_uuidRegex.hasMatch(id) ||
          age == null ||
          age.isNegative ||
          age >= AppTelemetryConfig.sessionRotation) {
        unawaited(_persistSession());
        return;
      }
      _sessionId = id;
      _sessionStartUtc = start!.toUtc();
      final keys = record['onceKeys'];
      if (keys is List) {
        _onceKeys.addAll(
            keys.whereType<String>().where((key) => key.startsWith('$id::')));
      }
    } catch (_) {
      // Invalid or legacy records are never adopted into a new consent scope.
    }
  }

  Future<void> _persistOnceKeys() => _persistSession();

  Future<void> _persistSession() {
    final epoch = _privacyEpoch;
    final scope =
        '${_actorUserId ?? 'guest'}:${OptionalAnalyticsConsent.instance.revision}';
    final id = _sessionId;
    final start = _sessionStartUtc.toIso8601String();
    final keys =
        _onceKeys.where((key) => key.startsWith('$id::')).take(200).toList();
    final work = (_measurementWrites ?? Future<void>.value()).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!_enabled || epoch != _privacyEpoch) return;
      if (!OptionalAnalyticsConsent.instance.granted ||
          !OptionalAnalyticsConsent.hasStoredPermission(prefs) ||
          _measurementScope(prefs) != scope) {
        return;
      }
      // One atomic value binds the identifier and dedupe guards to their owner.
      // Serializing writes also prevents a delayed old write overtaking cleanup.
      await prefs.setString(
          sessionRecordPrefsKey,
          jsonEncode({
            'scope': scope,
            'id': id,
            'start': start,
            'onceKeys': keys,
          }));
      if (!_enabled || epoch != _privacyEpoch) {
        await prefs.remove(sessionRecordPrefsKey);
      }
    });
    _measurementWrites = work.catchError((Object _) {
      // Correlation is optional. A failed write must not poison later cleanup.
    });
    return _measurementWrites!;
  }

  void _updateFlowStageFromScreen() {
    if (_isOnboardingScreen(_screenName, _screenRoute)) {
      _flowStage = 'onboarding';
    } else if (_isAuthFlowScreen(_screenName, _screenRoute)) {
      _flowStage = 'signin';
    } else {
      _flowStage = 'main';
    }
  }

  void _syncClientContext() {
    KubusClientContext.instance.update(
      sessionId: _sessionId,
      screenName: _screenName,
      screenRoute: _screenRoute,
      flowStage: _flowStage,
    );
  }

  /// Path portion of a route name, without query or fragment.
  ///
  /// Named routes are usually bare (`/register`), but a web deep link arrives
  /// with the launch query attached (`/register?utm_source=meta`). Everything
  /// downstream — screen naming, the signup/sign-in/onboarding predicates and
  /// the reported `screen_route` — wants the path alone.
  static String _routePathOf(String routeName) {
    final name = routeName.trim();
    if (name.isEmpty) return '';
    final path = Uri.tryParse(name)?.path;
    if (path == null || path.isEmpty) {
      return name.split('?').first.split('#').first;
    }
    return path;
  }

  String? _screenNameForRouteName(String routeName) {
    final name = routeName.trim();
    if (name.isEmpty) return null;
    if (!Web3EntryGate.canOpenRoute(name)) return null;
    if (name == '/' || name == '/init') return 'AppInitializer';
    if (name == '/main') return 'MainApp';
    if (name == '/sign-in') return 'SignIn';
    if (name == '/register') return 'Register';
    if (name == '/ar') return 'AR';
    if (name.startsWith('/wallet_connect') ||
        name.startsWith('/connect_wallet') ||
        name.startsWith('/connect-wallet')) {
      return 'ConnectWallet';
    }
    if (name.startsWith('/artwork')) return 'ArtworkDetail';
    if (name.startsWith('/onboarding')) return 'Onboarding';
    return null;
  }

  bool _isOnboardingScreen(String screenName, String? screenRoute) {
    final lowerName = screenName.toLowerCase();
    final lowerRoute = (screenRoute ?? '').toLowerCase();
    return lowerName.contains('onboarding') ||
        lowerRoute.startsWith('/onboarding');
  }

  bool _isAuthFlowScreen(String screenName, String? screenRoute) {
    final lowerName = screenName.toLowerCase();
    final lowerRoute = (screenRoute ?? '').toLowerCase();
    if (!Web3EntryGate.canOpenRoute(lowerRoute)) return false;
    return lowerRoute.startsWith('/sign-in') ||
        lowerRoute.startsWith('/register') ||
        lowerRoute.startsWith('/connect-wallet') ||
        lowerRoute.startsWith('/connect_wallet') ||
        lowerRoute.startsWith('/wallet_connect') ||
        lowerName.contains('signin');
  }

  bool _isSignInViewScreen(String screenName, String? screenRoute) {
    final lowerName = screenName.toLowerCase();
    final lowerRoute = (screenRoute ?? '').toLowerCase();
    return lowerRoute == '/sign-in' || lowerName == 'signin';
  }

  bool _isSignUpViewScreen(String screenName, String? screenRoute) {
    final lowerName = screenName.toLowerCase();
    final lowerRoute = (screenRoute ?? '').toLowerCase();
    return lowerRoute == '/register' || lowerName == 'register';
  }

  static String? _normalizeUuid(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return null;
    return _uuidRegex.hasMatch(v) ? v : null;
  }

  static String? _clampText(String? value, int maxLen) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return null;
    return raw.length > maxLen ? raw.substring(0, maxLen) : raw;
  }

  void _scheduleFlush(Duration delay) {
    if (!_enabled) return;
    if (_backoffTimer != null) return;
    final now = DateTime.now().toUtc();
    final desiredAt = now.add(delay);

    final currentFireAt = _flushScheduledForUtc;
    if (currentFireAt != null && !desiredAt.isBefore(currentFireAt)) {
      return;
    }

    _cancelFlushTimer();
    _flushScheduledForUtc = desiredAt;
    _flushTimer = Timer(desiredAt.difference(now), () {
      _flushTimer = null;
      _flushScheduledForUtc = null;
      unawaited(_flush());
    });
  }

  void _cancelFlushTimer() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _flushScheduledForUtc = null;
  }

  void _cancelBackoffTimer() {
    _backoffTimer?.cancel();
    _backoffTimer = null;
  }

  Future<void> _flush() async {
    if (_flushing) return;
    if (!_enabled) return;
    if (_backoffTimer != null) return;

    final epoch = _privacyEpoch;
    _flushing = true;
    try {
      if (!await _permissionStillCurrent(epoch)) return;
      final batch = await _queue.peekBatch(AppTelemetryConfig.maxBatchSize);
      if (batch.isEmpty || !await _permissionStillCurrent(epoch)) return;
      final eligible = batch
          .where((event) =>
              event.actorUserId == _actorUserId &&
              DateTime.now().toUtc().difference(event.eventTimeUtc) <=
                  AppTelemetryConfig.maxQueueAge &&
              !event.eventTimeUtc.isAfter(DateTime.now().toUtc()))
          .toList();
      if (eligible.isEmpty) {
        await _queue.removeFirst(batch.length);
        return;
      }
      final result = await _sender.sendBatch(eligible);
      if (!await _permissionStillCurrent(epoch)) return;
      if (result.ok) {
        _consecutiveFailures = 0;
        _cancelBackoffTimer();
        await _queue.removeFirst(batch.length);
        final remaining = await _queue.count();
        if (remaining > 0) {
          _scheduleFlush(const Duration(milliseconds: 250));
        }
        return;
      }

      if (result.shouldDrop) {
        _consecutiveFailures = 0;
        _cancelBackoffTimer();
        await _queue.removeFirst(batch.length);
        final remaining = await _queue.count();
        if (remaining > 0) {
          _scheduleFlush(const Duration(milliseconds: 500));
        }
        return;
      }

      _consecutiveFailures += 1;
      final retryAfter = result.retryAfter;
      final backoff = retryAfter ?? _computeBackoff(_consecutiveFailures);
      _cancelFlushTimer();
      _cancelBackoffTimer();
      _backoffTimer = Timer(backoff, () {
        _backoffTimer = null;
        unawaited(_flush());
      });
    } finally {
      _flushing = false;
    }
  }

  Duration _computeBackoff(int failures) {
    final exp = failures.clamp(1, 10);
    final baseMs = AppTelemetryConfig.baseBackoff.inMilliseconds;
    final maxMs = AppTelemetryConfig.maxBackoff.inMilliseconds;
    final backoffMs = min(maxMs, baseMs * (1 << (exp - 1)));
    final jitter = _rand.nextInt(500);
    return Duration(milliseconds: backoffMs + jitter);
  }
}
