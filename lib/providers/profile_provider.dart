import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' as foundation;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../config/config.dart';
import '../models/message.dart' show isSameAccountActor;
import '../models/user_profile.dart';
import '../models/user_persona.dart';
import '../services/account_identity.dart';
import '../services/account_cache_store.dart';
import '../services/backend_api_service.dart';
import '../services/stats_api_service.dart';
import '../models/user.dart';
import '../services/user_service.dart';
import '../services/profile_package_mutation_tracker.dart';
import '../services/event_bus.dart';
import '../utils/usable_public_profile.dart';
import '../utils/media_url_resolver.dart';
import '../utils/profile_media_ref_utils.dart';
import '../utils/wallet_utils.dart';
import '../utils/kubus_count_format.dart';
import 'wallet_provider.dart';

/// A profile request that failed on the backend (or before a usable URL came
/// back). [errorCode] is the machine-readable reason from the response body or
/// the upload quota; UI maps it to a specific message instead of a generic one.
class ProfileRequestFailure implements Exception {
  const ProfileRequestFailure({this.errorCode, this.statusCode, this.cause});

  final String? errorCode;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() =>
      'ProfileRequestFailure(errorCode: ${errorCode ?? 'unknown'}, '
      'statusCode: ${statusCode ?? 'none'}, cause: $cause)';
}

class ProfileOperationCancelled implements Exception {
  const ProfileOperationCancelled();
}

/// Reduces any thrown request error to a [ProfileRequestFailure].
ProfileRequestFailure profileRequestFailureFrom(Object error) {
  if (error is ProfileRequestFailure) return error;
  if (error is UploadRateLimitedException) {
    return ProfileRequestFailure(
      errorCode: error.errorCode ?? 'RATE_LIMITED',
      statusCode: 429,
      cause: error,
    );
  }
  if (error is BackendApiRequestException) {
    return ProfileRequestFailure(
      errorCode: _profileErrorCodeFromBody(error.body),
      statusCode: error.statusCode,
      cause: error,
    );
  }
  return ProfileRequestFailure(cause: error);
}

String? _profileErrorCodeFromBody(String? body) {
  final raw = (body ?? '').trim();
  if (!raw.startsWith('{')) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final code =
        (decoded['errorCode'] ?? decoded['error_code'] ?? '').toString().trim();
    return code.isEmpty ? null : code;
  } catch (_) {
    return null;
  }
}

class ProfileProvider extends foundation.ChangeNotifier {
  /// The held profile: the last one loaded or set. It is not the signed-in
  /// account: a session ended elsewhere leaves the stored wallet's profile here
  /// with nothing behind it. Read it through [currentUser] (gated by
  /// [isSignedIn]) or, for restore and auth flows only, [heldProfile].
  UserProfile? _currentUser;
  bool _isLoading = false;
  String? _error;

  // Real data from backend
  int _collectionsCount = 0;
  int _realFollowersCount = 0;
  int _realFollowingCount = 0;
  int _realPostsCount = 0;
  Map<String, int> _knownProfileStats = const <String, int>{};
  SharedPreferences? _prefs;
  final ProfileBackendApi _apiService;
  final StatsApiService _statsApi;
  Map<String, dynamic>? _lastUploadDebug;
  ProfilePreferences? _cachedPreferences;
  bool _hasHydratedProfile = false;
  bool? _confirmedPrivateProfile;
  String? _confirmedPrivateProfileAccountKey;
  bool _isAccountProfileHydrationPending = false;
  WalletProvider? _walletProvider;
  foundation.VoidCallback? _walletProviderListener;
  String? _boundWalletAddress;
  int _profileLoadEpoch = 0;
  bool _disposed = false;
  // The account the most recent load was started for.
  String _profileLoadAccountKey = '';
  // Whether the last announced state was signed in, so a session that starts
  // or ends without touching the held profile still reaches listeners.
  bool _announcedSignedIn = false;

  /// Account session the current request belongs to. A sign-out ends it, so a
  /// response that arrives afterwards must not write the previous account.
  int get _accountSessionEpoch => BackendApiService().authSessionEpoch;
  bool _isCurrentSessionRequest(int epoch) =>
      !_disposed &&
      AuthAttempt.active?.current != false &&
      (epoch == _accountSessionEpoch ||
          (AuthAttempt.active != null &&
              BackendApiService().browserSessionBearerActive));
  bool _isSavingPreferences = false;
  bool _hasUnsyncedPreferences = false;
  String? _preferencesSaveError;
  ProfilePreferences? _pendingPreferencesSync;
  int _preferencesSaveEpoch = 0;

