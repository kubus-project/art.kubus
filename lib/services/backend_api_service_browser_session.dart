part of 'backend_api_service.dart';

// Web browser-session restoration (CONTRACT-BROWSER-SESSION-20261116).
//
// Web only: on native every function here returns at once and no browser-session
// endpoint is called. The bearer stays in this tab's memory (AuthCredentialStore
// web mode). The cookie is HttpOnly and held by the browser; this code never reads,
// stores or logs it. Persisted account hints remain hints, never authority.
//
// Waits are bounded for the user, never for the transport: a bounded caller stops
// waiting, but the browser request keeps the cross-tab lock until it settles, and
// a result that arrives after its caller stopped waiting is never adopted.

const String _browserSessionApiPath = '/api/auth/browser-session';
const Duration _browserSessionStartWait = Duration(seconds: 15);
// After a failed owed-logout attempt during restore, the next attempt waits.
const Duration _browserLogoutRetryBackoff = Duration(seconds: 30);

bool _browserSessionIsWebPlatform() => kIsWeb;

BrowserSessionController? _browserSessionFor(BackendApiService service) {
  if (!service._browserSessionIsWeb()) return null;
  return service._browserSessionController ??= BrowserSessionController(
    api: HttpBrowserSessionApi(
      client: createBrowserSessionHttpClient(),
      endpointUri: (endpoint) => service._buildApiUri(
        service.baseUrl,
        '$_browserSessionApiPath/$endpoint',
      ),
    ),
  );
}

String? _browserSessionTokenOf(Map<String, dynamic> body) {
  final token = _backendApiResponsePayload(body)['token'] ?? body['token'];
  if (token is! String) return null;
  final trimmed = token.trim();
  return trimmed.isEmpty ? null : trimmed;
}

bool _browserSessionIsBound(BackendApiService service) {
  final bound = service._browserBoundToken;
  return bound != null && (service._authToken ?? '').trim() == bound;
}

/// Whether [token] is a stronger bearer for the account that is signed in here
/// through the browser session, as when its own wallet signs. The browser
/// session then stays: the same person is still there after a reload.
bool _browserSessionServes(BackendApiService service, String? token) =>
    !service._browserCookieBelongsElsewhere &&
    service._sameAuthenticatedAccount(service._authToken, token) &&
    service._sameAuthenticatedAccount(service._browserBoundToken, token);

/// One cookie restore in flight in this tab. Callers share its browser request
/// and its single commit. Only a transport timeout abandons the flight.
/// A page leaving cancels its own wait.
class _BrowserRestoreFlight {
  _BrowserRestoreFlight(this.result, this.epoch);

  final int epoch;

  final Future<BrowserSessionResult> result;
  final retained = Completer<bool>();
  Future<bool>? adoption;
  void Function()? onConfirmationExpiry;
  bool abandoned = false;

  /// The epoch that the end of the start wait itself set, if it ended.
  int? epochAfterWait;
}

/// Runs [operation] for at most [wait]. The operation is never cancelled; only
/// the caller stops waiting. Returns null on timeout.
Future<T?> _browserSessionBounded<T>(Future<T> operation, Duration wait) async {
  try {
    return await operation.timeout(wait);
  } on TimeoutException {
    return null;
  }
}

/// The shared logout marker, in preferences: every tab of the origin sees it.
/// It holds no credential, only the fact that a revocation is owed.
class _PreferencesLogoutIntentStore implements BrowserSessionLogoutIntentStore {
  static const String _key = PreferenceKeys.browserSessionPendingLogoutV1;

  @override
  Future<bool> writePendingLogout({bool sharedMarkerWritten = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
      // Read back from storage, not from this tab's cache.
      await prefs.reload();
      return prefs.getBool(_key) == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> readDependsOnSharedMarker() async => false;

  @override
  Future<bool?> readPendingLogout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Another tab may have confirmed the revocation and removed the marker since
      // this tab's cache loaded. A stale cached marker must never authorize a logout.
      await prefs.reload();
      return prefs.getBool(_key) == true;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
      // Read back from storage, not from this tab's cache.
      await prefs.reload();
      return prefs.getBool(_key) == null;
    } catch (_) {
      return false;
    }
  }
}

// Shared, non-secret permission to try the HttpOnly cookie. The version bit
// survives a missing adoption record. Before changing the cookie, invalidate
// even an earlier successful adoption and verify the durable write. All writes
// run inside the cookie lock, including writes that outlive a caller deadline.
const _adoptionVersion = PreferenceKeys.browserSessionAdoptionStartedV1;
const _adopted = 'browser_session_adopted_v1';

