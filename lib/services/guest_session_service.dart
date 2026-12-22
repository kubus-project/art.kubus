import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import 'account_identity.dart';
import 'telemetry/browser_privacy_signal.dart';
import 'telemetry/optional_analytics_consent.dart';

/// Captures campaign attribution from the launch URL and, independently,
/// guest-first discovery state when `mode=guest` or a supported intent exists.
///
/// Discovery traffic gets a lightweight guest flag so startup can open the map
/// without account onboarding. Direct acquisition traffic such as
/// `/register?utm_*` keeps the same structured UTM attribution without becoming
/// a guest session or being redirected to the map.
///
/// All methods are defensive and never throw — attribution must never block app
/// startup.
class GuestSessionService {
  GuestSessionService._();

  static const String guestModeKey = 'kubus_guest_mode_v1';
  static const String measuredIntentKey = 'kubus_entry_measured_intent_v1';
  static const String entryRouteKey = 'kubus_entry_route_v1';
  static const String _obsoleteFunctionalIntentKey = 'kubus_entry_intent_v1';
  static const String _utmPrefix = 'kubus_entry_utm_';

  /// When the stored attribution touch happened, as epoch milliseconds UTC.
  ///
  /// Written by the same capture that writes the UTMs and the entry route, so
  /// the whole touch ages as one unit.
  static const String attributionCapturedAtKey =
      'kubus_entry_attribution_at_v1';

  /// How long an acquisition touch keeps attributing later activity.
  ///
  /// Without a bound, attribution lived in SharedPreferences until another
  /// campaign replaced it, so a campaign that ran once could still be credited
  /// with a contribution months later — and for a low-volume campaign set,
  /// most installs never see a second touch to displace the first.
  ///
  /// Seven days covers the slowest path this product actually has: ad click →
  /// email registration → verification (the mail can sit unread overnight) →
  /// onboarding → first artwork, which the creator flow makes a multi-session
  /// task because it needs finished images. It is not long enough to become
  /// lifetime attribution.
  static const Duration attributionWindow = Duration(days: 7);

  /// App-home landing surfaces: the same shell in different guises. Since
  /// guest-first entry these are *discovery* entries (a fresh visitor opens the
  /// public map); the name and the literals are kept because the backend cohort
  /// and `campaign_contract_test.dart` mirror them.
  ///
  /// `/en` and `/sl` are the locale-prefixed roots. Neither this normaliser nor
  /// the backend's collapses a locale prefix, so they are stored verbatim and
  /// have to be listed — while they were missing, a campaign landing on
  /// `https://app.kubus.site/en?utm_*` kept valid UTMs but lost its
  /// `entry_route`, and the backend's direct-acquisition cohort requires that
  /// route. Those clicks were attributable but never activatable.
  static const Set<String> appHomeEntryRoutes = <String>{
    '/',
    '/en',
    '/sl',
    '/main',
  };

  /// Landing surfaces counted as direct acquisition by the backend cohort:
  /// `/register` is explicit account intent; the app-home routes are discovery
  /// entries kept in the set only so historical reporting stays continuous.
  static const Set<String> directAcquisitionEntryRoutes = <String>{
    '/register',
    ...appHomeEntryRoutes,
  };

  /// The guest discovery surface.
  static const String discoveryEntryRoute = '/map';

  /// Low-cardinality campaign landing dimensions accepted by telemetry.
  ///
  /// This intentionally is not the complete Flutter route table: entity ids,
  /// auth tokens and arbitrary paths must never become analytics dimensions.
  /// `/onboarding` is deliberately absent — it is an authenticated
  /// continuation, not an advertising destination.
  ///
  /// Mirrors `backend/src/config/campaignEntryRoutes.js`; a route missing from
  /// either side is dropped, so `test/services/campaign_contract_test.dart`
  /// asserts the two agree.
  static const Set<String> campaignEntryRoutes = <String>{
    ...directAcquisitionEntryRoutes,
    discoveryEntryRoute,
  };

  static const List<String> utmKeys = <String>[
    'utm_source',
    'utm_medium',
    'utm_campaign',
    'utm_content',
    'utm_term',
  ];

  /// Recognised landing intents from the marketing funnel.
  static const Set<String> intents = <String>{'discover', 'join', 'contribute'};

  /// Launch URL frozen at startup.
  ///
  /// `Uri.base` on web tracks the *live* browser location, so it stops carrying
  /// the campaign query string as soon as the router navigates away from the
  /// landing route. Reading it lazily therefore made attribution a race against
  /// the first navigation — one that a direct `/register?utm_*` entry lost,
  /// because that route resolves straight to the screen without ever building
  /// `AppInitializer` (the only caller of [captureFromLaunchUrl]).
  ///
  /// [snapshotLaunchUrl] freezes the launch URL once, synchronously, before
  /// `runApp`. Every later read is served from the snapshot, so attribution no
  /// longer depends on when it happens to be read.
  static Map<String, String>? _launchSnapshot;
  static String? _entryRouteSnapshot;
  static DateTime? _launchSnapshotCapturedAt;
  static Future<void>? _captureFuture;
  static String? _launchConsentRevision;
  // True when the launch URL was frozen before the stored analytics choice had
  // loaded. The campaign parameters are then held in memory only, until the
  // choice resolves.
  static bool _launchConsentPending = false;
  static bool _launchAttributionSuppressed = false;
  static String? _launchAccountKey;
  static Completer<void>? _platformInitialLinkCompleter;
  // True when the snapshot is an address without a query, frozen while the
  // platform had not yet said what the launch link was.
  static bool _launchSnapshotProvisional = false;
  static Future<void>? _replacedCapture;