  ProfileProvider({ProfileBackendApi? apiService, StatsApiService? statsApi})
      : _apiService = apiService ?? BackendApiService(),
        _statsApi = statsApi ?? StatsApiService() {
    _announcedSignedIn = isSignedIn;
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  void bindWalletProvider(WalletProvider walletProvider) {
    if (_disposed) return;
    if (identical(_walletProvider, walletProvider)) return;
    final listener = _walletProviderListener;
    if (_walletProvider != null && listener != null) {
      _walletProvider!.removeListener(listener);
    }
    _walletProvider = walletProvider;
    _boundWalletAddress = WalletUtils.canonical(
      walletProvider.currentWalletAddress,
    );
    _walletProviderListener = _handleWalletProviderChanged;
    walletProvider.addListener(_walletProviderListener!);
    notifyListeners();
  }

  void _handleWalletProviderChanged() {
    if (_disposed) return;
    final nextWallet = WalletUtils.canonical(
      _walletProvider?.currentWalletAddress,
    );
    if (nextWallet == _boundWalletAddress) {
      notifyListeners();
      return;
    }

    _boundWalletAddress = nextWallet;
    _profileLoadEpoch += 1;
    final hasAccountProfile = _currentUser?.accountId != null;

    if (hasAccountProfile) {
      // Only the session's own wallet: one that merely lies on this device is
      // not the account's yet.
      if (nextWallet.isNotEmpty &&
          WalletUtils.equals(
              nextWallet, BackendApiService().authWalletAddress) &&
          (_currentUser?.walletAddress.trim().isEmpty ?? true)) {
        _currentUser = _currentUser?.copyWith(walletAddress: nextWallet);
      }
      unawaited(loadAuthenticatedProfile());
    } else {
      _clearProfileState();
      if (nextWallet.isNotEmpty) {
        unawaited(loadProfile(nextWallet));
      }
    }
    notifyListeners();
  }

  /// The held profile belongs to the account it was loaded for. A walletless
  /// switch leaves the wallet empty on both sides, so the wallet listener cannot
  /// see it. A session that ends, a session for another account, and a session
  /// that starts (announced by [AccountIdentity], which also fires when there
  /// was no session before) all land here: a held profile that is not the
  /// session's account is cleared. A same-account change (token refresh, wallet
  /// link) keeps it.
  void _handleAccountIdentityChanged() {
    if (_disposed) return;
    _reconcileHeldProfileWithAccount();
    final signedIn = isSignedIn;
    final hydrationPending =
        BackendApiService().hasAuthSession && !_heldProfileBelongsToSession;
    final hydrationChanged =
        hydrationPending != _isAccountProfileHydrationPending;
    _isAccountProfileHydrationPending = hydrationPending;
    if (signedIn == _announcedSignedIn && !hydrationChanged) return;
    _announcedSignedIn = signedIn;
    // The held profile may now be, or no longer be, the signed-in account.
    notifyListeners();
  }

  void _reconcileHeldProfileWithAccount() {
    final key = BackendApiService().authAccountKey;
    final hasHeld = _currentUser != null;
    if (hasHeld && key.isNotEmpty && _heldProfileBelongsToSession) return;
    // A load still in flight may belong to the previous account even when
    // nothing is held yet. Its response must not reach the new account.
    if (hasHeld || _profileLoadAccountKey != key) {
      _profileLoadEpoch += 1;
    }
    if (!hasHeld) {
      // A read that failed for somebody else says nothing of this account.
      if (_profileLoadAccountKey != key) _error = null;
      return;
    }
    _clearProfileState();
    notifyListeners();
  }

  /// Whether the held profile is the live session's account. The account ids
  /// decide when both sides carry one; a wallet-only session token carries no
  /// account id, so the profile's wallet identifies it then. A wallet
  /// disconnect does not change the session, so it keeps the profile.
  bool get _heldProfileBelongsToSession {
    final user = _currentUser;
    if (user == null) return false;
    final session = BackendApiService();
    return isSameAccountActor(
      userId: user.accountId,
      wallet: user.walletAddress,
      otherUserId: session.authAccountKey,
      otherWallet: session.authWalletAddress,
    );
  }

  void _clearProfileState() {
    _currentUser = null;
    _collectionsCount = 0;
    _realFollowersCount = 0;
    _realFollowingCount = 0;
    _realPostsCount = 0;
    _knownProfileStats = const <String, int>{};
    _cachedPreferences = null;
    _confirmedPrivateProfile = null;
    _confirmedPrivateProfileAccountKey = null;
    _hasHydratedProfile = false;
    _isAccountProfileHydrationPending = false;
    _isLoading = false;
    _error = null;
    _clearPreferenceSyncState();
  }

  /// Releases the loading flag when a load returns without reaching its own
  /// completion. A stale response, or a session change without a sign-out
  /// (clearAuth on a wallet switch), leaves no newer load to clear it. A newer
  /// load owns the flag, and a sign-out already reset it.
  void _releaseStaleLoad(int requestEpoch) {
    if (requestEpoch != _profileLoadEpoch || !_isLoading) return;
    _isLoading = false;
    notifyListeners();
  }

  Future<SharedPreferences> _ensurePrefs() async {
    final existing = _prefs;
    if (existing != null) return existing;
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    return prefs;
  }

  @foundation.visibleForTesting
  Future<ProfilePreferences> cachedPreferencesForTesting() async {
    _prefs = await SharedPreferences.getInstance();
    return _cachedPreferencesFromPrefs();
  }

  /// Debug info for last upload attempt (raw server response + extraction + verification)
  Map<String, dynamic>? get lastUploadDebug => _lastUploadDebug;

  ProfileRequestFailure? _lastSaveFailure;

  /// Reason for the most recent failed [saveProfile] (null after success).
  ProfileRequestFailure? get lastSaveFailure => _lastSaveFailure;

  // Local debug logger to avoid shipping noisy logs in release builds.
  void debugPrint(Object? message) {
    if (!foundation.kDebugMode) return;
    final raw = message?.toString();
    if (raw == null) return;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final prefixed = trimmed.startsWith('ProfileProvider')
        ? trimmed
        : 'ProfileProvider: $trimmed';
    foundation.debugPrint(prefixed);
  }

  // Normalize returned URLs (make absolute if backend returns relative paths or IPFS links)
  String _resolveUrl(String? url) {
    return MediaUrlResolver.resolve(url) ?? '';
  }

  // Convert known SVG avatar providers to raster (PNG) so the app renders images only
  String _convertSvgToRaster(String url) {
    if (url.isEmpty) return url;
    final lower = url.toLowerCase();

    // DiceBear: Use internal proxy instead of direct dicebear URLs for consistent CORS and caching
    if (lower.contains('dicebear') &&
        (lower.contains('/svg') ||
            lower.endsWith('.svg') ||
            lower.contains('format=svg') ||
            lower.contains('type=svg') ||
            lower.contains('/identicon/') ||
            lower.contains('/api/'))) {
      try {
        // Extract seed from known formats:
        // - https://api.dicebear.com/{style}/svg?seed=FOO
        // - https://avatars.dicebear.com/api/{style}/FOO.svg
        String seed = '';
        String style = 'identicon';
        try {
          final uri = Uri.parse(url);
          if (uri.queryParameters.containsKey('seed')) {
            seed = uri.queryParameters['seed']!;
            final pathSegments = uri.pathSegments;
            // styles may be in the first segment (e.g., 9.x/identicon or api/identicon)
            if (pathSegments.isNotEmpty) {
              style = pathSegments.lastWhere(
                (s) => s.isNotEmpty,
                orElse: () => 'identicon',
              );
            }
          } else {
            // Try to get seed from last path segment without extension
            final last =
                uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
            seed = last.replaceAll('.svg', '');
            if (uri.pathSegments.length >= 2) {
              style = uri.pathSegments[uri.pathSegments.length - 2];
            }
          }
        } catch (_) {
          // Fallback: take last slash segment
          try {
            final p = url.split('/').last;
            seed = p.split('?').first.replaceAll('.svg', '');
          } catch (e) {
            seed = url;
          }
        }
        final proxy =
            '/api/avatar/${Uri.encodeComponent(seed)}?style=$style&format=png&raw=true';
        return _resolveUrl(proxy);
      } catch (_) {
        return url;
      }
    }

    // Generic .svg -> .png conversion (best-effort, trailing extension only).
    return MediaUrlResolver.svgAsPngReference(url);
  }

  // Try to extract a usable URL from various upload response shapes
  String? _extractUrlFromUploadResult(Map<String, dynamic> resultMap) {
    try {
      // Direct normalized field from BackendApiService
      if (resultMap.containsKey('uploadedUrl') &&
          resultMap['uploadedUrl'] != null &&
          resultMap['uploadedUrl'].toString().isNotEmpty) {
        final url = resultMap['uploadedUrl'].toString();
        return url;
      }

      // Common: top-level data.avatar (our backend response)
      if (resultMap.containsKey('data') &&
          resultMap['data'] is Map<String, dynamic>) {
        final data = Map<String, dynamic>.from(
          resultMap['data'] as Map<String, dynamic>,
        );

        // Check for avatar field first (our backend returns this)
        if (data.containsKey('avatar') &&
            data['avatar'] != null &&
            (data['avatar'] as String).isNotEmpty) {
          final url = data['avatar'] as String;
          return url;
        }

        if (data.containsKey('url') && (data['url'] as String).isNotEmpty) {
          return data['url'] as String;
        }
        if (data.containsKey('ipfsUrl') &&
            (data['ipfsUrl'] as String).isNotEmpty) {
          return data['ipfsUrl'] as String;
        }
        if (data.containsKey('httpUrl') &&
            (data['httpUrl'] as String).isNotEmpty) {
          return data['httpUrl'] as String;
        }
        if (data.containsKey('fileUrl') &&
            (data['fileUrl'] as String).isNotEmpty) {
          return data['fileUrl'] as String;
        }
        if (data.containsKey('path') && (data['path'] as String).isNotEmpty) {
          return data['path'] as String;
        }
        if (data.containsKey('result') &&
            data['result'] is Map<String, dynamic>) {
          final r = Map<String, dynamic>.from(
            data['result'] as Map<String, dynamic>,
          );
          if (r.containsKey('url') && (r['url'] as String).isNotEmpty) {
            return r['url'] as String;
          }
        }
        // IPFS cid
        if (data.containsKey('cid') && (data['cid'] as String).isNotEmpty) {
          return 'ipfs://${data['cid']}';
        }
      }

      // Some responses may embed raw body under 'raw'
      if (resultMap.containsKey('raw') &&
          resultMap['raw'] is Map<String, dynamic>) {
        final raw = Map<String, dynamic>.from(
          resultMap['raw'] as Map<String, dynamic>,
        );
        if (raw.containsKey('data') && raw['data'] is Map<String, dynamic>) {
          final d = Map<String, dynamic>.from(
            raw['data'] as Map<String, dynamic>,
          );
          if (d.containsKey('avatar') && (d['avatar'] as String).isNotEmpty) {
            return d['avatar'] as String;
          }
          if (d.containsKey('url') && (d['url'] as String).isNotEmpty) {
            return d['url'] as String;
          }
          if (d.containsKey('cid') && (d['cid'] as String).isNotEmpty) {
            return 'ipfs://${d['cid']}';
          }
        }
        if (raw.containsKey('url') && (raw['url'] as String).isNotEmpty) {
          return raw['url'] as String;
        }
      }

      // Top-level url or path
      if (resultMap.containsKey('url') &&
          (resultMap['url'] as String).isNotEmpty) {
        return resultMap['url'] as String;
      }
      if (resultMap.containsKey('path') &&
          (resultMap['path'] as String).isNotEmpty) {
        return resultMap['path'] as String;
      }

      return null;
    } catch (e) {
      debugPrint('Error extracting upload URL: ${e.runtimeType}');
      return null;
    }
  }

  // Verify that a URL is reachable and points to an image via backend transport.
  Future<bool> _verifyImageUrl(String url) async {
    return _apiService.verifyImageUrl(url);
  }

  /// The credential fact behind [isSignedIn]: a live account session exists and
  /// no profile of another account is held under it. Private on purpose.
  /// Nothing outside this provider decides who is signed in; the one gate that
  /// [isSignedIn], the preferences and the persona all share.
  bool get _hasLiveSession =>
      BackendApiService().hasAuthSession &&
      (_currentUser == null || _heldProfileBelongsToSession);

  /// THE definition of "signed in": a live account session, with the session's
  /// own account profile held to show for it. It is derived on every read,
  /// never latched, so a session lost in place or never restored (forced
  /// sign-out, wallet-only device) reads false the moment the credential is
  /// gone, and a session for another account never shows the profile that was
  /// held before it.
  bool get isSignedIn => _currentUser != null && _hasLiveSession;

  /// The signed-in account's profile, or null when nobody is signed in. This is
  /// the one accessor display code reads: name, handle, avatar, role badges,
  /// wallet shown as identity, counts and owner affordances all come from here.
  UserProfile? get currentUser => isSignedIn ? _currentUser : null;

  /// The profile held in memory whether or not a session backs it. For restore,
  /// sign-in and onboarding flows that must read what was just loaded before a
  /// session exists. Never for display: a held profile with no session is not
  /// the account of anyone signed in (see the architecture identity guard).
  UserProfile? get heldProfile => _currentUser;

  /// The signed-in account's sign-in email: a claim of the live credential, so
  /// it is read, never copied. Null when nobody is signed in.
  String? get accountEmail =>
      isSignedIn ? BackendApiService().getCurrentAuthEmail() : null;

  /// How the signed-in account signed in. Unknown when nobody is.
  AuthSignInMethod get accountSignInMethod => isSignedIn
      ? BackendApiService().currentSignInMethod
      : AuthSignInMethod.unknown;

  /// Whether [id] names the signed-in account by ANY identifier it is
  /// addressed by: its account id, profile row id, linked wallet or public
  /// actor id (profile pages and owner fields use all four). This is a lookup
  /// of an identifier; authorship of a post, comment or message is
  /// [isCurrentAccountActor], which compares account ids only (never the
  /// profile row id) and falls back to the wallet. False for everyone when
  /// nobody is signed in. Usernames and display names are never compared; they can
  /// collide or change independently of ownership.
  bool isCurrentAccount(String? id) {
    final target = _identityKey(id);
    if (target.isEmpty) return false;
    final account = currentUser;
    if (account == null) return false;
    return <String?>[
      account.accountId,
      account.id,
      account.walletAddress,
      account.publicActorId,
    ].any((identifier) {
      final key = _identityKey(identifier);
      return key.isNotEmpty && key == target;
    });
  }

  /// Whether an actor named by an account id and/or a wallet (a post or
  /// comment author, a message sender, an owner field) is the signed-in
  /// account. The ids decide when both sides carry one; the wallets decide
  /// otherwise (legacy payloads). False for everyone when nobody is signed in,
  /// so a wallet left on the device by a forced sign-out owns nothing.
  bool isCurrentAccountActor({String? accountId, String? wallet}) {
    final account = currentUser;
    if (account == null) return false;
    return isSameAccountActor(
      userId: accountId,
      wallet: wallet,
      otherUserId: account.accountId,
      otherWallet: account.walletAddress,
    );
  }

  static final RegExp _accountUuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static String _identityKey(String? identifier) {
    final value = WalletUtils.canonical(identifier);
    if (value.isEmpty) return '';
    // A UUID is an account ID and is case-insensitive. It must be recognised
    // before the wallet heuristic, which accepts any 32+ character
    // `[a-zA-Z0-9_-]` string (a hyphenated UUID included) and would keep its case.
    if (_accountUuid.hasMatch(value)) return value.toLowerCase();
    // Wallet keys are case-sensitive; other account IDs are treated as
    // case-insensitive stable identifiers.
    return WalletUtils.looksLikeWallet(value) ? value : value.toLowerCase();
  }

  bool get isLoading => _isLoading;

  // Load state of the held profile. Routing inputs for restore and onboarding
  // (booleans, no identity) remain available without a session.
  bool get hasHydratedProfile => _hasHydratedProfile;

  /// True only while a live account session is waiting for its matching
  /// profile load. A completed sign-out is settled, not pending hydration.
  bool get isAccountProfileHydrationPending =>
      _isAccountProfileHydrationPending;

  /// Somebody is signed in and only their profile is still on its way. A page
  /// waits then: it does not ask for a sign-in and tells nobody what a guest
  /// is told.
  bool get isAccountArriving =>
      !isSignedIn &&
      ((isAccountProfileHydrationPending && error == null) ||
          (isLoading && BackendApiService().hasAuthSession));

  /// Somebody is signed in, but the read of their profile failed. A page says
  /// that and offers [readAccountAgain]: a sign-in is not what is missing.
  bool get isAccountUnread =>
      !isSignedIn &&
      !isAccountArriving &&
      error != null &&
      BackendApiService().hasAuthSession;

  /// Signed in, and nothing is known of the profile yet: what the account
  /// holds or still owes cannot be told, so nothing is asked of it (N356).
  bool get isAccountUnknown => isAccountArriving || isAccountUnread;
  bool get isGuest => !isSignedIn && !isAccountUnknown;

  /// The signed-in account's id, known from the session itself before the
  /// profile has arrived. It says which records are one's own, nothing else.
  String? get ownAccountId {
    final known = currentUser?.accountId;
    if (known != null || isGuest) return known;
    final session = BackendApiService().authAccountKey;
    return session.isEmpty ? null : session;
  }

  void readAccountAgain() =>
      unawaited(loadAuthenticatedProfile().catchError((Object _) {}));

  /// Reads the profile of a session that came back after the start had looked
  /// for one: nobody else reads it then, and it would stay on its way.
  void readLateAccount() {
    if (isAccountArriving && !isLoading) readAccountAgain();
  }

  /// See [isUsablePublicProfile]: hydrated, with a display name.
  bool get hasUsablePublicProfile => isUsablePublicProfile(
        hydrated: _hasHydratedProfile,
        displayName: _currentUser?.displayName,
      );

  /// Privacy last confirmed by the server for this session's account.
  /// Local profile values and cached fallbacks never establish this value.
  bool? get confirmedPrivateProfile {
    final accountKey = _confirmedPrivateProfileAccountKey;
    final backend = BackendApiService();
    if (accountKey == null ||
        !backend.hasAuthSession ||
        backend.authAccountKey != accountKey ||
        !_heldProfileBelongsToSession) {
      return null;
    }
    return _confirmedPrivateProfile;
  }

  void _confirmPrivateProfile(bool isPrivate) {
    _confirmedPrivateProfile = isPrivate;
    _confirmedPrivateProfileAccountKey = BackendApiService().authAccountKey;
  }

  bool? _serverConfirmedPrivacy(Map<String, dynamic> rawProfile) {
    final rawPreferences = rawProfile['preferences'];
    if (rawPreferences is! Map || !rawPreferences.containsKey('privacy')) {
      return null;
    }
    final privacy = (rawPreferences['privacy']?.toString() ?? 'public')
        .trim()
        .toLowerCase();
    return privacy != 'public';
  }

  /// Which account private reads belong to; null when nobody is signed in.
  /// It changes whenever the person at the screen does.
  String? get accountKey {
    if (!isSignedIn) return null;
    final session = BackendApiService().authAccountKey;
    return session.isNotEmpty ? session : _currentUser?.walletAddress ?? '';
  }

  String? get error => _error;

  /// The account's preferences. Without a live session the survived local
  /// mirrors (privacy, activity status) are not anybody's setting, so the
  /// defaults are returned. While a session is live and the profile is still
  /// loading the mirrors keep offline continuity.
  ProfilePreferences get preferences => !_hasLiveSession
      ? ProfilePreferences()
      : _currentUser?.preferences ??
          _cachedPreferences ??
          _cachedPreferencesFromPrefs();
  bool get isSavingPreferences => _isSavingPreferences;
  bool get hasUnsyncedPreferences => _hasUnsyncedPreferences;
  String? get preferencesSaveError => _preferencesSaveError;
  bool get hasPendingPreferenceSync =>
      _isSavingPreferences || _hasUnsyncedPreferences;

  // The wallet the persona and onboarding keys are filed under: the held
  // profile's, else the wallet this device stored. Key material, not identity.
  String? get _currentWalletAddress {
    if (!AppConfig.web3Enabled) return null;
    final wallet = _currentUser?.walletAddress;
    if (wallet != null && wallet.isNotEmpty) return wallet;
    // Known to have none: a wallet still stored here is another account's.
    if (_currentUser != null) return null;
    final prefs = _prefs;
    if (prefs == null) return null;
    final stored = prefs.getString(PreferenceKeys.walletAddress) ??
        prefs.getString('wallet_address');
    if (stored != null && stored.isNotEmpty) return stored;
    return null;
  }

  /// Account-scoped key for the locally mirrored persona. Wallet accounts keep
  /// the wallet key they always had; walletless (email/Google) accounts are keyed
  /// by their account id so a chosen role is retained the same way.
  String? get _personaStorageKey {
    final wallet = _currentWalletAddress;
    if (wallet != null && wallet.isNotEmpty) return wallet;
    return _currentUser?.accountId;
  }

  String _personaKeyForWallet(String walletAddress) =>
      '${PreferenceKeys.userPersona}_$walletAddress';
  String _personaOnboardedKeyForWallet(String walletAddress) =>
      '${PreferenceKeys.userPersonaOnboardedV1}_$walletAddress';
  String _notificationPreferenceKeyForWallet(
    String walletAddress,
    String key,
  ) =>
      'notification_preference_${key}_$walletAddress';

  UserPersona? get userPersona {
    if (!_hasLiveSession) return null;
    final raw = preferences.persona;
    final parsed = UserPersonaX.tryParse(raw);
    if (parsed != null) return parsed;

    final storageKey = _personaStorageKey;
    if (storageKey == null) return null;
    final prefs = _prefs;
    if (prefs == null) return null;
    final persisted = prefs.getString(_personaKeyForWallet(storageKey));
    final persistedPersona = UserPersonaX.tryParse(persisted);
    if (persistedPersona != null) return persistedPersona;

    // Established accounts (e.g. DAO-confirmed artists/institutions created
    // before persona preferences existed) already declare their role on the
    // profile itself — infer it instead of treating them as un-onboarded.
    final user = _currentUser;
    if (user != null) {
      if (user.isInstitution) return UserPersona.institution;
      if (user.isArtist) return UserPersona.creator;
    }
    return null;
  }

  bool get hasCompletedPersonaOnboarding {
    final identity = _personaStorageKey;
    if (identity == null) return false;
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.getBool(_personaOnboardedKeyForWallet(identity)) ?? false;
  }

  /// Whether this wallet has neither a persona nor a recorded reconciliation.
  ///
  /// Nothing prompts on this any more: a role is requested only by an action
  /// that needs one, or chosen voluntarily from settings. It remains the
  /// condition under which an established account's persona is inferred silently
  /// from an approved DAO review.
  bool get needsPersonaOnboarding {
    if (!_hasLiveSession) return false;
    final wallet = _currentWalletAddress;
    if (wallet == null || wallet.isEmpty) return false;
    // Only prompt once per wallet. If the user dismissed the prompt we should
    // not keep resurfacing it on every rebuild.
    if (hasCompletedPersonaOnboarding) return false;
    return userPersona == null;
  }

  bool get hasSelectedStructuredRole => userPersona != null;

  bool get needsStructuredRoleSelection {
    if (!isSignedIn || !_hasHydratedProfile) return false;
    return !hasSelectedStructuredRole;
  }

  bool get needsStructuredProfileCompletion {
    if (!isSignedIn || !_hasHydratedProfile) return false;
    final user = _currentUser;
    if (user == null) return false;

    final normalizedUsername =
        user.username.replaceFirst(RegExp(r'^@+'), '').trim();
    final displayName = user.displayName.trim();
    final bio = user.bio.trim();
    final looksLikeWalletFallback =
        displayName == _shortWallet(user.walletAddress);
    final looksLikeGeneratedUsername =
        normalizedUsername.isNotEmpty && displayName == normalizedUsername;

    return displayName.isEmpty ||
        bio.isEmpty ||
        looksLikeWalletFallback ||
        looksLikeGeneratedUsername;
  }

  String? get nextStructuredOnboardingStepId {
    if (needsStructuredRoleSelection) return 'role';
    if (needsStructuredProfileCompletion) return 'profile';
    return null;
  }

  Future<void> markPersonaOnboardingSeen({String? walletAddress}) async {
    if (_disposed) return;
    final resolved = (AppConfig.web3Enabled
            ? walletAddress ?? _currentWalletAddress ?? ''
            : _currentUser?.accountId ?? '')
        .trim();
    if (resolved.isEmpty) return;
    try {
      final prefs = await _ensurePrefs();
      if (_disposed) return;
      await prefs.setBool(_personaOnboardedKeyForWallet(resolved), true);
    } catch (_) {}
  }

  // Dynamic getters for profile stats (from backend)
  // Counts belong to the account; without a session they read zero.
  int get artworksCount =>
      isSignedIn ? _currentUser?.stats?.artworksCreated ?? 0 : 0;

  int get collectionsCount => isSignedIn ? _collectionsCount : 0;

  int get followersCount => isSignedIn ? _realFollowersCount : 0;

  int get followingCount => isSignedIn ? _realFollowingCount : 0;

  int get postsCount => isSignedIn ? _realPostsCount : 0;

  /// Owner-profile figures stay absent until the stats response actually
  /// counted that metric. A counted zero is preserved as a real zero.
  int? get knownCollectionsCount =>
      isSignedIn ? _knownProfileStats['collections'] : null;

  int? get knownFollowersCount =>
      isSignedIn ? _knownProfileStats['followers'] : null;

  int? get knownFollowingCount =>
      isSignedIn ? _knownProfileStats['following'] : null;

  int? get knownPostsCount => isSignedIn ? _knownProfileStats['posts'] : null;

  int? get knownWorksCount =>
      isSignedIn ? _knownProfileStats['artworks'] : null;

  String get formattedFollowersCount => _formatCount(followersCount);
  String get formattedFollowingCount => _formatCount(followingCount);
  String get formattedArtworksCount => _formatCount(artworksCount);
  String get formattedCollectionsCount => _formatCount(collectionsCount);
  String get formattedPostsCount => _formatCount(postsCount);

  void setCurrentUser(UserProfile user) {
    if (_disposed) return;
    _currentUser = user;
    _hasHydratedProfile = true;
    _isAccountProfileHydrationPending =
        BackendApiService().hasAuthSession && !_heldProfileBelongsToSession;
    notifyListeners();
    try {
      EventBus().emitProfileUpdated(_currentUser);
    } catch (_) {}
  }

  Future<void> setUserPersona(
    UserPersona persona, {
    bool persistToBackend = true,
    bool throwOnBackendFailure = false,
  }) async {
    if (_disposed) return;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentRequest() => _isCurrentSessionRequest(sessionEpoch);
    // A walletless account is keyed by its account id instead of a wallet, so
    // the role it chose is kept rather than dropped. Only an account with no
    // identity at all has nothing to key the choice by.
    final storageKey = _personaStorageKey;
    if (storageKey == null || storageKey.isEmpty) return;
    final wallet = _currentWalletAddress ?? '';

    final nextValue = persona.storageValue;
    try {
      final prefs = await _ensurePrefs();
      if (!isCurrentRequest()) return;
      await prefs.setString(_personaKeyForWallet(storageKey), nextValue);
      if (!isCurrentRequest()) return;
      await prefs.setBool(_personaOnboardedKeyForWallet(storageKey), true);
    } catch (_) {}
    // The rest writes the account; a session that ended while the prefs
    // loaded keeps none of it.
    if (!isCurrentRequest()) return;

    final existing = _currentUser?.preferences ?? _cachedPreferencesFromPrefs();
    final nextPrefs = existing.copyWith(persona: nextValue);
    _cachedPreferences = nextPrefs;
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(preferences: nextPrefs);
      notifyListeners();
      try {
        EventBus().emitProfileUpdated(_currentUser);
      } catch (_) {}
    }

    await _persistPreferences(nextPrefs, sessionEpoch: sessionEpoch);
    if (!isCurrentRequest()) return;

    if (!persistToBackend) return;
    try {
      final saved = await saveProfile(
        walletAddress: wallet,
        preferences: nextPrefs,
      );
      if (!isCurrentRequest()) return;
      if (!saved && throwOnBackendFailure) {
        throw StateError('Failed to persist user persona');
      }
    } catch (_) {
      // Keep local preference even if backend update fails.
      if (throwOnBackendFailure) rethrow;
    }
  }