Future<bool> _writeAdoption(bool adopted) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (!adopted && !await prefs.setBool(_adoptionVersion, true)) return false;
    if (!await prefs.setBool(_adopted, adopted)) return false;
    await prefs.reload();
    return prefs.getBool(_adoptionVersion) == true &&
        prefs.getBool(_adopted) == adopted;
  } catch (_) {
    return false;
  }
}

/// Gives back the one restore of a pre-update session after an answer that
/// refused it before the server looked at the cookie. Runs in the cookie lock.
Future<void> _reopenAdoption() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_adopted);
    await prefs.remove(_adoptionVersion);
  } catch (_) {
    // It stays consumed: the person signs in once.
  }
}

enum _LogoutIntentState { none, owed, unreadable }

BrowserSessionLogoutIntentStore _sharedLogoutStore(BackendApiService service) =>
    service._browserLogoutPrimaryStore ??= _PreferencesLogoutIntentStore();

BrowserSessionLogoutIntentStore _tabLogoutStore(BackendApiService service) =>
    service._browserLogoutFallbackStore ??=
        createBrowserSessionLogoutIntentStore();

/// A platform store may never answer. Each step has its own deadline, so
/// the other store and a required revocation still get their turn.
Future<bool?> _markerStep(
    BackendApiService service, Future<bool?> Function() step) async {
  try {
    return await step().timeout(service._browserSessionOperationWait);
  } catch (_) {
    return null;
  }
}

Future<bool> _writeLogoutIntent(BackendApiService service) async {
  final generation = service._browserLogoutIntentSeq;
  Future<bool?> write(Future<bool> Function() save) {
    final pending = Object();
    service._browserMarkerWrites.add(pending);
    return _markerStep(
        service,
        () => Future.sync(save).whenComplete(() {
              service._browserMarkerWrites.remove(pending);
            }));
  }

  final primary = _sharedLogoutStore(service);
  final shared = await write(() => primary.writePendingLogout());
  // A failed rewrite must not turn a dependent tab marker into authority
  // to revoke a new cookie after a different tab clears the shared marker.
  final depends = shared == true ||
      await _markerStep(service, primary.readPendingLogout) == true;
  if (generation != service._browserLogoutIntentSeq) return false;
  final tab = await write(() => _tabLogoutStore(service)
      .writePendingLogout(sharedMarkerWritten: depends));
  final durable = shared == true || tab == true;
  if (generation == service._browserLogoutIntentSeq) {
    service._browserLogoutIntentUnwritten = !durable;
  }
  return shared != null && tab != null && durable;
}

Future<bool> _clearLogoutIntent(BackendApiService service) async {
  final cleared = await Future.wait([
    _markerStep(service, _sharedLogoutStore(service).clear),
    _markerStep(service, _tabLogoutStore(service).clear),
  ]);
  return cleared.every((result) => result == true);
}

/// Whether a logout is owed. The shared marker makes it owed. A tab marker does
/// too, unless it was written alongside a shared marker that is now gone (stale).
/// An unreadable shared store is unreadable, which never authorizes a restore.
Future<_LogoutIntentState> _readLogoutIntent(BackendApiService service) async {
  final shared =
      await _markerStep(service, _sharedLogoutStore(service).readPendingLogout);
  if (shared == true) return _LogoutIntentState.owed;
  final tabStore = _tabLogoutStore(service);
  final tab = await _markerStep(service, tabStore.readPendingLogout);
  if (tab == null) return _LogoutIntentState.unreadable;
  if (tab == true) {
    final dependent =
        await _markerStep(service, tabStore.readDependsOnSharedMarker);
    if (dependent == null) return _LogoutIntentState.unreadable;
    if (!dependent) {
      return _LogoutIntentState.owed;
    }
    // Written alongside a shared marker that is gone: another tab confirmed
    // the revocation, so this marker is stale. Acting on it would revoke
    // whatever account that tab signed in since.
    if (shared == false) {
      await _markerStep(service, tabStore.clear);
      return _LogoutIntentState.none;
    }
    // Shared unreadable: no verdict, so neither owed nor cleared.
  }
  if (shared == null) return _LogoutIntentState.unreadable;
  return _LogoutIntentState.none;
}