  /// How long startup waits for the platform's launch link. The probe is local
  /// and normally answers at once. Three seconds sits inside the range of the
  /// other local startup steps (two to four seconds) and keeps a silent probe
  /// from leaving the visit uncounted.
  static const Duration platformInitialLinkWaitLimit = Duration(seconds: 3);

  @visibleForTesting
  static Uri? currentEntryUrlOverrideForTesting;

  static bool get _privacySignalActive => isPrivacySignalActive();

  /// Whether a platform launch URL has been frozen for this process.
  /// Mobile receives this only when initial-route dispatch supplies it.
  static bool get hasLaunchSnapshot => _launchSnapshot != null;

  /// Register the Android/iOS initial-link probe before the widget tree starts.
  /// Attribution telemetry can then wait for the asynchronous app-links result
  /// without delaying UI startup or prematurely recording a bare entry.
  static void expectPlatformInitialLinkResolution() {
    if (kIsWeb) return;
    _platformInitialLinkCompleter ??= Completer<void>();
  }

  /// Waits for the launch link, never longer than
  /// [platformInitialLinkWaitLimit].
  static Future<void> waitForPlatformInitialLinkResolution() =>
      isPlatformInitialLinkPending
          ? platformInitialLinkResolved.timeout(
              platformInitialLinkWaitLimit,
              onTimeout: () {},
            )
          : Future<void>.value();

  /// Completes when the platform answers, however long that takes. Never await
  /// this on a path that has to finish; use
  /// [waitForPlatformInitialLinkResolution].
  static Future<void> get platformInitialLinkResolved =>
      _platformInitialLinkCompleter?.future ?? Future<void>.value();

  static bool get isPlatformInitialLinkPending =>
      _platformInitialLinkCompleter?.isCompleted == false;

  /// Capture this launch's attribution once the platform had its chance to
  /// supply the launch link. [bareEntryUri] is the route dispatched without a
  /// query. It gives way to a launch link with campaign tags, even a late one.
  static Future<void> captureLaunchAttribution({Uri? bareEntryUri}) async {
    await waitForPlatformInitialLinkResolution();
    if (!hasLaunchSnapshot && bareEntryUri != null) {
      snapshotLaunchUrl(override: bareEntryUri);
    }
    await captureFromLaunchUrl();
  }

  /// The order of one app entry, as `main.dart` runs it: read the attribution,
  /// count the entry, and read once more when the platform answers. The re-read
  /// is always attached, because the answer can land during the first read.
  ///
  /// A campaign from a link later than the wait limit is missing from the
  /// `app_entry` already sent. Only storage and later events carry it.
  static Future<void> runEntryBootstrap({
    required Future<void> Function() refresh,
    required Future<void> Function() countEntry,
  }) async {
    await refresh();
    unawaited(countEntry());
    unawaited(platformInitialLinkResolved.then((_) => refresh()));
  }