  // Initialize SharedPreferences and settings
  Future<void> initialize() async {
    if (_disposed) return;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentSession() => _isCurrentSessionRequest(sessionEpoch);
    final prefs = await _ensurePrefs();
    if (!isCurrentSession()) return;

    // Try to load existing profile
    final walletAddress = _walletAddressFromStartupPrefs(prefs);
    // Initialize persisted user cache for returning users only
    if (walletAddress != null && walletAddress.isNotEmpty) {
      try {
        await UserService.initialize();
      } catch (_) {}
      if (!isCurrentSession()) return;
    }
    if (walletAddress != null &&
        walletAddress.isNotEmpty &&
        !BackendApiService().sessionNamesNoWallet) {
      await loadProfile(walletAddress);
      if (!isCurrentSession()) return;
      // Load additional stats from backend
      await _loadBackendStats(walletAddress, isCurrent: isCurrentSession);
    } else if (BackendApiService().hasAuthSession) {
      // A restored email or Google session names no wallet; restore it from the
      // token so the account screens (and Edit profile) are reachable.
      try {
        await loadAuthenticatedProfile();
      } catch (_) {}
      if (!isCurrentSession()) return;
    }

    if (isCurrentSession()) notifyListeners();
  }

  static String? _walletAddressFromStartupPrefs(SharedPreferences prefs) =>
      AppConfig.web3Enabled ? prefs.getString('wallet_address') : null;

  @foundation.visibleForTesting
  static String? walletAddressFromStartupPrefsForTesting(
    SharedPreferences prefs,
  ) =>
      _walletAddressFromStartupPrefs(prefs);