/// Web, before a sign-in that does not start a browser session (wallet, Google,
/// passkey, registration) commits its bearer: revokes the browser session, so a
/// reload cannot restore an earlier email account. Sends /logout only (cookie
/// only, no bearer); never /issue or /restore. The request is bounded:
/// new sign-in proceeds only after confirmed revocation or a disabled endpoint
/// with no active session-bound bearer. A response without a bearer is no
/// sign-in and revokes nothing.
Future<bool> _browserSessionEndForSignIn(
  BackendApiService service,
  Map<String, dynamic> body,
  AuthAttempt attempt,
) async {
  attempt.check();
  if (_browserSessionFor(service) == null) return false;
  if (_browserSessionTokenOf(body) == null) return false;
  final end = await service._endBrowserSessionForLogout(
      requireConfirmation: true, owner: attempt);
  if (!end.revoked) {
    throw StateError('Could not end the previous browser session');
  }
  attempt.check();
  return !end.disabled;
}

/// Web, after a successful email login: exchanges the login token for a
/// session-bound bearer. Returns the body to commit. When no session starts the
/// login body is returned unchanged, so the login token stays this tab's bearer
/// (signed in for this tab only; nothing is restored after a reload).
Future<Map<String, dynamic>> _browserSessionIssueAfterEmailLogin(
  BackendApiService service,
  Map<String, dynamic> loginBody,
  AuthAttempt attempt,
) async {
  final controller = _browserSessionFor(service);
  final loginToken = _browserSessionTokenOf(loginBody);
  if (controller == null || loginToken == null) return loginBody;
  // A disabled endpoint permits a tab-only login. Never replace the
  // cookie while its previous family's revocation is still owed.
  if (!await _browserSessionEndForSignIn(service, loginBody, attempt)) {
    return loginBody;
  }
  attempt.check();
  final generation = service._browserLogoutIntentSeq;
  bool ownsCookie() => generation == service._browserLogoutIntentSeq;
  // A new sign-in ends any block left by an earlier sign-out or refusal.
  service._browserRestoreBlocked = false;
  service._browserSessionRestoreUnavailable = false;

  final keep = attempt._keepIssue = Completer<bool>();
  attempt._issuedGeneration = generation;
  final result = await _browserSessionBounded(
    controller.issue(
      loginToken: loginToken,
      allowed: () =>
          ownsCookie() && attempt.current && attempt._keepIssue == keep,
      retained: keep.future,
      prepareIssue: () => _writeAdoption(false),
      onAdopted: () async {
        await _writeAdoption(true);
      },
      onRevoked: (result) async {
        await _settleLogoutIntent(service, generation, result);
      },
    ),
    service._browserSessionOperationWait,
  );
  if (!ownsCookie() || !attempt._ownsSession) {
    throw const ConfirmationExpiredException();
  }
  if (result == null || !attempt.current) {
    throw StateError('Browser session start did not settle');
  }
  final payload = result.payload;
  final issuedToken = payload == null ? null : _browserSessionTokenOf(payload);
  if (!result.isSuccess || payload == null || issuedToken == null) {
    if (result.isSuccess) throw StateError('Missing browser credential');
    attempt._issuedGeneration = null;
    await _browserSessionEndForSignIn(service, loginBody, attempt);
    return loginBody;
  }
  return <String, dynamic>{...loginBody, 'data': payload};
}

/// The restore flight for this tab, joining the one in flight when present.
_BrowserRestoreFlight _browserSessionRestoreFlight(BackendApiService service) {
  final existing = service._browserRestoreFlight;
  if (existing != null) return existing;
  final controller = _browserSessionFor(service);
  final epoch = service.authSessionEpoch;
  var migrating = false;
  late final _BrowserRestoreFlight flight;
  final result = controller == null
      ? Future<BrowserSessionResult>.value(
          BrowserSessionResult.failure(BrowserSessionOutcome.disabled),
        )
      : controller.restore(
          canRestore: () async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.reload();
            if (prefs.containsKey(_adoptionVersion) ||
                prefs.containsKey(_adopted)) {
              return prefs.getBool(_adoptionVersion) == true &&
                  prefs.getBool(_adopted) == true;
            }
            // Only a browser untouched by this protocol can carry a live
            // pre-update session. Consume that exception before dispatch.
            migrating = await _writeAdoption(false);
            return migrating;
          },
          afterRestore: () async {
            if (migrating && await flight.retained.future) {
              await _writeAdoption(true);
            }
          },
          afterRefusal: (refusal) async {
            // Without an answer the cookie may already have been rotated. An
            // answer after the wait still counts, a sign-out since does not.
            final status = refusal.statusCode;
            if (migrating &&
                service.authSessionEpoch == (flight.epochAfterWait ?? epoch) &&
                (status == 429 || status == 503)) {
              await _reopenAdoption();
            }
          },
          // A queued issue can leave a newly owed logout behind it.
          sharedMarkerClear: () async =>
              await _markerStep(
                  service, _sharedLogoutStore(service).readPendingLogout) ==
              false,
          allowed: () =>
              service.authSessionEpoch == epoch &&
              !service._browserRestoreBlocked);
  flight = _BrowserRestoreFlight(result, epoch);
  service._browserRestoreFlight = flight;
  return flight;
}