  static void completePlatformInitialLinkResolution() {
    // Answered: whatever is frozen now is the launch touch.
    _launchSnapshotProvisional = false;
    final completer = _platformInitialLinkCompleter;
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  /// Freeze the launch URL. Called first thing in `main()`, before `runApp` and
  /// before any `await`, so no navigation can have rewritten the URL yet.
  ///
  /// Safe to call repeatedly: only the first call wins, so a later call cannot
  /// overwrite first-touch attribution with a post-navigation URL. The one
  /// exception: an address without a query, frozen while the launch link was
  /// unanswered, gives way to that link when it carries campaign tags. It stays
  /// the same launch: its consent period, account and time are kept.
  ///
  /// [isLaunchLink] marks the platform's initial link. Only the deep link
  /// listener can tell it from a warm link, so no other caller may replace.
  static void snapshotLaunchUrl({Uri? override, bool isLaunchLink = false}) {
    final replacing = _launchSnapshotProvisional &&
        isLaunchLink &&
        utmKeys.any(
          (key) => normalizeUtmValue(override?.queryParameters[key]) != null,
        );
    if (_launchSnapshot != null && !replacing) return;
    try {
      final uri = override ?? (kIsWeb ? Uri.base : null);
      // On mobile there is no launch URL at `main()` time — the deep link
      // arrives later as an `initialUri`. Leave the snapshot unset so that
      // call can still supply it, instead of freezing an empty one.
      if (uri == null) return;
      final consent = OptionalAnalyticsConsent.instance;
      if (replacing) {
        _launchAttributionSuppressed =
            _launchAttributionSuppressed || _privacySignalActive;
      } else {
        _launchAttributionSuppressed = _privacySignalActive;
        _launchConsentRevision = consent.revision;
        _launchConsentPending = !consent.isResolved;
        _launchAccountKey = AccountIdentity.accountKey;
      }
      final snapshot = <String, String>{};
      for (final entry in uri.queryParameters.entries) {
        if (entry.key == 'mode' || entry.key == 'intent') {
          snapshot[entry.key] = entry.value;
          continue;
        }
        // Before the stored choice has loaded, `granted` is false only because
        // nothing has loaded. Dropping the campaign here would lose it for a
        // returning visitor who already consented. Invalid values are removed
        // now and again at each later read through [normalizeUtmValue].
        if (!_launchAttributionSuppressed &&
            (consent.granted || _launchConsentPending) &&
            utmKeys.contains(entry.key)) {
          final value = normalizeUtmValue(entry.value);
          if (value != null) snapshot[entry.key] = value;
        }
      }
      _launchSnapshot = Map<String, String>.unmodifiable(snapshot);
      _entryRouteSnapshot = normalizeEntryRoute(uri.path);
      if (replacing) {
        // Capture again, after the capture of the bare route has finished.
        _replacedCapture = _captureFuture;
        _captureFuture = null;
      } else {
        _launchSnapshotCapturedAt = DateTime.now().toUtc();
      }
      _launchSnapshotProvisional = !replacing &&
          override != null &&
          !override.hasQuery &&
          isPlatformInitialLinkPending;
    } catch (_) {
      // Leave unset; `_launchParams` falls back to reading `Uri.base`.
    }
  }

  /// Reset the frozen launch URL. Tests only.
  @visibleForTesting
  static void resetLaunchSnapshotForTest() {
    _launchSnapshot = null;
    _entryRouteSnapshot = null;
    _launchSnapshotCapturedAt = null;
    _captureFuture = null;
    _launchConsentRevision = null;
    _launchConsentPending = false;
    _launchAttributionSuppressed = false;
    _launchAccountKey = null;
    _platformInitialLinkCompleter = null;
    _launchSnapshotProvisional = false;
    _replacedCapture = null;
    currentEntryUrlOverrideForTesting = null;
    _consentCaptures = Future<void>.value();
  }

  /// Removes the campaign parameters that were held while the stored analytics
  /// choice was still loading, once it is known the visitor has not consented.
  static void _discardPendingLaunchAttribution() {
    final snapshot = _launchSnapshot;
    if (!_launchConsentPending || snapshot == null) return;
    _launchConsentPending = false;
    _launchSnapshot = Map<String, String>.unmodifiable({
      for (final entry in snapshot.entries)
        if (!utmKeys.contains(entry.key)) entry.key: entry.value,
    });
  }

  /// The route the visitor landed on, without query or fragment.
  ///
  /// Only the path is kept: it answers "did this campaign land on /register or
  /// /map?" without storing arbitrary query values. UTMs are already captured
  /// as explicit structured fields, so nothing is lost by dropping the rest.
  static String? normalizeEntryRoute(String? rawPath) {
    final path = (rawPath ?? '').trim();
    if (path.isEmpty) return '/';
    final withoutQuery = path.split('?').first.split('#').first;
    if (withoutQuery.isEmpty) return '/';
    final prefixed =
        withoutQuery.startsWith('/') ? withoutQuery : '/$withoutQuery';
    // Collapse a trailing slash so `/register/` and `/register` are one row.
    final collapsed = prefixed.length > 1 && prefixed.endsWith('/')
        ? prefixed.substring(0, prefixed.length - 1)
        : prefixed;
    return campaignEntryRoutes.contains(collapsed) ? collapsed : null;
  }

  static Map<String, String> _launchParams() {
    final snapshot = _launchSnapshot;
    if (snapshot != null) return snapshot;
    if (!kIsWeb) return const <String, String>{};
    try {
      return Uri.base.queryParameters;
    } catch (_) {
      return const <String, String>{};
    }
  }

  static bool _isLaunchSnapshotAttributionFresh({DateTime? now}) {
    if (_launchSnapshot == null && _entryRouteSnapshot == null) return false;
    final capturedAt = _launchSnapshotCapturedAt;
    if (capturedAt == null) return true;
    final elapsed = (now ?? DateTime.now().toUtc()).difference(capturedAt);
    if (elapsed.isNegative) return true;
    return elapsed <= attributionWindow;
  }

  static Map<String, String> _attributionLaunchParams() {
    if (_launchAttributionSuppressed || _privacySignalActive) {
      return const <String, String>{};
    }
    if (_launchSnapshot != null) {
      return _isLaunchSnapshotAttributionFresh()
          ? _launchSnapshot!
          : const <String, String>{};
    }
    if (!kIsWeb) return const <String, String>{};
    try {
      return Uri.base.queryParameters;
    } catch (_) {
      return const <String, String>{};
    }
  }

  static String? _launchRevisionFor(OptionalAnalyticsConsent consent) =>
      _launchConsentPending
          ? consent.firstResolvedRevision
          : _launchConsentRevision;

  @visibleForTesting
  static void setLaunchSnapshotCapturedAtForTest(DateTime? value) {
    _launchSnapshotCapturedAt = value?.toUtc();
  }

  static String _clip(String value, int maxLen) =>
      value.length > maxLen ? value.substring(0, maxLen) : value;

  /// Trims and bounds an acquisition tag while rejecting address-like or
  /// structured values that could carry personal data from a launch URL.
  /// Validation happens before clipping so a dangerous suffix cannot be
  /// hidden beyond the 200 character limit.
  static String? normalizeUtmValue(String? raw) {
    if (raw == null ||
        raw.codeUnits
            .any((unit) => unit <= 0x1f || (unit >= 0x7f && unit <= 0x9f))) {
      return null;
    }
    final value = raw.trim();
    // The second half is the same characters percent-encoded once or more, and
    // encoded control characters.
    if (value.isEmpty ||
        RegExp(
          r'[@?&=#/\\<>]|'
          r'%(?:25)*(?:40|3f|26|3d|23|2f|5c|3c|3e|[01][0-9a-f]|7f)|'
          r'%(?:25)*c2%(?:25)*[89][0-9a-f]',
          caseSensitive: false,
        ).hasMatch(value)) {
      return null;
    }
    return _clip(value, 200);
  }

  /// Parse the launch URL and preserve functional guest routing plus consented
  /// UTMs or a bounded route-only entry touch. Safe to call repeatedly.
  static Future<void> captureFromLaunchUrl({SharedPreferences? prefs}) {
    final params = _launchParams();
    final entryRoute = _entryRouteSnapshot;
    if (params.isEmpty && entryRoute == null) {
      return _removeObsoleteFunctionalIntent(prefs: prefs);
    }
    if (_launchAccountKey != AccountIdentity.accountKey) {
      _launchAttributionSuppressed = true;
      return _removeObsoleteFunctionalIntent(prefs: prefs);
    }
    final accountKey = _launchAccountKey;
    Future<void> capture() => _captureFromParams(
          params,
          prefs: prefs,
          entryRouteOverride: entryRoute,
          expectedAccountKey: accountKey,
        );
    final replaced = _replacedCapture;
    return _captureFuture ??= replaced == null
        ? capture()
        : replaced.then((_) => capture(), onError: (Object _) => capture());
  }

  static Future<void> _removeObsoleteFunctionalIntent({
    SharedPreferences? prefs,
  }) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      await p.remove(_obsoleteFunctionalIntentKey);
    } catch (_) {
      // Removing an obsolete optional value must not block app startup.
    }
  }

  /// Lets telemetry wait for capture started by initial-route dispatch.
  static Future<void> waitForLaunchAttributionCapture() =>
      _captureFuture ?? Future<void>.value();

  static Future<void> _captureFromParams(
    Map<String, String> params, {
    SharedPreferences? prefs,
    String? entryRouteOverride,
    bool fromCurrentConsent = false,
    String? expectedAccountKey,
    String? grantRevision,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final accountKey = expectedAccountKey ?? AccountIdentity.accountKey;
    if (AccountIdentity.accountKey != accountKey) return;
    await p.remove(_obsoleteFunctionalIntentKey);

    final mode = (params['mode'] ?? '').trim().toLowerCase();
    final intent = (params['intent'] ?? '').trim().toLowerCase();

    // A grant can measure the current address, but it does not change the
    // visitor's functional guest state. Preserve the address's intent only as
    // consented attribution below.
    if (!fromCurrentConsent) {
      // `mode=guest`, or any recognised discovery intent, marks a guest-first
      // session. `intent=join` is treated as guest-first too: the visitor still
      // explores before any account/wallet step.
      if (mode == 'guest' || intents.contains(intent)) {
        await p.setBool(guestModeKey, true);
      }
    }

    // Guest routing remains available through the launch parameters and guest
    // mode flag. Only measured campaign fields require explicit consent.
    final consent = OptionalAnalyticsConsent.instance;
    final allowed = !_privacySignalActive && await consent.refresh();
    final generation = consent.generation;
    final consentRevision = consent.revision;
    bool current() =>
        !_privacySignalActive &&
        consent.granted &&
        consent.generation == generation &&
        consent.revision == consentRevision &&
        (grantRevision == null || consent.revision == grantRevision) &&
        AccountIdentity.accountKey == accountKey &&
        (fromCurrentConsent ||
            (!_launchAttributionSuppressed &&
                _launchRevisionFor(consent) == consent.revision));
    if (!allowed || !current()) {
      _launchAttributionSuppressed = true;
      _discardPendingLaunchAttribution();
      await clearAcquisitionAttribution(prefs: p);
      return;
    }
    final desiredScope =
        '${p.getString(OptionalAnalyticsConsent.prefsKey)}:$accountKey';
    final entryRoute = fromCurrentConsent
        ? entryRouteOverride
        : (entryRouteOverride ?? _entryRouteSnapshot);
    final hasLaunchAttribution = utmKeys.any(
      (key) => normalizeUtmValue(params[key]) != null,
    );
    if (p.getString('kubus_entry_attribution_scope_v2') != desiredScope) {
      // Remove fields from the previous consent/account scope without
      // mutating this launch's snapshot. `current()` above has already
      // established that this snapshot belongs to the active consent period;
      // it is the source for this launch's `app_entry` event even if the
      // persisted acquisition fields are being initialized or replaced.
      await _clearAcquisitionAttribution(
        prefs: p,
        preserveLaunchSnapshot: true,
      );
    }
    if (!hasLaunchAttribution && entryRoute != null) {
      // A bare allowlisted entry is a route-only touch only when there is no
      // live first touch already in scope. An unrelated later entry must not
      // replace the campaign, its original route, or its capture time.
      await pruneExpiredAttribution(prefs: p);
      final hasLiveTouch =
          p.getString('kubus_entry_attribution_scope_v2') == desiredScope &&
              _hasStoredAttribution(p) &&
              isStoredAttributionFreshSync(p);
      if (hasLiveTouch) {
        if (!current()) {
          await clearAcquisitionAttribution(prefs: p);
        }
        return;
      }
      await clearAcquisitionAttribution(prefs: p);
      if (!current()) {
        await clearAcquisitionAttribution(prefs: p);
        return;
      }
      final capturedAt = DateTime.now().toUtc().millisecondsSinceEpoch;

      Future<void> discardPartialTouch() async {
        try {
          await clearAcquisitionAttribution(prefs: p);
        } catch (_) {
          // A failed cleanup still leaves any written fields stamped at capture.
        }
      }

      Future<bool> writeRouteTouchPart(Future<bool> Function() write) async {
        if (!current()) {
          await discardPartialTouch();
          return false;
        }
        try {
          final written = await write();
          if (!written || !current()) {
            await discardPartialTouch();
            return false;
          }
        } catch (_) {
          await discardPartialTouch();
          return false;
        }
        return true;
      }

      if (!await writeRouteTouchPart(
        () => p.setInt(attributionCapturedAtKey, capturedAt),
      )) {
        return;
      }
      if (!await writeRouteTouchPart(
        () => p.setString(entryRouteKey, entryRoute),
      )) {
        return;
      }
      final measuredIntent = intents.contains(intent) ? intent : null;
      if (measuredIntent != null &&
          !await writeRouteTouchPart(
            () => p.setString(measuredIntentKey, measuredIntent),
          )) {
        return;
      }
      // Publish the scope last so readers see a route-only touch only after
      // its capture time and every route field were written successfully.
      await writeRouteTouchPart(
        () => p.setString('kubus_entry_attribution_scope_v2', desiredScope),
      );
      return;
    }
    await p.setString('kubus_entry_attribution_scope_v2',
        '${p.getString(OptionalAnalyticsConsent.prefsKey)}:$accountKey');
    if (!current()) {
      await clearAcquisitionAttribution(prefs: p);
      return;
    }
    if (hasLaunchAttribution) {
      // A replacement touch must not retain an optional creative/term from the
      // prior campaign, which would produce mixed structured attribution.
      for (final key in utmKeys) {
        if (normalizeUtmValue(params[key]) == null) {
          await p.remove('$_utmPrefix$key');
        }
      }
    } else {
      // No new touch to replace the stored one, so an expired touch is simply
      // gone. Doing this before the reads below keeps storage and the
      // expiry-aware getters telling the same story.
      await pruneExpiredAttribution(prefs: p);
    }
    for (final key in utmKeys) {
      final value = normalizeUtmValue(params[key]);
      if (value != null) {
        if (!current()) {
          await clearAcquisitionAttribution(prefs: p);
          return;
        }
        await p.setString('$_utmPrefix$key', value);
      }
    }

    // Stamp the touch so it can age out. Only a real campaign touch resets the
    // clock: ordinary in-app navigation never reaches here (capture reads the
    // frozen launch URL, not the live one), and a launch without UTMs must not
    // extend the previous campaign's window.
    if (hasLaunchAttribution) {
      await p.setInt(
        attributionCapturedAtKey,
        DateTime.now().toUtc().millisecondsSinceEpoch,
      );
    }

    // Keep the route and structured campaign fields as one attribution touch.
    // A later campaign URL is allowed to replace the stored UTM values, so its
    // landing route must replace the old route too. A navigation without UTMs
    // remains unable to overwrite the original landing surface.
    if (hasLaunchAttribution) {
      if (entryRoute != null && entryRoute.isNotEmpty) {
        await p.setString(entryRouteKey, entryRoute);
      } else {
        // A new campaign on an unlisted route replaces the whole touch. Do
        // not leave the previous campaign's allowlisted route beside it.
        await p.remove(entryRouteKey);
      }
      final measuredIntent = intents.contains(intent) ? intent : null;
      if (measuredIntent != null) {
        await p.setString(measuredIntentKey, measuredIntent);
      } else {
        await p.remove(measuredIntentKey);
      }
    }
    if (!current()) {
      await clearAcquisitionAttribution(prefs: p);
    }
  }

  /// The web address at this moment. Read it when the grant is observed and
  /// hand it on: everything after the grant waits, and the address may change.
  static Uri? get currentEntryUrl =>
      currentEntryUrlOverrideForTesting ?? (kIsWeb ? Uri.base : null);

  /// Capture the current web address after a fresh analytics grant.
  ///
  /// The frozen launch URL is intentionally ignored here: it may have been
  /// observed before permission or before the current account was active.
  /// The returned dimensions describe this app entry for its `app_entry`
  /// event. Tagged current URLs also replace the persisted acquisition touch;
  /// a bare URL can never refresh an earlier touch's clock.
  ///
  /// The address belongs to the grant it was read under. After a withdrawal and
  /// a new grant the older capture ends without a record, and the newer one
  /// waits for it, so the two never write into each other.
  static Future<Map<String, Object?>> captureAttributionAtConsent({
    Uri? currentUrl,
    SharedPreferences? prefs,
    String? expectedAccountKey,
    String? expectedRevision,
  }) {
    final uri = currentUrl ?? currentEntryUrl;
    final accountKey = expectedAccountKey ?? AccountIdentity.accountKey;
    final revision =
        expectedRevision ?? OptionalAnalyticsConsent.instance.revision;
    final capture = _consentCaptures.then(
      (_) => _captureAttributionAtConsent(
        uri: uri,
        prefs: prefs,
        accountKey: accountKey,
        grantRevision: revision,
      ),
    );
    _consentCaptures = capture.then<void>((_) {}, onError: (Object _) {});
    return capture;
  }

  static Future<void> _consentCaptures = Future<void>.value();

  static Future<Map<String, Object?>> _captureAttributionAtConsent({
    required Uri? uri,
    required SharedPreferences? prefs,
    required String accountKey,
    required String? grantRevision,
  }) async {
    if (AccountIdentity.accountKey != accountKey) {
      return const <String, Object?>{};
    }
    if (_privacySignalActive) return const <String, Object?>{};
    final consent = OptionalAnalyticsConsent.instance;
    bool sameGrant() =>
        grantRevision == null || consent.revision == grantRevision;
    if (!await consent.refresh() ||
        _privacySignalActive ||
        !consent.granted ||
        !sameGrant() ||
        AccountIdentity.accountKey != accountKey) {
      return const <String, Object?>{};
    }

    if (uri == null) return const <String, Object?>{};

    final entryRoute = normalizeEntryRoute(uri.path);
    final params = <String, String>{};
    for (final entry in uri.queryParameters.entries) {
      if (entry.key == 'mode' || entry.key == 'intent') {
        params[entry.key] = entry.value;
      } else if (utmKeys.contains(entry.key)) {
        final value = normalizeUtmValue(entry.value);
        if (value != null) params[entry.key] = value;
      }
    }
    final hasCurrentCampaignTags = utmKeys.any(
      (key) => normalizeUtmValue(params[key]) != null,
    );
    if (!hasCurrentCampaignTags) return const <String, Object?>{};
    final p = prefs ?? await SharedPreferences.getInstance();
    if (AccountIdentity.accountKey != accountKey ||
        !consent.granted ||
        !sameGrant() ||
        !OptionalAnalyticsConsent.hasStoredPermission(p)) {
      return const <String, Object?>{};
    }
    await _captureFromParams(
      params,
      prefs: p,
      entryRouteOverride: entryRoute,
      fromCurrentConsent: true,
      expectedAccountKey: accountKey,
      grantRevision: grantRevision,
    );
    if (_privacySignalActive ||
        !consent.granted ||
        !sameGrant() ||
        AccountIdentity.accountKey != accountKey) {
      return const <String, Object?>{};
    }

    final metadata = <String, Object?>{};
    for (final key in utmKeys) {
      final value = normalizeUtmValue(params[key]);
      if (value != null) metadata[key] = value;
    }
    final intent = (params['intent'] ?? '').trim().toLowerCase();
    if (intents.contains(intent)) metadata['entry_intent'] = intent;
    if (entryRoute != null) metadata['entry_route'] = entryRoute;
    if ((params['mode'] ?? '').trim().toLowerCase() == 'guest' ||
        intents.contains(intent)) {
      metadata['guest'] = true;
    }
    return metadata;
  }

  /// The route and tags eligible for the current launch's `app_entry` event.
  ///
  /// This deliberately reads only an entry snapshot made under the current
  /// consent revision and account. Persisted acquisition fields can continue
  /// to decorate later funnel events, but cannot bleed onto an unrelated bare
  /// app entry.
  static Map<String, Object?> appEntryMetadataSync(SharedPreferences prefs) {
    final consent = OptionalAnalyticsConsent.instance;
    if (_privacySignalActive ||
        !consent.granted ||
        !OptionalAnalyticsConsent.hasStoredPermission(prefs) ||
        _launchAttributionSuppressed ||
        _launchAccountKey != AccountIdentity.accountKey ||
        _launchRevisionFor(consent) != consent.revision ||
        !_isLaunchSnapshotAttributionFresh()) {
      return const <String, Object?>{};
    }

    final params = _launchSnapshot ?? const <String, String>{};
    final metadata = <String, Object?>{};
    for (final key in utmKeys) {
      final value = normalizeUtmValue(params[key]);
      if (value != null) metadata[key] = value;
    }
    final intent = (params['intent'] ?? '').trim().toLowerCase();
    if (intents.contains(intent)) metadata['entry_intent'] = intent;
    final route = (_entryRouteSnapshot ?? '').trim();
    if (route.isNotEmpty) metadata['entry_route'] = route;
    if ((params['mode'] ?? '').trim().toLowerCase() == 'guest' ||
        intents.contains(intent)) {
      metadata['guest'] = true;
    }
    return metadata;
  }

  /// When the stored acquisition touch was captured, if it was stamped.
  static DateTime? storedAttributionCapturedAt(SharedPreferences prefs) {
    try {
      final ms = prefs.getInt(attributionCapturedAtKey);
      if (ms == null || ms <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    } catch (_) {
      return null;
    }
  }

  /// Whether persisted attribution is still inside [attributionWindow].
  ///
  /// An unstamped touch reads as fresh: it is either a legacy install that
  /// predates the stamp or one written before [pruneExpiredAttribution] ran
  /// this launch, and dropping it on sight would silently discard live
  /// attribution on upgrade. Prune adopts it instead, which bounds it to one
  /// window from that point.
  ///
  /// A capture timestamp in the future means the device clock moved backwards,
  /// not that the touch is stale, so it also reads as fresh.
  static bool isStoredAttributionFreshSync(
    SharedPreferences prefs, {
    DateTime? now,
  }) {
    final capturedAt = storedAttributionCapturedAt(prefs);
    if (capturedAt == null) return true;
    final elapsed = (now ?? DateTime.now().toUtc()).difference(capturedAt);
    if (elapsed.isNegative) return true;
    return elapsed <= attributionWindow;
  }

  static bool _hasStoredAttribution(SharedPreferences prefs) {
    for (final key in utmKeys) {
      if (normalizeUtmValue(prefs.getString('$_utmPrefix$key')) != null) {
        return true;
      }
    }
    if ((prefs.getString(entryRouteKey) ?? '').isNotEmpty) return true;
    if ((prefs.getString(measuredIntentKey) ?? '').isNotEmpty) return true;
    return false;
  }

  /// Drops an acquisition touch that has aged past [attributionWindow], and
  /// stamps an unstamped one so it can age at all.
  ///
  /// Deliberately does not touch [guestModeKey]: guest mode is a UI mode that
  /// outlives any single campaign, not attribution.
  static Future<void> pruneExpiredAttribution({
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      if (!_hasStoredAttribution(p)) return;
      final scope =
          '${p.getString(OptionalAnalyticsConsent.prefsKey)}:${AccountIdentity.accountKey}';
      if (!OptionalAnalyticsConsent.hasStoredPermission(p) ||
          p.getString('kubus_entry_attribution_scope_v2') != scope) {
        await clearAcquisitionAttribution(prefs: p);
        return;
      }
      if (storedAttributionCapturedAt(p) == null) {
        await p.setInt(
          attributionCapturedAtKey,
          (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch,
        );
        return;
      }
      if (isStoredAttributionFreshSync(p, now: now)) return;
      await clearAcquisitionAttribution(
        prefs: p,
      );
    } catch (_) {
      // Attribution hygiene must never block startup.
    }
  }

  /// Removes the whole stored acquisition touch as one unit, so no field can
  /// outlive the campaign it belonged to.
  static Future<void> clearAcquisitionAttribution({
    SharedPreferences? prefs,
  }) async {
    await _clearAcquisitionAttribution(prefs: prefs);
  }

  static Future<void> _clearAcquisitionAttribution({
    SharedPreferences? prefs,
    bool preserveLaunchSnapshot = false,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (!preserveLaunchSnapshot && _launchSnapshot != null) {
      _launchSnapshot = Map<String, String>.unmodifiable({
        for (final entry in _launchSnapshot!.entries)
          if (!utmKeys.contains(entry.key)) entry.key: entry.value,
      });
    }
    Object? failure;
    for (final key in [
      ...utmKeys.map((key) => '$_utmPrefix$key'),
      entryRouteKey,
      measuredIntentKey,
      _obsoleteFunctionalIntentKey,
      attributionCapturedAtKey,
      'kubus_entry_attribution_scope_v2',
    ]) {
      try {
        if (key == _obsoleteFunctionalIntentKey && !p.containsKey(key)) {
          continue;
        }
        if (!await p.remove(key)) {
          failure ??= StateError('Campaign removal failed');
        }
      } catch (error) {
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
  }

  /// Landing route for this visitor, preferring the persisted first-touch value.
  ///
  /// The stored route belongs to the stored acquisition touch and expires with
  /// it.
  /// A frozen launch snapshot uses the same window, because an open web tab or
  /// suspended process can outlive the original acquisition touch.
  static String? entryRouteSync(SharedPreferences prefs) {
    final consent = OptionalAnalyticsConsent.instance;
    if (_privacySignalActive ||
        !consent.granted ||
        !OptionalAnalyticsConsent.hasStoredPermission(prefs)) {
      return null;
    }
    final storedScope =
        '${prefs.getString(OptionalAnalyticsConsent.prefsKey)}:${AccountIdentity.accountKey}';
    final storedHasFreshTouch =
        prefs.getString('kubus_entry_attribution_scope_v2') == storedScope &&
            _hasStoredAttribution(prefs) &&
            isStoredAttributionFreshSync(prefs);
    if (storedHasFreshTouch) {
      final stored = (prefs.getString(entryRouteKey) ?? '').trim();
      return stored.isEmpty ? null : stored;
    }
    final launchRevision = _launchRevisionFor(consent);
    if (_launchAttributionSuppressed ||
        launchRevision != consent.revision ||
        _launchAccountKey != AccountIdentity.accountKey) {
      return null;
    }
    if (!_isLaunchSnapshotAttributionFresh()) return null;
    final snapshot = (_entryRouteSnapshot ?? '').trim();
    return snapshot.isEmpty ? null : snapshot;
  }

  /// Whether the current session should be treated as a guest (skips the
  /// account/wallet/tutorial onboarding and lands on the map).
  static bool isGuestActiveSync(SharedPreferences prefs) {
    final mode = (_launchParams()['mode'] ?? '').trim().toLowerCase();
    if (mode == 'guest') return true;
    final intent = (_launchParams()['intent'] ?? '').trim().toLowerCase();
    if (intents.contains(intent)) return true;
    return prefs.getBool(guestModeKey) ?? false;
  }

  static Future<bool> isGuestActive({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    return isGuestActiveSync(p);
  }

  /// Marks a direct public discovery entry as guest-first even when it did not
  /// originate from a campaign URL. This keeps account and coach-mark
  /// onboarding dormant until the visitor attempts a protected action.
  static Future<void> activateGuestMode({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setBool(guestModeKey, true);
  }

  /// Entry intent authorized for optional measurement, scoped to the current
  /// consent receipt, account and seven-day acquisition touch. Functional
  /// routing comes from the launch URL and guest mode, not stored attribution.
  static String? measuredEntryIntentSync(SharedPreferences prefs) {
    final consent = OptionalAnalyticsConsent.instance;
    if (_privacySignalActive ||
        !consent.granted ||
        !OptionalAnalyticsConsent.hasStoredPermission(prefs)) {
      return null;
    }
    final scope =
        '${prefs.getString(OptionalAnalyticsConsent.prefsKey)}:${AccountIdentity.accountKey}';
    if (prefs.getString('kubus_entry_attribution_scope_v2') != scope ||
        !isStoredAttributionFreshSync(prefs)) {
      return null;
    }
    final stored = (prefs.getString(measuredIntentKey) ?? '').trim();
    return intents.contains(stored) ? stored : null;
  }

  static Map<String, String> entryUtmSync(SharedPreferences prefs) {
    final consent = OptionalAnalyticsConsent.instance;
    if (_privacySignalActive ||
        !consent.granted ||
        !OptionalAnalyticsConsent.hasStoredPermission(prefs)) {
      return {};
    }
    final scope =
        '${prefs.getString(OptionalAnalyticsConsent.prefsKey)}:${AccountIdentity.accountKey}';
    // A launch frozen before the stored choice loaded is bound to the choice
    // that was in effect when it first resolved: a returning visitor who had
    // consented qualifies; one who consented after landing does not.
    final launchRevision = _launchConsentPending
        ? consent.firstResolvedRevision
        : _launchConsentRevision;
    final params = launchRevision == consent.revision &&
            _launchAccountKey == AccountIdentity.accountKey
        ? _attributionLaunchParams()
        : const <String, String>{};
    final storedIsFresh =
        prefs.getString('kubus_entry_attribution_scope_v2') == scope &&
            isStoredAttributionFreshSync(prefs);
    final out = <String, String>{};
    for (final key in utmKeys) {
      // Prefer the persisted first-touch value; fall back to the live launch
      // URL so attribution is available even before captureFromLaunchUrl runs.
      // An expired touch is skipped entirely rather than field by field, so a
      // stale campaign can never blend into a live one.
      if (storedIsFresh) {
        final stored = normalizeUtmValue(prefs.getString('$_utmPrefix$key'));
        if (stored != null) {
          out[key] = stored;
          continue;
        }
      }
      final live = normalizeUtmValue(params[key]);
      if (live != null) out[key] = live;
    }
    return out;
  }

  /// Clear the guest flag once the visitor creates an account / completes
  /// onboarding, so subsequent launches use the normal returning-user flow.
  static Future<void> clearGuestMode({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.remove(guestModeKey);
  }
}