  /// Load additional stats from backend (collections, followers, following)
  Future<void> _loadBackendStats(
    String walletAddress, {
    bool forceRefresh = false,
    bool Function()? isCurrent,
  }) async {
    if (!AppConfig.web3Enabled || _disposed) return;
    final requestEpoch = _profileLoadEpoch;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentRequest() =>
        !_disposed &&
        requestEpoch == _profileLoadEpoch &&
        sessionEpoch == _accountSessionEpoch &&
        (isCurrent?.call() ?? true);
    try {
      final api = BackendApiService();
      final currentUser = _currentUser;
      final accountKey = api.authAccountKey;
      final isOwnerSession = currentUser != null &&
          accountKey.isNotEmpty &&
          WalletUtils.sameIdentity(currentUser.accountId, accountKey) &&
          WalletUtils.sameIdentity(currentUser.walletAddress, walletAddress);
      final metrics = const [
        'collections',
        'followers',
        'following',
        'posts',
        'artworks',
        'nftsMinted',
        'achievementsUnlocked',
      ];
      final snapshot = isOwnerSession
          ? await _statsApi.fetchOwnerSnapshot(
              entityType: 'user',
              entityId: walletAddress,
              metrics: metrics,
            )
          : await _statsApi.fetchSnapshot(
              entityType: 'user',
              entityId: walletAddress,
              metrics: metrics,
              scope: 'public',
              forceRefresh: forceRefresh,
            );
      // A sign-out or account switch while the request was in flight must not
      // apply the previous account's counts.
      if (!isCurrentRequest()) return;

      final knownStats = <String, int>{};
      for (final metric in const <String>[
        'collections',
        'followers',
        'following',
        'posts',
        'artworks',
      ]) {
        final count = snapshot.countFor(metric);
        if (count != null) knownStats[metric] = count;
      }
      _knownProfileStats = knownStats;

      _collectionsCount = snapshot.counters['collections'] ?? 0;
      _realFollowersCount = snapshot.counters['followers'] ?? 0;
      _realFollowingCount = snapshot.counters['following'] ?? 0;
      _realPostsCount = snapshot.counters['posts'] ?? 0;

      final existingStats = _currentUser?.stats;
      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(
          stats: UserStats(
            artworksDiscovered: existingStats?.artworksDiscovered ?? 0,
            artworksCreated: snapshot.counters['artworks'] ??
                (existingStats?.artworksCreated ?? 0),
            nftsOwned: snapshot.counters['nftsMinted'] ??
                (existingStats?.nftsOwned ?? 0),
            kub8Balance: existingStats?.kub8Balance ?? 0.0,
            achievementsUnlocked: snapshot.counters['achievementsUnlocked'] ??
                (existingStats?.achievementsUnlocked ?? 0),
            followersCount: snapshot.counters['followers'] ??
                (existingStats?.followersCount ?? 0),
            followingCount: snapshot.counters['following'] ??
                (existingStats?.followingCount ?? 0),
          ),
        );
      }

      if (isCurrentRequest()) notifyListeners();
    } catch (e) {
      debugPrint('Error loading backend stats: ${e.runtimeType}');
    }
  }

  /// Load profile by wallet address
  Future<void> loadAuthenticatedProfile() async {
    if (_disposed) return;
    final requestEpoch = ++_profileLoadEpoch;
    _profileLoadAccountKey = BackendApiService().authAccountKey;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentLoad() =>
        !_disposed &&
        requestEpoch == _profileLoadEpoch &&
        sessionEpoch == _accountSessionEpoch;
    _isLoading = true;
    _error = null;
    _hasHydratedProfile = false;
    _isAccountProfileHydrationPending =
        BackendApiService().hasAuthSession && !_heldProfileBelongsToSession;
    notifyListeners();

    try {
      final response = await _apiService.getMyProfile();
      if (!isCurrentLoad()) return;
      if (response['success'] == false) {
        throw Exception(
          response['error'] ??
              'Authenticated profile request failed: ${response['status'] ?? 'unknown'}',
        );
      }
      final raw = response['data'] is Map
          ? Map<String, dynamic>.from(response['data'] as Map)
          : Map<String, dynamic>.from(response);
      _currentUser = UserProfile.fromJson(raw);
      if (_heldProfileBelongsToSession) {
        final confirmed = _serverConfirmedPrivacy(raw);
        if (confirmed != null) _confirmPrivateProfile(confirmed);
      }
      _isAccountProfileHydrationPending = false;
      try {
        final av = _currentUser?.avatar ?? '';
        final resolved = _resolveUrl(av);
        _currentUser = _currentUser?.copyWith(
          avatar: _convertSvgToRaster(resolved),
        );
      } catch (_) {}

      _hasHydratedProfile = true;
      final preferenceKey =
          (_currentUser?.walletAddress.trim().isNotEmpty ?? false)
              ? _currentUser!.walletAddress
              : (_currentUser?.accountId ?? '');
      final mergedPrefs = _mergePreferencesWithLocalPersona(preferenceKey);
      _currentUser = _currentUser?.copyWith(preferences: mergedPrefs);
      await _persistPreferences(mergedPrefs, sessionEpoch: sessionEpoch);
      if (!isCurrentLoad()) return;
      final accountId = _currentUser?.accountId;
      if (accountId != null) {
        await _writeAccountPrefsIfCurrent(sessionEpoch, isCurrentLoad, {
          'user_id': accountId,
        });
      }

      final walletAddress = _currentUser?.walletAddress.trim() ?? '';
      if (walletAddress.isNotEmpty) {
        await _loadBackendStats(walletAddress, isCurrent: isCurrentLoad);
        if (!isCurrentLoad()) return;
        await _writeAccountPrefsIfCurrent(sessionEpoch, isCurrentLoad, {
          'wallet_address': walletAddress,
        });
      }

      if (!isCurrentLoad()) return;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      if (!isCurrentLoad()) return;
      _error = 'Failed to load authenticated profile: ${e.runtimeType}';
      _isLoading = false;
      _hasHydratedProfile = false;
      _isAccountProfileHydrationPending = false;
      debugPrint('Error loading authenticated profile: ${e.runtimeType}');
      notifyListeners();
      rethrow;
    } finally {
      _releaseStaleLoad(requestEpoch);
    }
  }

  String _profileIdForCachedUser(User user) {
    final profileId = user.profileId?.trim();
    if (profileId != null && profileId.isNotEmpty) return profileId;
    return 'profile_${user.id}';
  }

  Future<void> loadProfile(
    String walletAddress, {
    bool allowWalletAutoRegister = false,
  }) async {
    if (_disposed) return;
    final requestEpoch = ++_profileLoadEpoch;
    _profileLoadAccountKey = BackendApiService().authAccountKey;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentLoad() =>
        !_disposed &&
        requestEpoch == _profileLoadEpoch &&
        sessionEpoch == _accountSessionEpoch;
    _isLoading = true;
    _error = null;
    _hasHydratedProfile = false;
    if (allowWalletAutoRegister) {
      try {
        final provisional = UserProfile(
          id: 'profile_${walletAddress.substring(0, 8)}',
          walletAddress: walletAddress,
          username: _generateUsername(walletAddress),
          displayName: _shortWallet(walletAddress),
          bio: '',
          avatar: '',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        _currentUser = provisional;
      } catch (_) {}
    }
    notifyListeners();

    try {
      // Prefer cached user service profile to avoid extra backend calls
      try {
        final user = await UserService.getUserById(walletAddress);
        if (!isCurrentLoad()) return;
        if (user != null) {
          // Normalize username coming from UserService: strip leading '@' if present
          final normalized = user.username.replaceFirst(RegExp(r'^@+'), '');
          _currentUser = UserProfile(
            id: _profileIdForCachedUser(user),
            userId: user.userId,
            walletAddress: user.id,
            username: normalized,
            displayName: user.name,
            bio: user.bio,
            avatar: user.profileImageUrl ?? '',
            coverImage: MediaUrlResolver.resolve(user.coverImageUrl),
            isArtist: user.isArtist,
            isInstitution: user.isInstitution,
            artistInfo: (user.fieldOfWork.isNotEmpty || user.yearsActive > 0)
                ? ArtistInfo(
                    verified: user.isVerified,
                    specialty: user.fieldOfWork,
                    yearsActive: user.yearsActive,
                  )
                : null,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          );

          // Fetch authoritative profile fields (preferences, artistInfo, etc.)
          // even when UserService already had a cached lightweight user record.
          try {
            final profileData = await _apiService.getProfileByWallet(
              walletAddress,
            );
            if (!isCurrentLoad()) return;
            _currentUser = UserProfile.fromJson(profileData);
            if (_heldProfileBelongsToSession) {
              final confirmed = _serverConfirmedPrivacy(profileData);
              if (confirmed != null) _confirmPrivateProfile(confirmed);
            }
          } catch (_) {
            if (!isCurrentLoad()) return;
          }
        } else {
          final profileData = await _apiService.getProfileByWallet(
            walletAddress,
          );
          if (!isCurrentLoad()) return;
          try {
            _currentUser = UserProfile.fromJson(profileData);
          } catch (e, st) {
            debugPrint(
              'ProfileProvider.loadProfile: UserProfile.fromJson failed: ${e.runtimeType}',
            );
            debugPrint('Stack trace: $st');
            // Fallback to a minimal profile to avoid crash in the UI
            _currentUser = UserProfile(
              id: 'profile_fallback_${walletAddress.substring(0, walletAddress.length > 8 ? 8 : walletAddress.length)}',
              walletAddress: walletAddress,
              username: _generateUsername(walletAddress),
              displayName: _shortWallet(walletAddress),
              bio: profileData['bio']?.toString() ?? '',
              avatar: profileData['avatar']?.toString() ?? '',
              coverImage:
                  (profileData['coverImage'] ?? profileData['cover_image_url'])
                      ?.toString(),
              isArtist: profileData['isArtist'] == true ||
                  profileData['is_artist'] == true,
              isInstitution: profileData['isInstitution'] == true ||
                  profileData['is_institution'] == true,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            );
          }
          if (_heldProfileBelongsToSession) {
            final confirmed = _serverConfirmedPrivacy(profileData);
            if (confirmed != null) _confirmPrivateProfile(confirmed);
          }
        }
        // Ensure avatar URL is rasterized and absolute
        try {
          final av = _currentUser?.avatar ?? '';
          final resolved = _resolveUrl(av);
          _currentUser = _currentUser?.copyWith(
            avatar: _convertSvgToRaster(resolved),
          );
        } catch (_) {}
        _hasHydratedProfile = true;
        // Merge backend preferences with locally cached toggles for offline continuity
        final mergedPrefs = _mergePreferencesWithLocalPersona(walletAddress);
        _currentUser = _currentUser?.copyWith(preferences: mergedPrefs);
        await _persistPreferences(mergedPrefs, sessionEpoch: sessionEpoch);
        if (!isCurrentLoad()) return;
        // Load additional stats (collections, followers, following)
        await _loadBackendStats(walletAddress, isCurrent: isCurrentLoad);
        if (!isCurrentLoad()) return;
      } catch (e) {
        if (!isCurrentLoad()) return;
        final lowerError = e.toString().toLowerCase();
        final shouldAutoRegister =
            (e is BackendApiRequestException && e.statusCode == 404) ||
                lowerError.contains('request failed: 404') ||
                lowerError.contains('profile not found');

        if (!shouldAutoRegister || !allowWalletAutoRegister) {
          debugPrint(
            'ProfileProvider: Profile fetch failed (no auto-register): ${e.runtimeType}',
          );
          rethrow;
        }

        debugPrint(
          'ProfileProvider: Profile not found on backend, auto-registering via auth: ${e.runtimeType}',
        );
        // Profile doesn't exist; ask auth/register to bootstrap the wallet-root
        // user/profile. Signer-backed session issuance is separate.
        try {
          await _apiService.registerWallet(
            walletAddress: walletAddress,
            username: 'user_${walletAddress.substring(0, 8)}',
          );
          if (!isCurrentLoad()) return;
          // After registration, prefer cached UserService or fetch profile
          final user = await UserService.getUserById(walletAddress);
          if (!isCurrentLoad()) return;
          if (user != null) {
            final normalized = user.username.replaceFirst(RegExp(r'^@+'), '');
            _currentUser = UserProfile(
              id: _profileIdForCachedUser(user),
              userId: user.userId,
              walletAddress: user.id,
              username: normalized,
              displayName: user.name,
              bio: user.bio,
              avatar: user.profileImageUrl ?? '',
              coverImage: MediaUrlResolver.resolve(user.coverImageUrl),
              artistInfo: (user.fieldOfWork.isNotEmpty || user.yearsActive > 0)
                  ? ArtistInfo(
                      verified: user.isVerified,
                      specialty: user.fieldOfWork,
                      yearsActive: user.yearsActive,
                    )
                  : null,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            );

            // Fetch authoritative profile fields after registration.
            try {
              final profileData = await _apiService.getProfileByWallet(
                walletAddress,
              );
              if (!isCurrentLoad()) return;
              _currentUser = UserProfile.fromJson(profileData);
              if (_heldProfileBelongsToSession) {
                final confirmed = _serverConfirmedPrivacy(profileData);
                if (confirmed != null) _confirmPrivateProfile(confirmed);
              }
            } catch (_) {
              if (!isCurrentLoad()) return;
            }
          } else {
            final profileData = await _apiService.getProfileByWallet(
              walletAddress,
            );
            if (!isCurrentLoad()) return;
            _currentUser = UserProfile.fromJson(profileData);
            if (_heldProfileBelongsToSession) {
              final confirmed = _serverConfirmedPrivacy(profileData);
              if (confirmed != null) _confirmPrivateProfile(confirmed);
            }
          }
          try {
            final av = _currentUser?.avatar ?? '';
            final resolved = _resolveUrl(av);
            _currentUser = _currentUser?.copyWith(
              avatar: _convertSvgToRaster(resolved),
            );
          } catch (_) {}
          _hasHydratedProfile = true;
          final mergedPrefs = _mergePreferencesWithLocalPersona(walletAddress);
          _currentUser = _currentUser?.copyWith(preferences: mergedPrefs);
          await _persistPreferences(mergedPrefs, sessionEpoch: sessionEpoch);
        } catch (regError) {
          if (!isCurrentLoad()) return;
          debugPrint(
            'ProfileProvider: Auto-registration failed: ${regError.runtimeType}, creating local default',
          );
          // If registration also fails, create local default
          _currentUser = _createDefaultProfile(walletAddress);
          _hasHydratedProfile = true;
          final mergedPrefs = _mergePreferencesWithLocalPersona(walletAddress);
          _currentUser = _currentUser?.copyWith(preferences: mergedPrefs);
          await _persistPreferences(mergedPrefs, sessionEpoch: sessionEpoch);
          if (!isCurrentLoad()) return;
        }
      }

      // Save wallet address
      await _loadBackendStats(walletAddress, isCurrent: isCurrentLoad);
      if (!isCurrentLoad()) return;
      await _writeAccountPrefsIfCurrent(sessionEpoch, isCurrentLoad, {
        'wallet_address': walletAddress,
      });
      if (!isCurrentLoad()) return;
      debugPrint('ProfileProvider: Wallet address saved and profile loaded');

      _isLoading = false;
      _hasHydratedProfile = true;
      notifyListeners();
    } catch (e) {
      if (!isCurrentLoad()) return;
      _error = 'Failed to load profile: ${e.runtimeType}';
      _isLoading = false;
      _hasHydratedProfile = true;
      debugPrint('Error loading profile: ${e.runtimeType}');
      notifyListeners();
    } finally {
      _releaseStaleLoad(requestEpoch);
    }
  }

  /// Create or update profile
  Future<bool> saveProfile({
    required String walletAddress,
    String? username,
    String? displayName,
    String? bio,
    String? avatar,
    String? coverImage,
    Map<String, String>? social,
    List<String>? fieldOfWork,
    int? yearsActive,
    bool? isArtist,
    bool? isInstitution,
    ProfilePreferences? preferences,
    bool reloadStats = true,
  }) async {
    if (_disposed) return false;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentRequest() => _isCurrentSessionRequest(sessionEpoch);
    _isLoading = true;
    _error = null;
    _lastSaveFailure = null;
    notifyListeners();

    try {
      // Ensure persistent user cache is initialized on profile save (wallet registration)
      try {
        await UserService.initialize();
      } catch (_) {}
      if (!isCurrentRequest()) return false;
      // Normalize username: strip any leading '@' characters so stored usernames
      // never contain the '@' prefix. UI can add '@' for display when needed.
      final effectiveUsername = username?.replaceFirst(RegExp(r'^@+'), '');
      final effectiveAvatar = ProfileMediaRefUtils.toPersistableAvatarRef(
        avatar,
      );
      final effectiveCover = ProfileMediaRefUtils.toPersistableCoverRef(
        coverImage,
      );
      final effectivePreferences = preferences;
      final fallbackIdSuffix = walletAddress.length > 8
          ? walletAddress.substring(0, 8)
          : walletAddress;

      final profileData = {
        // Email/Google sessions have no wallet: omit it so the backend derives
        // the owner from the token instead of receiving an empty identifier.
        if (walletAddress.isNotEmpty) 'walletAddress': walletAddress,
        if (effectiveUsername != null) 'username': effectiveUsername,
        if (displayName != null) 'displayName': displayName,
        if (bio != null) 'bio': bio,
        if (effectiveAvatar != null) 'avatar': effectiveAvatar,
        if (effectiveCover != null) 'coverImage': effectiveCover,
        if (social != null) 'social': social,
        if (isArtist != null) 'isArtist': isArtist,
        if (isInstitution != null) 'isInstitution': isInstitution,
        if (fieldOfWork != null || yearsActive != null)
          'artistInfo': {
            if (fieldOfWork != null) 'specialty': fieldOfWork,
            if (yearsActive != null) 'yearsActive': yearsActive,
          },
        if (effectivePreferences != null)
          'preferences': effectivePreferences.toJson(),
      };

      // Always save to backend
      final savedProfileRaw = await _apiService.saveProfile(profileData);
      // A sign-out that landed while the save was in flight owns the state
      // now: a late response must not mark the signed-out session signed in.
      if (!isCurrentRequest()) return false;

      // Backends can return either:
      // 1) a profile map directly, or
      // 2) an envelope (e.g. { success: true, data: {...profile...}).
      // If neither contains a usable wallet, keep identity by falling back to
      // submitted/current values instead of replacing user with an empty profile.
      Map<String, dynamic> profileJson;
      try {
        final raw = Map<String, dynamic>.from(savedProfileRaw);
        final nested = raw['data'];
        final candidate = nested is Map<String, dynamic>
            ? Map<String, dynamic>.from(nested)
            : raw;
        final candidateWallet =
            (candidate['walletAddress'] ?? candidate['wallet_address'] ?? '')
                .toString()
                .trim();
        final candidateId = (candidate['id'] ?? '').toString().trim();
        // A walletless (email/Google) account's profile is identified by its
        // id; only a wallet save needs the wallet echoed back.
        final identified = candidateWallet.isNotEmpty ||
            (walletAddress.trim().isEmpty && candidateId.isNotEmpty);
        if (!identified) {
          throw const FormatException(
            'saveProfile response missing walletAddress',
          );
        }
        profileJson = candidate;
      } catch (e) {
        debugPrint(
            'ProfileProvider: failed to parse saveProfile response: ${e.runtimeType}');
        final fallbackCover =
            profileData['coverImage'] ?? _currentUser?.coverImage;
        final fallbackCreatedAt = _currentUser?.createdAt ?? DateTime.now();
        profileJson = {
          'id': _currentUser?.id ?? 'profile_$fallbackIdSuffix',
          if (_currentUser?.accountId != null)
            'userId': _currentUser!.accountId,
          'walletAddress': walletAddress,
          'username': profileData['username'] ?? _currentUser?.username ?? '',
          'displayName':
              profileData['displayName'] ?? _currentUser?.displayName ?? '',
          'bio': profileData['bio'] ?? _currentUser?.bio ?? '',
          'avatar': profileData['avatar'] ?? _currentUser?.avatar ?? '',
          if (fallbackCover != null) 'coverImage': fallbackCover,
          'social': profileData['social'] ?? _currentUser?.social ?? {},
          'isArtist':
              profileData['isArtist'] ?? _currentUser?.isArtist ?? false,
          'isInstitution': profileData['isInstitution'] ??
              _currentUser?.isInstitution ??
              false,
          if (profileData['artistInfo'] is Map)
            'artistInfo': Map<String, dynamic>.from(
              profileData['artistInfo'] as Map,
            ),
          if (profileData['preferences'] != null)
            'preferences': profileData['preferences'],
          'createdAt': fallbackCreatedAt.toIso8601String(),
          'updatedAt': DateTime.now().toIso8601String(),
        };
      }

      // The request is sparse, while the returned profile still needs to be a
      // complete client model. Prefer the server's fresh fields, then the
      // submitted changes, and use the held profile only for omitted response
      // fields. Merge nested social and artist data so a partial response does
      // not erase fields the caller did not send.
      final held = _currentUser;
      final submittedSocial = profileData['social'];
      final responseSocial = profileJson['social'];
      final mergedSocial = <String, dynamic>{
        if (held != null) ...held.social,
        if (submittedSocial is Map)
          ...Map<String, dynamic>.from(submittedSocial),
        if (responseSocial is Map) ...Map<String, dynamic>.from(responseSocial),
      };
      final submittedArtistInfo = profileData['artistInfo'];
      final responseArtistInfo =
          profileJson['artistInfo'] ?? profileJson['artist_info'];
      final mergedArtistInfo = <String, dynamic>{
        if (held?.artistInfo != null) ...held!.artistInfo!.toJson(),
        if (submittedArtistInfo is Map)
          ...Map<String, dynamic>.from(submittedArtistInfo),
        if (responseArtistInfo is Map)
          ...Map<String, dynamic>.from(responseArtistInfo),
      };
      profileJson = <String, dynamic>{
        if (held != null) ...held.toJson(),
        ...profileData,
        ...profileJson,
        'social': mergedSocial,
        if (mergedArtistInfo.isNotEmpty) 'artistInfo': mergedArtistInfo,
      };

      // Saving does not change whose profile this is: a response that carries no
      // account id keeps the one already held, so the saved profile is still
      // the signed-in account's.
      if (held != null) {
        if ((profileJson['id'] ?? '').toString().trim().isEmpty) {
          profileJson['id'] = held.id;
        }
        final heldUserId = held.accountId ?? '';
        if (heldUserId.isNotEmpty &&
            (profileJson['userId'] ?? profileJson['user_id'] ?? '')
                .toString()
                .trim()
                .isEmpty) {
          profileJson['userId'] = heldUserId;
        }
      }
      _profileLoadEpoch += 1;
      _profileLoadAccountKey = BackendApiService().authAccountKey;
      _hasHydratedProfile = true;
      _isAccountProfileHydrationPending = false;
      _currentUser = UserProfile.fromJson(profileJson);
      // A saved avatar must stay in the cache even when the response omits it.
      final submittedAvatar = effectiveAvatar;
      if (submittedAvatar != null &&
          submittedAvatar.isNotEmpty &&
          (_currentUser?.avatar ?? '').trim().isEmpty) {
        _currentUser = _currentUser?.copyWith(avatar: submittedAvatar);
      }
      try {
        final av = _currentUser?.avatar ?? '';
        final resolved = _resolveUrl(av);
        _currentUser = _currentUser?.copyWith(
          avatar: _convertSvgToRaster(resolved),
        );
      } catch (_) {}

      if (reloadStats && walletAddress.isNotEmpty) {
        unawaited(
          _loadBackendStats(
            walletAddress,
          ).timeout(const Duration(seconds: 5)).catchError((_) {}),
        );
      }

      // Persist preferences (including persona) locally for offline continuity.
      try {
        final mergedPrefs = _mergePreferencesWithLocalPersona(
          walletAddress.trim().isNotEmpty
              ? walletAddress
              : (_personaStorageKey ?? ''),
        );
        _currentUser = _currentUser?.copyWith(preferences: mergedPrefs);
        await _persistPreferences(mergedPrefs, sessionEpoch: sessionEpoch);
      } catch (_) {}
      if (!isCurrentRequest()) return false;

      // Save to SharedPreferences
      final prefs = await _ensurePrefs();
      if (!isCurrentRequest()) return false;
      if (walletAddress.isNotEmpty) {
        await _writeAccountPrefsIfCurrent(sessionEpoch, isCurrentRequest, {
          'wallet_address': walletAddress,
        });
      }
      if (!isCurrentRequest()) return false;
      final persistedUsername = _currentUser?.username ??
          (profileJson['username']?.toString() ?? '').trim();
      if (!isCurrentRequest()) return false;
      if (persistedUsername.isNotEmpty) {
        await prefs.setString('username', persistedUsername);
      }
      if (!isCurrentRequest()) return false;

      // Persist to UserService cache (the source of truth for other surfaces)
      _publishSavedProfileToUserCache(sessionEpoch);
      // Emit an application event indicating the profile was updated
      try {
        EventBus().emitProfileUpdated(_currentUser);
      } catch (_) {}
      if (walletAddress.isNotEmpty) {
        ProfilePackageMutationTracker.profileChanged(walletAddress);
      }
      return true;
    } on TimeoutException catch (e) {
      if (!isCurrentRequest()) return false;
      _error =
          'Profile save timed out. Your connection may be slow. Please retry.';
      debugPrint('ProfileProvider.saveProfile timed out: ${e.runtimeType}');
      return false;
    } catch (e) {
      if (!isCurrentRequest()) return false;
      _lastSaveFailure = profileRequestFailureFrom(e);
      // Detect 429 response message and provide a friendly error
      final errMsg = e.toString();
      if (errMsg.contains('429') ||
          errMsg.toLowerCase().contains('too many requests')) {
        _error = 'Too many requests. Please wait a moment and try again.';
      } else {
        _error = 'Failed to save profile';
      }
      debugPrint('Error saving profile: ${e.runtimeType}');
      return false;
    } finally {
      if (isCurrentRequest() ||
          (!_disposed && sessionEpoch == _accountSessionEpoch)) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Writes the saved owner profile into UserService's shared cache under the
  /// wallet key and the account id key, then marks the media revision so every
  /// avatar surface re-resolves to the saved URL (cache-busted when unchanged).
  /// Walletless accounts are not cached.
  void _publishSavedProfileToUserCache(int sessionEpoch) {
    // A profile saved under a session that has ended must not reach the shared
    // cache that the next account reads.
    if (!_isCurrentSessionRequest(sessionEpoch)) return;
    try {
      final u = _currentUser;
      if (u == null || u.walletAddress.trim().isEmpty) return;
      final joinedDate = u.createdAt.toIso8601String();
      final coverUrl = MediaUrlResolver.resolve(u.coverImage);
      User userFor(String id) => User(
            id: id,
            name: u.displayName,
            username: u.username,
            bio: u.bio,
            profileImageUrl: u.avatar,
            coverImageUrl: coverUrl,
            fieldOfWork: u.artistInfo?.specialty ?? const <String>[],
            yearsActive: u.artistInfo?.yearsActive ?? 0,
            followersCount: u.stats?.followersCount ?? 0,
            followingCount: u.stats?.followingCount ?? 0,
            postsCount: u.stats?.artworksCreated ?? 0,
            isFollowing: false,
            // The owner's own profile states all three roles, so a
            // revocation must reach the shared cache.
            isVerified: u.artistInfo?.verified ?? false,
            isVerifiedSpecified: true,
            joinedDate: joinedDate,
            achievementProgress: [],
            isArtist: u.isArtist,
            isArtistSpecified: true,
            isInstitution: u.isInstitution,
            isInstitutionSpecified: true,
          );
      final wallet = u.walletAddress.trim();
      final accountId = u.id.trim();
      final ids = <String>[
        wallet,
        if (accountId.isNotEmpty && accountId != wallet) accountId,
      ];
      UserService.setUsersInCacheAuthoritative(
        ids.map(userFor).toList(growable: false),
        sessionEpoch: sessionEpoch,
      );
      UserService.markProfileMediaChanged(ids);
    } catch (_) {}
  }

  Future<bool> saveProfileMedia({
    required String walletAddress,
    String? avatar,
    String? coverImage,
  }) async {
    if (_disposed) return false;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentRequest() => _isCurrentSessionRequest(sessionEpoch);
    _error = null;
    final effectiveAvatar = ProfileMediaRefUtils.toPersistableAvatarRef(avatar);
    final effectiveCover = ProfileMediaRefUtils.toPersistableCoverRef(
      coverImage,
    );
    final profileData = <String, dynamic>{
      'walletAddress': walletAddress,
      if (effectiveAvatar != null) 'avatar': effectiveAvatar,
      if (effectiveCover != null) 'coverImage': effectiveCover,
    };

    try {
      final savedProfileRaw = await _apiService
          .saveProfile(profileData)
          .timeout(AppConfig.requestTimeout);
      if (!isCurrentRequest()) return false;
      final raw = Map<String, dynamic>.from(savedProfileRaw);
      final nested = raw['data'];
      final candidate = nested is Map ? Map<String, dynamic>.from(nested) : raw;
      final candidateWallet =
          (candidate['walletAddress'] ?? candidate['wallet_address'] ?? '')
              .toString()
              .trim();

      if (candidateWallet.isNotEmpty) {
        final current = _currentUser;
        if (current != null) {
          candidate.putIfAbsent('id', () => current.id);
          candidate.putIfAbsent('username', () => current.username);
          candidate.putIfAbsent('displayName', () => current.displayName);
          candidate.putIfAbsent('bio', () => current.bio);
          candidate.putIfAbsent('avatar', () => current.avatar);
          candidate.putIfAbsent('coverImage', () => current.coverImage);
          candidate.putIfAbsent('social', () => current.social);
          candidate.putIfAbsent('isArtist', () => current.isArtist);
          candidate.putIfAbsent('isInstitution', () => current.isInstitution);
          candidate.putIfAbsent(
            'preferences',
            () => current.preferences?.toJson(),
          );
          candidate.putIfAbsent('stats', () => current.stats?.toJson());
          candidate.putIfAbsent(
            'createdAt',
            () => current.createdAt.toIso8601String(),
          );
        }
        candidate.putIfAbsent(
          'updatedAt',
          () => DateTime.now().toIso8601String(),
        );
        _currentUser = UserProfile.fromJson(candidate);
      } else {
        final now = DateTime.now();
        final current = _currentUser ??
            UserProfile(
              id: 'profile_${walletAddress.length > 8 ? walletAddress.substring(0, 8) : walletAddress}',
              walletAddress: walletAddress,
              username: '',
              displayName: '',
              bio: '',
              avatar: '',
              createdAt: now,
              updatedAt: now,
            );
        _currentUser = current.copyWith(
          avatar: effectiveAvatar ?? current.avatar,
          coverImage: effectiveCover ?? current.coverImage,
          updatedAt: now,
        );
      }

      if (effectiveAvatar != null) {
        try {
          final resolved = _resolveUrl(effectiveAvatar);
          _currentUser = _currentUser?.copyWith(
            avatar: _convertSvgToRaster(resolved),
          );
        } catch (_) {}
      }

      // Avatar/cover-only saves must reach the shared cache too, otherwise
      // other surfaces keep showing the previous image.
      _publishSavedProfileToUserCache(sessionEpoch);
      notifyListeners();
      try {
        EventBus().emitProfileUpdated(_currentUser);
      } catch (_) {}
      ProfilePackageMutationTracker.profileMediaChanged(walletAddress);
      return true;
    } on TimeoutException catch (e) {
      if (!isCurrentRequest()) return false;
      _error =
          'Profile save timed out. Your connection may be slow. Please retry.';
      debugPrint(
          'ProfileProvider.saveProfileMedia timed out: ${e.runtimeType}');
      notifyListeners();
      return false;
    } catch (e) {
      if (!isCurrentRequest()) return false;
      _error = 'Failed to save profile media';
      debugPrint('Error saving profile media: ${e.runtimeType}');
      notifyListeners();
      return false;
    }
  }

  /// Upload avatar image to backend
  Future<String> uploadAvatar({
    required String imagePath,
    required String walletAddress,
  }) async {
    if (_disposed) return '';
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentRequest() => _isCurrentSessionRequest(sessionEpoch);
    try {
      // Read file bytes
      final file = File(imagePath);
      final fileBytes = await file.readAsBytes();
      if (!isCurrentRequest()) return '';
      final fileName = path.basename(imagePath);

      final result = await _apiService.uploadAvatarToProfile(
        fileBytes: fileBytes,
        fileName: fileName,
        fileType: 'avatar',
        metadata: {
          if (walletAddress.isNotEmpty) 'walletAddress': walletAddress,
        },
      );
      if (!isCurrentRequest()) return '';

      // Normalize response: backend may wrap in { data: { url: ... } }
      final Map<String, dynamic> resultMap = Map<String, dynamic>.from(result);
      _lastUploadDebug = {'received': true};
      notifyListeners();

      // Prefer a normalized uploadedUrl if provided by BackendApiService
      // Try to extract URL from the upload result using helper
      String? rawUrl = _extractUrlFromUploadResult(resultMap);
      final url = rawUrl?.toString();
      final resolved = _resolveUrl(url);

      final raster = resolved.isNotEmpty ? _convertSvgToRaster(resolved) : '';

      // Verify the raster URL is reachable and points to an image
      final verified = await _verifyImageUrl(raster);
      if (!isCurrentRequest()) return '';
      _lastUploadDebug!['verified'] = verified;
      notifyListeners();
      if (!verified) {
        debugPrint(
          'ProfileProvider.uploadAvatar: uploaded image not verified',
        );
        // Don't fail the upload if remote verification fails. Accept the URL
        // returned by backend so clients can use backend-hosted avatars even
        // when the URL is not directly reachable from the client (private
        // networks, proxy, or timing). Keep verification result in debug info.
      }

      if (raster.isNotEmpty && _currentUser != null) {
        try {
          _currentUser = _currentUser!.copyWith(avatar: raster);
          notifyListeners();
          try {
            EventBus().emitProfileUpdated(_currentUser);
          } catch (_) {}
        } catch (_) {}
      }

      return raster;
    } on TimeoutException catch (e, stackTrace) {
      if (!isCurrentRequest()) return '';
      debugPrint('ProfileProvider.uploadAvatar timed out: ${e.runtimeType}');
      _lastUploadDebug = {
        'error': 'avatar upload timed out',
        'stackTrace': stackTrace.toString(),
      };
      notifyListeners();
      rethrow;
    } catch (e) {
      if (!isCurrentRequest()) return '';
      debugPrint('Error uploading avatar: ${e.runtimeType}');
      // Return empty string so the UI uses local initials instead of synthetic URLs
      return '';
    }
  }

  /// Upload avatar using raw bytes (works with Android content:// URIs from image_picker)
  Future<String> uploadAvatarBytes({
    required List<int> fileBytes,
    required String fileName,
    required String walletAddress,
    String? mimeType,
  }) async {
    if (_disposed) throw const ProfileOperationCancelled();
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentRequest() => _isCurrentSessionRequest(sessionEpoch);
    try {
      debugPrint('ProfileProvider.uploadAvatarBytes: start');

      // Determine MIME type from file extension if not provided
      String fileType = mimeType ?? 'image/jpeg';
      if (mimeType == null) {
        final ext = fileName.toLowerCase().split('.').last;
        if (ext == 'png') {
          fileType = 'image/png';
        } else if (ext == 'jpg' || ext == 'jpeg') {
          fileType = 'image/jpeg';
        } else if (ext == 'webp') {
          fileType = 'image/webp';
        } else if (ext == 'gif') {
          fileType = 'image/gif';
        } else if (ext == 'svg') {
          fileType = 'image/svg+xml';
        }
      }

      debugPrint('   determined fileType: $fileType');
      debugPrint('   calling API uploadAvatarToProfile...');

      final result = await _apiService.uploadAvatarToProfile(
        fileBytes: fileBytes,
        fileName: fileName,
        fileType: fileType,
        metadata: {
          if (walletAddress.isNotEmpty) 'walletAddress': walletAddress,
        },
      );
      if (!isCurrentRequest()) throw const ProfileOperationCancelled();

      debugPrint('   API call completed successfully');

      final Map<String, dynamic> resultMap = Map<String, dynamic>.from(result);
      _lastUploadDebug = {'received': true};
      notifyListeners();

      // Extract and normalize URL
      String? rawUrl = _extractUrlFromUploadResult(resultMap);
      final url = rawUrl?.toString();
      final resolved = _resolveUrl(url);
      final raster = resolved.isNotEmpty ? _convertSvgToRaster(resolved) : '';
      if (raster.isEmpty) {
        throw const ProfileRequestFailure(
          cause: 'upload returned no avatar URL',
        );
      }

      // Verify reachable image
      final verified = await _verifyImageUrl(raster);
      if (!isCurrentRequest()) throw const ProfileOperationCancelled();
      _lastUploadDebug!['verified'] = verified;
      notifyListeners();
      if (!verified) {
        debugPrint(
          'ProfileProvider.uploadAvatarBytes: uploaded image not verified',
        );
        // Do not throw here; accept the returned URL so the app can display
        // backend-hosted images even if the quick HEAD/GET check fails.
      }

      if (raster.isNotEmpty && _currentUser != null) {
        try {
          _currentUser = _currentUser!.copyWith(avatar: raster);
          notifyListeners();
          try {
            EventBus().emitProfileUpdated(_currentUser);
          } catch (_) {}
        } catch (_) {}
      }

      return raster;
    } on ProfileOperationCancelled {
      rethrow;
    } on TimeoutException catch (e, stackTrace) {
      if (!isCurrentRequest()) throw const ProfileOperationCancelled();
      debugPrint(
          'ProfileProvider.uploadAvatarBytes timed out: ${e.runtimeType}');
      _lastUploadDebug = {
        'error': 'avatar upload timed out',
        'stackTrace': stackTrace.toString(),
      };
      notifyListeners();
      rethrow;
    } catch (e, stackTrace) {
      if (!isCurrentRequest()) throw const ProfileOperationCancelled();
      debugPrint(
        'ProfileProvider.uploadAvatarBytes: error uploading avatar bytes: ${e.runtimeType}',
      );
      debugPrint('Stack trace: $stackTrace');
      _lastUploadDebug = {
        'error': e.runtimeType.toString(),
        'stackTrace': stackTrace.toString(),
      };
      notifyListeners();
      // Never report an empty URL as success: surface the reason instead.
      throw profileRequestFailureFrom(e);
    }
  }

  Future<Map<String, dynamic>> uploadProfileCoverBytes({
    required List<int> fileBytes,
    required String fileName,
    required String walletAddress,
  }) async {
    if (_disposed) throw const ProfileOperationCancelled();
    final sessionEpoch = _accountSessionEpoch;
    final service = _apiService;
    final Map<String, dynamic> result;
    if (service is BackendApiService) {
      result = await service.uploadFile(
        fileBytes: fileBytes,
        fileName: fileName,
        fileType: 'cover',
        metadata: {'uploadFolder': 'profiles/cover'},
        walletAddress: walletAddress,
      );
    } else {
      result = await BackendApiService().uploadFile(
        fileBytes: fileBytes,
        fileName: fileName,
        fileType: 'cover',
        metadata: {'uploadFolder': 'profiles/cover'},
        walletAddress: walletAddress,
      );
    }
    if (!_isCurrentSessionRequest(sessionEpoch)) {
      throw const ProfileOperationCancelled();
    }
    return result;
  }

  /// Create profile when wallet is created
  Future<bool> createProfileFromWallet({
    required String walletAddress,
    String? username,
  }) async {
    if (_disposed) return false;
    final sessionEpoch = _accountSessionEpoch;
    // Compute effective username once and use it for both username and displayName
    final effectiveUsername = username ?? _generateUsername(walletAddress);
    // Instead of saving profile client-side, call server auth/register so server
    // creates the wallet-root user/profile. Backend handles username/avatar
    // defaults; signer-backed sessions are issued by wallet challenge login.
    final reg = await _apiService.registerWallet(
      walletAddress: walletAddress,
      username: effectiveUsername,
    );
    if (!_isCurrentSessionRequest(sessionEpoch)) return false;
    final result = reg['success'] == true || reg['message'] != null;

    debugPrint('ProfileProvider: Profile creation result: $result');
    return result;
  }

  /// Helper: Create default profile
  UserProfile _createDefaultProfile(String walletAddress) {
    return UserProfile(
      id: 'profile_${walletAddress.substring(0, 8)}',
      walletAddress: walletAddress,
      username: _generateUsername(walletAddress),
      displayName: 'Art Enthusiast',
      bio: 'Exploring the world of AR art',
      avatar: '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  /// Helper: Generate username from wallet
  String _generateUsername(String walletAddress) {
    return 'user_${walletAddress.substring(0, 8)}';
  }

  /// Helper: Shorten wallet address for immediate display (e.g. 0x1234...abcd)
  String _shortWallet(String wallet) {
    if (wallet.isEmpty) return '';
    try {
      if (wallet.length <= 16) return wallet;
      final head = wallet.substring(0, 8);
      final tail = wallet.substring(wallet.length - 6);
      return '$head...$tail';
    } catch (_) {
      return wallet;
    }
  }

  ProfilePreferences _cachedPreferencesFromPrefs() {
    try {
      final prefs = _prefs;
      if (prefs == null) {
        return _currentUser?.preferences ??
            _cachedPreferences ??
            ProfilePreferences();
      }
      final wallet = _currentWalletAddress ?? '';
      final privacyCleanupPending = AccountIdentity.cleanupPending ||
          AccountCacheStore.hasPendingPurge(prefs);
      final bool isPrivate = privacyCleanupPending
          ? false
          : prefs.getBool('private_profile') ?? false;
      final bool showActivityStatus = privacyCleanupPending
          ? true
          : prefs.getBool('show_activity_status') ?? true;
      final bool showAchievements = privacyCleanupPending
          ? true
          : prefs.getBool('show_achievements') ??
              prefs.getBool('showAchievements') ??
              true;
      final bool shareLastVisitedLocation = privacyCleanupPending
          ? false
          : prefs.getBool('share_last_visited_location') ?? false;
      final bool showCollection = privacyCleanupPending
          ? true
          : prefs.getBool('show_collection') ?? true;
      final bool allowMessages = privacyCleanupPending
          ? true
          : prefs.getBool('allow_messages') ?? true;
      final String? persona = wallet.isNotEmpty
          ? prefs.getString(_personaKeyForWallet(wallet))
          : null;
      final notificationPreferences = NotificationPreferenceSettings(
        enabled: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(wallet, 'enabled'),
                ) ??
                true)
            : true,
        art: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(wallet, 'art'),
                ) ??
                true)
            : true,
        community: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(wallet, 'community'),
                ) ??
                true)
            : true,
        dao: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(wallet, 'dao'),
                ) ??
                true)
            : true,
        artistHub: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(wallet, 'artistHub'),
                ) ??
                true)
            : true,
        institutionHub: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(
                    wallet,
                    'institutionHub',
                  ),
                ) ??
                true)
            : true,
        account: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(wallet, 'account'),
                ) ??
                true)
            : true,
        promotion: wallet.isNotEmpty
            ? (prefs.getBool(
                  _notificationPreferenceKeyForWallet(wallet, 'promotion'),
                ) ??
                true)
            : true,
      );
      return ProfilePreferences(
        privacy: isPrivate ? 'private' : 'public',
        notifications: notificationPreferences.enabled,
        notificationPreferences: notificationPreferences,
        theme: 'auto',
        showActivityStatus: showActivityStatus,
        showAchievements: showAchievements,
        shareLastVisitedLocation: shareLastVisitedLocation,
        showCollection: showCollection,
        allowMessages: allowMessages,
        persona: persona,
      );
    } catch (_) {
      return _currentUser?.preferences ?? ProfilePreferences();
    }
  }

  ProfilePreferences _mergePreferencesWithLocalPersona(String walletAddress) {
    final existing = _currentUser?.preferences ?? _cachedPreferencesFromPrefs();
    final scopedIdentity =
        AppConfig.web3Enabled ? walletAddress : (_currentUser?.accountId ?? '');
    if (scopedIdentity.trim().isEmpty) return existing;
    final currentPersona = (existing.persona ?? '').trim();
    if (currentPersona.isNotEmpty) {
      // Ensure local keys are kept in sync so onboarding doesn't reappear.
      try {
        final prefs = _prefs;
        if (prefs != null) {
          prefs.setString(_personaKeyForWallet(scopedIdentity), currentPersona);
          prefs.setBool(_personaOnboardedKeyForWallet(scopedIdentity), true);
        }
      } catch (_) {}
      return existing;
    }

    final prefs = _prefs;
    if (prefs == null) return existing;
    final persisted =
        (prefs.getString(_personaKeyForWallet(scopedIdentity)) ?? '').trim();
    if (persisted.isEmpty) return existing;

    // Mark onboarding complete when we have a persisted persona.
    try {
      prefs.setBool(_personaOnboardedKeyForWallet(scopedIdentity), true);
    } catch (_) {}
    return existing.copyWith(persona: persisted);
  }

  /// Writes the profile privacy and preference mirrors for [sessionEpoch], the
  /// account session the caller started under. Once a sign-out ends that session
  /// nothing more is written. Each write checks it right before it is issued,
  /// because every await can yield to a sign-out, and a late response must not
  /// restore the previous account's toggles.
  /// Writes account-keyed prefs (`user_id`, `wallet_address`) only while the
  /// load's account session is still current. The check runs inside the
  /// auth-session lease, so a token replacement or sign-out cannot interleave
  /// between the check and the write. A stale load writes nothing.
  Future<void> _writeAccountPrefsIfCurrent(
    int sessionEpoch,
    bool Function() isCurrent,
    Map<String, String> values,
  ) async {
    final entries = values.entries
        .where(
            (entry) => AppConfig.web3Enabled || entry.key != 'wallet_address')
        .toList(growable: false);
    if (entries.isEmpty ||
        !isCurrent() ||
        !_isCurrentSessionRequest(sessionEpoch)) {
      return;
    }
    await BackendApiService().withAuthSessionLease(_accountSessionEpoch,
        () async {
      if (!isCurrent()) return;
      try {
        final prefs = await _ensurePrefs();
        for (final entry in entries) {
          if (!isCurrent()) return;
          await prefs.setString(entry.key, entry.value);
        }
      } catch (_) {
        // Preference persistence is best-effort, as before.
      }
    });
  }

  Future<void> _persistPreferences(
    ProfilePreferences preferences, {
    required int sessionEpoch,
    String? sameAccountKey,
  }) async {
    bool sessionEnded() {
      if (_disposed) return true;
      if (sameAccountKey != null) {
        final backend = BackendApiService();
        return !backend.hasAuthSession ||
            backend.authAccountKey != sameAccountKey;
      }
      return !_isCurrentSessionRequest(sessionEpoch);
    }

    try {
      final prefs = await _ensurePrefs();
      Future<void> setBool(String key, bool value) async {
        if (sessionEnded()) return;
        await prefs.setBool(key, value);
      }

      Future<void> setString(String key, String value) async {
        if (sessionEnded()) return;
        await prefs.setString(key, value);
      }

      await setBool('private_profile', preferences.isPrivate);
      await setBool('show_activity_status', preferences.showActivityStatus);
      await setBool('show_achievements', preferences.showAchievements);
      await setBool('showAchievements', preferences.showAchievements);
      await setBool(
        'share_last_visited_location',
        preferences.shareLastVisitedLocation,
      );
      await setBool('show_collection', preferences.showCollection);
      await setBool('allow_messages', preferences.allowMessages);
      final persona = (preferences.persona ?? '').trim();
      final personaKey = _personaStorageKey;
      if (personaKey != null && persona.isNotEmpty) {
        await setString(_personaKeyForWallet(personaKey), persona);
        await setBool(_personaOnboardedKeyForWallet(personaKey), true);
      }
      final wallet = _currentWalletAddress;
      if (wallet != null && wallet.isNotEmpty) {
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'enabled'),
          preferences.notificationPreferences.enabled,
        );
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'art'),
          preferences.notificationPreferences.art,
        );
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'community'),
          preferences.notificationPreferences.community,
        );
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'dao'),
          preferences.notificationPreferences.dao,
        );
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'artistHub'),
          preferences.notificationPreferences.artistHub,
        );
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'institutionHub'),
          preferences.notificationPreferences.institutionHub,
        );
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'account'),
          preferences.notificationPreferences.account,
        );
        await setBool(
          _notificationPreferenceKeyForWallet(wallet, 'promotion'),
          preferences.notificationPreferences.promotion,
        );
      }
      if (!sessionEnded()) _cachedPreferences = preferences;
    } catch (_) {}
  }

  void _clearPreferenceSyncState() {
    _isSavingPreferences = false;
    _hasUnsyncedPreferences = false;
    _preferencesSaveError = null;
    _pendingPreferencesSync = null;
  }

  String _preferenceSyncErrorMessage(Object error) {
    if (error is TimeoutException) {
      return 'Profile preference save timed out. Please retry.';
    }
    final raw = error.toString().trim();
    if (raw.isEmpty) {
      return 'Unable to sync profile preferences. Please retry.';
    }
    return 'Unable to sync profile preferences: $raw';
  }

  bool _samePreferencePayload(
    ProfilePreferences left,
    ProfilePreferences right,
  ) {
    final leftNotifications = left.notificationPreferences;
    final rightNotifications = right.notificationPreferences;
    return left.privacy == right.privacy &&
        left.notifications == right.notifications &&
        left.theme == right.theme &&
        left.showActivityStatus == right.showActivityStatus &&
        left.showAchievements == right.showAchievements &&
        left.shareLastVisitedLocation == right.shareLastVisitedLocation &&
        left.showCollection == right.showCollection &&
        left.allowMessages == right.allowMessages &&
        left.persona == right.persona &&
        leftNotifications.enabled == rightNotifications.enabled &&
        leftNotifications.art == rightNotifications.art &&
        leftNotifications.community == rightNotifications.community &&
        leftNotifications.dao == rightNotifications.dao &&
        leftNotifications.artistHub == rightNotifications.artistHub &&
        leftNotifications.institutionHub == rightNotifications.institutionHub &&
        leftNotifications.account == rightNotifications.account &&
        leftNotifications.promotion == rightNotifications.promotion;
  }

  Future<bool> _syncPreferencesToBackend(
    ProfilePreferences preferencesToSync,
  ) async {
    if (_disposed) return false;
    final user = _currentUser;
    if (user == null) {
      _clearPreferenceSyncState();
      notifyListeners();
      return true;
    }

    final wallet = user.walletAddress.trim();
    final accountKey = BackendApiService().authAccountKey;
    final epoch = ++_preferencesSaveEpoch;
    // A token refresh for this account keeps the write alive. A sign-out or
    // account switch drops its result before it can touch another profile.
    bool accountEnded() {
      final backend = BackendApiService();
      if (backend.hasAuthSession &&
          backend.authAccountKey == accountKey &&
          _heldProfileBelongsToSession) {
        return false;
      }
      if (!_disposed && epoch == _preferencesSaveEpoch) {
        _clearPreferenceSyncState();
        notifyListeners();
      }
      return true;
    }

    _isSavingPreferences = true;
    _hasUnsyncedPreferences = true;
    _preferencesSaveError = null;
    _pendingPreferencesSync = preferencesToSync;
    notifyListeners();

    if (wallet.isEmpty && !BackendApiService().hasAuthSession) {
      if (epoch == _preferencesSaveEpoch) {
        _isSavingPreferences = false;
        _hasUnsyncedPreferences = true;
        _preferencesSaveError =
            'No wallet is connected to sync profile preferences.';
        _pendingPreferencesSync = preferencesToSync;
        notifyListeners();
      }
      return false;
    }

    try {
      if (wallet.isEmpty) {
        // Email and Google sessions have no wallet route; the owner-scoped
        // save resolves the profile from the session token.
        await _apiService.saveProfile({
          'preferences': preferencesToSync.toJson(),
        });
      } else {
        await _apiService.updateProfile(wallet, {
          'preferences': preferencesToSync.toJson(),
        });
      }

      if (accountEnded()) return false;
      if (epoch != _preferencesSaveEpoch) {
        final latest = _currentUser?.preferences ?? _cachedPreferences;
        if (latest != null &&
            !_samePreferencePayload(latest, preferencesToSync)) {
          unawaited(_syncPreferencesToBackend(latest));
        }
        return false;
      }

      _clearPreferenceSyncState();
      _confirmPrivateProfile(preferencesToSync.isPrivate);
      if (wallet.isNotEmpty) {
        ProfilePackageMutationTracker.profileChanged(wallet);
      }
      notifyListeners();
      return true;
    } catch (e) {
      if (accountEnded()) return false;
      if (epoch == _preferencesSaveEpoch) {
        _isSavingPreferences = false;
        _hasUnsyncedPreferences = true;
        _preferencesSaveError = _preferenceSyncErrorMessage(e);
        _pendingPreferencesSync = preferencesToSync;
        notifyListeners();
      }
      debugPrint(
        'ProfileProvider.updatePreferences: backend update failed: ${e.runtimeType}',
      );
      return false;
    }
  }

  Future<bool> retryPreferenceSync() async {
    if (_disposed) return false;
    final pending = _pendingPreferencesSync;
    if (pending == null) return true;
    return _syncPreferencesToBackend(pending);
  }

  // Refresh stats from backend.
  //
  // This is intentionally resilient: on first profile open, the UI may render
  // before profile hydration or before prefs have been loaded into `_prefs`.
  // We therefore try multiple wallet sources and ensure prefs are available.
  Future<void> refreshStats({
    bool forceRefresh = false,
    String? walletAddress,
  }) async {
    if (!AppConfig.web3Enabled || _disposed) return;
    // Capture the load epoch before any await: sign-out or an account switch
    // bumps it, and the late stats response must then be dropped.
    final requestEpoch = _profileLoadEpoch;
    final sessionEpoch = _accountSessionEpoch;
    bool isCurrentLoad() =>
        !_disposed &&
        requestEpoch == _profileLoadEpoch &&
        sessionEpoch == _accountSessionEpoch;
    final explicit = walletAddress?.trim();
    String? resolved = (explicit != null && explicit.isNotEmpty)
        ? explicit
        : _currentUser?.walletAddress;

    // An account without a wallet has none: one still stored on the device is
    // another account's.
    if (_currentUser == null && (resolved ?? '').trim().isEmpty) {
      try {
        final prefs = await _ensurePrefs();
        resolved = prefs.getString(PreferenceKeys.walletAddress) ??
            prefs.getString('wallet_address');
      } catch (_) {
        resolved = null;
      }
    }

    final wallet = resolved?.trim() ?? '';
    if (wallet.isEmpty) return;
    if (!isCurrentLoad()) return;
    await _loadBackendStats(
      wallet,
      forceRefresh: forceRefresh,
      isCurrent: isCurrentLoad,
    );
  }

  /// Update privacy/display preferences locally and attempt to persist to backend.
  Future<bool> updatePreferences({
    bool? privateProfile,
    bool? notificationsEnabled,
    NotificationPreferenceSettings? notificationPreferences,
    bool? showActivityStatus,
    bool? showAchievements,
    bool? shareLastVisitedLocation,
    bool? showCollection,
    bool? allowMessages,
    bool rollbackOnFailure = false,
  }) async {
    if (_disposed) return false;
    final requestEpoch = _profileLoadEpoch;
    bool isCurrentRequest() => !_disposed && requestEpoch == _profileLoadEpoch;
    final sessionEpoch = _accountSessionEpoch;
    final accountKey = BackendApiService().authAccountKey;
    ProfilePreferences? previous;
    ProfilePreferences? next;
    try {
      previous = _currentUser?.preferences ?? _cachedPreferencesFromPrefs();
      next = previous.copyWith(
        privacy: (privateProfile ?? previous.isPrivate) ? 'private' : 'public',
        notifications: notificationsEnabled ?? previous.notifications,
        notificationPreferences:
            (notificationPreferences ?? previous.notificationPreferences)
                .copyWith(
          enabled: notificationsEnabled ??
              notificationPreferences?.enabled ??
              previous.notificationPreferences.enabled,
        ),
        showActivityStatus: showActivityStatus ?? previous.showActivityStatus,
        showAchievements: showAchievements ?? previous.showAchievements,
        shareLastVisitedLocation:
            shareLastVisitedLocation ?? previous.shareLastVisitedLocation,
        showCollection: showCollection ?? previous.showCollection,
        allowMessages: allowMessages ?? previous.allowMessages,
      );

      _cachedPreferences = next;
      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(preferences: next);
      }
      await _persistPreferences(next, sessionEpoch: sessionEpoch);
      if (!isCurrentRequest()) return false;
      final saved = await _syncPreferencesToBackend(next);
      if (!saved &&
          rollbackOnFailure &&
          isCurrentRequest() &&
          _pendingPreferencesSync == next) {
        _cachedPreferences = previous;
        if (_currentUser != null) {
          _currentUser = _currentUser!.copyWith(preferences: previous);
        }
        await _persistPreferences(
          previous,
          sessionEpoch: sessionEpoch,
          sameAccountKey: accountKey.isEmpty ? null : accountKey,
        );
        if (_pendingPreferencesSync == next) _clearPreferenceSyncState();
        notifyListeners();
      }
      return saved;
    } catch (e) {
      if (!isCurrentRequest()) return false;
      if (rollbackOnFailure && previous != null && next != null) {
        _cachedPreferences = previous;
        if (_currentUser != null) {
          _currentUser = _currentUser!.copyWith(preferences: previous);
        }
        await _persistPreferences(
          previous,
          sessionEpoch: sessionEpoch,
          sameAccountKey: accountKey.isEmpty ? null : accountKey,
        );
        if (_pendingPreferencesSync == next) _clearPreferenceSyncState();
        notifyListeners();
        return false;
      }
      _isSavingPreferences = false;
      _hasUnsyncedPreferences = true;
      _preferencesSaveError = _preferenceSyncErrorMessage(e);
      _pendingPreferencesSync = _currentUser?.preferences ?? _cachedPreferences;
      debugPrint('ProfileProvider.updatePreferences failed: ${e.runtimeType}');
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateNotificationPreferences(
    NotificationPreferenceSettings notificationPreferences, {
    bool rollbackOnFailure = false,
  }) {
    return updatePreferences(
      notificationsEnabled: notificationPreferences.enabled,
      notificationPreferences: notificationPreferences,
      rollbackOnFailure: rollbackOnFailure,
    );
  }

  // Helper method to format large numbers
  String _formatCount(int count) {
    return formatCompactCount(count, locale: Intl.defaultLocale ?? 'en');
  }

  void signOut() {
    if (_disposed) return;
    _profileLoadEpoch += 1;
    _clearProfileState();
    unawaited(UserService.clearCache());
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _profileLoadEpoch += 1;
    _preferencesSaveEpoch += 1;
    _isLoading = false;
    _isSavingPreferences = false;
    final listener = _walletProviderListener;
    if (_walletProvider != null && listener != null) {
      _walletProvider!.removeListener(listener);
    }
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    super.dispose();
  }
}