/// Frees the flight slot, but only while it still holds [flight].
void _releaseBrowserRestoreFlight(
  BackendApiService service,
  _BrowserRestoreFlight flight,
) {
  if (!flight.retained.isCompleted) flight.retained.complete(false);
  if (identical(service._browserRestoreFlight, flight)) {
    service._browserRestoreFlight = null;
  }
}

/// Restores the browser session for one caller. The caller waits at most the
/// restore bound. The flight commits its bearer once, and the slot stays
/// claimed until that commit settles, so a caller that starts during the commit
/// joins it instead of making a second restore. Every caller then checks the
/// restored identity against its own expectation, and against the current
/// bearer, before it reports success.
Future<bool> _browserSessionRestoreOnce(
  BackendApiService service, {
  String? expectedBrowserSessionToken,
}) async {
  final waiter = AuthAttempt._active;
  waiter?.check();
  final flight =
      AuthAttempt.announce(() => _browserSessionRestoreFlight(service));
  if (waiter != null && waiter.confirming) {
    // The flight may have started on another page. Check this confirmation
    // in its own route zone, before clearing the expired session closes it.
    flight.onConfirmationExpiry = Zone.current.bindCallback(() {
      if (waiter.current && waiter.confirming) waiter.requestSignIn();
    });
  }
  final restored = await AuthAttempt.announce(() => _restoreForSession(
      service, flight,
      expectedBrowserSessionToken: expectedBrowserSessionToken));
  return restored && waiter?.current != false;
}

Future<bool> _restoreForSession(
  BackendApiService service,
  _BrowserRestoreFlight flight, {
  String? expectedBrowserSessionToken,
}) async {
  final epoch = flight.epoch;
  final result = await _browserSessionBounded(
    flight.result,
    service._browserSessionRestoreWait,
  );
  if (result == null) {
    // Stop waiting: the late result is never adopted. The cookie may have been
    // rotated, so the tab does not replay the restore and shows a settled state.
    flight.abandoned = true;
    _releaseBrowserRestoreFlight(service, flight);
    await _browserSessionHandleRefusal(
      service,
      const BrowserSessionResult.unavailable(),
      expectedEpoch: epoch,
    );
    return false;
  }
  if (!result.isSuccess) {
    _releaseBrowserRestoreFlight(service, flight);
    await _browserSessionHandleRefusal(service, result,
        expectedEpoch: epoch,
        onExpiry: flight.abandoned ? null : flight.onConfirmationExpiry);
    return false;
  }
  final body = result.body;
  final restoredToken = body == null ? null : _browserSessionTokenOf(body);
  if (body == null || restoredToken == null) {
    _releaseBrowserRestoreFlight(service, flight);
    return false;
  }
  final expected = expectedBrowserSessionToken;
  if (expected != null &&
      !_browserSessionSameIdentity(service, expected, restoredToken)) {
    _releaseBrowserRestoreFlight(service, flight);
    await _browserSessionRejectMismatchedRestore(
      service,
      expected,
      expectedEpoch: epoch,
    );
    return false;
  }
  if (flight.abandoned) {
    _releaseBrowserRestoreFlight(service, flight);
    return false;
  }
  try {
    final adopted = await (flight.adoption ??= _browserSessionAdopt(
      service,
      body,
      expectedEpoch: epoch,
    ));
    if (!adopted ||
        flight.abandoned ||
        service.authSessionEpoch != epoch + 1 ||
        service.getAuthToken() != restoredToken) {
      return false;
    }
    if (!flight.retained.isCompleted) flight.retained.complete(true);
    if (expected == null) return true;
    // Joined flights adopt once; a later account change must still refuse this one.
    return _browserSessionSameIdentity(
      service,
      expected,
      (service._authToken ?? '').trim(),
    );
  } finally {
    _releaseBrowserRestoreFlight(service, flight);
  }
}

bool _browserSessionSameIdentity(
  BackendApiService service,
  String expectedToken,
  String restoredToken,
) {
  final expected = service._tryDecodeJwtPayload(expectedToken);
  final restored = service._tryDecodeJwtPayload(restoredToken);
  final expectedId = expected?['id'];
  final expectedFamily = expected?['bsid'];
  return expectedId != null &&
      expectedFamily is String &&
      expectedFamily.isNotEmpty &&
      restored?['id'] == expectedId &&
      restored?['bsid'] == expectedFamily;
}

Future<void> _browserSessionRejectMismatchedRestore(
  BackendApiService service,
  String expectedToken, {
  required int expectedEpoch,
}) async {
  if (expectedEpoch != service._authSessionEpoch) return;
  service._browserRestoreBlocked = true;
  service._browserSessionRestoreUnavailable = true;
  service._browserRestoreRetryAt = null;
  service._browserCookieBelongsElsewhere = true;
  if ((service._authToken ?? '').trim() == expectedToken) {
    // Remove this tab's stale identity only. The cookie may belong to a newer
    // account in another tab, so never call the cookie-only logout here.
    service._browserEndedToken = expectedToken;
    try {
      await service.clearAuth();
    } catch (_) {
      // Browser-session cleanup continues if local auth clearing fails.
    }
  }
}

/// Commits a restored or issued session exactly as the email sign-in does, then
/// records the bearer as session-bound.
Future<bool> _browserSessionAdopt(
  BackendApiService service,
  Map<String, dynamic> body, {
  required int expectedEpoch,
}) async {
  final token = _browserSessionTokenOf(body);
  if (token == null) return false;
  try {
    final renewal =
        _browserSessionSameIdentity(service, service._authToken ?? '', token);
    final sessionEpoch = await service._commitAuthSession(
      token,
      expectedEpoch: expectedEpoch,
      renewal: renewal,
    );
    if (sessionEpoch != service.authSessionEpoch) return false;
    service._browserBoundToken = token;
    service._browserRestoreBlocked = false;
    service._browserSessionRestoreUnavailable = false;
    service._browserRestoreRetryAt = null;
    if (!renewal) {
      _rememberSignIn(service, body, AuthSignInMethod.email, sessionEpoch);
    }
    return true;
  } catch (_) {
    // The session ended while the restore was in flight; nothing was committed.
    return false;
  }
}

Future<void> _browserSessionHandleRefusal(
  BackendApiService service,
  BrowserSessionResult result, {
  required int expectedEpoch,
  void Function()? onExpiry,
}) async {
  if (expectedEpoch != service._authSessionEpoch) return;
  switch (result.outcome) {
    case BrowserSessionOutcome.unavailable:
    case BrowserSessionOutcome.rateLimited:
      // A transport failure may have lost a successful rotation response.
      // Do not replay it automatically; expose a settled recovery state and
      // require an explicit sign-in flow, which revokes before changing account.
      service._browserRestoreBlocked = true;
      service._browserSessionRestoreUnavailable = true;
      service._browserRestoreRetryAt = null;
    case BrowserSessionOutcome.invalid:
      // Expired, revoked, replayed or closed: the server ended the session.
      service._browserRestoreBlocked = true;
      if (expectedEpoch == service._authSessionEpoch &&
          _browserSessionIsBound(service)) {
        service._browserEndedToken = service._browserBoundToken;
        service._browserBoundToken = null;
        onExpiry?.call();
        // requestSignIn already cleared a live confirmation synchronously.
        if (expectedEpoch == service._authSessionEpoch) {
          await service.clearAuth();
        }
      }
    case BrowserSessionOutcome.success:
    case BrowserSessionOutcome.disabled:
    case BrowserSessionOutcome.notEligible:
    case BrowserSessionOutcome.rejected:
      service._browserRestoreBlocked = true;
  }
}

/// `restoreExistingSession` with no usable bearer in this tab: one restore per
/// settled outcome. Blocked after a refusal, backed off after a transient failure.
/// A logout owed to the server is settled first, and never followed by a restore.
Future<bool> _browserSessionRestoreIfDue(
  BackendApiService service, {
  String? expectedBrowserSessionToken,
}) async {
  if (_browserSessionFor(service) == null) return false;
  // A marker that could not be written is retried once per decision.
  final epoch = service.authSessionEpoch;
  final owner = AuthAttempt._active;
  owner?.check();
  if (service._browserLogoutIntentUnwritten) {
    await _writeLogoutIntent(service);
  }
  if (epoch != service.authSessionEpoch) return false;
  final retryAt = service._browserRestoreRetryAt;
  final backingOff = retryAt != null && DateTime.now().isBefore(retryAt);
  final intent = await _readLogoutIntent(service);
  if (epoch != service.authSessionEpoch) return false;
  owner?.check();
  switch (intent) {
    case _LogoutIntentState.owed:
      if (owner?.confirming == true) return false;
      // A revocation is owed: settle it (bounded) and restore nothing. A blocked
      // tab still settles it, but not on every request: a failed attempt backs
      // off, so the owed revocation never becomes a wait on each call.
      if (backingOff) return false;
      final end = await AuthAttempt.announce(() =>
          service._endBrowserSessionForLogout(
              requireConfirmation: false, retryOwed: true));
      if (epoch != service.authSessionEpoch) return false;
      if (!end.revoked) {
        service._browserSessionRestoreUnavailable = true;
      }
      // A feature that is off (404) keeps the marker owed for re-enable and is
      // not a revocation, so it backs off like a failed attempt. Otherwise every
      // request without a bearer would POST /logout again.
      if (!end.revoked || end.disabled) {
        service._browserRestoreRetryAt =
            DateTime.now().add(_browserLogoutRetryBackoff);
      }
      return false;
    case _LogoutIntentState.unreadable:
      // Storage uncertainty never authorizes restoring a browser cookie.
      service._browserRestoreBlocked = true;
      service._browserSessionRestoreUnavailable = true;
      return false;
    case _LogoutIntentState.none:
      break;
  }
  if (service._browserRestoreBlocked) return false;
  if (backingOff) return false;
  return _browserSessionRestoreOnce(
    service,
    expectedBrowserSessionToken: expectedBrowserSessionToken,
  );
}

/// A 401 for the bearer this request sent. Returns true when the request should
/// be retried once with a current bearer. Only a session-bound bearer is
/// restored; any other rejection keeps the existing re-auth path.
Future<bool> _browserSessionRecoverRejectedBearer(
  BackendApiService service,
  String? sentAuthorization,
) async {
  if (_browserSessionFor(service) == null) return false;
  final sent =
      (sentAuthorization ?? '').replaceFirst(RegExp(r'^Bearer\s+'), '').trim();
  final current = (service._authToken ?? '').trim();
  if (sent.isEmpty || current.isEmpty) return false;
  final sentClaims = service._tryDecodeJwtPayload(sent);
  final currentClaims = service._tryDecodeJwtPayload(current);
  if (sentClaims == null ||
      currentClaims == null ||
      sentClaims['bsid'] == null ||
      sentClaims['bsid'] != currentClaims['bsid'] ||
      sentClaims['id'] == null ||
      sentClaims['id'] != currentClaims['id'] ||
      current != service._browserBoundToken) {
    return false;
  }
  // Only a token rotation within the same bound family may retry. A 401 is
  // produced before protected route execution, so the original operation was
  // not accepted; unrelated credential changes are never replayed.
  if (sent != current) return true;
  // The restore is checked against the originating account and family, before
  // it is committed or retried. A different account is refused, never replayed.
  // A blocked tab, or a logout still owed to the server, never restores here.
  if (service._browserRestoreBlocked) return false;
  if (await _readLogoutIntent(service) != _LogoutIntentState.none) return false;
  if (service._browserRestoreBlocked ||
      service._authToken != sent ||
      !_browserSessionIsBound(service)) {
    return false;
  }
  return _browserSessionRestoreOnce(
    service,
    expectedBrowserSessionToken: sent,
  );
}

void _debugSetBrowserSession(
  BackendApiService service,
  BrowserSessionController? controller,
  bool Function()? isWeb,
) {
  service._browserSessionController = controller;
  service._browserSessionIsWeb = isWeb ?? _browserSessionIsWebPlatform;
  service._browserRestoreFlight = null;
  service._browserBoundToken = null;
  service._browserRestoreRetryAt = null;
  service._browserRestoreBlocked = false;
  service._browserCookieBelongsElsewhere = false;
  service._browserSessionRestoreUnavailable = false;
  service._browserSessionRestoreWait = const Duration(seconds: 15);
  service._browserSessionOperationWait = const Duration(seconds: 5);
  service._browserLogoutPrimaryStore = null;
  service._browserLogoutFallbackStore = null;
  service._browserLogoutIntentSeq = 0;
  service._browserMarkerWrites.clear();
  service._browserLogoutIntentUnwritten = false;
  service._browserLogoutUnconfirmed = false;
}

extension BackendApiBrowserSession on BackendApiService {
  /// Web: settles a browser-session restore before the first routing decision so
  /// a slow response is not mistaken for a guest session. A timed-out or
  /// ambiguous result is shown as unavailable and cannot be silently replayed.
  /// Resolves to false on native or a settled refusal.
  Future<bool> restoreBrowserSessionForStart({
    Duration waitLimit = _browserSessionStartWait,
  }) async {
    if (_browserSessionFor(this) == null) return false;
    final epoch = _authSessionEpoch;
    final restore = restoreExistingSession(allowRefresh: false);
    try {
      return await restore.timeout(waitLimit);
    } on TimeoutException {
      // Only this flight's own commit can advance its epoch once. A later
      // login or logout owns the tab even if our adoption is still pending.
      final flight = _browserRestoreFlight;
      if (_authSessionEpoch != epoch &&
          (flight?.epoch != epoch ||
              flight?.adoption == null ||
              _authSessionEpoch != epoch + 1)) {
        return false;
      }
      // Future.timeout does not cancel the browser request. Keep its
      // cross-tab lock held, abandon the flight so a late result cannot adopt,
      // and let the unavailable UI route to sign-in. Sign-in waits behind the
      // same lock.
      _browserRestoreFlight?.abandoned = true;
      _browserRestoreBlocked = true;
      _browserSessionRestoreUnavailable = true;
      _browserRestoreRetryAt = null;
      _authSessionEpoch += 1;
      flight?.epochAfterWait = _authSessionEpoch;
      _sessionStartEpoch = _authSessionEpoch;
      AuthAttempt.announce(() => _epochChanges.value = _authSessionEpoch);
      return false;
    } catch (_) {
      if (_authSessionEpoch != epoch) return false;
      _browserRestoreBlocked = true;
      _browserSessionRestoreUnavailable = true;
      return false;
    }
  }

  /// Sign-out, web only: persists the logout intent and revokes the browser
  /// session. Resolves within the operation bound. Returns true only for a
  /// confirmed revocation (or a feature that is off with no bound bearer). When
  /// the revocation has not settled, the intent stays owed and the late result
  /// is recorded when it arrives; it never claims the server operation was
  /// cancelled.
  Future<bool> endBrowserSessionForLogout({
    bool requireConfirmation = false,
  }) async =>
      (await _endBrowserSessionForLogout(
        requireConfirmation: requireConfirmation,
      ))
          .revoked;

  /// [endBrowserSessionForLogout], also reporting whether the feature is off on
  /// the server (`disabled`). A disabled feature is not a revocation.
  Future<({bool revoked, bool disabled})> _endBrowserSessionForLogout({
    required bool requireConfirmation,
    bool retryOwed = false,
    AuthAttempt? owner,
  }) async {
    owner?.check();
    final controller = _browserSessionFor(this);
    if (controller == null) return (revoked: true, disabled: false);
    // The intent is written before the revocation starts, so a reload or another
    // tab sees it owed. Only the newest intent may clear the markers.
    final generation = ++_browserLogoutIntentSeq;
    final epoch = _authSessionEpoch;
    // Never recreate an old intent while another tab settles it.
    final recorded = retryOwed ||
        ((owner == null || _browserMarkerWrites.isEmpty) &&
            await _writeLogoutIntent(this));
    bool allowed() =>
        generation == _browserLogoutIntentSeq && (owner?.current ?? true);
    if (owner == null && !allowed()) return (revoked: false, disabled: false);
    if (!allowed() || (owner != null && !recorded)) {
      // The marker can predate this attempt. Only settlement can remove it.
      if (generation == _browserLogoutIntentSeq) {
        _browserLogoutUnconfirmed = true;
      }
      if (allowed()) throw StateError('Browser session storage unavailable');
      throw const ConfirmationExpiredException();
    }
    if (!requireConfirmation) {
      _browserRestoreBlocked = true;
      _browserRestoreRetryAt = null;
      _browserBoundToken = null;
    }
    // The revocation holds the cross-tab lock until it settles, so a late issue
    // or restore response cannot set a cookie after logout returns.
    final settled = controller
        .logout(
          allowed: allowed,
          beforeLogout: () async {
            // A failed storage write must never suppress server revocation.
            await _writeAdoption(false);
          },
          stillOwed: retryOwed
              ? () async =>
                  await _readLogoutIntent(this) == _LogoutIntentState.owed
              : null,
        )
        .then((result) => _settleLogoutIntent(this, generation, result));
    final result = await _browserSessionBounded(
          settled,
          _browserSessionOperationWait,
        ) ??
        const BrowserSessionResult.unavailable();
    if (!allowed()) {
      if (owner == null) return (revoked: false, disabled: false);
      throw const ConfirmationExpiredException();
    }
    if (!_logoutConfirmed(result) &&
        result.outcome != BrowserSessionOutcome.disabled &&
        generation == _browserLogoutIntentSeq) {
      // Unsettled or refused: the revocation stays owed, and the tab says so.
      _browserLogoutUnconfirmed = true;
    }
    final disabled = result.outcome == BrowserSessionOutcome.disabled;
    final legacyDisabled = disabled && !_browserSessionIsBound(this);
    final revoked = _logoutConfirmed(result) || legacyDisabled;
    if (requireConfirmation && !revoked) {
      return (revoked: false, disabled: disabled);
    }
    if (_authSessionEpoch == epoch) {
      _browserRestoreBlocked = true;
      _browserRestoreRetryAt = null;
      _browserBoundToken = null;
    }
    return (revoked: revoked, disabled: disabled);
  }

  /// Explicit Retry after an accepted bind. Only this bound family can
  /// replace the walletless bearer, even if the cookie changed in another tab.
  Future<bool> renewBrowserSessionAfterWalletLink() async {
    final token = _browserBoundToken;
    final epoch = _authSessionEpoch;
    if (token == null ||
        !_browserSessionIsBound(this) ||
        _browserCookieBelongsElsewhere ||
        _browserLogoutIntentUnwritten ||
        _browserLogoutUnconfirmed ||
        await _readLogoutIntent(this) != _LogoutIntentState.none ||
        epoch != _authSessionEpoch ||
        token != _browserBoundToken) {
      return false;
    }
    AuthAttempt.active?.check();
    _browserRestoreBlocked = false;
    return _browserSessionRestoreOnce(this, expectedBrowserSessionToken: token);
  }

  /// True while this tab's bearer was issued or restored by a browser session.
  bool get browserSessionBearerActive => _browserSessionIsBound(this);

  /// Startup settled without proving the cookie session. The caller may show a
  /// recoverable sign-in prompt; automatic restore is blocked for this tab.
  bool get browserSessionRestoreUnavailable =>
      _browserSessionRestoreUnavailable;

  /// True while a logout is owed to the server and has not been confirmed. The
  /// tab must say so; it must not present the session as ended.
  bool get browserSessionLogoutUnresolved => _browserLogoutUnconfirmed;

  /// Test seam: installs a controller and whether this build counts as web.
  @visibleForTesting
  void debugSetBrowserSessionForTesting(
    BrowserSessionController? controller, {
    bool Function()? isWeb,
  }) {
    _debugSetBrowserSession(this, controller, isWeb);
  }

  /// Test seam: bounds for restore and for sign-in, logout and issue waits.
  @visibleForTesting
  void debugSetBrowserSessionWaitsForTesting({
    Duration? restore,
    Duration? operation,
  }) {
    _browserSessionRestoreWait = restore ?? _browserSessionRestoreWait;
    _browserSessionOperationWait = operation ?? _browserSessionOperationWait;
  }

  /// Test seam: the shared marker and the tab-scoped fallback. Null restores
  /// the defaults.
  @visibleForTesting
  void debugSetBrowserSessionLogoutIntentStoresForTesting({
    BrowserSessionLogoutIntentStore? primary,
    BrowserSessionLogoutIntentStore? fallback,
  }) {
    _browserLogoutPrimaryStore = primary;
    _browserLogoutFallbackStore = fallback;
  }

  /// Test seam: a page reload. Tab memory is lost; the stores, which model
  /// shared and tab-session storage, keep what they hold.
  @visibleForTesting
  void debugSimulateTabReloadForTesting() {
    _authToken = null;
    _credentialTargetToken = null;
    _browserBoundToken = null;
    _browserRestoreFlight = null;
    _browserRestoreRetryAt = null;
    _browserRestoreBlocked = false;
    _browserSessionRestoreUnavailable = false;
    _browserLogoutIntentUnwritten = false;
    _browserLogoutUnconfirmed = false;
    _browserMarkerWrites.clear();
  }
}

// A generic 401 cannot distinguish a refusal from an absent family.
bool _logoutConfirmed(BrowserSessionResult result) =>
    result.isSuccess ||
    (result.outcome == BrowserSessionOutcome.invalid &&
        result.statusCode == 401 &&
        result.errorCode == 'BROWSER_SESSION_INVALID');

/// Runs when a revocation settles, whether or not a caller still waits. A
/// confirmed revocation of the newest intent clears the markers. A failed one
/// keeps the logout unconfirmed. Older intents never change either state.
Future<BrowserSessionResult> _settleLogoutIntent(
  BackendApiService service,
  int generation,
  BrowserSessionResult result,
) async {
  final newest = generation == service._browserLogoutIntentSeq;
  if (_logoutConfirmed(result)) {
    if (newest) {
      service._browserLogoutUnconfirmed = false;
      // Checked synchronously above: any newer intent is issued after this
      // clear, so its marker survives it.
      if (!await _clearLogoutIntent(service)) {
        return const BrowserSessionResult.unavailable();
      }
      if (generation == service._browserLogoutIntentSeq) {
        service._browserLogoutIntentUnwritten = false;
      }
    }
  } else if (newest && result.outcome != BrowserSessionOutcome.disabled) {
    // A disabled feature leaves the marker for re-enable and cannot restore.
    service._browserLogoutUnconfirmed = true;
  }
  return result;
}
