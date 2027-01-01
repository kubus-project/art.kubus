import 'dart:async';
import 'package:flutter/services.dart' show MissingPluginException;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'browser_session/browser_session_api.dart';
import 'browser_session/browser_session_controller.dart';
import 'browser_session/browser_session_http_client.dart';
import 'browser_session/browser_session_logout_intent_store.dart';
import '../models/account_security.dart';
import '../models/art_marker.dart';
import '../models/map_marker_overview.dart';
import '../models/promotion.dart';
import '../models/artwork.dart';
import '../models/gallery_presentation.dart';
import '../models/artwork_comment.dart';
import '../models/kubus_node_models.dart';
import '../models/prepared_scan.dart';
import '../models/community_group.dart';
import '../models/event.dart';
import '../models/exhibition.dart';
import '../models/public_venue_projection.dart';
import '../utils/geo_bounds.dart';
import '../models/account_verification.dart';
import '../models/artist_application.dart';
import '../models/institution_claim.dart';
import '../models/community_subject.dart';
import '../models/profile_artworks_page.dart';
import '../models/profile_identity_data.dart';
import '../models/saved_item.dart';
import '../models/attestation.dart';
import '../models/achievements.dart' as achievements_model;
import '../models/collab_member.dart';
import '../models/collab_invite.dart';
import '../models/street_art_claim.dart';
import '../community/community_interactions.dart';
import '../utils/wallet_utils.dart';
import '../utils/search_suggestions.dart';
import '../utils/media_url_resolver.dart';
import '../utils/http_retry_after.dart';
import 'share/share_types.dart';
import '../config/config.dart';
import 'encrypted_wallet_backup_service.dart';
import 'public_action_outbox_service.dart';
import 'public_fallback_service.dart';
import 'account_cache_store.dart';
import 'user_action_logger.dart';
import 'auth_gating_service.dart';
import 'auth/two_factor_required.dart';
import 'auth_credential_store.dart';
import 'device_identity_service.dart';
import '../models/account_closure.dart';
import 'public_entity_load_outcome.dart';
import 'account_closure_coordinator.dart';
import 'auth_session_coordinator.dart';
import 'http_client_factory.dart';
import 'media_upload_optimizer.dart';
import 'telemetry/browser_privacy_signal.dart';
import 'telemetry/kubus_client_context.dart';
import 'telemetry/optional_analytics_consent.dart';
import 'telemetry/telemetry_uuid.dart';
import 'node/turn_configuration.dart';
import 'account_identity.dart';

import '../models/spatial_upload_draft.dart';
import '../models/spatial_source_intake.dart';
import '../models/spatial_mask_review.dart';

part 'backend_api_service_auth_helpers.dart';
part 'backend_api_service_institution_follow.dart';
part 'backend_api_service_auth_account_helpers.dart';
part 'backend_api_service_auth_transport.dart';
part 'backend_api_service_domain_transports.dart';
part 'backend_api_service_recovery_transport.dart';
part 'backend_api_service_public_object_transport.dart';
part 'backend_api_service_availability_transport.dart';
part 'backend_api_service_spatial_transport.dart';
part 'backend_api_service_signed_action_transport.dart';
part 'backend_api_service_dao_transport.dart';
part 'backend_api_service_wallet_settlement_transport.dart';
part 'backend_api_service_collectibles_attestations_transport.dart';
part 'backend_api_service_messages.dart';
part 'backend_api_service_profile_helpers.dart';
part 'backend_api_service_parsers.dart';
part 'backend_api_service_upload_helpers.dart';
part 'backend_api_service_browser_session.dart';
part 'backend_api_service_account_security.dart';
part 'backend_api_service_two_factor.dart';

/// Backend API Service
///
/// Provides a centralized interface for all backend API calls.
/// Handles authentication, error handling, and data transformation.
///
/// Endpoints:
/// - User/Profile: Register, login, profile management
/// - AR Markers: Geospatial queries, CRUD operations
/// - Artworks: Discovery, interactions, filtering
/// - Community: Posts, likes, shares, comments
/// - Storage: File uploads with metadata

/// Exception that preserves HTTP status for callers that want to implement
/// graceful fallback/backoff behavior (e.g. polling endpoints).
/// The promotion payment transaction exists but has not confirmed yet.
///
/// This is not a failure: the caller should keep polling verification until the cluster
/// finalises the transfer.
class PromotionPaymentPendingException implements Exception {
  const PromotionPaymentPendingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What a post-like route reported. A queued write is not an acknowledgement,
/// and an accepted write can legitimately omit its updated count.
class PostLikeMutationResult {
  const PostLikeMutationResult({
    this.accepted = false,
    this.pending = false,
    this.likeCount,
  });

  final bool accepted;
  final bool pending;
  final int? likeCount;
}

/// True when a 404 body is the account artist-application "not found" answer.
/// A non-JSON body (for example a route missing on an older backend) is not
/// that answer, so it must not be read as "no application".
bool _isNoArtistApplicationBody(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is Map && decoded['error'] == 'Artist application not found';
  } catch (_) {
    return false;
  }
}

/// A preflight refusal (including snapshot mode) and a definite server
/// rejection have no missing acknowledgement to check.
bool isUncertainCommentResponse(Object error) => switch (error) {
      TimeoutException() || http.ClientException() || FormatException() => true,
      BackendApiRequestException(:final statusCode) =>
        const {0, 408, 502, 504, 522, 524}.contains(statusCode),
      _ => false,
    };

class BackendApiRequestException implements Exception {
  final int statusCode;
  final String path;
  final String? body;
  final Duration? retryAfter;

  const BackendApiRequestException({
    required this.statusCode,
    required this.path,
    this.body,
    this.retryAfter,
  });

  /// The wait a limit named, in whole minutes, for the page to say.
  int? get retryAfterMinutes => statusCode != 429 || retryAfter == null
      ? null
      : (retryAfter!.inSeconds / 60).ceil().clamp(1, 1440);

  String get userMessage {
    if (statusCode == 504 || statusCode == 524) {
      final lowerPath = path.toLowerCase();
      if (lowerPath.contains('upload') ||
          lowerPath.contains('avatar') ||
          lowerPath.contains('cover')) {
        return 'Upload timed out. Try a smaller image or retry.';
      }
      return 'Server timed out. Your connection is okay, but art.kubus API '
          'did not respond in time.';
    }
    if (statusCode == 502 ||
        statusCode == 503 ||
        statusCode == 522 ||
        statusCode == 523 ||
        statusCode == 530) {
      return 'Server is temporarily unavailable.';
    }
    final trimmedBody = (body ?? '').trim();
    if (path.startsWith('/api/auth/') ||
        path.startsWith('/api/wallet-backup') ||
        path.startsWith('/api/wallet/backup/')) {
      return 'Request failed: $statusCode';
    }
    if (trimmedBody.isNotEmpty) return trimmedBody;
    return 'Request failed: $statusCode';
  }

  /// The machine code the API names for this refusal, or null when the body
  /// carries none. The generic error handler sends it as `errorCode`. A spatial
  /// mask review refusal that names a field (its `details`) is sent as `code`
  /// instead, by the mask review router. Callers compare the exact code, so a
  /// refusal is never matched on its message.
  String? get apiCode {
    final trimmedBody = (body ?? '').trim();
    if (trimmedBody.isEmpty) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(trimmedBody);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    final code = decoded['errorCode'] ?? decoded['code'];
    return code is String && code.isNotEmpty ? code : null;
  }

  @override
  String toString() {
    return userMessage;
  }
}

/// A server-confirmed sign-in whose local credential could not be committed.
/// The epoch identifies this failure so screens can ignore a later sign-in.
class AuthSessionCommitFailure extends StateError {
  AuthSessionCommitFailure(this.invalidatedEpoch)
      : super('Authentication session credential could not be saved.');

  final int invalidatedEpoch;
}

class _AuthSessionCredentialWriteFailure implements Exception {
  const _AuthSessionCredentialWriteFailure();
}

class _AuthSessionCredentialReadFailure implements Exception {
  const _AuthSessionCredentialReadFailure();
}

class _AuthSessionClosureRefusal extends StateError {
  _AuthSessionClosureRefusal()
      : super(BackendApiService._closurePendingRefusal);
}

/// The server knows no closure for this receipt: nothing was deleted.
class AccountClosureNotStartedException implements Exception {
  const AccountClosureNotStartedException();
}

/// Which editorial hold refused an owner publish.
enum ArtworkEditorialHoldKind {
  /// An editor rejected or archived the artwork.
  withdrawn,

  /// The artwork is waiting for editorial review.
  inReview,

  /// The backend named the hold without saying which one.
  unspecified,
}

/// The backend refused to publish an editorially held artwork: HTTP 409 with
/// errorCode `ARTWORK_EDITORIAL_HOLD`. Only an editorial decision lifts the
/// hold, so a caller must not retry. It is still a 409
/// [BackendApiRequestException] for code that only looks at the status.
class ArtworkEditorialHoldException extends BackendApiRequestException {
  const ArtworkEditorialHoldException({
    required super.path,
    required this.kind,
    this.editorialState,
    super.body,
  }) : super(statusCode: 409);

  static const String errorCode = 'ARTWORK_EDITORIAL_HOLD';

  final ArtworkEditorialHoldKind kind;
  final String? editorialState;

  /// The typed hold for a 409 response carrying [errorCode], else null.
  static ArtworkEditorialHoldException? tryParse({
    required int statusCode,
    required String path,
    String? body,
  }) {
    if (statusCode != 409 || body == null || body.isEmpty) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (decoded is! Map || decoded['errorCode'] != errorCode) return null;
    final state = decoded['editorialState']?.toString().trim().toLowerCase();
    final kind = switch (state) {
      'rejected' || 'archived' => ArtworkEditorialHoldKind.withdrawn,
      'needs_review' => ArtworkEditorialHoldKind.inReview,
      _ => ArtworkEditorialHoldKind.unspecified,
    };
    return ArtworkEditorialHoldException(
      path: path,
      kind: kind,
      editorialState: state,
      body: body,
    );
  }
}

/// Account-scoped unread counts returned by `/api/notifications/unread-summary`.
/// Message counts come from authoritative conversation state and are kept
/// separate from notification rows so a DM is counted only once.
class NotificationUnreadSummary {
  const NotificationUnreadSummary({
    required this.notificationsUnreadCount,
    required this.messagesUnreadCount,
    required this.totalUnreadCount,
    this.generatedAt,
  });

  final int notificationsUnreadCount;
  final int messagesUnreadCount;
  final int totalUnreadCount;
  final DateTime? generatedAt;

  factory NotificationUnreadSummary.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;
    final notifications = data['notifications'] is Map
        ? Map<String, dynamic>.from(data['notifications'] as Map)
        : const <String, dynamic>{};
    final messages = data['messages'] is Map
        ? Map<String, dynamic>.from(data['messages'] as Map)
        : const <String, dynamic>{};
    int count(dynamic value) => value is num ? value.toInt() : 0;
    final notificationCount = count(
      data['notificationUnreadCount'] ?? notifications['unreadCount'],
    );
    final messageCount = count(
      data['messageUnreadCount'] ?? messages['unreadCount'],
    );
    final suppliedTotal = data['totalUnreadCount'];
    return NotificationUnreadSummary(
      notificationsUnreadCount: notificationCount,
      messagesUnreadCount: messageCount,
      totalUnreadCount: suppliedTotal is num
          ? suppliedTotal.toInt()
          : notificationCount + messageCount,
      generatedAt: DateTime.tryParse(data['generatedAt']?.toString() ?? ''),
    );
  }
}

Never _throwTypedMutationFailure({
  required Object error,
  required StackTrace stackTrace,
  required String operation,
  required String path,
}) {
  final requestError = switch (error) {
    BackendApiRequestException() => error,
    TimeoutException() => BackendApiRequestException(
        statusCode: 504,
        path: path,
        body: error.message,
      ),
    http.ClientException() => BackendApiRequestException(
        statusCode: 0,
        path: path,
        body: error.message,
      ),
    _ => BackendApiRequestException(
        statusCode: 0,
        path: path,
        body: error.toString(),
      ),
  };
  AppConfig.debugPrint(
    '$operation failed: status=${requestError.statusCode} '
    'path=${requestError.path}',
  );
  Error.throwWithStackTrace(requestError, stackTrace);
}

/// Minimal contract for artwork endpoints used by providers.
///
/// Providers depend on this interface to allow deterministic unit tests without
/// binding to a real HTTP server.
abstract class ArtworkBackendApi {
  Future<List<Artwork>> getArtworks({
    String? category,
    bool? arEnabled,
    int page = 1,
    int limit = 20,
    String? walletAddress,
    bool includePrivateForWallet = false,
    List<String>? ids,
    bool mine = false,
    String? authorProfileId,
  });

  Future<Artwork> getArtwork(String artworkId);
  Future<Artwork?> updateArtwork(
    String artworkId,
    Map<String, dynamic> updates,
  );
  Future<Artwork?> publishArtwork(String artworkId);
  Future<Artwork?> unpublishArtwork(String artworkId);
  Future<int?> likeArtwork(String artworkId);
  Future<int?> unlikeArtwork(String artworkId);
  Future<int?> discoverArtworkWithCount(String artworkId);
  Future<int?> recordArtworkView(String artworkId);

  Future<List<ArtworkComment>> getArtworkComments({
    required String artworkId,
    int page = 1,
    int limit = 50,
  });

  Future<ArtworkComment> createArtworkComment({
    required String artworkId,
    required String content,
    String? parentCommentId,
  });

  Future<ArtworkComment> editArtworkComment({
    required String commentId,
    required String content,
  });

  Future<int?> deleteArtworkComment(String commentId);
  Future<int?> likeComment(String commentId);
  Future<int?> unlikeComment(String commentId);
}

/// Optional authenticated preview transport used only by owner/collaborator
/// draft detail and edit surfaces.
abstract class ArtworkPrivatePreviewApi {
  Future<Artwork> getArtworkDetailWithMediaPreview(String artworkId);

  Future<List<int>> getArtworkPrivateMediaBytes({
    required String artworkId,
    required String slot,
    required String descriptorPath,
  });
}

class ArtworkCurrentMediaDetail {
  const ArtworkCurrentMediaDetail({
    required this.artwork,
    required this.publicMediaAllowed,
  });

  final Artwork artwork;
  final bool publicMediaAllowed;
}

/// Current artwork detail mode that binds media URLs and permission to one
/// live PostgreSQL row. Implementations must bypass snapshots and mirrors.
abstract class ArtworkCurrentMediaApi {
  int get authSessionEpoch;
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    required bool includeAuth,
  });
}

/// Minimal contract for profile endpoints used by providers.
abstract class ProfileBackendApi {
  String get baseUrl;

  Future<Map<String, dynamic>> registerWallet({
    required String walletAddress,
    String? username,
  });

  Future<Map<String, dynamic>> getMyProfile();
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress);
  Future<Map<String, dynamic>> saveProfile(Map<String, dynamic> profileData);

  Future<Map<String, dynamic>> updateProfile(
    String walletAddress,
    Map<String, dynamic> updates,
  );

  Future<Map<String, dynamic>> uploadAvatarToProfile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
  });

  Future<bool> verifyImageUrl(String url);

  Future<void> followUser(String walletAddress);
  Future<void> unfollowUser(String walletAddress);
  Future<bool> isFollowing(String walletAddress);
}

/// Minimal contract for marker endpoints used by providers.
abstract class MarkerBackendApi {
  String? getAuthToken();
  Future<List<ArtMarker>> getArtMarkersByArtwork(String artworkId);
  Future<List<ArtMarker>> getMyArtMarkers();
  Future<ArtMarker?> createArtMarkerRecord(Map<String, dynamic> payload);
  Future<ArtMarker?> updateArtMarkerRecord(
    String markerId,
    Map<String, dynamic> updates,
  );
  Future<bool> deleteArtMarkerRecord(String markerId);
  Future<StreetArtClaim> submitStreetArtClaim({
    required String markerId,
    required String reason,
    String? evidenceUrl,
    String? claimantProfileName,
  });
  Future<List<StreetArtClaim>> getStreetArtClaims(String markerId);
  Future<StreetArtClaim?> reviewStreetArtClaim({
    required String markerId,
    required String claimId,
    required StreetArtClaimReviewAction action,
    String? note,
  });
}

enum AuthSignInMethod { unknown, email, google, wallet, passkey }

String _authSignInMethodToStorageValue(AuthSignInMethod method) {
  switch (method) {
    case AuthSignInMethod.email:
      return 'email';
    case AuthSignInMethod.google:
      return 'google';
    case AuthSignInMethod.wallet:
      return 'wallet';
    case AuthSignInMethod.passkey:
      return 'passkey';
    case AuthSignInMethod.unknown:
      return '';
  }
}

AuthSignInMethod _authSignInMethodFromStorageValue(String? value) {
  final normalized = (value ?? '').trim().toLowerCase();
  switch (normalized) {
    case 'email':
      return AuthSignInMethod.email;
    case 'google':
      return AuthSignInMethod.google;
    case 'wallet':
      return AuthSignInMethod.wallet;
    case 'passkey':
      return AuthSignInMethod.passkey;
    default:
      return AuthSignInMethod.unknown;
  }
}

final RegExp _accountIdPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Query key the collections list expects for a profile owner identifier:
/// `ownerId` for a profile/account id (walletless artist), `walletAddress`
/// otherwise.
@visibleForTesting
String collectionsOwnerQueryKey(String identifier) =>
    _accountIdPattern.hasMatch(identifier.trim()) ? 'ownerId' : 'walletAddress';

/// Whether a snapshot collection entry belongs to the profile/account [ownerId].
/// Mirrors the live `ownerId` filter: profile id or account id, case-insensitive
/// because UUIDs are, never compared as wallets.
@visibleForTesting
bool snapshotCollectionOwnedBy(Map<String, dynamic> entry, String ownerId) {
  final wanted = ownerId.trim().toLowerCase();
  if (wanted.isEmpty) return false;
  for (final key in const <String>[
    'ownerId',
    'owner_id',
    'ownerProfileId',
    'owner_profile_id',
    'ownerUserId',
    'owner_user_id',
    'profileId',
    'profile_id',
    'userId',
    'user_id',
  ]) {
    final value = entry[key]?.toString().trim().toLowerCase() ?? '';
    if (value.isNotEmpty && value == wanted) return true;
  }
  return false;
}

/// Merges collection lists (owner-id lookup first, legacy wallet lookup
/// second), keeping the first occurrence of each collection id. Entries
/// without an id are kept as they come.
@visibleForTesting
List<Map<String, dynamic>> mergeCollectionLists(
  List<Map<String, dynamic>> primary,
  List<Map<String, dynamic>> secondary, {
  required int limit,
}) {
  final seen = <String>{};
  final merged = <Map<String, dynamic>>[];
  for (final entry in [...primary, ...secondary]) {
    final id = (entry['id'] ?? '').toString().trim().toLowerCase();
    if (id.isNotEmpty && !seen.add(id)) continue;
    merged.add(entry);
  }
  if (limit > 0 && merged.length > limit) {
    return merged.sublist(0, limit);
  }
  return merged;
}

/// Largest private artwork media body the client accepts. Matches the preview
/// contract (server `MAX_UPLOAD_SIZE`, default 50 MB).
const int _privateArtworkMediaMaxBytes = 50 * 1024 * 1024;

/// Opt-in for a GET whose body is streamed and bounded while it arrives. Used
/// only for private artwork media, where the buffered path would hold an
/// unbounded response in memory before any size check runs.
class _BoundedBodyRequest {
  const _BoundedBodyRequest({required this.maxBytes, required this.isCurrent});

  final int maxBytes;

  /// False once the session that asked for the bytes has moved on. Chunks that
  /// arrive after that are dropped, not collected.
  final bool Function() isCurrent;
}

class BackendApiService
    implements
        ArtworkBackendApi,
        ArtworkPrivatePreviewApi,
        ArtworkCurrentMediaApi,
        GalleryApi,
        ProfileBackendApi,
        MarkerBackendApi,
        AccountClosureApi {
  static final BackendApiService _instance = BackendApiService._internal();
  factory BackendApiService() => _instance;

  @visibleForTesting
  factory BackendApiService.forBrowserTabTest() =>
      BackendApiService._internal();

  Future<Map<String, dynamic>?> _galleryRequest(
    GalleryHost host,
    String method,
    String suffix, {
    required bool includeAuth,
    Map<String, dynamic>? body,
  }) async {
    final epoch = authSessionEpoch;
    if (includeAuth) await ensureAuthLoaded();
    if (epoch != authSessionEpoch) {
      throw StateError('Authentication session changed');
    }
    final credential = (_authToken ?? '').trim();
    if (includeAuth && credential.isEmpty) {
      if (method == 'GET') return null;
      throw const GalleryRequestException(401);
    }
    final uri = Uri.parse(
      '$baseUrl/api/${host.type.route}/${Uri.encodeComponent(host.id)}/gallery$suffix',
    );
    final request = http.Request(method, uri)..followRedirects = false;
    request.headers.addAll(_getHeaders(includeAuth: false));
    if (includeAuth) request.headers['Authorization'] = 'Bearer $credential';
    if (body != null) request.body = jsonEncode(body);
    // A write carries the credential captured for this account epoch. This
    // transport does not retry after reauth.
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(recordReadWait);
    if (epoch != authSessionEpoch ||
        (includeAuth && credential != (_authToken ?? '').trim())) {
      throw StateError('Authentication session changed');
    }
    if (method == 'GET' &&
        suffix == '/draft' &&
        (response.statusCode == 401 ||
            response.statusCode == 403 ||
            response.statusCode == 404)) {
      return null;
    }
    Map<String, dynamic>? payload;
    try {
      payload =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      // An unavailable route may return an HTML error page.
    } on TypeError {
      // Treat unexpected JSON shapes like an unavailable contract.
    }
    if (response.statusCode != 200 || payload?['success'] != true) {
      throw GalleryRequestException(
        response.statusCode,
        code: payload?['errorCode'] as String?,
        currentRevision: payload?['currentRevision'] as int?,
      );
    }
    if (!(response.headers['cache-control'] ?? '')
        .toLowerCase()
        .contains('no-store')) {
      throw const FormatException('Gallery response is cacheable');
    }
    return payload!['data'] as Map<String, dynamic>;
  }

  @override
  Future<PublishedGallery> getPublishedGallery(GalleryHost host) async =>
      PublishedGallery.fromJson(
        (await _galleryRequest(host, 'GET', '', includeAuth: false))!,
      );

  @override
  Future<DraftGallery?> getGalleryDraft(GalleryHost host) async {
    final payload =
        await _galleryRequest(host, 'GET', '/draft', includeAuth: true);
    return payload == null ? null : DraftGallery.fromJson(payload);
  }

  @override
  Future<void> saveGalleryDraft(
    GalleryHost host, {
    required int expectedRevision,
    required String mutationId,
    required GalleryLayout? layout,
  }) async {
    await _galleryRequest(
      host,
      'PUT',
      '/draft',
      includeAuth: true,
      body: {
        'expectedRevision': expectedRevision,
        'mutationId': mutationId,
        'layout': layout?.toJson(),
      },
    );
  }

  @override
  Future<void> publishGallery(
    GalleryHost host, {
    required int expectedRevision,
    required String mutationId,
  }) async {
    await _galleryRequest(
      host,
      'POST',
      '/publish',
      includeAuth: true,
      body: {'expectedRevision': expectedRevision, 'mutationId': mutationId},
    );
  }

  BackendApiService._internal() {
    // Ensure a single, consistent HTTP client across the app.
    // On Flutter Web, this enables credentialed requests (cookies) when needed.
    _client = createPlatformHttpClient();
  }

  http.Client _client = http.Client();
  // Carries the existing public-read boundary to its transport calls so
  // standalone and authentication requests keep their current behavior.
  static const Object _publicReadRetryZoneKey = Object();
  static const int _restrictionReadMaxRetries = 2;
  static const Duration _restrictionReadRetryBudget = Duration(seconds: 8);
  final Map<String, Future<http.Response>> _restrictionReadRetryFlights =
      <String, Future<http.Response>>{};
  DateTime Function()? _restrictionReadRetryNowForTesting;
  Duration Function()? _restrictionReadRetryElapsedForTesting;
  Future<void> Function(Duration)? _restrictionReadRetryDelayForTesting;
  AuthSessionCoordinator? _authCoordinator;
  TwoFactorRequiredException? _heldSecondStep;
  String? _heldSecondStepWallet;
  bool _askingSecondStep = false;
  bool _heldSecondStepLapsed = false;

  AuthAttempt _signInAttempt() => AuthAttempt._active ?? AuthAttempt();

  // An ordinary login, even to the same account, starts a new session.
  // Restoring a verified browser family only advances the credential epoch.
  int _sessionStartEpoch = 0;

  /// Changes when somebody signs in or out, not when a session is renewed.
  int get sessionStartEpoch => _sessionStartEpoch;

  final _epochChanges = ValueNotifier<int>(0);
  Listenable get authSessionChanges => _epochChanges;

  // Web browser-session state (backend_api_service_browser_session.dart). Native
  // never sets these, and the session endpoints are never called there.
  BrowserSessionController? _browserSessionController;
  bool Function() _browserSessionIsWeb = _browserSessionIsWebPlatform;
  _BrowserRestoreFlight? _browserRestoreFlight;
  // The bearer this tab holds because a browser session issued or restored it.
  String? _browserBoundToken;
  DateTime? _browserRestoreRetryAt;
  // Set when the server refused the session or the user signed out; a sign-in clears it.
  bool _browserRestoreBlocked = false;

  /// Set when this tab cleared itself because the cookie restored another
  /// session; a cookie logout from here would end that one.
  bool _browserCookieBelongsElsewhere = false;
  bool get browserCookieBelongsElsewhere => _browserCookieBelongsElsewhere;
  bool _browserSessionRestoreUnavailable = false;
  // Waits bound only how long a caller stops waiting. The browser request keeps
  // its cross-tab lock until it settles, and a late result never adopts.
  Duration _browserSessionRestoreWait = const Duration(seconds: 15);
  Duration _browserSessionOperationWait = const Duration(seconds: 5);
  // Logout-intent stores: the shared marker first, a tab-scoped fallback second.
  // Null until first use; tests inject them.
  BrowserSessionLogoutIntentStore? _browserLogoutPrimaryStore;
  BrowserSessionLogoutIntentStore? _browserLogoutFallbackStore;
  // Generation of the newest logout intent. Only that generation may clear the
  // markers, so a late confirmation of an older intent cannot erase a newer one.
  int _browserLogoutIntentSeq = 0;
  // A timed-out platform write can still land against a later cookie.
  final _browserMarkerWrites = <Object>{};
  // A logout is owed to the server and not yet confirmed. Cleared only by a
  // confirmed revocation of the newest intent.
  bool _browserLogoutUnconfirmed = false;
  // The newest intent could not be written to any store.
  bool _browserLogoutIntentUnwritten = false;

  /// Bumped at every credential commit and sign-out. Account requests capture it when
  /// they start and drop their local writes once it has moved on, so a response
  /// that lands after sign-out cannot repopulate the next session's state.
  int _authSessionEpoch = 0;
  bool _sessionEnded = false;
  int? _sessionCleanupEpoch;
  Future<CredentialCleanupResult>? _credentialClearFuture;
  Future<void>? _sessionCleanupFuture;

  /// Epoch of the current credential session; changes on commit and sign-out.
  @override
  int get authSessionEpoch => _authSessionEpoch;

  Future<void> _authSessionMutationTail = Future<void>.value();

  /// Longest time one auth-session mutation waits for the previous holder.
  ///
  /// Choice (no deadlock): sign-out and account switch never wait unboundedly.
  /// The epoch is invalidated synchronously before any wait, so a stuck lease
  /// can only no-op at its next epoch check. After this bound the queued
  /// mutation proceeds. A platform write already in flight at that moment can
  /// still land late; the lease rolls its own keys back when it resumes.
  @visibleForTesting
  static Duration authSessionMutationMaxWait = const Duration(seconds: 2);

  /// How long a page waits for an artwork, its own picture or a gallery. A slow
  /// connection is not a failure, so it is as long as for every other read.
  @visibleForTesting
  static Duration recordReadWait = AppConfig.requestTimeout;

  Future<T> _withAuthSessionMutationLock<T>(
    Future<T> Function() operation,
  ) async {
    final previous = _authSessionMutationTail;
    final release = Completer<void>();
    _authSessionMutationTail = release.future;
    try {
      await previous.timeout(authSessionMutationMaxWait, onTimeout: () {});
      return await operation();
    } finally {
      if (!release.isCompleted) release.complete();
    }
  }

  /// Runs a short local commit while token replacement and sign-out are
  /// serialized behind it. Returns false when the session epoch no longer
  /// matches [expectedEpoch] at entry or exit. Network work must finish before
  /// calling this; exceptions from [localCommit] propagate. The lease is
  /// always released in `finally`.
  Future<bool> withAuthSessionLease(
    int expectedEpoch,
    Future<void> Function() localCommit,
  ) {
    if (expectedEpoch != _authSessionEpoch) return Future<bool>.value(false);
    return _withAuthSessionMutationLock(() async {
      if (expectedEpoch != _authSessionEpoch) return false;
      await localCommit();
      return expectedEpoch == _authSessionEpoch;
    });
  }

  MediaUploadOptimizer _mediaUploadOptimizer = const MediaUploadOptimizer();

  // Used only for diagnostic logging; the actual behavior is determined by the
  // platform client returned by [createPlatformHttpClient()].
  bool get _webCredentialsExpected => kIsWeb;

  @override
  final String baseUrl = AppConfig.baseApiUrl;
  final PublicFallbackService _publicFallbackService = PublicFallbackService();
  final PublicActionOutboxService _publicActionOutboxService =
      PublicActionOutboxService();
  String? _authToken;
  String? _credentialTargetToken;
  String? _authWalletCanonical;
  // How the live credential was obtained, kept beside it so account screens
  // can read it without waiting on storage. Cleared with the credential.
  AuthSignInMethod _signInMethod = AuthSignInMethod.unknown;
  String? _preferredWalletCanonical;
  AuthCredentialStore _credentialStore = AuthCredentialStore();
  Future<void>? _authInitFuture;
  final Map<String, DateTime> _rateLimitResets = {};
  final Map<String, Future<List<Map<String, dynamic>>>>
      _pendingCommunityPeopleReads =
      <String, Future<List<Map<String, dynamic>>>>{};
  final Map<String, DateTime> _debugLogThrottle = <String, DateTime>{};
  Duration? _lastMultipartTimeoutForTesting;
  String? _lastRequestId;

  bool? _exhibitionsApiAvailable;
  bool? _institutionsApiAvailable;
  bool? _eventsApiAvailable;

  bool? get exhibitionsApiAvailable => _exhibitionsApiAvailable;
  bool? get institutionsApiAvailable => _institutionsApiAvailable;
  bool? get eventsApiAvailable => _eventsApiAvailable;
  String? get lastRequestId => _lastRequestId;

  /// Obtains an ephemeral relay credential from the authenticated control
  /// plane. This is deliberately a backend-service concern: providers only
  /// coordinate state and must never know the TURN endpoint or wire shape.
  ///
  /// A relay is optional. Failure therefore returns an empty configuration so
  /// direct ICE can still be attempted; no permanent credential is cached.
  Future<IceConfiguration> fetchTurnIceConfiguration() async {
    if ((_authToken ?? '').trim().isEmpty) return const IceConfiguration();
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/turn/credentials'),
        headers: const <String, String>{'Content-Type': 'application/json'},
        body: jsonEncode(const <String, Object?>{}),
        timeout: const Duration(seconds: 12),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const IceConfiguration();
      }
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? decoded['data'] : null;
      if (data is! Map) return const IceConfiguration();
      final urls = (data['urls'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .toList(growable: false);
      final stunUrls = <String>{
        ...((data['stunUrls'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>()),
        ...urls.where((url) => url.startsWith('stun:')),
      };
      final stun = stunUrls.map(StunServer.new).toList(growable: false);
      final username = data['username'] as String?;
      final credential = data['credential'] as String?;
      final expiresAt = DateTime.tryParse(data['expiresAt'] as String? ?? '');
      if (username == null || credential == null || expiresAt == null) {
        return IceConfiguration(stun: stun);
      }
      final turn = TurnCredentials(
        urls: urls,
        username: username,
        credential: credential,
        expiresAt: expiresAt,
      );
      final now = DateTime.now();
      turn.validate(now: now, issuedAt: now);
      return IceConfiguration(stun: stun, turn: turn);
    } on Object {
      return const IceConfiguration();
    }
  }

  /// Whether a backend account session (JWT) is currently loaded.
  ///
  /// Guests have no session; callers should skip auth-only endpoints
  /// (saved items, follow status, self achievements) when this is false.
  bool get hasAuthSession => (_authToken ?? '').isNotEmpty;

  /// Whether any wallet identity is stored locally (preferred wallet or a
  /// persisted wallet address). Distinguishes signed-in-but-tokenless states
  /// (e.g. cookie-backed sessions) from true guests.
  void bindAuthCoordinator(AuthSessionCoordinator coordinator) {
    _authCoordinator = coordinator;
  }

  /// Hint the API layer about the currently active wallet.
  ///
  /// This is important on web/desktop where tokens can be persisted across
  /// sessions and the connected wallet may change; marker CRUD endpoints are
  /// ownership-gated and will return 403 when the token belongs to a different
  /// wallet.
  void setPreferredWalletAddress(
    String? walletAddress, {
    bool persist = true,
    int? expectedAuthSessionEpoch,
    String? expectedAccountKey,
  }) {
    if (!AppConfig.web3Enabled) {
      _preferredWalletCanonical = null;
      return;
    }
    final accountKey = (expectedAccountKey ?? '').trim();
    if (accountKey.isNotEmpty && !isSessionOfAccount(accountKey)) return;
    if (expectedAuthSessionEpoch != null &&
        expectedAuthSessionEpoch != _authSessionEpoch) {
      return;
    }
    final canonical = WalletUtils.canonical(walletAddress);
    _preferredWalletCanonical = canonical.isEmpty ? null : canonical;

    // Best-effort persistence so cold-start auth can re-issue correctly.
    final raw = (walletAddress ?? '').trim();
    if (!persist || raw.isEmpty) return;
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (accountKey.isNotEmpty && !isSessionOfAccount(accountKey)) return;
        if (expectedAuthSessionEpoch != null &&
            expectedAuthSessionEpoch != _authSessionEpoch) {
          return;
        }
        await prefs.setString(PreferenceKeys.walletAddress, raw);
      } catch (_) {
        // Ignore persistence failures.
      }
    }());
  }

  @visibleForTesting
  String? get preferredWalletForTesting => preferredWalletAddress;

  /// The canonical wallet currently preferred for wallet-scoped API requests.
  String? get preferredWalletAddress => _preferredWalletCanonical;

  Map<String, dynamic>? _tryDecodeJwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      final payload = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(payload));
      final parsed = jsonDecode(decoded);
      if (parsed is Map<String, dynamic>) return parsed;
    } catch (_) {}
    return null;
  }

  String? _tryExtractWalletFromToken(String? token) {
    if (!AppConfig.web3Enabled) return null;
    final t = (token ?? '').trim();
    if (t.isEmpty) return null;
    final payload = _tryDecodeJwtPayload(t);
    if (payload == null) return null;

    // Prefer explicit wallet claims first.
    for (final key in const ['walletAddress', 'wallet_address', 'wallet']) {
      final raw = (payload[key] ?? '').toString();
      final canonical = WalletUtils.canonical(raw);
      if (canonical.isNotEmpty) return canonical;
    }

    // Backward compatibility: only use id/sub claims when value actually
    // looks like a wallet to avoid treating UUIDs as wallet addresses.
    for (final key in const ['user_id', 'id', 'sub']) {
      final raw = (payload[key] ?? '').toString();
      final canonical = WalletUtils.canonical(raw);
      if (canonical.isEmpty) continue;
      // An account UUID is an identity, never a wallet. looksLikeWallet accepts
      // a long hyphenated string, so it is excluded explicitly.
      if (WalletUtils.isAccountUuid(canonical)) continue;
      if (WalletUtils.looksLikeWallet(canonical)) {
        return canonical;
      }
    }
    return null;
  }

  AuthSignInMethod inferSignInMethodFromClaims([Map<String, dynamic>? claims]) {
    final resolvedClaims = claims ?? getCurrentAuthTokenClaims();
    if (resolvedClaims == null) return AuthSignInMethod.unknown;

    final provider = (resolvedClaims['authProvider'] ??
            resolvedClaims['auth_provider'] ??
            resolvedClaims['provider'] ??
            resolvedClaims['signInMethod'] ??
            resolvedClaims['signin_method'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();
    if (provider.contains('google')) {
      return AuthSignInMethod.google;
    }
    if (provider.contains('email') || provider.contains('password')) {
      return AuthSignInMethod.email;
    }
    if (provider.contains('wallet') || provider.contains('solana')) {
      return AppConfig.web3Enabled
          ? AuthSignInMethod.wallet
          : AuthSignInMethod.unknown;
    }
    if (provider.contains('passkey')) {
      return AuthSignInMethod.passkey;
    }

    final email = (resolvedClaims['email'] ??
            resolvedClaims['emailAddress'] ??
            resolvedClaims['email_address'] ??
            '')
        .toString()
        .trim();
    if (email.isNotEmpty) return AuthSignInMethod.email;

    final wallet = getCurrentAuthWalletAddress();
    if ((wallet ?? '').isNotEmpty) return AuthSignInMethod.wallet;

    return AuthSignInMethod.unknown;
  }

  Future<void> setLastSignInMethod(
    AuthSignInMethod method, {
    int? sessionEpoch,
  }) async {
    if (!AppConfig.web3Enabled && method == AuthSignInMethod.wallet) {
      _signInMethod = AuthSignInMethod.unknown;
      return;
    }
    final epoch = sessionEpoch ?? _authSessionEpoch;
    final value = _authSignInMethodToStorageValue(method);
    if (epoch == _authSessionEpoch) _signInMethod = method;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (epoch != _authSessionEpoch || AuthAttempt._active?.current == false) {
        return;
      }
      if (value.isEmpty) {
        await prefs.remove(PreferenceKeys.authLastSignInMethodV1);
      } else {
        await prefs.setString(PreferenceKeys.authLastSignInMethodV1, value);
      }
    } catch (e) {
      AppConfig.debugPrint(
          'BackendApiService.setLastSignInMethod failed (${e.runtimeType})');
    }
  }

  Future<AuthSignInMethod> getLastSignInMethod() async {
    if (!AppConfig.web3Enabled) return AuthSignInMethod.unknown;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = _authSignInMethodFromStorageValue(
        prefs.getString(PreferenceKeys.authLastSignInMethodV1),
      );
      if (stored != AuthSignInMethod.unknown && hasAuthSession) {
        _signInMethod = stored;
      }
      return stored;
    } catch (e) {
      AppConfig.debugPrint(
          'BackendApiService.getLastSignInMethod failed (${e.runtimeType})');
      return AuthSignInMethod.unknown;
    }
  }

  /// How the live credential was obtained, readable synchronously: the method
  /// recorded at sign-in, else what the token's claims say. Unknown without a
  /// credential.
  AuthSignInMethod get currentSignInMethod {
    if (!hasAuthSession) return AuthSignInMethod.unknown;
    if (_signInMethod != AuthSignInMethod.unknown) return _signInMethod;
    return inferSignInMethodFromClaims();
  }

  Future<AuthSignInMethod> resolveLastSignInMethod({
    bool inferFromToken = true,
  }) async {
    final stored = await getLastSignInMethod();
    if (stored != AuthSignInMethod.unknown || !inferFromToken) {
      return stored;
    }
    final inferred = inferSignInMethodFromClaims();
    if (inferred != AuthSignInMethod.unknown) {
      await setLastSignInMethod(inferred);
    }
    return inferred;
  }

  @visibleForTesting
  void setHttpClient(http.Client client) {
    _client = client;
  }

  @visibleForTesting
  void setRestrictionReadRetryClockForTesting({
    DateTime Function()? now,
    Duration Function()? elapsed,
    Future<void> Function(Duration)? delay,
  }) {
    _restrictionReadRetryNowForTesting = now;
    _restrictionReadRetryElapsedForTesting = elapsed;
    _restrictionReadRetryDelayForTesting = delay;
  }

  @visibleForTesting
  void setMediaUploadOptimizerForTesting(MediaUploadOptimizer optimizer) {
    _mediaUploadOptimizer = optimizer;
  }

  @visibleForTesting
  void resetCredentialStoreForTesting({AuthCredentialStore? store}) {
    _credentialStore = store ?? AuthCredentialStore();
    _authInitFuture = null;
    _closureReceiptLoaded = false;
    _closureReceiptRaw = null;
    _acceptedClosureOperationIds.clear();
    closureReceiptStorageTimeout = const Duration(seconds: 10);
    closureDeleteTimeoutForTesting = null;
    // A lock taken under one test's fake clock never opens for the next.
    _authSessionMutationTail = Future<void>.value();
    _heldSecondStep = null;
    _askingSecondStep = false;
    _sessionEnded = false;
    _sessionCleanupEpoch = null;
    _credentialClearFuture = null;
    _sessionCleanupFuture = null;
  }

  /// Forgets waits that a finished test left open in a zone that no longer runs.
  @visibleForTesting
  void discardPendingSessionWorkForTesting() {
    _credentialStore.discardQueueForTesting();
    _authSessionMutationTail = Future<void>.value();
    _credentialClearFuture = null;
    _sessionCleanupFuture = null;
  }

  @visibleForTesting
  void setAuthTokenForTesting(String? token) {
    if ((token ?? '').isEmpty) _signInMethod = AuthSignInMethod.unknown;
    _liveSecurityEmail = null;
    _authToken = token;
    _credentialTargetToken = token;
    _authWalletCanonical = _tryExtractWalletFromToken(token);
    _sessionEnded = false;
    _sessionCleanupEpoch = null;
    _credentialClearFuture = null;
    _sessionCleanupFuture = null;
    AccountIdentity.setAccountKey(_accountKeyOf(token));
  }

  @visibleForTesting
  void refreshAuthSessionForTesting(String token) {
    _authSessionEpoch += 1;
    if (authAccountKey.isEmpty || authAccountKey != _accountKeyOf(token)) {
      _sessionStartEpoch = _authSessionEpoch;
    }
    setAuthTokenForTesting(token);
    _epochChanges.value = _authSessionEpoch;
  }

  @visibleForTesting
  Duration? get lastMultipartTimeoutForTesting =>
      _lastMultipartTimeoutForTesting;

  void _debugLogThrottled(
    String key,
    String message, {
    Duration throttle = const Duration(seconds: 8),
  }) {
    if (!kDebugMode) return;
    final now = DateTime.now();
    final lastAt = _debugLogThrottle[key];
    if (lastAt != null && now.difference(lastAt) < throttle) return;
    _debugLogThrottle[key] = now;
    AppConfig.debugPrint(message);
  }

  bool get _hasInitializedBinding {
    try {
      WidgetsBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isExhibitionsPath(Uri uri) {
    final path = uri.path;
    return path.startsWith('/api/exhibitions') ||
        path.contains('/api/exhibitions/');
  }

  bool _isExhibitionsRootPath(Uri uri) {
    final segments = uri.pathSegments;
    if (segments.length < 2) return false;
    return segments[0] == 'api' &&
        segments[1] == 'exhibitions' &&
        segments.length == 2;
  }

  int? _tryParseRequestFailedStatus(Object error) {
    if (error is BackendApiRequestException && error.statusCode != 0) {
      return error.statusCode;
    }
    // _fetchJson throws Exception('Request failed: <code>')
    final message = error.toString();
    final match = RegExp(r'Request failed: (\d{3})').firstMatch(message);
    if (match == null) return null;
    return int.tryParse(match.group(1) ?? '');
  }

  String _rateLimitKey(String method, Uri uri) =>
      '${method.toUpperCase()} ${uri.path}';

  bool _isRateLimited(String key) {
    final resetAt = _rateLimitResets[key];
    if (resetAt == null) return false;
    if (resetAt.isBefore(DateTime.now())) {
      _rateLimitResets.remove(key);
      return false;
    }
    return true;
  }

  void _markRateLimited(
    String key,
    http.Response response, {
    int defaultWindowMs = 60000,
  }) {
    int windowMs = defaultWindowMs;
    final retryAfter = parseHttpRetryAfter(response.headers['retry-after']);
    if (retryAfter != null) {
      windowMs = retryAfter.inMilliseconds;
    }
    try {
      if (retryAfter == null && response.body.isNotEmpty) {
        final parsed = jsonDecode(response.body);
        if (parsed is Map<String, dynamic>) {
          final fromBody = parsed['windowMs'] ??
              parsed['window_ms'] ??
              parsed['retryAfterMs'] ??
              parsed['retry_after_ms'];
          if (fromBody is num) {
            windowMs = fromBody.toInt();
          }
        }
      }
    } catch (_) {}
    final resetAt = DateTime.now().add(Duration(milliseconds: windowMs));
    _rateLimitResets[key] = resetAt;
    _debugLogThrottled(
      'rate_limit_set:$key',
      'BackendApiService: rate limit set for $key until $resetAt (window ${windowMs}ms)',
      throttle: const Duration(seconds: 20),
    );
  }

  String _rateLimitMessage(String key) {
    final resetAt = _rateLimitResets[key];
    if (resetAt == null) return 'Rate limit exceeded. Please retry shortly.';
    final remaining = resetAt.difference(DateTime.now());
    if (remaining.isNegative) {
      return 'Rate limit exceeded. Please retry shortly.';
    }
    final mins = remaining.inMinutes;
    final secs = remaining.inSeconds % 60;
    final human = mins > 0 ? '${mins}m ${secs}s' : '${secs}s';
    return 'Rate limit exceeded. Please retry in ~$human.';
  }

  Map<String, dynamic> _sanitizeDiagnosticsMetadata(
    Map<String, dynamic> input,
  ) {
    final output = <String, dynamic>{};
    input.forEach((key, value) {
      final lower = key.toLowerCase();
      final secret = lower.contains('authorization') ||
          lower.contains('cookie') ||
          lower.contains('token') ||
          lower.contains('password') ||
          lower.contains('secret') ||
          lower.contains('private') ||
          lower.contains('seed') ||
          lower.contains('mnemonic') ||
          lower.contains('backup');
      if (secret) {
        output[key] = '[redacted]';
      } else if (value is String) {
        output[key] = _redactDiagnosticsString(value);
      } else if (value is Map) {
        output[key] = _sanitizeDiagnosticsMetadata(
          Map<String, dynamic>.from(value),
        );
      } else {
        output[key] = value;
      }
    });
    return output;
  }

  String _redactDiagnosticsString(String value) {
    var out = value;
    out = out.replaceAll(
      RegExp(r'Bearer\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false),
      'Bearer [redacted]',
    );
    out = out.replaceAll(
      RegExp(
        r'(token|password|secret|private[_-]?key)=([^&\s]+)',
        caseSensitive: false,
      ),
      r'$1=[redacted]',
    );
    out = out.replaceAll(
      RegExp(r'postgres(?:ql)?://[^\s]+', caseSensitive: false),
      'postgres://[redacted]',
    );
    out = out.replaceAll(
      RegExp(r'redis(?:s)?://[^\s]+', caseSensitive: false),
      'redis://[redacted]',
    );
    return out.length > 1000 ? out.substring(0, 1000) : out;
  }

  /// Best-effort, single attempt: diagnostics carry no bearer token and are
  /// never retried or failed over, so a broken backend cannot amplify reports.
  Future<http.Response?> postClientDiagnostics(String jsonBody) async {
    try {
      return await _post(
        Uri.parse('$baseUrl/api/diagnostics/error'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
        body: jsonBody,
        isIdempotent: false,
        timeout: const Duration(seconds: 5),
      );
    } catch (_) {
      return null;
    }
  }

  static const Duration _diagnosticsRepeatWindow = Duration(minutes: 5);
  final Map<String, DateTime> _diagnosticsLastReportAt = <String, DateTime>{};

  /// Tests that install counting/asserting MockClients set this so the
  /// fire-and-forget failure reports don't race their request expectations
  /// (the singleton client means a late report can even land in the next
  /// test's mock).
  @visibleForTesting
  static bool disableHttpFailureDiagnosticsForTesting = false;

  static String _diagnosticsPathWithoutQuery(String rawPath) {
    final queryStart = rawPath.indexOf('?');
    return queryStart < 0 ? rawPath : rawPath.substring(0, queryStart);
  }

  static final RegExp _diagnosticsUuidSegment = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _diagnosticsNumericSegment = RegExp(r'^\d+$');
  static final RegExp _diagnosticsHexSegment = RegExp(
    r'^0x[0-9a-fA-F]+$',
    caseSensitive: false,
  );
  static final RegExp _diagnosticsBase58Segment = RegExp(
    r'^[1-9A-HJ-NP-Za-km-z]{32,}$',
  );

  /// Collapses identifier-like path segments so `/api/profiles/<id>` reports
  /// for different ids share one dedupe key.
  static String _diagnosticsDedupePath(String path) {
    return _diagnosticsPathWithoutQuery(path).split('/').map((segment) {
      if (segment.isEmpty) return segment;
      if (_diagnosticsUuidSegment.hasMatch(segment) ||
          _diagnosticsNumericSegment.hasMatch(segment) ||
          _diagnosticsHexSegment.hasMatch(segment) ||
          _diagnosticsBase58Segment.hasMatch(segment)) {
        return ':id';
      }
      return segment;
    }).join('/');
  }

  void _captureHttpFailureDiagnostics({
    required String method,
    required Uri uri,
    required http.Response response,
  }) {
    if (disableHttpFailureDiagnosticsForTesting) return;
    if (uri.path == '/api/diagnostics/error') return;
    final status = response.statusCode;
    if (status < 500 && status != 401 && status != 403) return;
    // 401/403 without a session is an expected guest outcome, not a defect;
    // reporting each one doubles guest request volume for no signal.
    if ((status == 401 || status == 403) && !hasAuthSession) return;
    // Nor is the server asking for a fresh sign-in or the second step.
    if ((status == 401 || status == 403) &&
        const {'REAUTH_REQUIRED', 'TWO_FACTOR_REQUIRED'}.contains(
            BackendApiRequestException(
                    statusCode: status, path: '', body: response.body)
                .apiCode)) {
      return;
    }
    // Dedupe repeats: one report per method+normalized path+status per window.
    final path = _diagnosticsPathWithoutQuery(_loggablePath(uri.path));
    final dedupeKey = '$method ${_diagnosticsDedupePath(path)} $status';
    final lastAt = _diagnosticsLastReportAt[dedupeKey];
    final now = DateTime.now();
    if (lastAt != null && now.difference(lastAt) < _diagnosticsRepeatWindow) {
      return;
    }
    _diagnosticsLastReportAt[dedupeKey] = now;
    if (_diagnosticsLastReportAt.length > 200) {
      _diagnosticsLastReportAt.removeWhere(
        (_, at) => now.difference(at) >= _diagnosticsRepeatWindow,
      );
    }

    unawaited(AuthAttempt.announce(() async {
      try {
        final context = KubusClientContext.instance.snapshot;
        final payload = <String, dynamic>{
          'eventId': TelemetryUuid.v4(),
          'source': 'flutter_http',
          'severity': status >= 500 ? 'error' : 'warning',
          'message': 'HTTP $status ${method.toUpperCase()} $path',
          'clientVersion': AppInfo.fullVersion,
          'buildNumber': AppInfo.buildNumber,
          'platform': defaultTargetPlatform.name,
          'screenRoute': context?.screenRoute ?? path,
          'screenName': context?.screenName,
          'flowStage': context?.flowStage,
          'sessionId': context?.sessionId,
          'requestId': _lastRequestId,
          'metadata': _sanitizeDiagnosticsMetadata({
            'method': method.toUpperCase(),
            'path': path,
            'status_code': status,
          }),
        };
        final jsonBody = jsonEncode(payload);
        if (utf8.encode(jsonBody).length > 16 * 1024) return;
        await postClientDiagnostics(jsonBody);
      } catch (_) {}
    }));
  }

  /// Ensure an existing backend account session is loaded.
  ///
  /// This restores JWT state only. It does not create/register an account and
  /// never implies local or external signer restoration.
  Future<void> ensureAuthLoaded({String? walletAddress}) async {
    // Fast path when token already present
    if ((_authToken ?? '').isNotEmpty) {
      return;
    }
    // Await any inflight initialization first
    if (_authInitFuture != null) {
      await _authInitFuture!;
      if ((_authToken ?? '').isNotEmpty) {
        return;
      }
    }
    // Run initialization (allowed to retry when token still missing).
    // Deliberately session-only: signer-backed login is handled by
    // ensureSessionForActiveSigner in the auth transport part.
    _authInitFuture = AuthAttempt.announce(() => _doAuthInit(walletAddress));
    await _authInitFuture;
  }

  Future<void> _doAuthInit(String? walletAddress) async {
    try {
      await loadAuthToken();
    } finally {
      _authInitFuture = null;
    }
  }

  /// Ensure stored session state is loaded.
  ///
  /// This intentionally does not issue or register a token for a stored wallet.
  /// Wallet-root account bootstrap is explicit, and signer-backed login must
  /// go through the challenge/sign/login flow.
  Future<void> _ensureAuthWithStoredWallet() async {
    // If token already loaded, nothing to do
    if ((_authToken ?? '').isNotEmpty) return;
    // Try to load token from storage
    await loadAuthToken();
    if ((_authToken ?? '').isNotEmpty) return;
  }

  Future<void> _ensureAuthBeforeRequest({String? walletAddress}) async {
    // Determine which wallet we should be authenticated as.
    //
    // SECURITY: Never auto-issue or switch auth tokens for an arbitrary
    // wallet passed in from a *read* path (e.g. viewing someone else's
    // profile). The only wallet we should authenticate as on the client is
    // the user's own connected/preferred wallet.
    //
    // Rule:
    // - If we have a preferred wallet, we only honor walletAddress when it
    //   matches that preferred wallet.
    // - If we do NOT have a preferred wallet yet (cold start), we can honor
    //   walletAddress (used by explicit sign-in/connect flows).
    final preferredCanonical = (_preferredWalletCanonical ?? '').trim();
    final requestedCanonical = WalletUtils.canonical(walletAddress);
    final canHonorRequested = requestedCanonical.isNotEmpty &&
        (preferredCanonical.isEmpty ||
            requestedCanonical == preferredCanonical);
    final desiredCanonical = canHonorRequested
        ? requestedCanonical
        : (preferredCanonical.isNotEmpty
            ? preferredCanonical
            : requestedCanonical);

    if (preferredCanonical.isNotEmpty &&
        requestedCanonical.isNotEmpty &&
        requestedCanonical != preferredCanonical) {
      _debugLogThrottled(
        'ignored_wallet_mismatch',
        'BackendApiService: ignoring requested wallet for auth (mismatch with preferred wallet)',
        throttle: const Duration(seconds: 20),
      );
    }

    // If we already have a token but it's for a different wallet, re-issue.
    if ((_authToken ?? '').isNotEmpty && desiredCanonical.isNotEmpty) {
      _authWalletCanonical ??= _tryExtractWalletFromToken(_authToken);
      final currentCanonical = _authWalletCanonical ?? '';
      if (currentCanonical.isNotEmpty && currentCanonical != desiredCanonical) {
        _debugLogThrottled(
          'auth_wallet_mismatch',
          'BackendApiService: auth token wallet mismatch, re-issuing token',
          throttle: const Duration(seconds: 15),
        );
        // Clear the mismatched account token. Re-authentication must be
        // performed explicitly through wallet signature or linked auth.
        await clearAuth();
      }
    }

    if ((_authToken ?? '').isNotEmpty) return;
    await _ensureAuthWithStoredWallet();
    if ((_authToken ?? '').isNotEmpty) return;
    await ensureAuthLoaded(walletAddress: desiredCanonical);
  }

  /// [_ensureAuthBeforeRequest] for a change: whoever starts it also sends it.
  /// Reads keep the plain form, they may be answered for the restored session.
  Future<void> _ensureAuthBeforeWrite({String? walletAddress}) async {
    final startedWith = _authToken;
    await _ensureAuthBeforeRequest(walletAddress: walletAddress);
    _throwIfWriterChanged(startedWith);
  }

  /// Whether the signed-in session is still the one [token] belonged to.
  ///
  /// A session is compared by its account, not by its bearer. [_request] may
  /// refresh the bearer before it sends a request: its pre-send restore commits
  /// a new token and a new session epoch for the same account. Comparing the raw
  /// token or the epoch would then refuse a private body the same account is
  /// entitled to. A sign-out, or a different account, still refuses it. A token
  /// with no account id (not a JWT) can only be matched exactly.
  ///
  /// While another account's commit is pending, the live token still belongs to
  /// the old account, so the account comparison below would accept a read of
  /// it. The read is refused for that whole window: its bytes must not be
  /// handed out once the switch has begun. A same-account refresh has no
  /// pending switch, so it is unaffected.
  bool _isSameSession(String token) {
    if (hasPendingAccountSwitch) return false;
    final current = (_authToken ?? '').trim();
    final account = _accountKeyOf(token);
    if (account.isEmpty) return current == token;
    return _accountKeyOf(current) == account;
  }

  /// The account a token belongs to: its wallet and user id from the payload.
  /// Empty when the token cannot be read.
  String _authIdentityOf(String? token) {
    final payload = _tryDecodeJwtPayload((token ?? '').trim());
    if (payload == null) return '';
    final wallet = _tryExtractWalletFromToken(token) ?? '';
    final userId = (payload['user_id'] ?? payload['id'] ?? payload['sub'] ?? '')
        .toString()
        .trim();
    return '$wallet|$userId';
  }

  // A wallet address is not proof of an account. Reject conflicting claims.
  String? _tokenAccountId(String? token) {
    final claims = _tryDecodeJwtPayload(token ?? '');
    String? id;
    for (final name in const ['id', 'user_id', 'sub']) {
      final value = claims?[name];
      if (value == null) continue;
      if (value is! String ||
          value.trim().isEmpty ||
          (id != null && id != value)) {
        return null;
      }
      id = value;
    }
    return id;
  }

  /// The stable id of the account a token belongs to, for the device records
  /// kept per account. Empty when the token cannot be read (a guest).
  String _accountKeyOf(String? token) {
    final payload = _tryDecodeJwtPayload((token ?? '').trim());
    if (payload == null) return '';
    for (final claim in const ['user_id', 'id', 'sub']) {
      final value = (payload[claim] ?? '').toString().trim();
      if (value.isNotEmpty) return value;
    }
    return _tryExtractWalletFromToken(token) ?? '';
  }

  /// A change belongs to the account that started it. Waiting for a sign-in, a
  /// restored session or a retry can end under another account, and the change
  /// is then dropped, never sent in that account's name. A renewed credential
  /// of the same account, or a sign-in the change itself asked for, may send it.
  void _throwIfWriterChanged(String? writerToken) {
    final started = (writerToken ?? '').trim();
    final current = (_authToken ?? '').trim();
    // A guest's change may ask for a sign-in, and a signed-out one goes out
    // without an account and is refused by the server.
    if (started.isEmpty || current.isEmpty || started == current) return;
    if (_sameAuthenticatedAccount(started, current)) return;
    throw StateError('Authentication session changed');
  }

  /// The writer of a change that is repeated after the sign-in it asked for.
  /// Two credentials that name no account cannot be compared, so the answer of
  /// that sign-in counts for them. A readable one is still held to its account.
  String? _writerAfterReauth(String? writerToken) =>
      _accountKeyOf(writerToken).isEmpty && _accountKeyOf(_authToken).isEmpty
          ? _authToken
          : writerToken;

  /// Compares two credentials only when both name an authenticated account.
  /// The writer guard has separate guest/sign-out exemptions; request checks
  /// during an awaited closure read must never inherit those exemptions.
  bool _sameAuthenticatedAccount(String? firstToken, String? secondToken) {
    final started = (firstToken ?? '').trim();
    final current = (secondToken ?? '').trim();
    if (started.isEmpty || current.isEmpty) return false;
    if (started == current) return true;
    final writer = _accountKeyOf(started);
    final sender = _accountKeyOf(current);
    if (writer.isNotEmpty && writer == sender) return true;
    // A legacy token names its account by wallet only.
    final writerWallet = _tryExtractWalletFromToken(started) ?? '';
    final senderWallet = _tryExtractWalletFromToken(current) ?? '';
    return writerWallet.isNotEmpty &&
        WalletUtils.equals(writerWallet, senderWallet) &&
        (writer == writerWallet || sender == senderWallet);
  }

  /// Checks the credential that will actually be attached to a request.
  /// Session renewals can happen while the closure receipt is being read, so
  /// repeat that read once for a renewed credential of the same account.
  Future<void> _checkClosureForCurrentCredential(String token) async {
    var checkedToken = token;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (checkedToken.isNotEmpty && await _isClosurePendingFor(checkedToken)) {
        throw StateError(_closurePendingRefusal);
      }

      final currentToken = (_authToken ?? '').trim();
      if (currentToken == checkedToken) return;
      if (!_sameAuthenticatedAccount(checkedToken, currentToken)) {
        throw StateError('Authentication session changed');
      }

      // The receipt may have been stored while the previous check was in
      // flight. The renewed credential must observe the latest stored state.
      _closureReceiptLoaded = false;
      _closureReceiptRaw = null;
      checkedToken = currentToken;
    }

    throw StateError('Authentication session changed');
  }

  /// The live session's own account id (a JWT claim), or its wallet for a
  /// legacy token with no id claim; empty without a session. The owner
  /// (ProfileProvider) binds the held profile to the session with this; display
  /// code never reads it.
  String get authAccountKey => _accountKeyOf(_authToken);

  /// A session is held whose credential does not say whose it is, so nothing
  /// that arrives for an account can be shown to be meant for it.
  bool get isSessionUnnamed => authAccountKey.isEmpty && hasAuthSession;

  /// True when [response] names an account and another one is signed in.
  bool isResponseForAnotherAccount(Map<String, dynamic> response) {
    final data = response['data'] is Map ? response['data'] as Map : response;
    final user = data['user'] is Map ? data['user'] as Map : const {};
    final account = (user['userId'] ?? user['user_id'] ?? user['id'] ?? '')
        .toString()
        .trim();
    final current = authAccountKey;
    final returned = _accountKeyOf(_browserSessionTokenOf(response));
    if (account.isEmpty && returned.isNotEmpty) {
      return current.isNotEmpty && current != returned;
    }
    // An older token names its account by the wallet only.
    final wallet = (user['walletAddress'] ?? user['wallet_address'] ?? '')
        .toString()
        .trim();
    return current.isNotEmpty &&
        account.isNotEmpty &&
        current != account &&
        current != wallet;
  }

  /// The wallet the live session's token carries, or empty.
  String get authWalletAddress =>
      _authWalletCanonical ?? _tryExtractWalletFromToken(_authToken) ?? '';

  /// The account the session is moving to or already is: the credential target
  /// when a commit is pending, else the live token. The target is set
  /// synchronously with the epoch bump and cleared on sign-out, so from the
  /// instant another account's credential becomes the target this differs
  /// from the account an earlier operation started under. Empty for a guest.
  String get pendingAuthAccountKey =>
      _accountKeyOf(_credentialTargetToken ?? _authToken);

  /// True while a credential of another account than the live token's is the
  /// commit target: the live token no longer speaks for the session.
  bool get hasPendingAccountSwitch =>
      pendingAuthAccountKey != _accountKeyOf(_authToken);

  /// Whether the session still belongs to [accountKey]. A token refresh for the
  /// same person keeps it, so a screen opened for that person keeps working
  /// across the refresh. A sign-out, or another account signing in, ends it.
  ///
  /// It is judged against [pendingAuthAccountKey], not the live token: another
  /// account's sign-in ends the session when its commit starts, not when the
  /// commit has stored the new token. An empty key never matches, because a
  /// guest has no account and a token with no account id cannot be told apart.
  bool isSessionOfAccount(String accountKey) =>
      accountKey.isNotEmpty && pendingAuthAccountKey == accountKey;

  /// Native secure persistence; browser credentials remain in memory only.
  ///
  /// Returns the session epoch this token was committed under. A caller that
  /// keeps working across an await must use that value, not a later read of
  /// [authSessionEpoch]: a sign-out in the meantime would advance the live
  /// epoch and make the stale caller look current.
  Future<int> setAuthToken(String token, {int? expectedEpoch}) =>
      _commitAuthSession(token, expectedEpoch: expectedEpoch);

  /// Commits a credential pair. The epoch and the credential target advance
  /// synchronously here, before the commit waits for the mutation lock. An older
  /// commit still writing therefore sees it was superseded when it resumes and
  /// throws before the newer commit runs. The bump occurs before any await.
  Future<int> _commitAuthSession(
    String token, {
    String? refreshToken,
    int? expectedEpoch,
    AuthAttempt? attempt,
    bool renewal = false,
  }) async {
    attempt?.check();
    if (expectedEpoch != null && expectedEpoch != _authSessionEpoch) {
      throw StateError('Authentication request belongs to an ended session');
    }
    if (!renewal && _namesAnotherAccount(_authToken, token)) {
      clearAuth();
      expectedEpoch = _authSessionEpoch;
      if (attempt != null) {
        attempt._epoch = _authSessionEpoch;
        attempt._committedAccount = '';
      }
    }
    // A replacement session may not overtake cleanup for the account that
    // just left. Refreshing the still-running session is not a takeover.
    if (!renewal) {
      await AccountIdentity.waitForPendingCleanup().timeout(
        const Duration(seconds: 15),
      );
      attempt?.check();
      if (expectedEpoch != null && expectedEpoch != _authSessionEpoch) {
        throw StateError('Authentication request belongs to an ended session');
      }
    }
    _sessionEnded = false;
    _sessionCleanupEpoch = null;
    _credentialClearFuture = null;
    _sessionCleanupFuture = null;
    final epoch = ++_authSessionEpoch;
    if (!renewal) {
      _sessionStartEpoch = epoch;
      _liveSecurityEmail = null;
    }
    // A sign-in happened: the held question is answered.
    _heldSecondStep = null;
    _browserCookieBelongsElsewhere = false;
    _credentialTargetToken = token;
    if (attempt != null) {
      attempt._epoch = epoch;
      attempt._committedAccount = pendingAuthAccountKey;
    }
    AuthAttempt.announce(() => _epochChanges.value = epoch);
    final committed = await _withAuthSessionMutationLock(
      () => _commitAuthSessionLocked(
        token,
        epoch: epoch,
        attempt: attempt,
        refreshToken: refreshToken,
      ),
    );
    if (_hasInitializedBinding) unawaited(_rememberOnboarding(committed));
    return committed;
  }

  Future<int> _commitAuthSessionLocked(
    String token, {
    required int epoch,
    AuthAttempt? attempt,
    String? refreshToken,
  }) async {
    if (epoch != _authSessionEpoch) {
      throw StateError('Authentication session changed');
    }
    final previousIdentity = _authIdentityOf(_authToken);
    try {
      if (_namesAnotherAccount(_authToken, token)) {
        throw StateError('Authentication session changed');
      }
      // Checked before any secret is written, so a refused or account-switched
      // session never reaches storage.
      if (_hasInitializedBinding) {
        try {
          await _reconcileClosureReceiptFor(_accountKeyOf(token))
              .timeout(const Duration(seconds: 3));
        } on _AuthSessionClosureRefusal {
          rethrow;
        } catch (_) {
          throw const _AuthSessionCredentialReadFailure();
        }
        if (epoch != _authSessionEpoch) {
          throw StateError('Authentication session changed');
        }
      }
      attempt?.check();
      bool stored;
      if (!_hasInitializedBinding) {
        stored = true;
      } else {
        try {
          stored = await _credentialStore
              .saveSession(token, refreshToken)
              .timeout(const Duration(seconds: 3));
        } catch (_) {
          if (epoch == _authSessionEpoch) {
            throw const _AuthSessionCredentialWriteFailure();
          }
          rethrow;
        }
        if (!stored && epoch == _authSessionEpoch) {
          throw const _AuthSessionCredentialWriteFailure();
        }
      }
      if (!stored || epoch != _authSessionEpoch) {
        throw StateError('Authentication session changed');
      }
      attempt?.check();
      if (attempt != null && attempt._issuedGeneration != null) {
        if (attempt._issuedGeneration != _browserLogoutIntentSeq) {
          throw StateError('Browser session changed');
        }
        _browserBoundToken = token;
      }
    } catch (error, stack) {
      if (epoch == _authSessionEpoch) {
        // Invalidate synchronously. The store serializes late writes with
        // deletion, but neither a failed save nor its cleanup owns the cookie.
        final invalidatedEpoch = _invalidateAuthSession();
        unawaited(AccountIdentity.runCleanup(
          AccountCleanupKind.session,
          () => _withAuthSessionMutationLock(
            () => _finishClearAuth(invalidatedEpoch),
          ),
        ));
        if (error is _AuthSessionCredentialWriteFailure ||
            error is _AuthSessionCredentialReadFailure) {
          Error.throwWithStackTrace(
            AuthSessionCommitFailure(invalidatedEpoch),
            stack,
          );
        }
      }
      Error.throwWithStackTrace(error, stack);
    }

    // The last check and installation are one synchronous decision. Nothing
    // below can turn it back into a failed sign-in, even a leaving route.
    _authToken = token;
    _authWalletCanonical = _tryExtractWalletFromToken(token);
    _sessionEnded = false;
    attempt?._keepIssue?.complete(true);
    attempt?._keepIssue = null;
    attempt?._issuedGeneration = null;
    AuthAttempt.announce(() {
      AccountIdentity.setAccountKey(_accountKeyOf(token));
      if (previousIdentity.isNotEmpty &&
          previousIdentity != _authIdentityOf(token)) {
        AccountIdentity.notifyListenersChanged();
      }
    });
    return epoch;
  }

  /// Whether [next] signs in somebody else than [previous]. The account decides,
  /// not the wallet: a credential of the same account that names a wallet for
  /// the first time, or no longer names one, keeps everything it stored here.
  bool _namesAnotherAccount(String? previous, String? next) {
    final identity = _authIdentityOf(previous);
    return identity.isNotEmpty &&
        identity != _authIdentityOf(next) &&
        !_sameAuthenticatedAccount(previous, next);
  }

  Future<void> _rememberOnboarding(int epoch) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (epoch == _authSessionEpoch) {
        await prefs.setBool(PreferenceKeys.hasCompletedAuthOnboarding, true);
      }
    } catch (_) {
      // A hint only.
    }
  }

  Future<void> setRefreshToken(
    String token, {
    required String forAccessToken,
  }) async {
    if (token.trim().isEmpty || !_hasInitializedBinding) return;
    final epoch = _authSessionEpoch;
    bool current() =>
        epoch == _authSessionEpoch &&
        _credentialTargetToken == forAccessToken &&
        _authToken == forAccessToken;
    if (!current()) return;
    try {
      await _credentialStore
          .save('refresh_token', token.trim(), isCurrent: current)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      if (current()) await clearAuth();
      rethrow;
    }
  }

  Future<bool> refreshAuthTokenFromStorage() async {
    // There is no backend refresh endpoint. Never infer a usable session from
    // a refresh credential or a preference hint.
    return false;
  }

  Future<void> loadAuthToken() async {
    if ((_authToken ?? '').isNotEmpty || _sessionEnded) return;
    try {
      await AccountIdentity.waitForPendingCleanup().timeout(
        const Duration(seconds: 15),
      );
    } catch (_) {
      return;
    }
    if ((_authToken ?? '').isNotEmpty || _sessionEnded) return;
    final epoch = _authSessionEpoch;
    try {
      final token = await _credentialStore.readAccess().timeout(
            const Duration(seconds: 1),
          );
      if (epoch != _authSessionEpoch || (_authToken ?? '').isNotEmpty) return;
      if (token != null &&
          token.isNotEmpty &&
          AuthGatingService.isAccessTokenValid(token)) {
        final pending =
            _hasInitializedBinding && await _isClosurePendingFor(token);
        if (epoch != _authSessionEpoch ||
            (_authToken ?? '').isNotEmpty ||
            AuthAttempt._active?.current == false) {
          return;
        }
        if (pending) {
          // A session whose closure is pending is never restored. Ending it
          // here leaves the account with the status receipt only.
          await clearAuth();
          return;
        }
        _authToken = token;
        _authWalletCanonical = _tryExtractWalletFromToken(token);
        _sessionEnded = false;
        _sessionCleanupEpoch = null;
        _credentialClearFuture = null;
        _sessionCleanupFuture = null;
        AuthAttempt.announce(
            () => AccountIdentity.setAccountKey(_accountKeyOf(token)));
        await resolveLastSignInMethod();
      }
    } catch (_) {
      // Unavailable/corrupt storage is not a session and never enables a
      // preference fallback. No platform error text or credential is logged.
      AppConfig.debugPrint(
        'BackendApiService: credential restoration unavailable',
      );
    }
  }

  /// Local sign-out is immediate. Cleanup failures do not skip other stores or
  /// prevent socket/profile cleanup. A durable marker blocks restart restore
  /// when an OS secret could not be removed.
  Future<void> clearAuth() {
    final epoch = _invalidateAuthSession();
    return AccountIdentity.runCleanup(
      AccountCleanupKind.session,
      () => _finishClearAuth(epoch),
    );
  }

  /// Performs the auth portion from inside the cleanup already queued at tap.
  Future<void> clearAuthWithinCleanup() =>
      _finishClearAuth(_invalidateAuthSession());

  int _invalidateAuthSession() {
    // An end whose clean-up is still running is joined, not repeated. Once it
    // is over, ending again tells the listeners and cleans again.
    if (_sessionEnded &&
        (AccountIdentity.pendingCleanupKind?.index ?? -1) >=
            AccountCleanupKind.session.index) {
      return _authSessionEpoch;
    }
    _sessionEnded = true;
    _authSessionEpoch += 1;
    _sessionStartEpoch = _authSessionEpoch;
    _liveSecurityEmail = null;
    _authToken = null;
    _credentialTargetToken = null;
    _authWalletCanonical = null;
    _signInMethod = AuthSignInMethod.unknown;
    _heldSecondStep = null;
    _heldSecondStepWallet = null;
    AuthAttempt.announce(() => _epochChanges.value = _authSessionEpoch);
    _authCoordinator?.reset();
    AuthAttempt.announce(() {
      AccountIdentity.setAccountKey('');
      AccountIdentity.notifyListenersChanged();
    });
    _sessionCleanupEpoch = _authSessionEpoch;
    _credentialClearFuture = _credentialStore.clear();
    _sessionCleanupFuture = null;
    return _authSessionEpoch;
  }

  Future<void> _finishClearAuth(int epoch) {
    final running = _sessionCleanupFuture;
    if (running != null && _sessionCleanupEpoch == epoch) return running;
    _sessionCleanupEpoch = epoch;
    final cleanup = _finishClearAuthOnce(epoch);
    _sessionCleanupFuture = cleanup;
    return cleanup;
  }

  Future<void> _finishClearAuthOnce(int epoch) async {
    final accountCleanup = AccountIdentity.purgeChangedAccount();
    CredentialCleanupResult result;
    try {
      result = await (_credentialClearFuture ??= _credentialStore.clear());
    } catch (_) {
      result = const CredentialCleanupResult(
        complete: false,
        restartBlocked: false,
      );
    }
    if (!result.complete || !result.restartBlocked) {
      // The serialized cleanup continues behind its deadline.
      AppConfig.debugPrint(
        'BackendApiService: credential cleanup incomplete; restoration blocked where marker persisted',
      );
    }
    await accountCleanup;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in [
        PreferenceKeys.authLastSignInMethodV1,
        ...secureAccountStatusPrefKeys,
      ]) {
        if (epoch != _authSessionEpoch) return;
        try {
          await prefs.remove(key);
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Loads a stored backend account session without issuing a new account token
  /// for an arbitrary wallet.
  ///
  /// This never restores signer authority. Callers that need wallet-proofed
  /// authority must upgrade through ensureSessionForActiveSigner.
  Future<bool> restoreExistingSession({
    bool allowRefresh = true,
    String? expectedBrowserSessionToken,
  }) async {
    try {
      await loadAuthToken();
      final token = (_authToken ?? '').trim();
      if (token.isNotEmpty && AuthGatingService.isAccessTokenValid(token)) {
        return true;
      }
      if (AccountIdentity.cleanupPending) return false;

      // Web: no usable bearer in this tab. Browser-session restore (native: false).
      return await _browserSessionRestoreIfDue(
        this,
        expectedBrowserSessionToken:
            expectedBrowserSessionToken ?? (token.isEmpty ? null : token),
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.restoreExistingSession failed (${e.runtimeType})',
      );
      return false;
    }
  }

  /// Get common headers for API requests
  Map<String, String> _getHeaders({bool includeAuth = true}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    headers.addAll(KubusClientContext.instance.headers);

    if (includeAuth && _authToken != null) {
      headers['Authorization'] = 'Bearer $_authToken';
    }

    return headers;
  }

  Map<String, String> _applyAuthHeader(
    Map<String, String> headers, {
    required bool includeAuth,
  }) {
    if (!includeAuth) return headers;
    final token = (_authToken ?? '').trim();
    if (token.isEmpty) {
      headers.remove('Authorization');
      return headers;
    }

    // Always refresh the Authorization header from the current in-memory token.
    // This matters for re-auth retries: callers often pass a precomputed headers
    // map (containing an expired token). If we keep it, retries will keep
    // sending the stale token even after a successful re-auth.
    headers['Authorization'] = 'Bearer $token';
    return headers;
  }

  bool _looksLikeTokenErrorMessage(String message) {
    final lower = message.toLowerCase();
    if (!lower.contains('token') && !lower.contains('auth')) return false;
    return lower.contains('expired') ||
        lower.contains('invalid') ||
        lower.contains('authentication required') ||
        lower.contains('unauthorized');
  }

  /// Reports that the backend refused this session because the account is
  /// suspended (socket `auth:error` / handshake rejection). Goes through the
  /// same coordinator as a REST `403 ACCOUNT_INACTIVE`, so there is one path
  /// that ends the session. Returns whether a coordinator took it.
  Future<bool> reportAccountInactive({required String source}) async {
    final coordinator = _authCoordinator;
    if (coordinator == null) {
      // Production binds the SecurityGateProvider at startup; without one the
      // most that can be done here is to drop the credentials, never to keep a
      // suspended session alive.
      await clearAuth();
      return false;
    }
    await coordinator.handleAuthFailure(
      AuthFailureContext(
        statusCode: 403,
        method: source,
        path: '/socket.io',
        body: jsonEncode(<String, Object>{
          'success': false,
          'errorCode': AccountInactiveSignal.errorCode,
        }),
      ),
    );
    return true;
  }

  bool _isAuthFailureStatus({
    required int statusCode,
    required String? responseBody,
  }) {
    if (statusCode == 401) {
      // A wrong password, or a sign-in that is too old for this one action:
      // the session itself is fine, and repeating the request would not help.
      final code = BackendApiRequestException(
              statusCode: statusCode, path: '', body: responseBody)
          .apiCode;
      return !(code?.startsWith('REAUTH_') ?? false);
    }
    if (statusCode != 403) return false;

    final body = (responseBody ?? '').trim();
    // Some deployments return a bare 403 with an empty body for invalid/expired
    // tokens. Treat this as an auth failure so the session re-auth flow can
    // repair the token.
    if (body.isEmpty) return true;

    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final msg =
            (decoded['error'] ?? decoded['message'] ?? decoded['detail'] ?? '')
                .toString();
        if (msg.trim().isEmpty) return false;
        // IMPORTANT:
        // 403 is commonly used for *authorization* (valid session but not allowed),
        // such as "only view your own achievements" endpoints. Treating every
        // "Forbidden" as an auth failure causes spurious re-auth prompts when
        // browsing other users' public content.
        //
        // Only treat 403 as an auth failure when the body indicates a token/auth
        // issue (or when the body is empty, handled above).
        return _looksLikeTokenErrorMessage(msg);
      }
      if (decoded is String) {
        return _looksLikeTokenErrorMessage(decoded);
      }
    } catch (_) {
      return _looksLikeTokenErrorMessage(body);
    }

    return false;
  }

  bool _isConfiguredApiUri(Uri uri) {
    final base = Uri.tryParse(AppConfig.baseApiUrl);
    if (base == null) return false;
    return uri.scheme == base.scheme &&
        uri.host == base.host &&
        uri.port == base.port;
  }

  Future<http.Response> _request(
    String method,
    Uri uri, {
    bool includeAuth = true,
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    bool isIdempotent = false,
    Duration timeout = AppConfig.requestTimeout,
    bool retriedAfterReauth = false,
    _BoundedBodyRequest? boundedBody,
    AccountClosureReceipt? closureReceipt,
    void Function(http.Response?)? onBindResponse,
    bool allowRestrictionReadRetry = true,
    int? expectedSessionEpoch,
    Completer<void>? abort,
    void Function()? onDispatch,
    String? writerToken,
    AccountClosureReceipt? replacedClosureReceipt,
  }) async {
    assert(boundedBody == null || method.toUpperCase() == 'GET');
    final owner = AuthAttempt._active;
    owner?.check();
    final startedWith = writerToken ?? _authToken;

    void throwIfAborted() {
      if (abort?.isCompleted ?? false) {
        throw http.RequestAbortedException(uri);
      }
    }

    throwIfAborted();

    if (includeAuth &&
        _authCoordinator != null &&
        _authCoordinator!.isResolving) {
      final settled = await _authCoordinator!.waitForResolution();
      if (settled != null && !settled.isSuccess) {
        throw BackendApiRequestException(
          statusCode: 401,
          path: _loggablePath(uri.path),
          body: settled.message,
        );
      }
      throwIfAborted();
    }

    owner?.check();
    if (includeAuth) {
      final token = (_authToken ?? '').trim();
      final needsSessionRestore =
          token.isEmpty || !AuthGatingService.isAccessTokenValid(token);
      if (needsSessionRestore) {
        try {
          await restoreExistingSession(
            expectedBrowserSessionToken: token.isEmpty ? null : token,
          );
        } catch (_) {
          // Fall through and let the request/auth-coordinator path decide.
        }
        throwIfAborted();
      }
    }

    owner?.check();
    if (includeAuth) {
      final token = (_authToken ?? '').trim();
      await _checkClosureForCurrentCredential(token);
      throwIfAborted();
    }

    if (expectedSessionEpoch != null &&
        expectedSessionEpoch != _authSessionEpoch) {
      throw StateError('Authentication session changed');
    }

    if (includeAuth && method.toUpperCase() != 'GET') {
      _throwIfWriterChanged(startedWith);
    }

    owner?.check();
    final resolvedHeaders = _applyAuthHeader(
      Map<String, String>.from(
        headers ?? _getHeaders(includeAuth: includeAuth),
      ),
      includeAuth: includeAuth,
    );
    final route = '${method.toUpperCase()} ${uri.path}';
    final eligible = _carriesProof(route) && _isConfiguredApiUri(uri);
    final proof = eligible ? owner?._takeProof(route) : null;
    if (proof != null) resolvedHeaders['Authorization'] = 'Bearer $proof';
    final requestSessionEpoch = _authSessionEpoch;
    onDispatch?.call();

    if (kDebugMode &&
        includeAuth &&
        !resolvedHeaders.containsKey('Authorization')) {
      // Debug-only visibility into protected requests that go out without a
      // token. Never logs the token value itself.
      _debugLogThrottled(
        'auth_header_missing_${_loggablePath(uri.path)}',
        'BackendApiService: protected request without Authorization '
            '(path=${_loggablePath(uri.path)}, includeAuth=$includeAuth, tokenPresent=${(_authToken ?? '').trim().isNotEmpty})',
        throttle: const Duration(seconds: 10),
      );
    }

    // Minimal, scoped HTTP tracing for debugging auth/403 issues on web.
    // Guarded by AppConfig.enableNetworkLogging and only logs marker endpoints
    // to avoid noisy console output.
    final shouldTrace = AppConfig.enableNetworkLogging &&
        kDebugMode &&
        (uri.path.startsWith('/api/art-markers') ||
            uri.path.contains('/api/art-markers/'));
    if (shouldTrace) {
      final hasAuthHeader = resolvedHeaders.containsKey('Authorization');
      final authWallet =
          _authWalletCanonical ?? _tryExtractWalletFromToken(_authToken) ?? '';
      final preferredWallet = _preferredWalletCanonical ?? '';
      AppConfig.networkLog(
        method.toUpperCase(),
        uri.toString(),
        data: {
          'authHeader': hasAuthHeader,
          'includeAuth': includeAuth,
          'webCredentialsExpected': _webCredentialsExpected,
          'tokenWallet': authWallet,
          'preferredWallet': preferredWallet,
        },
      );
    }

    throwIfAborted();
    final http.Response receivedResponse;
    switch (method.toUpperCase()) {
      case 'GET':
        final bounded = boundedBody;
        if (bounded != null) {
          receivedResponse = await _getBoundedBody(
            uri,
            headers: resolvedHeaders,
            timeout: timeout,
            bounded: bounded,
          );
        } else if (abort != null) {
          final request = http.AbortableRequest(
            'GET',
            uri,
            abortTrigger: abort.future,
          )..headers.addAll(resolvedHeaders);
          final streamed = await _client.send(request).timeout(timeout);
          receivedResponse =
              await http.Response.fromStream(streamed).timeout(timeout);
        } else {
          receivedResponse =
              await _client.get(uri, headers: resolvedHeaders).timeout(timeout);
        }
        break;
      case 'HEAD':
        receivedResponse =
            await _client.head(uri, headers: resolvedHeaders).timeout(timeout);
        break;
      case 'POST':
        receivedResponse = await _client
            .post(
          uri,
          headers: resolvedHeaders,
          body: body,
          encoding: encoding,
        )
            .then((response) {
          onBindResponse?.call(response);
          return response;
        }, onError: (Object error, StackTrace stack) {
          onBindResponse?.call(null);
          Error.throwWithStackTrace(error, stack);
        }).timeout(timeout);
        break;
      case 'PUT':
        receivedResponse = await _client
            .put(
              uri,
              headers: resolvedHeaders,
              body: body,
              encoding: encoding,
            )
            .timeout(timeout);
        break;
      case 'PATCH':
        receivedResponse = await _client
            .patch(
              uri,
              headers: resolvedHeaders,
              body: body,
              encoding: encoding,
            )
            .timeout(timeout);
        break;
      case 'DELETE':
        receivedResponse = await _client
            .delete(
          uri,
          headers: resolvedHeaders,
          body: body,
          encoding: encoding,
        )
            .then((response) {
          // Settlement belongs to this attempt even after the caller times
          // out or leaves. Storage is queued in the background so it cannot
          // keep a confirmation dialog open after DELETE has answered.
          if (closureReceipt != null) {
            unawaited(_settleClosureDeleteResponse(
              response,
              closureReceipt,
              replacedClosureReceipt,
              uri.path,
            ));
          }
          return response;
        }).timeout(timeout);
        break;
      default:
        throw ArgumentError('Unsupported method: $method');
    }
    throwIfAborted();

    owner?.check();
    if (owner != null &&
        eligible &&
        receivedResponse.statusCode == 401 &&
        !owner._retrying &&
        !owner._confirming) {
      owner._requested = route;
    }
    final isRetryablePublicRead = proof == null &&
        allowRestrictionReadRetry &&
        method.toUpperCase() == 'GET' &&
        Zone.current[_publicReadRetryZoneKey] == true &&
        _isConfiguredApiUri(uri) &&
        uri.path.startsWith('/api/') &&
        uri.path != '/api/auth' &&
        !uri.path.startsWith('/api/auth/') &&
        uri.queryParameters['source'] != 'orbit';
    final http.Response response = isRetryablePublicRead &&
            _isRestrictionReadRetryResponse(receivedResponse)
        ? await _retryRestrictionReadSingleFlight(
            uri: uri,
            firstResponse: receivedResponse,
            includeAuth: includeAuth,
            headers: resolvedHeaders,
            requestSessionEpoch: requestSessionEpoch,
          )
        : receivedResponse;

    if (shouldTrace) {
      final snippet = response.body.length <= 240
          ? response.body
          : response.body.substring(0, 240);
      AppConfig.networkLog(
        'RESP',
        uri.toString(),
        data: {'status': response.statusCode, 'bodySnippet': snippet},
      );
    }

    final responseRequestId = response.headers['x-request-id'] ??
        response.headers['x-kubus-request-id'];
    if ((responseRequestId ?? '').trim().isNotEmpty) {
      _lastRequestId = responseRequestId!.trim();
    }
    _captureHttpFailureDiagnostics(
      method: method,
      uri: uri,
      response: response,
    );

    // Web browser session: a 401 for the bearer this request sent. One restore,
    // then one retry. A failed restore falls through to the re-auth path below.
    // An answer that asks for a fresh sign-in does not reject the bearer: a
    // restore cannot satisfy it, so it goes back to the caller as it is.
    // The retry keeps this request's bounds, so a bounded
    // private read stays bounded after a restore.
    // A refusal of the action proof says nothing about the live session.
    if (proof != null) return response;

    // Optional public reads can proceed without a session when the server is
    // temporarily unable to look it up. Classify that refusal here so raw
    // response readers and JSON readers share the same single guest retry.
    if (response.statusCode == 503 &&
        Zone.current[_optionalSessionZoneKey] == true &&
        _decodeResponseJsonObject(response)?['errorCode'] ==
            'AUTH_UNAVAILABLE') {
      throw StateError(_authUnavailableRefusal);
    }

    if (response.statusCode == 401 &&
        includeAuth &&
        isIdempotent &&
        !retriedAfterReauth &&
        _isAuthFailureStatus(
          statusCode: response.statusCode,
          responseBody: response.body,
        ) &&
        requestSessionEpoch == _authSessionEpoch &&
        await _browserSessionRecoverRejectedBearer(
          this,
          resolvedHeaders['Authorization'],
        )) {
      return _request(
        method,
        uri,
        includeAuth: includeAuth,
        headers: headers,
        body: body,
        encoding: encoding,
        isIdempotent: isIdempotent,
        timeout: timeout,
        retriedAfterReauth: true,
        boundedBody: boundedBody,
        allowRestrictionReadRetry: allowRestrictionReadRetry,
        expectedSessionEpoch: expectedSessionEpoch,
        abort: abort,
        onBindResponse: onBindResponse,
        onDispatch: onDispatch,
        writerToken: startedWith,
      );
    }

    // A public read that merely carries the session never prompts for one: a
    // refusal is answered by reading as a guest (_readWithOptionalSession).
    final coordinator =
        Zone.current[_optionalSessionZoneKey] == true ? null : _authCoordinator;
    // Only a 403 can be an account-inactive or token-error answer, so the body
    // is decoded for that status alone. Decoding every authenticated body,
    // including a 50 MB private image, would cost memory for no effect.
    final failureBody = response.statusCode == 403 || response.statusCode == 401
        ? response.body
        : null;
    final accountInactive = includeAuth &&
        coordinator != null &&
        AccountInactiveSignal.isRestResponse(
          statusCode: response.statusCode,
          body: failureBody,
        );
    final isAuthFailure = accountInactive ||
        (includeAuth &&
            coordinator != null &&
            AppConfig.isFeatureEnabled('rePromptLoginOnExpiry') &&
            _isAuthFailureStatus(
              statusCode: response.statusCode,
              responseBody: failureBody,
            ));

    if (!isAuthFailure) {
      // Only an answer from the configured API counts towards leaving the
      // snapshot mode: `verifyImageUrl` sends this request to media hosts too.
      if (_isSuccessStatus(response.statusCode) && _isConfiguredApiUri(uri)) {
        AuthAttempt.announce(_publicFallbackService.recordBackendSuccess);
      }

      if (_isNodeNotWritableResponse(response) &&
          method.toUpperCase() != 'GET') {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: _loggablePath(uri.path),
          body: response.body,
        );
      }

      return response;
    }

    if (retriedAfterReauth && !accountInactive) {
      return response;
    }

    // A suspended account is ended by the coordinator and never retried: the
    // result is never a success, so the request below is not replayed.
    final result =
        await AuthAttempt.announce(() => coordinator.handleAuthFailure(
              AuthFailureContext(
                statusCode: response.statusCode,
                method: method.toUpperCase(),
                path: _loggablePath(uri.path),
                body: response.body,
              ),
            ));

    // Treat 401/403 as safe-to-retry once: servers must not perform side effects
    // when rejecting a request for auth reasons.
    final canRetry = true;
    if (result.isSuccess && canRetry) {
      owner?.check();
      if ((_authToken ?? '').isEmpty) {
        await loadAuthToken();
      }
      return _request(
        method,
        uri,
        includeAuth: includeAuth,
        headers: headers,
        body: body,
        encoding: encoding,
        isIdempotent: isIdempotent,
        timeout: timeout,
        retriedAfterReauth: true,
        boundedBody: boundedBody,
        allowRestrictionReadRetry: allowRestrictionReadRetry,
        expectedSessionEpoch: expectedSessionEpoch,
        abort: abort,
        onBindResponse: onBindResponse,
        onDispatch: onDispatch,
        writerToken: _writerAfterReauth(startedWith),
      );
    }

    return response;
  }

  ({String token, int epoch, Future<bool> answer})? _sessionCheck;

  /// The bearer whose browser session a restore found ended.
  String? _browserEndedToken;

  /// Whether the server refuses the session itself, although its token has not
  /// run out: it was signed out from another device, or the password was reset.
  ///
  /// One request can be refused for a reason of its own, so the server is asked
  /// who is signed in. Only its plain refusal of the same token counts; a
  /// missing profile, an outage or another account's sign-in meanwhile do not.
  /// Requests of one session share one question; another session asks its own.
  ///
  /// The question can end a browser session itself. Then the answer is yes and
  /// this tab holds no session any more.
  Future<bool> isSessionRefused() async {
    final token = (_authToken ?? '').trim();
    final epoch = _authSessionEpoch;
    if (token.isEmpty || signInIsUnderWay) return false;
    final asked = _sessionCheck;
    if (asked != null && asked.token == token && asked.epoch == epoch) {
      return asked.answer;
    }
    final question = (
      token: token,
      epoch: epoch,
      answer: _askWhetherSessionIsRefused(token, epoch),
    );
    _sessionCheck = question;
    try {
      return await question.answer;
    } finally {
      if (identical(_sessionCheck, question)) _sessionCheck = null;
    }
  }

  /// Somebody signs in while the old token is still the live one: the answer is
  /// awaited, the second step is open, or the new credential is being stored.
  /// Ending the old session now would end the new one.
  bool get signInIsUnderWay =>
      AuthAttempt._running > 0 ||
      _heldSecondStep != null ||
      (_credentialTargetToken != null && _credentialTargetToken != _authToken);

  Future<bool> _askWhetherSessionIsRefused(String token, int epoch) async {
    try {
      // Without the coordinator: this answer decides, it does not ask again.
      final response = await AuthAttempt.announce(() => runZoned(
            () => _get(Uri.parse('$baseUrl/api/profiles/me')),
            zoneValues: <Object, Object>{_optionalSessionZoneKey: true},
          ));
      if (signInIsUnderWay) return false;
      if ((_authToken ?? '').isEmpty) return _browserEndedToken == token;
      return response.statusCode == 401 &&
          epoch == _authSessionEpoch &&
          token == (_authToken ?? '').trim() &&
          BackendApiRequestException(
                statusCode: response.statusCode,
                path: '',
                body: response.body,
              ).apiCode ==
              'AUTH_REQUIRED';
    } catch (_) {
      return false;
    }
  }

  /// Streams a GET over the same [_client] and collects its body as it arrives.
  ///
  /// A declared Content-Length above the cap is refused before the body is
  /// listened to, so none of it is read. Otherwise [_collectBoundedBody] reads
  /// the body and cancels at the cap.
  ///
  /// Web: the app's web client is package:http BrowserClient. In http >=1.4.0
  /// (locked 1.6.0) it reads the Fetch ReadableStream chunk by chunk and
  /// cancels the reader when the subscription is cancelled, so the bound holds
  /// on web as well.
  ///
  /// Redirects are not followed: the request carries the bearer token, and a
  /// redirect would re-send it to another location.
  Future<http.Response> _getBoundedBody(
    Uri uri, {
    required Map<String, String> headers,
    required Duration timeout,
    required _BoundedBodyRequest bounded,
  }) async {
    final request = http.Request('GET', uri)
      ..headers.addAll(headers)
      ..followRedirects = false;
    final streamed = await _client.send(request).timeout(timeout);
    final declared = streamed.contentLength ??
        int.tryParse(streamed.headers['content-length'] ?? '');
    if (declared != null && declared > bounded.maxBytes) {
      // Release the body unread: listening and cancelling closes the response
      // now rather than leaving it open until it times out.
      unawaited(streamed.stream.listen(null).cancel().catchError((_) {}));
      throw const FormatException('Invalid private media size');
    }
    final bytes = await _collectBoundedBody(
      streamed.stream,
      bounded: bounded,
      timeout: timeout,
    );
    return http.Response.bytes(
      bytes,
      streamed.statusCode,
      headers: streamed.headers,
      request: request,
      reasonPhrase: streamed.reasonPhrase,
    );
  }

  /// Collects [stream] into one buffer that never holds more than
  /// `bounded.maxBytes`. The subscription is cancelled the moment the running
  /// total would pass the cap, so later chunks are never pulled. Each chunk is
  /// checked against the session first, and a chunk that arrives after an
  /// account switch is dropped. Every failure path discards the partial buffer.
  Future<Uint8List> _collectBoundedBody(
    Stream<List<int>> stream, {
    required _BoundedBodyRequest bounded,
    required Duration timeout,
  }) {
    final builder = BytesBuilder(copy: false);
    final completer = Completer<Uint8List>();
    var total = 0;
    StreamSubscription<List<int>>? subscription;

    void release() {
      builder.clear();
      final active = subscription;
      subscription = null;
      if (active != null) unawaited(active.cancel().catchError((_) {}));
    }

    void fail(Object error, [StackTrace? stack]) {
      release();
      if (!completer.isCompleted) {
        completer.completeError(error, stack ?? StackTrace.current);
      }
    }

    subscription = stream.listen(
      (chunk) {
        if (completer.isCompleted) return;
        if (!bounded.isCurrent()) {
          fail(StateError('Authentication session changed'));
          return;
        }
        if (chunk.length > bounded.maxBytes - total) {
          fail(const FormatException('Invalid private media size'));
          return;
        }
        total += chunk.length;
        builder.add(chunk);
      },
      onError: (Object error, StackTrace stack) => fail(error, stack),
      onDone: () {
        if (completer.isCompleted) return;
        subscription = null;
        completer.complete(builder.takeBytes());
      },
      cancelOnError: true,
    );

    return completer.future.timeout(
      timeout,
      onTimeout: () {
        release();
        throw TimeoutException('Private media body', timeout);
      },
    );
  }

  Future<http.Response> _get(
    Uri uri, {
    bool includeAuth = true,
    Map<String, String>? headers,
    Duration timeout = AppConfig.requestTimeout,
  }) {
    return _request(
      'GET',
      uri,
      includeAuth: includeAuth,
      headers: headers,
      isIdempotent: true,
      timeout: timeout,
    );
  }

  Future<http.Response> _head(
    Uri uri, {
    bool includeAuth = true,
    Map<String, String>? headers,
    Duration timeout = AppConfig.requestTimeout,
  }) {
    return _request(
      'HEAD',
      uri,
      includeAuth: includeAuth,
      headers: headers,
      isIdempotent: true,
      timeout: timeout,
    );
  }

  Future<http.Response> _post(
    Uri uri, {
    bool includeAuth = true,
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    bool isIdempotent = false,
    Duration timeout = AppConfig.requestTimeout,
  }) {
    return _request(
      'POST',
      uri,
      includeAuth: includeAuth,
      headers: headers,
      body: body,
      encoding: encoding,
      isIdempotent: isIdempotent,
      timeout: timeout,
    );
  }

  Future<http.Response> _put(
    Uri uri, {
    bool includeAuth = true,
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    bool isIdempotent = false,
    Duration timeout = AppConfig.requestTimeout,
  }) {
    return _request(
      'PUT',
      uri,
      includeAuth: includeAuth,
      headers: headers,
      body: body,
      encoding: encoding,
      isIdempotent: isIdempotent,
      timeout: timeout,
    );
  }

  Future<http.Response> _patch(
    Uri uri, {
    bool includeAuth = true,
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    bool isIdempotent = false,
    Duration timeout = AppConfig.requestTimeout,
  }) {
    return _request(
      'PATCH',
      uri,
      includeAuth: includeAuth,
      headers: headers,
      body: body,
      encoding: encoding,
      isIdempotent: isIdempotent,
      timeout: timeout,
    );
  }

  Future<http.Response> _delete(
    Uri uri, {
    bool includeAuth = true,
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    bool isIdempotent = false,
    Duration timeout = AppConfig.requestTimeout,
  }) {
    return _request(
      'DELETE',
      uri,
      includeAuth: includeAuth,
      headers: headers,
      body: body,
      encoding: encoding,
      isIdempotent: isIdempotent,
      timeout: timeout,
    );
  }

  Future<http.Response> _sendMultipart(
    http.MultipartRequest Function() requestFactory, {
    bool includeAuth = true,
    Duration timeout = AppConfig.requestTimeout,
    bool retriedAfterReauth = false,
    String? writerToken,
  }) async {
    _lastMultipartTimeoutForTesting = timeout;
    final startedWith = writerToken ?? _authToken;

    if (includeAuth &&
        _authCoordinator != null &&
        _authCoordinator!.isResolving) {
      final settled = await _authCoordinator!.waitForResolution();
      if (settled != null && !settled.isSuccess) {
        final request = requestFactory();
        throw BackendApiRequestException(
          statusCode: 401,
          path: request.url.path,
          body: settled.message,
        );
      }
    }

    if (includeAuth) {
      final token = (_authToken ?? '').trim();
      await _checkClosureForCurrentCredential(token);
      _throwIfWriterChanged(startedWith);
    }
    AuthAttempt.active?.check();
    final request = requestFactory();
    final baseHeaders = <String, String>{
      'Accept': 'application/json',
      ...request.headers,
    };
    request.headers
      ..clear()
      ..addAll(_applyAuthHeader(baseHeaders, includeAuth: includeAuth));

    final streamed = await _client.send(request).timeout(timeout);
    final response = await http.Response.fromStream(streamed).timeout(timeout);
    AuthAttempt.active?.check();

    if (_isSuccessStatus(response.statusCode)) {
      _publicFallbackService.recordBackendSuccess();
    }

    if (_isNodeNotWritableResponse(response) &&
        request.method.toUpperCase() != 'GET') {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: request.url.path,
        body: response.body,
      );
    }

    final coordinator = _authCoordinator;
    final accountInactive = includeAuth &&
        coordinator != null &&
        AccountInactiveSignal.isRestResponse(
          statusCode: response.statusCode,
          body: response.body,
        );
    final isAuthFailure = accountInactive ||
        (includeAuth &&
            coordinator != null &&
            AppConfig.isFeatureEnabled('rePromptLoginOnExpiry') &&
            _isAuthFailureStatus(
              statusCode: response.statusCode,
              responseBody: response.body,
            ));

    if (!isAuthFailure) return response;
    if (retriedAfterReauth && !accountInactive) return response;

    final result = await coordinator.handleAuthFailure(
      AuthFailureContext(
        statusCode: response.statusCode,
        method: request.method,
        path: request.url.path,
        body: response.body,
      ),
    );

    if (!result.isSuccess) return response;
    if ((_authToken ?? '').isEmpty) {
      await loadAuthToken();
    }

    return _sendMultipart(
      requestFactory,
      includeAuth: includeAuth,
      timeout: timeout,
      retriedAfterReauth: true,
      writerToken: _writerAfterReauth(startedWith),
    );
  }

  Future<int> _persistTokenFromResponse(
    Map<String, dynamic> body, {
    required int expectedEpoch,
    AuthAttempt? attempt,
  }) =>
      _backendApiPersistTokenFromResponse(
        this,
        body,
        expectedEpoch: expectedEpoch,
        attempt: attempt ?? AuthAttempt._active,
      );

  /// Persists the backend JWT (and refresh token) returned inside an auth
  /// success response (`data.token` / `token`). Used by auth-continuation
  /// events such as email verification, where the verification endpoint
  /// returns a fresh authenticated session for the same user.
  ///
  /// Returns true when a non-empty token was persisted.
  Future<bool> persistAuthTokensFromResponse(
    Map<String, dynamic> body, {
    int? sessionEpoch,
  }) async {
    await _backendApiPersistTokenFromResponse(
      this,
      body,
      expectedEpoch: sessionEpoch ?? _authSessionEpoch,
    );
    final token = (getAuthToken() ?? '').trim();
    return token.isNotEmpty;
  }

  /// As [persistAuthTokensFromResponse], but returns the session epoch the
  /// persisted token was committed under (the epoch unchanged when the response
  /// carries no token). Throws when [sessionEpoch] has already ended.
  Future<int> persistAuthTokensFromResponseCommitted(
    Map<String, dynamic> body, {
    required int sessionEpoch,
  }) =>
      _backendApiPersistTokenFromResponse(
        this,
        body,
        expectedEpoch: sessionEpoch,
        attempt: AuthAttempt.active,
      );

  Map<String, dynamic> _responsePayload(Map<String, dynamic> body) {
    return _backendApiResponsePayload(body);
  }

  Map<String, dynamic>? _mapOrNull(Object? value) {
    return _backendApiMapOrNull(value);
  }

  Future<void> _persistSecureAccountStatus({
    required bool hasEmail,
    required bool hasPassword,
    required String? email,
    required bool emailVerified,
    required bool emailAuthEnabled,
    int? sessionEpoch,
  }) async {
    await _backendApiPersistSecureAccountStatus(
      hasEmail: hasEmail,
      hasPassword: hasPassword,
      email: email,
      emailVerified: emailVerified,
      emailAuthEnabled: emailAuthEnabled,
      sessionEpoch: sessionEpoch,
    );
  }

  Map<String, dynamic> _normalizeSecurityStatusMap(Map<String, dynamic> data) {
    return _backendApiNormalizeSecurityStatusMap(data);
  }

  ({String account, String? email})? _liveSecurityEmail;

  /// Account id and address must come from the same record.
  Future<String?> keptAccountEmail() async {
    final account = _tokenAccountId(_authToken);
    if (account == null || account != pendingAuthAccountKey) return null;
    final live = _liveSecurityEmail;
    if (live != null && live.account == account) return live.email;
    try {
      final status = await getCachedSecureAccountStatus();
      if (account != _tokenAccountId(_authToken) ||
          account != pendingAuthAccountKey) {
        return null;
      }
      final latest = _liveSecurityEmail;
      if (latest != null && latest.account == account) return latest.email;
      return _confirmationEmail(status);
    } catch (_) {
      return null;
    }
  }

  String? _confirmationEmail(Map<String, dynamic> status) {
    final email = status['email'];
    return email is String && email.trim().contains('@') ? email.trim() : null;
  }

  Future<Map<String, dynamic>> getCachedSecureAccountStatus() async {
    return _backendApiGetCachedSecureAccountStatus(this);
  }

  /// [sessionEpoch] is the epoch captured when the request that produced [body]
  /// started. A body that arrives after sign-out is then discarded.
  Future<void> syncSecureAccountStatusFromResponse(
    Map<String, dynamic> body, {
    bool fetchIfMissing = true,
    int? sessionEpoch,
  }) async {
    await _backendApiSyncSecureAccountStatusFromResponse(
      this,
      body,
      fetchIfMissing: fetchIfMissing,
      sessionEpoch: sessionEpoch,
    );
  }

  bool _isSuccessStatus(int statusCode) =>
      statusCode >= 200 && statusCode < 300;

  bool _isTransientWriteStatusCode(int statusCode) => statusCode >= 500;

  Uri _withOrbitSource(Uri uri) {
    final qp = Map<String, String>.from(uri.queryParameters);
    qp['source'] = 'orbit';
    return uri.replace(queryParameters: qp);
  }

  /// Decodes a JSON object, or null when [body] is not valid JSON or not an
  /// object (a gateway or captive-portal page answering with 200 and HTML).
  Map<String, dynamic>? _tryDecodeJsonObject(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Whether a failed primary read may be retried against the Orbit mirror:
  /// an outage (timeout, gateway or server error), never an answer. A 4xx is
  /// the API's decision (not found, not allowed, invalid) and a stale mirror
  /// must not overrule it.
  bool _isOrbitFallbackStatus(int statusCode) =>
      statusCode == 408 || statusCode >= 500;

  /// A public read with an optional Orbit mirror fallback.
  ///
  /// Every failure leaves here as an [Exception] whose message begins with the
  /// primary failure in the form `_isFallbackEligibleReadError` and
  /// `_tryParseRequestFailedStatus` understand (`Request failed: <code>`, or the
  /// transport error text). That is what lets `_performPublicRead` move on to
  /// the public snapshot when the primary API
  /// and its Orbit mirror are down, instead of surfacing a raw exception.
  Future<Map<String, dynamic>> _fetchJson(
    Uri uri, {
    bool includeAuth = true,
    void Function()? onDispatch,
    bool allowOrbitFallback = false,
    bool orbitAnswerIsAuthoritative = false,
  }) async {
    final key = _rateLimitKey('GET', uri);
    if (_isRateLimited(key)) {
      final message = _rateLimitMessage(key);
      final retryAfter = _rateLimitResets[key]?.difference(DateTime.now());
      _debugLogThrottled(
        'rate_limit_skip:$key',
        'BackendApiService: skipping $key because of active rate limit',
        throttle: const Duration(seconds: 20),
      );
      throw BackendApiRequestException(
        statusCode: 429,
        path: uri.path,
        body: message,
        retryAfter: retryAfter,
      );
    }

    final headers = _getHeaders(includeAuth: includeAuth);
    http.Response? primaryResponse;
    late final String primaryFailure;
    try {
      primaryResponse = await _request(
        'GET',
        uri,
        includeAuth: includeAuth,
        onDispatch: onDispatch,
        headers: headers,
        isIdempotent: true,
      );
    } catch (e) {
      if (e is StateError && e.message == _authUnavailableRefusal) rethrow;
      if (!allowOrbitFallback) {
        _debugLogThrottled(
          'fetch_json_error:${uri.path}',
          'BackendApiService: request error for ${uri.path}: $e',
        );
        rethrow;
      }
      if (e is BackendApiRequestException &&
          !_isOrbitFallbackStatus(e.statusCode)) {
        // An answer from the API or its auth layer (for example an expired
        // session that could not be renewed), not an outage: the mirror must
        // not hide it.
        rethrow;
      }
      _debugLogThrottled(
        'fetch_json_fallback_error:${uri.path}',
        'BackendApiService: primary request error for ${uri.path}, trying Orbit fallback -> $e',
      );
      primaryFailure = 'Request failed for ${uri.toString()}: $e';
    }

    if (primaryResponse != null) {
      final status = primaryResponse.statusCode;
      if (_isSuccessStatus(status)) {
        final decoded = _tryDecodeJsonObject(primaryResponse.body);
        if (decoded != null) {
          if (_isExhibitionsPath(uri)) {
            _exhibitionsApiAvailable = true;
          }
          return decoded;
        }
        primaryFailure = 'Invalid JSON response from ${uri.path}';
        if (!allowOrbitFallback) throw Exception(primaryFailure);
      } else {
        if (status == 429) {
          final retryAfter =
              parseHttpRetryAfter(primaryResponse.headers['retry-after']);
          _markRateLimited(key, primaryResponse, defaultWindowMs: 900000);
          throw BackendApiRequestException(
            statusCode: 429,
            path: uri.path,
            body: _rateLimitMessage(key),
            retryAfter:
                retryAfter ?? _rateLimitResets[key]?.difference(DateTime.now()),
          );
        }

        if (_isExhibitionsRootPath(uri) &&
            (status == 404 || status == 405 || status == 501)) {
          // Provisional routes can appear during staged deploys; keep the next
          // request retryable instead of pinning the process to unavailable.
          _exhibitionsApiAvailable = null;
        }

        _debugLogThrottled(
          'fetch_json_status:${uri.path}:$status',
          'BackendApiService: ${uri.path} failed with status $status',
        );
        if (!allowOrbitFallback || !_isOrbitFallbackStatus(status)) {
          if (status == 503) {
            throw BackendApiRequestException(
              statusCode: status,
              path: uri.path,
              body: primaryResponse.body,
              retryAfter:
                  parseHttpRetryAfter(primaryResponse.headers['retry-after']),
            );
          }
          throw Exception('Request failed: $status');
        }
        primaryFailure = 'Request failed: $status';
      }
    }

    final fallbackUri = _withOrbitSource(uri);
    final http.Response fallbackResponse;
    try {
      fallbackResponse = await _request(
        'GET',
        fallbackUri,
        includeAuth: includeAuth,
        headers: headers,
        isIdempotent: true,
      );
    } catch (e) {
      _debugLogThrottled(
        'fetch_json_orbit_error:${fallbackUri.path}',
        'BackendApiService: Orbit fallback request error for ${fallbackUri.path}: $e',
      );
      throw Exception('$primaryFailure (Orbit fallback unavailable: $e)');
    }
    if (_isSuccessStatus(fallbackResponse.statusCode)) {
      final data = _tryDecodeJsonObject(fallbackResponse.body);
      if (data == null) {
        throw Exception(
          '$primaryFailure (Orbit fallback returned an invalid response)',
        );
      }
      data['source'] = data['source'] ?? 'orbitdb';
      return data;
    }
    if (fallbackResponse.statusCode == 429) {
      final retryAfter =
          parseHttpRetryAfter(fallbackResponse.headers['retry-after']);
      _markRateLimited(key, fallbackResponse, defaultWindowMs: 900000);
      throw BackendApiRequestException(
        statusCode: 429,
        path: uri.path,
        body: _rateLimitMessage(key),
        retryAfter:
            retryAfter ?? _rateLimitResets[key]?.difference(DateTime.now()),
      );
    }
    if (fallbackResponse.statusCode == 503) {
      throw BackendApiRequestException(
        statusCode: 503,
        path: uri.path,
        body: fallbackResponse.body,
        retryAfter: parseHttpRetryAfter(
              fallbackResponse.headers['retry-after'],
            ) ??
            parseHttpRetryAfter(primaryResponse?.headers['retry-after']),
      );
    }
    _debugLogThrottled(
      'fetch_json_orbit_failed:${fallbackUri.path}:${fallbackResponse.statusCode}',
      'BackendApiService: Orbit fallback failed ${fallbackResponse.statusCode} for ${fallbackUri.path}',
    );
    final fallbackStatus = fallbackResponse.statusCode;
    if (orbitAnswerIsAuthoritative &&
        fallbackStatus >= 400 &&
        fallbackStatus < 500 &&
        fallbackStatus != 408) {
      // The mirror answered: the entity is absent there (404) or refused. Report
      // that answer as the status itself, so the caller sees it as a 4xx answer
      // and not as an outage, while the primary failure stays in the message.
      throw Exception('Request failed: $fallbackStatus ($primaryFailure)');
    }
    throw Exception(
      '$primaryFailure (Orbit fallback failed: ${fallbackResponse.statusCode})',
    );
  }

  String _normalizeApiBaseUrl(String rawBaseUrl) {
    final trimmed = rawBaseUrl.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Uri _buildApiUri(
    String rawBaseUrl,
    String path, {
    Map<String, String>? queryParameters,
  }) {
    return Uri.parse(
      '${_normalizeApiBaseUrl(rawBaseUrl)}$path',
    ).replace(queryParameters: queryParameters);
  }

  Map<String, dynamic>? _decodeResponseJsonObject(http.Response response) {
    final raw = response.body.trim();
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  bool _isNodeNotWritableResponse(http.Response response) {
    if (response.statusCode != 503) return false;
    final payload = _decodeResponseJsonObject(response);
    if (payload?['code']?.toString() == 'NODE_NOT_WRITABLE') return true;
    if (payload?['errorCode']?.toString() == 'NODE_NOT_WRITABLE') return true;
    final data = payload?['data'];
    if (data is Map && data['code']?.toString() == 'NODE_NOT_WRITABLE') {
      return true;
    }
    final nestedResponse = payload?['response'];
    if (nestedResponse is Map &&
        nestedResponse['code']?.toString() == 'NODE_NOT_WRITABLE') {
      return true;
    }
    return false;
  }

  bool _isRestrictionReadRetryResponse(http.Response response) {
    if (response.statusCode != 503) return false;
    return _decodeResponseJsonObject(response)?['errorCode'] ==
        'RESTRICTION_READ_RETRY_REQUIRED';
  }

  Duration _restrictionReadRetryDelay(http.Response response) {
    final requested = parseHttpRetryAfter(
          response.headers['retry-after'],
          now: _restrictionReadRetryNowForTesting?.call() ?? DateTime.now(),
        ) ??
        const Duration(seconds: 1);
    return Duration(
      milliseconds: requested.inMilliseconds.clamp(1000, 5000).toInt(),
    );
  }

  Duration _minimumDuration(Duration first, Duration second) =>
      first <= second ? first : second;

  Future<http.Response> _retryRestrictionReadSingleFlight({
    required Uri uri,
    required http.Response firstResponse,
    required bool includeAuth,
    required Map<String, String> headers,
    required int requestSessionEpoch,
  }) {
    if (_authSessionEpoch != requestSessionEpoch) {
      return Future<http.Response>.value(firstResponse);
    }

    final key = '$uri|auth=$includeAuth|epoch=$requestSessionEpoch';
    final existing = _restrictionReadRetryFlights[key];
    if (existing != null) return existing;

    final retryHeaders = Map<String, String>.from(headers)
      ..removeWhere((name, _) => name.toLowerCase() == 'authorization');

    final flight = _runRestrictionReadRetrySequence(
      uri: uri,
      firstResponse: firstResponse,
      includeAuth: includeAuth,
      headers: retryHeaders,
      sessionEpoch: requestSessionEpoch,
    );
    _restrictionReadRetryFlights[key] = flight;
    return flight.whenComplete(() {
      if (identical(_restrictionReadRetryFlights[key], flight)) {
        _restrictionReadRetryFlights.remove(key);
      }
    });
  }

  Future<http.Response> _runRestrictionReadRetrySequence({
    required Uri uri,
    required http.Response firstResponse,
    required bool includeAuth,
    required Map<String, String> headers,
    required int sessionEpoch,
  }) async {
    final stopwatch = Stopwatch()..start();
    Duration elapsed() =>
        _restrictionReadRetryElapsedForTesting?.call() ?? stopwatch.elapsed;
    Future<void> wait(Duration duration) =>
        _restrictionReadRetryDelayForTesting?.call(duration) ??
        Future<void>.delayed(duration);

    var response = firstResponse;
    var retries = 0;
    while (retries < _restrictionReadMaxRetries &&
        _isRestrictionReadRetryResponse(response)) {
      if (_authSessionEpoch != sessionEpoch) return response;

      final remaining = _restrictionReadRetryBudget - elapsed();
      if (remaining <= Duration.zero) return response;

      final requestedDelay = _restrictionReadRetryDelay(response);
      if (requestedDelay > remaining) return response;

      await wait(requestedDelay);
      if (_authSessionEpoch != sessionEpoch ||
          elapsed() >= _restrictionReadRetryBudget) {
        return response;
      }

      final requestBudget = _restrictionReadRetryBudget - elapsed();
      if (requestBudget <= Duration.zero) return response;

      final abort = Completer<void>();
      try {
        response = await _request(
          'GET',
          uri,
          includeAuth: includeAuth,
          headers: headers,
          isIdempotent: true,
          timeout: _minimumDuration(AppConfig.requestTimeout, requestBudget),
          allowRestrictionReadRetry: false,
          expectedSessionEpoch: sessionEpoch,
          abort: abort,
        ).timeout(requestBudget);
      } catch (_) {
        if (!abort.isCompleted) abort.complete();
        // Continue through the existing 503 fallback path using the last
        // restriction response. A failed retry never starts another request.
        return response;
      }
      retries += 1;
    }
    return response;
  }

  Future<Map<String, dynamic>> _fetchJsonFromBaseUrl(
    String rawBaseUrl,
    String path, {
    Map<String, String>? queryParameters,
    bool includeAuth = true,
    bool allowOrbitFallback = false,
    bool orbitAnswerIsAuthoritative = false,
  }) {
    return _fetchJson(
      _buildApiUri(rawBaseUrl, path, queryParameters: queryParameters),
      includeAuth: includeAuth,
      allowOrbitFallback: allowOrbitFallback,
      orbitAnswerIsAuthoritative: orbitAnswerIsAuthoritative,
    );
  }

  bool _isFallbackEligibleReadError(Object error) {
    final status = _tryParseRequestFailedStatus(error);
    if (status == null) {
      final message = error.toString().toLowerCase();
      return message.contains('timeout') ||
          message.contains('timed out') ||
          message.contains('socketexception') ||
          message.contains('clientexception') ||
          message.contains('failed host lookup') ||
          message.contains('connection closed') ||
          message.contains('network') ||
          message.contains('invalid json response') ||
          message.contains('cors');
    }

    // Only gateway/outage-style responses activate the public snapshot.
    // Generic 500 application errors should not move the app into snapshot
    // mode when the primary API is still the source of truth.
    return const <int>{502, 503, 504, 522, 523, 524, 530}.contains(status);
  }

  /// [snapshotMissIsFailure] is for public-entry reads that must tell "absent"
  /// from "unreachable": when every live read failed with an outage and the
  /// snapshot has no entry either, the outage is rethrown instead of a null
  /// answer. Default callers keep the snapshot's null.
  static final Object _snapshotAnsweredZoneKey = Object();

  /// Runs [read] and calls [onSnapshot] when the public snapshot answered in
  /// place of the server: what such an answer lacks was not read.
  static Future<T> notingSnapshotAnswers<T>(
    Future<T> Function() read,
    void Function() onSnapshot,
  ) =>
      runZoned(read, zoneValues: <Object, Object>{
        _snapshotAnsweredZoneKey: onSnapshot,
      });

  Future<R> _performPublicRead<R>({
    required Future<R> Function(String baseUrl) liveRead,
    required Future<R> Function() snapshotRead,
    bool allowSnapshot = true,
    bool snapshotMissIsFailure = false,
  }) async {
    Object? lastFallbackEligibleError;

    if (_publicFallbackService.mode != AppRuntimeMode.ipfsFallback) {
      try {
        // Keep retry eligibility scoped to this existing read path without
        // changing unrelated GETs that share the same transport.
        final result = await runZoned<Future<R>>(
          () => liveRead(AppConfig.baseApiUrl),
          zoneValues: <Object, Object>{_publicReadRetryZoneKey: true},
        );
        _publicFallbackService.recordBackendSuccess();
        return result;
      } catch (error) {
        if (!_isFallbackEligibleReadError(error)) {
          rethrow;
        }
        lastFallbackEligibleError = error;
      }
      _publicFallbackService.recordBackendFailure();
    }

    if (allowSnapshot) {
      final R snapshotResult;
      try {
        snapshotResult = await snapshotRead();
      } catch (snapshotError) {
        if (lastFallbackEligibleError != null) {
          throw lastFallbackEligibleError;
        }
        rethrow;
      }
      if (snapshotMissIsFailure &&
          snapshotResult == null &&
          lastFallbackEligibleError != null) {
        throw lastFallbackEligibleError;
      }
      (Zone.current[_snapshotAnsweredZoneKey] as void Function()?)?.call();
      return snapshotResult;
    }

    if (lastFallbackEligibleError != null) {
      throw lastFallbackEligibleError;
    }
    throw Exception('Public read failed');
  }

  /// The public copy of a list. A list that could not be read is a failed
  /// read, never an empty one: a page may only say "none" about what it has
  /// seen. Markers are left out of the public copy on purpose and stay empty.
  Future<List<Map<String, dynamic>>> _loadSnapshotDatasetMaps(
    String datasetKey,
  ) async {
    final records = await _loadSnapshotDatasetMapsIfAvailable(datasetKey);
    if (records == null && datasetKey != 'markers') {
      throw StateError('The public copy of $datasetKey is unavailable');
    }
    return records ?? const <Map<String, dynamic>>[];
  }

  Future<List<Map<String, dynamic>>?> _loadSnapshotDatasetMapsIfAvailable(
    String datasetKey,
  ) async {
    final records = await _publicFallbackService.loadDatasetArrayIfAvailable(
      datasetKey,
    );
    if (records == null) return null;
    return records
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList(growable: false);
  }

  static const _proofRoutes = {
    'POST /api/auth/register/email',
    'POST /api/auth/account-security/password',
    'POST /api/auth/passkey/register/options',
    'POST /api/auth/passkey/register/verify',
    'POST /api/auth/bind-wallet',
    'POST /api/auth/two-factor/recovery-codes',
    'GET /api/account/data-export',
    'DELETE /api/auth/me',
    'PUT /api/wallet-backup',
    'DELETE /api/wallet-backup',
  };

  static bool _carriesProof(String route) {
    if (_proofRoutes.contains(route)) return true;
    const credentialPrefix =
        'DELETE /api/wallet-backup/passkey-recovery/credentials/';
    if (!route.startsWith(credentialPrefix)) return false;
    final credentialId = route.substring(credentialPrefix.length);
    return credentialId.isNotEmpty &&
        !credentialId.contains('/') &&
        !RegExp(r'%2f', caseSensitive: false).hasMatch(credentialId);
  }

  Future<http.Response> _sendAuthRequest(
    String method,
    String path, {
    void Function(http.Response?)? onBindResponse,
    void Function()? onDispatch,
    Map<String, String>? queryParameters,
    bool includeAuth = false,
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    bool isIdempotent = false,
    Duration timeout = AppConfig.requestTimeout,
    AuthAttempt? attempt,
  }) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final normalizedMethod = method.toUpperCase();
    attempt?.check();
    final expected = attempt != null &&
            attempt._confirming &&
            _confirmingSignInPaths.contains(normalizedPath)
        ? attempt.account
        : null;
    var sentHeaders = headers;
    var sentBody = body;
    if (expected != null && body is String) {
      // The server checks it before it writes anything (409 when it differs).
      sentBody = jsonEncode(<String, dynamic>{
        ...jsonDecode(body) as Map<String, dynamic>,
        'confirmAccountId': expected,
      });
      final bearer = (_authToken ?? '').trim();
      sentHeaders = <String, String>{
        ...headers ?? _getHeaders(includeAuth: false),
        if (bearer.isNotEmpty) 'Authorization': 'Bearer $bearer',
      };
    }
    return _request(
      normalizedMethod,
      _buildApiUri(
        AppConfig.baseApiUrl,
        normalizedPath,
        queryParameters: queryParameters,
      ),
      includeAuth: includeAuth,
      headers: sentHeaders,
      body: sentBody,
      encoding: encoding,
      isIdempotent: isIdempotent || normalizedMethod == 'GET',
      onBindResponse: onBindResponse,
      onDispatch: onDispatch,
      timeout: timeout,
    ).then((response) {
      // Preserve the credential writer's stale success contract.
      if (attempt != null &&
          !attempt._confirming &&
          response.statusCode ~/ 100 == 2 &&
          !attempt.current) {
        throw StateError('Authentication session ended');
      }
      attempt?.check();
      if (attempt != null) {
        _throwIfSecondStepAsked(normalizedPath, response, attempt);
      }
      return _refuseOtherAccount(
          response, expected, attempt, sentHeaders?['Authorization']);
    });
  }

  static const Set<String> _confirmingSignInPaths = <String>{
    '/api/auth/login',
    '/api/auth/login/email',
    '/api/auth/login/google',
    '/api/auth/login/google/code',
    '/api/auth/passkey/login/verify',
    '/api/auth/register',
    '/api/auth/register/email',
    '/api/auth/two-factor/sign-in',
    '/api/auth/two-factor/recovery/start',
    '/api/auth/two-factor/recovery/complete',
  };

  http.Response _refuseOtherAccount(http.Response response, String? expected,
      AuthAttempt? attempt, String? sentAuthorization) {
    final code = response.statusCode == 401 || response.statusCode == 409
        ? BackendApiRequestException(
                statusCode: response.statusCode, path: '', body: response.body)
            .apiCode
        : null;
    if (expected != null &&
        response.statusCode == 401 &&
        const {'SIGN_IN_CONFIRMATION_EXPIRED', 'AUTH_REQUIRED'}
            .contains(code)) {
      if (sentAuthorization != 'Bearer $_authToken') {
        throw const ConfirmationExpiredException();
      }
      attempt!._expired();
    }
    if (response.statusCode == 409 && code == 'SIGN_IN_ACCOUNT_MISMATCH') {
      throw const DifferentAccountException();
    }
    // An older server ignores the field; its answer is still checked here.
    if (expected == null || response.statusCode ~/ 100 != 2) return response;
    final token = _browserSessionTokenOf(_authMap(response));
    if (token != null && _tokenAccountId(token) != expected) {
      throw const DifferentAccountException();
    }
    return response;
  }

  void _throwIfIpfsFallbackUnavailable(String featureLabel) =>
      _backendApiThrowIfIpfsFallbackUnavailable(this, featureLabel);

  Map<String, dynamic>? _decodeResponseMap(http.Response response) =>
      _backendApiDecodeResponseMap(response);

  List<dynamic> _requireListPayload(
    Map<String, dynamic> decoded, {
    required String path,
    required List<String> keys,
  }) {
    if (decoded['success'] == false) {
      throw FormatException('The $path list request was refused.');
    }
    for (final key in keys) {
      if (!decoded.containsKey(key)) continue;
      final payload = decoded[key];
      if (payload is List) return payload;
      throw FormatException('The $path response did not contain a list.');
    }
    throw FormatException('The $path response did not contain a list.');
  }

  Map<String, dynamic>? _extractResponseEntityMap(
    dynamic payload, {
    Iterable<String> preferredKeys = const <String>[],
  }) {
    if (payload is Map<String, dynamic>) {
      for (final key in preferredKeys) {
        final extracted = _extractResponseEntityMap(
          payload[key],
          preferredKeys: preferredKeys,
        );
        if (extracted != null) return extracted;
      }

      for (final alias in const <String>[
        'data',
        'item',
        'result',
        'payload',
        'entity',
      ]) {
        final extracted = _extractResponseEntityMap(
          payload[alias],
          preferredKeys: preferredKeys,
        );
        if (extracted != null) return extracted;
      }

      if (payload.containsKey('id')) {
        return payload;
      }

      for (final nested in payload.values) {
        final extracted = _extractResponseEntityMap(
          nested,
          preferredKeys: preferredKeys,
        );
        if (extracted != null) return extracted;
      }
      return null;
    }

    if (payload is Map) {
      return _extractResponseEntityMap(
        Map<String, dynamic>.from(payload),
        preferredKeys: preferredKeys,
      );
    }

    if (payload is List) {
      for (final item in payload) {
        final extracted = _extractResponseEntityMap(
          item,
          preferredKeys: preferredKeys,
        );
        if (extracted != null) return extracted;
      }
    }

    return null;
  }

  Map<String, dynamic>? _extractSuccessfulEntityMap(
    http.Response response, {
    Iterable<String> preferredKeys = const <String>[],
  }) {
    if (!_isSuccessStatus(response.statusCode)) return null;
    if (response.body.isEmpty) return null;

    final decoded = _decodeResponseMap(response);
    if (decoded == null) return null;

    return _extractResponseEntityMap(decoded, preferredKeys: preferredKeys) ??
        decoded;
  }

  bool? _tryBoolValue(dynamic value) => _backendApiTryBoolValue(value);

  int? _extractIntFromResponse(http.Response response, List<String> keys) =>
      _backendApiExtractIntFromResponse(response, keys);

  Future<http.Response?> _sendQueueablePublicAction({
    required String method,
    required String path,
    required String actionType,
    required String entityType,
    required String entityId,
    String? walletAddress,
    Map<String, dynamic> payload = const <String, dynamic>{},
    Object? body,
    Encoding? encoding,
    bool isIdempotent = false,
  }) =>
      _backendApiSendQueueablePublicAction(
        this,
        method: method,
        path: path,
        actionType: actionType,
        entityType: entityType,
        entityId: entityId,
        walletAddress: walletAddress,
        payload: payload,
        body: body,
        encoding: encoding,
        isIdempotent: isIdempotent,
      );

  /// Normalize search suggestion payloads from various backend shapes into a
  /// stable list of maps with keys: `label`, `subtitle`, `id`, `type`, `lat`, `lng`.
  ///
  /// Accepts raw JSON that may be a List, a Map with `data`/`results` keys,
  /// or a single item map. The normalization is defensive to support multiple
  /// backend response shapes used across endpoints.
  List<Map<String, dynamic>> normalizeSearchSuggestions(dynamic raw) {
    return normalizeSearchSuggestionsPayload(raw);
  }

  /// Fetch backend server version from health endpoint.
  ///
  /// Returns null when unavailable/unreachable and never throws.
  Future<String?> fetchServerVersion({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    try {
      return await _performPublicRead<String?>(
        liveRead: (candidateBaseUrl) async {
          final response = await _get(
            _buildApiUri(candidateBaseUrl, '/health'),
            includeAuth: false,
            headers: _getHeaders(includeAuth: false),
            timeout: timeout,
          );
          if (response.statusCode < 200 || response.statusCode >= 300) {
            throw Exception('Request failed: ${response.statusCode}');
          }
          final decoded = jsonDecode(response.body);
          if (decoded is! Map) {
            return null;
          }
          final map = Map<String, dynamic>.from(decoded);
          final rawVersion = (map['version'] ?? '').toString().trim();
          return rawVersion.isEmpty ? null : rawVersion;
        },
        snapshotRead: () async => null,
        allowSnapshot: false,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.fetchServerVersion failed: $e');
      return null;
    }
  }

  // ==================== User/Profile Endpoints ====================

  /// Create a new user profile with wallet
  /// POST /api/profiles (uses saveProfile)
  Future<Map<String, dynamic>> createProfile({
    required String walletAddress,
    required String publicKey,
    String? username,
    String? email,
  }) async {
    // Use saveProfile which calls /api/profiles and doesn't require email/password
    return await saveProfile({
      'walletAddress': walletAddress,
      if (username != null) 'username': username,
      'displayName': username ?? 'User ${walletAddress.substring(0, 8)}',
      'bio': '',
      'isArtist': false,
    });
  }

  /// Bootstrap a wallet-root user/profile via auth endpoint.
  ///
  /// This does not prove signer authority and does not persist the returned
  /// bootstrap token as the app session. Use ensureSessionForActiveSigner for
  /// challenge/sign/login when a signer is available.
  /// POST /api/auth/register { walletAddress, username? }
  @override
  Future<Map<String, dynamic>> registerWallet({
    required String walletAddress,
    String? username,
  }) =>
      _backendApiRegisterWallet(
        this,
        walletAddress: walletAddress,
        username: username,
      );

  /// Login with wallet signature
  /// POST /api/auth/login
  Future<Map<String, dynamic>> loginWithWallet({
    required String walletAddress,
    required String signature,
    required String message,
    int? expectedEpoch,
    String? signedInAs,
  }) async {
    if (!AppConfig.web3Enabled) {
      throw const BackendApiRequestException(
        statusCode: 501,
        path: '/api/auth/login',
        body: 'Wallet sign-in is unavailable in this build.',
      );
    }
    return _backendApiLoginWithWallet(
      this,
      walletAddress: walletAddress,
      signature: signature,
      message: message,
      expectedEpoch: expectedEpoch,
      signedInAs: signedInAs,
    );
  }

  /// Register with email + password.
  ///
  /// Any walletAddress included here is advisory only. Email auth establishes a
  /// backend account session, not signer authority.
  /// POST /api/auth/register/email
  Future<Map<String, dynamic>> registerWithEmail({
    required String email,
    required String password,
    String? username,
    String? displayName,
    String? walletAddress,
    Map<String, String>? termsAccepted,
    bool includeAuth = false,
  }) =>
      _backendApiRegisterWithEmail(
        this,
        email: email,
        password: password,
        username: username,
        displayName: displayName,
        walletAddress: walletAddress,
        termsAccepted: termsAccepted,
        includeAuth: includeAuth,
      );

  /// Records a server-confirmed acceptance receipt for provider-created
  /// accounts. A missing endpoint or an unacknowledged payload is not treated
  /// as accepted and does not invalidate the successful sign-in.
  Future<bool> recordTermsAcceptance({
    required Map<String, String> termsAccepted,
  }) async {
    final expected = <String, String>{
      'version': (termsAccepted['version'] ?? '').trim(),
      'locale': (termsAccepted['locale'] ?? '').trim().toLowerCase(),
    };
    if (expected['version']!.isEmpty || expected['locale']!.isEmpty) {
      return false;
    }
    try {
      final response = await _sendAuthRequest(
        'POST',
        '/api/auth/terms',
        includeAuth: true,
        headers: _getHeaders(includeAuth: true),
        body: jsonEncode(<String, Object>{'termsAccepted': expected}),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return false;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return false;
      final envelope = decoded.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      final data = envelope['data'];
      final dataMap = data is Map
          ? data.map((key, value) => MapEntry(key.toString(), value))
          : const <String, Object?>{};
      final receiptVersion =
          (dataMap['termsAcceptedVersion'] ?? envelope['termsAcceptedVersion'])
              ?.toString()
              .trim();
      final acceptedAt =
          (dataMap['termsAcceptedAt'] ?? envelope['termsAcceptedAt'])
              ?.toString()
              .trim();
      if (receiptVersion == expected['version'] &&
          acceptedAt != null &&
          acceptedAt.isNotEmpty) {
        return true;
      }
      final receipt = dataMap['termsAccepted'] ?? envelope['termsAccepted'];
      if (receipt is! Map) return false;
      return receipt['version'] == expected['version'] &&
          receipt['locale'] == expected['locale'];
    } catch (_) {
      return false;
    }
  }

  /// Login with email + password.
  ///
  /// This restores backend account state only. Wallet-signed authority still
  /// requires ensureSessionForActiveSigner.
  /// POST /api/auth/login/email
  Future<Map<String, dynamic>> loginWithEmail({
    required String email,
    required String password,
  }) =>
      _backendApiLoginWithEmail(this, email: email, password: password);

  /// The second step of a sign-in: a code or a recovery code.
  /// POST /api/auth/two-factor/sign-in
  Future<Map<String, dynamic>> completeTwoFactorSignIn({
    required TwoFactorRequiredException challenge,
    String? code,
    String? recoveryCode,
  }) =>
      _backendApiCompleteTwoFactorSignIn(
        this,
        challenge: challenge,
        code: code,
        recoveryCode: recoveryCode,
      );

  /// Finishes a reset by email that has waited long enough.
  /// POST /api/auth/two-factor/recovery/complete
  Future<Map<String, dynamic>> completeTwoFactorRecovery(
          TwoFactorRequiredException challenge) =>
      _backendApiCompleteTwoFactorSignIn(this,
          challenge: challenge, byEmailReset: true);

  /// POST /api/auth/two-factor/recovery/start
  Future<TwoFactorRecovery> startTwoFactorRecovery(
          TwoFactorRequiredException challenge) =>
      _backendApiStartTwoFactorRecovery(this, challenge);

  /// POST /api/auth/two-factor/recovery/cancel
  Future<void> cancelTwoFactorRecovery() => _backendApiAccountSecurityRequest(
      this, 'POST', '/api/auth/two-factor/recovery/cancel',
      body: const <String, dynamic>{});

  /// The secret and the `otpauth` link of a new authenticator.
  /// POST /api/auth/two-factor/setup
  Future<Map<String, dynamic>> setupTwoFactor(
      {required String password}) async {
    final response = await _backendApiAccountSecurityRequest(
        this, 'POST', '/api/auth/two-factor/setup',
        body: {'password': password});
    final data = response['data'];
    if (data is! Map) throw const FormatException('No setup in the answer');
    return Map<String, dynamic>.from(data);
  }

  /// Returns the recovery codes. POST /api/auth/two-factor/enable
  Future<List<String>> enableTwoFactor({required String code}) =>
      _backendApiEnableTwoFactor(this, code);

  /// POST /api/auth/two-factor/recovery-codes
  Future<List<String>> regenerateTwoFactorRecoveryCodes(
          {required String code}) async =>
      _backendApiTwoFactorRecoveryCodes(await _backendApiAccountSecurityRequest(
          this, 'POST', '/api/auth/two-factor/recovery-codes',
          body: {'code': code}));

  /// POST /api/auth/two-factor/disable
  Future<void> disableTwoFactor({
    required String password,
    String? code,
    String? recoveryCode,
  }) =>
      _backendApiAccountSecurityRequest(
          this, 'POST', '/api/auth/two-factor/disable',
          body: {
            'password': password,
            if (code != null) 'code': code,
            if (recoveryCode != null) 'recoveryCode': recoveryCode,
          });

  Future<Map<String, dynamic>> getPasskeyLoginOptions({String? email}) =>
      _backendApiGetPasskeyLoginOptions(this, email: email);

  Future<Map<String, dynamic>> verifyPasskeyLogin({
    required Map<String, dynamic> responsePayload,
  }) =>
      _backendApiVerifyPasskeyLogin(this, responsePayload: responsePayload);

  /// Account passkey (sign-in) registration options.
  /// POST /api/auth/passkey/register/options (authenticated)
  Future<Map<String, dynamic>> getAccountPasskeyRegisterOptions({
    String? deviceLabel,
    String? purpose,
  }) =>
      _backendApiGetAccountPasskeyRegisterOptions(
        this,
        deviceLabel: deviceLabel,
        purpose: purpose,
      );

  /// Verify and store an account passkey (sign-in) credential.
  /// POST /api/auth/passkey/register/verify (authenticated)
  Future<Map<String, dynamic>> verifyAccountPasskeyRegister({
    required Map<String, dynamic> responsePayload,
    String? deviceLabel,
    String? purpose,
    bool prfSupported = false,
  }) =>
      _backendApiVerifyAccountPasskeyRegister(
        this,
        responsePayload: responsePayload,
        deviceLabel: deviceLabel,
        purpose: purpose,
        prfSupported: prfSupported,
      );

  /// List account passkeys + account-sign-in readiness.
  /// GET /api/auth/passkey/credentials (authenticated)
  Future<Map<String, dynamic>> getAccountPasskeyStatus() =>
      _backendApiGetAccountPasskeyStatus(this);

  /// Revoke an account passkey by id.
  /// DELETE /api/auth/passkey/:id (authenticated)
  Future<Map<String, dynamic>> revokeAccountPasskey({
    required String passkeyId,
  }) =>
      _backendApiRevokeAccountPasskey(this, passkeyId: passkeyId);

  /// Resend email verification link
  /// POST /api/auth/resend-verification { email }
  Future<Map<String, dynamic>> _resendEmailVerificationRequest({
    required String email,
    required bool includeAuth,
  }) =>
      _backendApiResendEmailVerificationRequest(
        this,
        email: email,
        includeAuth: includeAuth,
      );

  Future<Map<String, dynamic>> resendEmailVerification({
    required String email,
  }) =>
      _resendEmailVerificationRequest(email: email, includeAuth: false);

  Future<Map<String, dynamic>> resendEmailVerificationForCurrentAccount({
    String? email,
  }) =>
      _resendEmailVerificationRequest(email: email ?? '', includeAuth: true);

  /// Check whether an email has been verified.
  /// GET /api/auth/email-status?email=...
  Future<Map<String, dynamic>> getEmailVerificationStatus({
    required String email,
  }) =>
      _backendApiGetEmailVerificationStatus(this, email: email);

  /// Return email/password credential status for the authenticated account.
  /// GET /api/auth/account-security-status
  Future<Map<String, dynamic>> getAccountSecurityStatus() =>
      _backendApiGetAccountSecurityStatus(this);

  /// Read and change the session controls owned by the signed-in account.
  /// `AccountSecurityProvider` is the only caller of the GET method.
  Future<Map<String, dynamic>> getAccountSecurity() =>
      _backendApiAccountSecurityRequest(this, 'GET', '/api/account/security');

  Future<Map<String, dynamic>> updateAccountSessionLifetime({
    required String lifetime,
  }) =>
      _backendApiAccountSecurityRequest(
        this,
        'PUT',
        '/api/account/security/session-lifetime',
        body: <String, dynamic>{'lifetime': lifetime},
      );

  Future<Map<String, dynamic>> updateAccountSignInNotices({
    required bool enabled,
  }) =>
      _backendApiAccountSecurityRequest(
        this,
        'PUT',
        '/api/account/security/sign-in-notices',
        body: <String, dynamic>{'enabled': enabled},
      );

  /// [days] null keeps activity history until the account is deleted.
  Future<Map<String, dynamic>> updateAccountActivityRetention({
    required int? days,
  }) =>
      _backendApiAccountSecurityRequest(
        this,
        'PUT',
        '/api/account/security/activity-retention',
        body: <String, dynamic>{'days': days},
      );

  Future<Map<String, dynamic>> signOutEverywhere() =>
      _backendApiAccountSecurityRequest(
        this,
        'POST',
        '/api/account/security/sign-out-everywhere',
        body: const <String, dynamic>{},
      );

  Future<void> syncSecureAccountStatusToPrefs() =>
      _backendApiSyncSecureAccountStatusToPrefs(this);

  /// Add a password to the currently authenticated account.
  /// POST /api/auth/account-security/password { password }
  Future<Map<String, dynamic>> addPasswordToCurrentAccount({
    required String password,
  }) =>
      _backendApiAddPasswordToCurrentAccount(this, password: password);

  /// Verify email
  /// POST /api/auth/verify-email { token }
  Future<Map<String, dynamic>> verifyEmail({required String token}) =>
      _backendApiVerifyEmail(this, token: token);

  /// Request password reset (always returns 200 when enabled)
  /// POST /api/auth/forgot-password { email }
  Future<Map<String, dynamic>> forgotPassword({required String email}) =>
      _backendApiForgotPassword(this, email: email);

  /// Reset password with token (single-use)
  /// POST /api/auth/reset-password { token, newPassword }
  Future<Map<String, dynamic>> resetPassword({
    required String token,
    required String newPassword,
  }) =>
      _backendApiResetPassword(this, token: token, newPassword: newPassword);

  /// Login with Google idToken (verified server-side).
  ///
  /// Google auth is a linked backend account method. It must not be treated as
  /// signer restoration or wallet-proofed authority.
  /// POST /api/auth/login/google
  Future<Map<String, dynamic>> loginWithGoogle({
    String? idToken,
    String? code,
    String? email,
    String? username,
    String? walletAddress,
    String? displayName,
    String origin = 'signin',
  }) =>
      _backendApiLoginWithGoogle(
        this,
        idToken: idToken,
        code: code,
        email: email,
        username: username,
        walletAddress: walletAddress,
        displayName: displayName,
        origin: origin,
      );

  /// Binds [walletAddress] to the authenticated account.
  ///
  /// The backend requires proof of wallet ownership unless the session is
  /// already wallet-signed for that wallet: pass [signature] — the active
  /// signer's signature over a fresh `/api/auth/challenge` message. Google and
  /// email onboarding sessions are never wallet-signed, so account-link flows
  /// must always supply it (see AccountWalletLinkService).
  Future<Map<String, dynamic>> bindAuthenticatedWallet(
    String walletAddress, {
    String? signature,
    void Function(String account)? onAccepted,
    void Function(bool open)? onWire,
    Duration timeout = AppConfig.requestTimeout,
  }) =>
      _backendApiBindAuthenticatedWallet(
        this,
        walletAddress,
        onAccepted: onAccepted,
        onWire: onWire,
        signature: signature,
        timeout: timeout,
      );

  Future<EncryptedWalletBackupDefinition?> getEncryptedWalletBackup({
    String? walletAddress,
  }) =>
      _backendApiGetEncryptedWalletBackup(this, walletAddress: walletAddress);

  Future<EncryptedWalletBackupDefinition> putEncryptedWalletBackup(
    EncryptedWalletBackupDefinition definition,
  ) =>
      _backendApiPutEncryptedWalletBackup(this, definition);

  Future<void> deleteEncryptedWalletBackup({String? walletAddress}) =>
      _backendApiDeleteEncryptedWalletBackup(
        this,
        walletAddress: walletAddress,
      );

  Future<Map<String, dynamic>> getWalletBackupPasskeyRegistrationOptions({
    required String walletAddress,
    String? nickname,
  }) =>
      _backendApiGetWalletBackupPasskeyRegistrationOptions(
        this,
        walletAddress: walletAddress,
        nickname: nickname,
      );

  Future<Map<String, dynamic>> verifyWalletBackupPasskeyRegistration({
    required String walletAddress,
    required Map<String, dynamic> responsePayload,
    String? nickname,
    String? encryptedWrappedRecoveryKey,
    String? encryptedWrappedRecoveryKeyNonce,
    String? prfSalt,
    String? wrappingAlgorithm,
    bool prfSupported = false,
  }) =>
      _backendApiVerifyWalletBackupPasskeyRegistration(
        this,
        walletAddress: walletAddress,
        responsePayload: responsePayload,
        nickname: nickname,
        encryptedWrappedRecoveryKey: encryptedWrappedRecoveryKey,
        encryptedWrappedRecoveryKeyNonce: encryptedWrappedRecoveryKeyNonce,
        prfSalt: prfSalt,
        wrappingAlgorithm: wrappingAlgorithm,
        prfSupported: prfSupported,
      );

  Future<Map<String, dynamic>> getWalletBackupPasskeyAuthOptions({
    required String walletAddress,
  }) =>
      _backendApiGetWalletBackupPasskeyAuthOptions(
        this,
        walletAddress: walletAddress,
      );

  Future<Map<String, dynamic>> getWalletBackupPasskeyRecoveryStatus({
    String? walletAddress,
  }) =>
      _backendApiGetWalletBackupPasskeyRecoveryStatus(
        this,
        walletAddress: walletAddress,
      );

  Future<List<WalletBackupPasskeyDefinition>> getWalletRecoveryPasskeys({
    String? walletAddress,
  }) =>
      _backendApiGetWalletRecoveryPasskeys(this, walletAddress: walletAddress);

  Future<Map<String, dynamic>> revokeWalletRecoveryPasskey({
    required String id,
    String? walletAddress,
  }) =>
      _backendApiRevokeWalletRecoveryPasskey(
        this,
        id: id,
        walletAddress: walletAddress,
      );

  Future<Map<String, dynamic>> getWalletBackupPasskeyRecoverOptions({
    required String walletAddress,
  }) =>
      _backendApiGetWalletBackupPasskeyRecoverOptions(
        this,
        walletAddress: walletAddress,
      );

  Future<Map<String, dynamic>> verifyWalletBackupPasskeyRecover({
    required String walletAddress,
    required Map<String, dynamic> responsePayload,
  }) =>
      _backendApiVerifyWalletBackupPasskeyRecover(
        this,
        walletAddress: walletAddress,
        responsePayload: responsePayload,
      );

  Future<Map<String, dynamic>> verifyWalletBackupPasskeyAuth({
    required String walletAddress,
    required Map<String, dynamic> responsePayload,
  }) =>
      _backendApiVerifyWalletBackupPasskeyAuth(
        this,
        walletAddress: walletAddress,
        responsePayload: responsePayload,
      );

  Future<void> emitWalletBackupEvent({
    required String walletAddress,
    required String eventType,
  }) =>
      _backendApiEmitWalletBackupEvent(
        this,
        walletAddress: walletAddress,
        eventType: eventType,
      );

  /// Get authenticated user's email preferences
  /// GET /api/profiles/me/preferences
  Future<Map<String, dynamic>> getMyEmailPreferences() async {
    try {
      final uri = Uri.parse('$baseUrl/api/profiles/me/preferences');
      final response = await _get(uri, headers: _getHeaders());
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      if (response.statusCode == 404) {
        throw Exception(
          'Email preferences endpoint not available on the backend (received 404). Ensure the server is updated.',
        );
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getMyEmailPreferences failed: $e',
      );
      rethrow;
    }
  }

  /// Update authenticated user's email preferences
  /// PATCH /api/profiles/me/preferences
  Future<Map<String, dynamic>> updateMyEmailPreferences(
    Map<String, dynamic> preferences,
  ) async {
    try {
      final uri = Uri.parse('$baseUrl/api/profiles/me/preferences');
      final response = await _patch(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(preferences),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      if (response.statusCode == 404) {
        throw Exception(
          'Email preferences endpoint not available on the backend (received 404). Ensure the server is updated.',
        );
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.updateMyEmailPreferences failed: $e',
      );
      rethrow;
    }
  }

  Future<SavedItemsPage> getSavedItems({
    SavedItemType? type,
    int limit = 50,
    String? cursor,
  }) async {
    final uri = Uri.parse('$baseUrl/api/saved').replace(
      queryParameters: <String, String>{
        'limit': limit.clamp(1, 100).toString(),
        if (type != null) 'type': type.storageKey,
        if ((cursor ?? '').trim().isNotEmpty) 'cursor': cursor!.trim(),
      },
    );
    final response = await _get(uri, headers: _getHeaders());
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
          'The saved items response was not an object.');
    }
    final rawItems = _requireListPayload(
      decoded,
      path: uri.path,
      keys: const <String>['items', 'data'],
    );
    final items = rawItems
        .whereType<Map>()
        .map(
          (entry) => SavedItemRecord.fromJson(Map<String, dynamic>.from(entry)),
        )
        .where((record) => record.id.isNotEmpty)
        .toList(growable: false);
    return SavedItemsPage(
      items: items,
      nextCursor: decoded['nextCursor']?.toString(),
      serverRowCount: rawItems.length,
    );
  }

  Future<SavedItemRecord> saveSavedItem(SavedItemRecord item) async {
    final uri = Uri.parse('$baseUrl/api/saved');
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode(item.toJson()),
    );
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
    final decoded = jsonDecode(response.body);
    final payload =
        decoded is Map ? (decoded['item'] ?? decoded['data']) : null;
    return payload is Map
        ? SavedItemRecord.fromJson(Map<String, dynamic>.from(payload))
        : item;
  }

  Future<void> deleteSavedItem(SavedItemType type, String id) async {
    final uri = Uri.parse(
      '$baseUrl/api/saved/${Uri.encodeComponent(type.storageKey)}/${Uri.encodeComponent(id)}',
    );
    final response = await _delete(uri, headers: _getHeaders());
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
  }

  Future<Map<String, bool>> getSavedBatchStatus(
    Iterable<SavedItemRecord> items,
  ) async {
    final uri = Uri.parse('$baseUrl/api/saved/batch-status');
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode({
        'items': [
          for (final item in items)
            {'type': item.type.storageKey, 'id': item.id},
        ],
      }),
    );
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
    final decoded = jsonDecode(response.body);
    final raw = decoded is Map ? (decoded['status'] ?? decoded['data']) : null;
    if (raw is! Map) return const <String, bool>{};
    return {
      for (final entry in raw.entries)
        entry.key.toString(): entry.value == true,
    };
  }

  // ==================== Chat / Messaging Helpers (wrappers used by providers) ====================

  /// Return current in-memory auth token (may be null)
  @override
  String? getAuthToken() => _authToken;

  /// Returns decoded JWT claims for the current in-memory auth token.
  /// Returns null when token is missing or malformed.
  Map<String, dynamic>? getCurrentAuthTokenClaims() {
    final token = (_authToken ?? '').trim();
    if (token.isEmpty) return null;
    return _tryDecodeJwtPayload(token);
  }

  /// Returns normalized email claim from current auth token, if present.
  String? getCurrentAuthEmail() {
    final claims = getCurrentAuthTokenClaims();
    if (claims == null) return null;
    final email =
        (claims['email'] ?? claims['emailAddress'] ?? '').toString().trim();
    return email.isEmpty ? null : email.toLowerCase();
  }

  /// Returns wallet claim from current auth token, if present.
  /// This only reads explicit wallet claims and intentionally ignores `id/sub`.
  String? getCurrentAuthWalletAddress() {
    if (!AppConfig.web3Enabled) return null;
    final claims = getCurrentAuthTokenClaims();
    if (claims == null) return null;
    final wallet = (claims['walletAddress'] ??
            claims['wallet_address'] ??
            claims['wallet'] ??
            '')
        .toString()
        .trim();
    return wallet.isEmpty ? null : wallet;
  }

  /// Get current authenticated profile
  /// GET /api/profiles/me
  @override
  Future<Map<String, dynamic>> getMyProfile() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/profiles/me'),
        headers: _getHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {'success': true, 'data': data['data'] ?? data};
      }
      return {'success': false, 'status': response.statusCode};
    } catch (e) {
      AppConfig.debugPrint(
          'BackendApiService.getMyProfile failed (${e.runtimeType})');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Fetch list of conversations (lightweight)
  /// GET /api/messages
  Future<Map<String, dynamic>> fetchConversations() =>
      _backendApiFetchConversationsImpl(this);

  /// Fetch messages for a conversation
  /// GET /api/messages/:conversationId/messages
  /// Private media never goes through public image proxies or URL launchers.
  /// Only this backend origin and exact attachment route can receive the bearer.
  Future<Uint8List> fetchPrivateMessageAttachment(String reference) async {
    final base = Uri.parse(baseUrl);
    final uri = base.resolve(reference);
    final uuid = r'[0-9a-fA-F-]{36}';
    final route = RegExp(
      '^/api/messages/$uuid/messages/$uuid/attachments/$uuid\$',
    );
    if (uri.origin != base.origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !route.hasMatch(uri.path)) {
      throw ArgumentError('Invalid private attachment URL');
    }
    await loadAuthToken();
    final epoch = _authSessionEpoch;
    if ((_authToken ?? '').isEmpty) throw StateError('Authentication required');
    final request = http.Request('GET', uri)..followRedirects = false;
    request.headers.addAll(_getHeaders());
    final streamed =
        await _client.send(request).timeout(AppConfig.requestTimeout);
    final response = await http.Response.fromStream(
      streamed,
    ).timeout(AppConfig.requestTimeout);
    if (epoch != _authSessionEpoch || response.statusCode != 200) {
      throw StateError('Attachment is unavailable for this session');
    }
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> fetchMessages(
    String conversationId, {
    int page = 1,
    int limit = 50,
    String? before,
  }) =>
      _backendApiFetchMessagesImpl(
        this,
        conversationId,
        page: page,
        limit: limit,
        before: before,
      );

  /// Send a message to a conversation (JSON)
  /// POST /api/messages/:conversationId/messages { message, data, replyToId }
  Future<Map<String, dynamic>> sendMessage(
    String conversationId,
    String message, {
    Map<String, dynamic>? data,
    String? replyToId,
  }) =>
      _backendApiSendMessageImpl(
        this,
        conversationId,
        message,
        data: data,
        replyToId: replyToId,
      );

  /// Fetch conversation members
  /// GET /api/messages/:conversationId/members
  Future<Map<String, dynamic>> fetchConversationMembers(
    String conversationId,
  ) =>
      _backendApiFetchConversationMembersImpl(this, conversationId);

  /// Upload a message attachment by posting multipart to the messages endpoint
  Future<Map<String, dynamic>> uploadMessageAttachment(
    String conversationId,
    List<int> bytes,
    String filename,
    String contentType, {
    bool compress = true,
    String? clientTempId,
    UploadCompressionPolicy? compressionPolicy,
    void Function(UploadCompressionProgress progress)? onCompressionProgress,
  }) =>
      _backendApiUploadMessageAttachmentImpl(
        this,
        conversationId,
        bytes,
        filename,
        contentType,
        compress: compress,
        clientTempId: clientTempId,
        compressionPolicy: compressionPolicy,
        onCompressionProgress: onCompressionProgress,
      );

  /// Create a conversation
  /// POST /api/messages { title, members }
  Future<Map<String, dynamic>> createConversation({
    String? title,
    bool isGroup = false,
    List<String>? members,
  }) =>
      _backendApiCreateConversationImpl(
        this,
        title: title,
        isGroup: isGroup,
        members: members,
      );

  /// Upload conversation avatar (attempt common endpoints)
  Future<Map<String, dynamic>> uploadConversationAvatar(
    String conversationId,
    List<int> bytes,
    String filename,
    String contentType, {
    bool compress = true,
    UploadCompressionPolicy? compressionPolicy,
    void Function(UploadCompressionProgress progress)? onCompressionProgress,
  }) =>
      _backendApiUploadConversationAvatarImpl(
        this,
        conversationId,
        bytes,
        filename,
        contentType,
        compress: compress,
        compressionPolicy: compressionPolicy,
        onCompressionProgress: onCompressionProgress,
      );

  /// Add a member to conversation. A walletless target is named by [userId].
  Future<Map<String, dynamic>> addConversationMember(
    String conversationId,
    String walletAddress, {
    String? userId,
  }) =>
      _backendApiAddConversationMemberImpl(
        this,
        conversationId,
        walletAddress,
        userId: userId,
      );

  /// Remove a member from conversation (best-effort)
  Future<Map<String, dynamic>> removeConversationMember(
    String conversationId,
    String walletOrUsername, {
    String? userId,
  }) =>
      _backendApiRemoveConversationMemberImpl(
        this,
        conversationId,
        walletOrUsername,
        userId: userId,
      );

  /// Transfer conversation ownership (best-effort)
  Future<Map<String, dynamic>> transferConversationOwner(
    String conversationId,
    String newOwnerWallet, {
    String? userId,
  }) =>
      _backendApiTransferConversationOwnerImpl(
        this,
        conversationId,
        newOwnerWallet,
        userId: userId,
      );

  /// Mark conversation as read
  Future<Map<String, dynamic>> markConversationRead(String conversationId) =>
      _backendApiMarkConversationReadImpl(this, conversationId);

  /// Mark a specific message as read
  Future<Map<String, dynamic>> markMessageRead(
    String conversationId,
    String messageId,
  ) =>
      _backendApiMarkMessageReadImpl(this, conversationId, messageId);

  Future<Map<String, dynamic>> renameConversation(
    String conversationId,
    String newTitle,
  ) =>
      _backendApiRenameConversationImpl(this, conversationId, newTitle);

  Future<Map<String, dynamic>> deleteConversation(String conversationId) =>
      _backendApiDeleteConversationImpl(this, conversationId);

  /// Update user profile (preferences / metadata)
  /// POST /api/profiles
  @override
  Future<Map<String, dynamic>> updateProfile(
    String walletAddress,
    Map<String, dynamic> updates,
  ) =>
      _backendApiUpdateProfileImpl(this, walletAddress, updates);

  // ==================== Profile/Artists API (New) ====================

  /// Get a public profile by wallet or another stable public identifier.
  /// GET /api/profiles/:identifier
  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) =>
      _backendApiGetProfileByWalletImpl(this, walletAddress);

  /// Get wallet-scoped collectible ownership index
  /// GET /api/profiles/:walletAddress/collectibles
  Future<Map<String, dynamic>> getWalletCollectibleIndex(
    String walletAddress,
  ) =>
      _backendApiGetWalletCollectibleIndex(this, walletAddress);

  /// Fetch multiple profiles in a single batch call
  /// POST /api/profiles/batch { wallets: [wallet1,wallet2] }
  Future<Map<String, dynamic>> getProfilesBatch(List<String> wallets) =>
      _backendApiGetProfilesBatchImpl(this, wallets);

  /// Fetch multiple presence records in a single batch call
  /// POST /api/presence/batch { wallets: [wallet1,wallet2] }
  Future<Map<String, dynamic>> getPresenceBatch(List<String> wallets) =>
      _backendApiGetPresenceBatchImpl(this, wallets);

  /// Record a last-visited subject (best-effort; server enforces privacy and may return 204).
  /// POST /api/presence/visit { type, id }
  Future<Map<String, dynamic>> recordPresenceVisit({
    required String type,
    required String id,
    String? walletAddress,
  }) =>
      _backendApiRecordPresenceVisitImpl(
        this,
        type: type,
        id: id,
        walletAddress: walletAddress,
      );

  /// Keep the authenticated user's presence lastSeen timestamp fresh.
  /// POST /api/presence/ping
  Future<Map<String, dynamic>> pingPresence({String? walletAddress}) =>
      _backendApiPingPresenceImpl(this, walletAddress: walletAddress);

  /// Find a profile by username (helper built on top of the search endpoint)
  Future<Map<String, dynamic>?> findProfileByUsername(String username) =>
      _backendApiFindProfileByUsernameImpl(this, username);

  /// Create or update profile
  /// POST /api/profiles
  @override
  Future<Map<String, dynamic>> saveProfile(Map<String, dynamic> profileData) =>
      _backendApiSaveProfileImpl(this, profileData);

  /// List artists
  /// GET /api/profiles/artists/list
  Future<List<Map<String, dynamic>>> listArtists({
    bool? verified,
    int limit = 50,
    int offset = 0,
  }) =>
      _backendApiListArtistsImpl(
        this,
        verified: verified,
        limit: limit,
        offset: offset,
      );

  // ===========================================================================
  // PROMOTION RATE CARDS (New Dynamic Pricing System)
  // ===========================================================================

  /// Get rate cards for dynamic pricing.
  /// GET /api/app/promotion-rate-cards?entityType=artwork|profile
  Future<List<PromotionRateCard>> getPromotionRateCards({
    required PromotionEntityType entityType,
  }) async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/app/promotion-rate-cards').replace(
        queryParameters: <String, String>{'entityType': entityType.apiValue},
      );
      final dynamic data = await _fetchJson(
        uri,
        includeAuth: true,
        allowOrbitFallback: false,
      );
      final List<dynamic> list = (() {
        if (data is List) return data;
        if (data is Map<String, dynamic>) {
          final payload = data['data'] ?? data['rateCards'];
          if (payload is List) return payload;
        }
        return const <dynamic>[];
      })();
      return list
          .whereType<Map>()
          .map((e) => PromotionRateCard.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getPromotionRateCards failed: $e',
      );
      rethrow;
    }
  }

  /// Check slot availability for a rate card.
  /// GET /api/app/promotion-slot-availability?rateCardId=...&startDate=...&endDate=...
  Future<SlotAvailability> getSlotAvailability({
    required String rateCardId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      await _ensureAuthBeforeRequest();
      final params = <String, String>{'rateCardId': rateCardId};
      if (startDate != null) {
        params['startDate'] = startDate.toIso8601String();
      }
      if (endDate != null) {
        params['endDate'] = endDate.toIso8601String();
      }
      final uri = Uri.parse(
        '$baseUrl/api/app/promotion-slot-availability',
      ).replace(queryParameters: params);
      final dynamic data = await _fetchJson(
        uri,
        includeAuth: true,
        allowOrbitFallback: false,
      );
      if (data is Map<String, dynamic>) {
        final payload = data['data'] ?? data;
        return SlotAvailability.fromJson(
          payload is Map<String, dynamic> ? payload : <String, dynamic>{},
        );
      }
      throw Exception('Invalid slot availability response');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getSlotAvailability failed: $e');
      rethrow;
    }
  }

  /// Get alternative dates when a slot is unavailable.
  /// GET /api/app/promotion-alternative-dates?rateCardId=...&slotIndex=...&startDate=...&durationDays=...
  Future<AlternativeDatesResponse> getAlternativeDates({
    required String rateCardId,
    required int slotIndex,
    required DateTime startDate,
    required int durationDays,
  }) async {
    try {
      await _ensureAuthBeforeRequest();
      final uri =
          Uri.parse('$baseUrl/api/app/promotion-alternative-dates').replace(
        queryParameters: <String, String>{
          'rateCardId': rateCardId,
          'slotIndex': slotIndex.toString(),
          'startDate': startDate.toIso8601String(),
          'durationDays': durationDays.toString(),
        },
      );
      final dynamic data = await _fetchJson(
        uri,
        includeAuth: true,
        allowOrbitFallback: false,
      );
      if (data is Map<String, dynamic>) {
        final payload = data['data'] ?? data;
        return AlternativeDatesResponse.fromJson(
          payload is Map<String, dynamic> ? payload : <String, dynamic>{},
        );
      }
      throw Exception('Invalid alternative dates response');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getAlternativeDates failed: $e');
      rethrow;
    }
  }

  /// Promotion scheduling and payment policy, so the app never hardcodes the booking horizon,
  /// the cancellation window or the canonical KUB8 mint.
  /// GET /api/app/promotion-config
  Future<PromotionPolicyConfig> getPromotionConfig() async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/app/promotion-config');
      final response = await _get(uri, headers: _getHeaders());
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final data = decoded['data'] ?? decoded;
        if (data is Map<String, dynamic>) {
          return PromotionPolicyConfig.fromJson(data);
        }
      }
      throw Exception('Invalid promotion config response');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getPromotionConfig failed: $e');
      rethrow;
    }
  }

  /// Request an immutable promotion quote.
  ///
  /// The returned amounts are frozen server-side. Submission references `quoteId`, so a
  /// rate-card change between quote and submit cannot alter what the user is charged.
  /// POST /api/app/promotion-price-quote
  Future<PriceQuote> calculatePriceQuote({
    required String rateCardId,
    required int durationDays,
    required PromotionEntityType entityType,
    required String targetEntityId,
    int? slotIndex,
    DateTime? startDate,
  }) async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/app/promotion-price-quote');
      final payload = <String, dynamic>{
        'rateCardId': rateCardId,
        'durationDays': durationDays,
        'entityType': entityType.apiValue,
        'targetEntityId': targetEntityId,
        if (slotIndex != null) 'slotIndex': slotIndex,
        if (startDate != null) 'startDate': startDate.toIso8601String(),
      };
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final data = decoded['data'] ?? decoded;
        return PriceQuote.fromJson(
          data is Map<String, dynamic> ? data : <String, dynamic>{},
        );
      }
      throw Exception('Invalid price quote response');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.calculatePriceQuote failed: $e');
      rethrow;
    }
  }

  /// Cancel a promotion request.
  /// POST /api/app/promotion-requests/:id/cancel
  Future<CancellationResult> cancelPromotionRequest({
    required String requestId,
  }) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse(
        '$baseUrl/api/app/promotion-requests/$requestId/cancel',
      );
      final response = await _post(uri, headers: _getHeaders(), body: '{}');
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final data = decoded['data'] ?? decoded;
        return CancellationResult.fromJson(
          data is Map<String, dynamic> ? data : <String, dynamic>{},
        );
      }
      throw Exception('Invalid cancellation response');
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.cancelPromotionRequest failed: $e',
      );
      rethrow;
    }
  }

  // ===========================================================================
  // END PROMOTION RATE CARDS
  // ===========================================================================

  /// Submit a promotion request against an immutable quote.
  ///
  /// [idempotencyKey] must be stable across retries of the same user action: if the response is
  /// lost, resending with the same key returns the original request rather than creating a
  /// second one or charging twice.
  /// POST /api/app/promotion-requests
  Future<PromotionRequestSubmission> createPromotionRequest({
    required String quoteId,
    required PromotionPaymentMethod paymentMethod,
    required String idempotencyKey,
    String? walletAddress,
  }) async {
    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse('$baseUrl/api/app/promotion-requests');
      final payload = <String, dynamic>{
        'quoteId': quoteId,
        'paymentMethod': paymentMethod.apiValue,
        'idempotencyKey': idempotencyKey,
        // Sent so the backend can refuse a submission whose connected wallet has drifted from
        // the authenticated session, rather than charging the wrong identity.
        if (walletAddress != null && walletAddress.isNotEmpty)
          'walletAddress': walletAddress,
      };
      final response = await _post(
        uri,
        headers: <String, String>{
          ..._getHeaders(),
          'Idempotency-Key': idempotencyKey,
        },
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        return PromotionRequestSubmission.fromJson(decoded);
      }
      throw Exception('Invalid promotion request response payload');
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.createPromotionRequest failed: $e',
      );
      rethrow;
    }
  }

  /// Hand a signed on-chain KUB8 transfer to the backend for verification.
  ///
  /// Safe to retry: the same signature on the same request is a no-op once verified, and the
  /// backend refuses to let one signature pay for two promotions.
  ///
  /// Returns the refreshed request on success. Throws [PromotionPaymentPendingException] while
  /// the transaction is still confirming, which the caller should retry.
  /// POST /api/app/promotion-requests/:id/kub8-payment
  Future<PromotionRequest> attachPromotionKub8Payment({
    required String requestId,
    required String signature,
    String? walletAddress,
  }) async {
    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse(
        '$baseUrl/api/app/promotion-requests/$requestId/kub8-payment',
      );
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{
          'signature': signature,
          if (walletAddress != null && walletAddress.isNotEmpty)
            'walletAddress': walletAddress,
        }),
      );

      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;

      if (response.statusCode == 202) {
        throw PromotionPaymentPendingException(
          decoded is Map && decoded['error'] != null
              ? decoded['error'].toString()
              : 'Payment transaction is still confirming.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      if (decoded is Map<String, dynamic>) {
        final data = decoded['data'] ?? decoded;
        if (data is Map<String, dynamic>) {
          final request = data['request'];
          if (request is Map<String, dynamic>) {
            return PromotionRequest.fromJson(request);
          }
          return PromotionRequest.fromJson(data);
        }
      }
      throw Exception('Invalid KUB8 payment verification response');
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.attachPromotionKub8Payment failed: $e',
      );
      rethrow;
    }
  }

  /// Get my promotion requests.
  /// GET /api/app/promotion-requests/me
  Future<List<PromotionRequest>> getMyPromotionRequests() async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/app/promotion-requests/me');
      final dynamic data = await _fetchJson(
        uri,
        includeAuth: true,
        allowOrbitFallback: false,
      );
      final List<dynamic> list = (() {
        if (data is List) return data;
        if (data is Map<String, dynamic>) {
          final payload = data['data'] ?? data['requests'];
          if (payload is List) return payload;
        }
        return const <dynamic>[];
      })();
      return list
          .whereType<Map>()
          .map((e) => PromotionRequest.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getMyPromotionRequests failed: $e',
      );
      rethrow;
    }
  }

  /// Public backend-ranked home rails.
  /// GET /api/public/home-rails?locale=en|sl
  Future<HomeRailsResponse> getPublicHomeRails({
    String locale = 'en',
    int? limitPerRail,
  }) async {
    try {
      final query = <String, String>{'locale': locale};
      if (limitPerRail != null) {
        query['limit'] = limitPerRail.toString();
      }
      final uri = Uri.parse(
        '$baseUrl/api/public/home-rails',
      ).replace(queryParameters: query);
      final dynamic data = await _fetchJson(
        uri,
        includeAuth: false,
        allowOrbitFallback: true,
      );
      if (data is Map<String, dynamic>) {
        return HomeRailsResponse.fromJson(data);
      }
      if (data is Map) {
        return HomeRailsResponse.fromJson(Map<String, dynamic>.from(data));
      }
      throw Exception('Invalid home rails response');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getPublicHomeRails failed: $e');
      rethrow;
    }
  }

  /// Get artist artworks
  /// GET /api/profiles/:walletAddress/artworks
  Future<List<Map<String, dynamic>>> getArtistArtworks(
    String walletAddress, {
    String? status,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final queryParams = <String, String>{
        'limit': limit.toString(),
        'offset': offset.toString(),
      };
      if (status != null) queryParams['status'] = status;

      final uri = Uri.parse(
        '$baseUrl/api/profiles/$walletAddress/artworks',
      ).replace(queryParameters: queryParams);
      return await _readWithOptionalSession((includeAuth) async {
        final response = await _get(
          uri,
          includeAuth: includeAuth,
          headers: _getHeaders(includeAuth: includeAuth),
        );
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          return List<Map<String, dynamic>>.from(data['data'] as List);
        }
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: uri.path,
            body: response.body,
          );
        }
        throw Exception(
          'Failed to get artist artworks: ${response.statusCode}',
        );
      });
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getArtistArtworks failed: $e');
      rethrow;
    }
  }

  /// Get a public profile's artworks scoped by relationship.
  /// GET /api/profiles/:walletAddress/artworks?relationship=authored|documented|managed
  ///
  /// Older backends ignore `relationship`; check
  /// [ProfileArtworksPage.relationshipHonoured] before trusting the scope.
  ///
  /// [includeAuth] is for the signed-in owner reading their own scope: the
  /// backend returns the owner's private drafts only to an authenticated
  /// owner. Public callers keep the default anonymous read.
  Future<ProfileArtworksPage> getProfileArtworks(
    String walletAddress, {
    required String relationship,
    int limit = 20,
    int offset = 0,
    String? status,
    bool includeAuth = false,
  }) async {
    try {
      final queryParams = <String, String>{
        'relationship': relationship,
        'limit': limit.toString(),
        'offset': offset.toString(),
      };
      if (status != null) queryParams['status'] = status;

      final uri = Uri.parse(
        '$baseUrl/api/profiles/$walletAddress/artworks',
      ).replace(queryParameters: queryParams);

      Future<ProfileArtworksPage> read(bool useSession) async {
        final response = await _get(
          uri,
          includeAuth: useSession,
          headers: _getHeaders(includeAuth: useSession),
        );
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          return ProfileArtworksPage.fromJson(
            data,
            requestedRelationship: relationship,
          );
        }
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: uri.path,
            body: response.body,
          );
        }
        throw Exception(
          'Failed to get profile artworks: ${response.statusCode}',
        );
      }

      return includeAuth ? _readWithOptionalSession(read) : read(false);
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getProfileArtworks failed: $e');
      rethrow;
    }
  }

  /// Get user stats
  /// GET /api/profiles/:walletAddress/stats
  Future<Map<String, dynamic>> getUserStats(String walletAddress) async {
    try {
      final uri = Uri.parse('$baseUrl/api/profiles/$walletAddress/stats');
      return await _readWithOptionalSession((includeAuth) async {
        final response = await _get(
          uri,
          includeAuth: includeAuth,
          headers: _getHeaders(includeAuth: includeAuth),
        );
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          return data['data'] as Map<String, dynamic>;
        }
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: uri.path,
            body: response.body,
          );
        }
        throw Exception('Failed to get user stats: ${response.statusCode}');
      });
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getUserStats failed: $e');
      rethrow;
    }
  }

  /// Read public metric definitions for the signed-in profile owner. This is
  /// intentionally uncached: the shared snapshot cache does not include the
  /// viewer identity in its key.
  Future<Map<String, dynamic>> getOwnerStatsSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String? groupBy,
  }) async {
    final queryParams = <String, String>{};
    if (metrics.isNotEmpty) queryParams['metrics'] = metrics.join(',');
    queryParams['scope'] = 'public';
    if (groupBy != null && groupBy.trim().isNotEmpty) {
      queryParams['groupBy'] = groupBy.trim();
    }
    final encodedId = Uri.encodeComponent(entityId);
    final uri = Uri.parse(
      '$baseUrl/api/stats/$entityType/$encodedId',
    ).replace(queryParameters: queryParams);

    return _readWithOptionalSession((includeAuth) async {
      final response = await _get(
        uri,
        includeAuth: includeAuth,
        headers: _getHeaders(includeAuth: includeAuth),
        timeout: const Duration(seconds: 12),
      );
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final data = decoded['data'];
          if (data is Map<String, dynamic>) return data;
        }
        throw Exception('Unexpected stats snapshot payload');
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      throw Exception('Failed to get stats snapshot (${response.statusCode})');
    });
  }

  /// Get aggregate storage statistics through the central backend transport.
  /// GET /api/storage/stats
  Future<Map<String, dynamic>> getStorageStats() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/storage/stats'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
        timeout: const Duration(seconds: 10),
      );

      if (response.statusCode != 200) return <String, dynamic>{};
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getStorageStats failed: $e');
    }
    return <String, dynamic>{};
  }

  /// Best-effort image probe for URLs returned by backend upload endpoints.
  @override
  Future<bool> verifyImageUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return false;

    try {
      try {
        final headResponse = await _head(
          uri,
          includeAuth: false,
          headers: _getHeaders(includeAuth: false),
          timeout: const Duration(seconds: 5),
        );
        if (headResponse.statusCode >= 200 && headResponse.statusCode < 400) {
          final contentType = headResponse.headers['content-type'] ?? '';
          if (contentType.toLowerCase().startsWith('image/')) return true;
          final contentLength = headResponse.headers['content-length'];
          final parsedLength =
              contentLength == null ? null : int.tryParse(contentLength);
          if (parsedLength != null && parsedLength > 0) return true;
        }
      } catch (_) {
        // Some storage backends block HEAD; fall through to GET.
      }

      final getResponse = await _get(
        uri,
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
        timeout: const Duration(seconds: 7),
      );
      if (getResponse.statusCode != 200) return false;
      final contentType = getResponse.headers['content-type'] ?? '';
      return contentType.toLowerCase().startsWith('image/') ||
          getResponse.bodyBytes.isNotEmpty;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.verifyImageUrl failed: $e');
      return false;
    }
  }

  /// Get canonical stats snapshot
  /// GET /api/stats/:entityType/:entityId
  Future<Map<String, dynamic>> getStatsSnapshot({
    required String entityType,
    required String entityId,
    List<String> metrics = const [],
    String scope = 'public',
    String? groupBy,
  }) async {
    try {
      // Public scope must remain a genuinely anonymous read. A stale local
      // account must not let an optional stats request invoke global re-auth.
      if (scope.trim().toLowerCase() != 'public') {
        try {
          await _ensureAuthWithStoredWallet();
        } catch (_) {}
      }
      final includeAuth =
          scope.trim().toLowerCase() != 'public' && hasAuthSession;

      final queryParams = <String, String>{};
      if (metrics.isNotEmpty) queryParams['metrics'] = metrics.join(',');
      if (scope.trim().isNotEmpty) queryParams['scope'] = scope.trim();
      if (groupBy != null && groupBy.trim().isNotEmpty) {
        queryParams['groupBy'] = groupBy.trim();
      }

      final encodedId = Uri.encodeComponent(entityId);
      final uri = Uri.parse(
        '$baseUrl/api/stats/$entityType/$encodedId',
      ).replace(queryParameters: queryParams.isEmpty ? null : queryParams);
      final response = await _get(
        uri,
        includeAuth: includeAuth,
        headers: _getHeaders(includeAuth: includeAuth),
        timeout: const Duration(seconds: 12),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final data = decoded['data'];
          if (data is Map<String, dynamic>) return data;
        }
        throw Exception('Unexpected stats snapshot payload');
      }

      throw Exception('Failed to get stats snapshot (${response.statusCode})');
    } catch (e) {
      if (kDebugMode) {
        AppConfig.debugPrint('BackendApiService.getStatsSnapshot failed: $e');
      }
      rethrow;
    }
  }

  /// Get canonical stats series (graph-ready)
  /// GET /api/stats/:entityType/:entityId/series
  Future<Map<String, dynamic>> getStatsSeries({
    required String entityType,
    required String entityId,
    required String metric,
    String bucket = 'day',
    String timeframe = '30d',
    String? from,
    String? to,
    String? groupBy,
    String scope = 'public',
  }) async {
    try {
      if (scope.trim().toLowerCase() != 'public') {
        try {
          await _ensureAuthWithStoredWallet();
        } catch (_) {}
      }
      final includeAuth =
          scope.trim().toLowerCase() != 'public' && hasAuthSession;

      final queryParams = <String, String>{'metric': metric, 'bucket': bucket};
      if (timeframe.trim().isNotEmpty) {
        queryParams['timeframe'] = timeframe.trim();
      }
      if (from != null && from.trim().isNotEmpty) {
        queryParams['from'] = from.trim();
      }
      if (to != null && to.trim().isNotEmpty) queryParams['to'] = to.trim();
      if (groupBy != null && groupBy.trim().isNotEmpty) {
        queryParams['groupBy'] = groupBy.trim();
      }
      if (scope.trim().isNotEmpty) queryParams['scope'] = scope.trim();

      final encodedId = Uri.encodeComponent(entityId);
      final uri = Uri.parse(
        '$baseUrl/api/stats/$entityType/$encodedId/series',
      ).replace(queryParameters: queryParams);
      final response = await _get(
        uri,
        includeAuth: includeAuth,
        headers: _getHeaders(includeAuth: includeAuth),
        timeout: const Duration(seconds: 20),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final data = decoded['data'];
          if (data is Map<String, dynamic>) return data;
        }
        throw Exception('Unexpected stats series payload');
      }

      throw Exception('Failed to get stats series (${response.statusCode})');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getStatsSeries failed: $e');
      rethrow;
    }
  }

  // ==================== AR Marker Endpoints ====================

  /// Get nearby art markers (geospatial query)
  /// GET /api/art-markers?lat=&lng=&radius=
  ///
  /// The public snapshot holds no markers, so in an outage it answers with an
  /// empty list. A caller that must tell "nothing near" from "not read" passes
  /// [allowSnapshot] false and gets the failure.
  Future<List<ArtMarker>> getNearbyArtMarkers({
    required double latitude,
    required double longitude,
    double radiusKm = 5.0,
    int? limit,
    bool allowSnapshot = true,
  }) async {
    try {
      final qp = <String, String>{
        'lat': latitude.toString(),
        'lng': longitude.toString(),
        'radius': radiusKm.toString(),
        if (limit != null) 'limit': limit.toString(),
      };
      return await _performPublicRead<List<ArtMarker>>(
        allowSnapshot: allowSnapshot,
        liveRead: (candidateBaseUrl) async {
          final data = await _readWithOptionalSession(
            (includeAuth) => _fetchJsonFromBaseUrl(
              candidateBaseUrl,
              '/api/art-markers',
              queryParameters: qp,
              includeAuth: includeAuth,
              allowOrbitFallback: true,
            ),
          );
          final dynamic maybeList =
              data['data'] ?? data['markers'] ?? data['artMarkers'];
          final List<dynamic> markerList =
              maybeList is List ? maybeList : const <dynamic>[];
          return markerList
              .map(
                (json) =>
                    _artMarkerFromBackendJson(json as Map<String, dynamic>),
              )
              .toList(growable: false);
        },
        snapshotRead: () async {
          const distance = Distance();
          final center = LatLng(latitude, longitude);
          var markers = (await _loadSnapshotDatasetMaps('markers'))
              .map(_artMarkerFromBackendJson)
              .where((marker) {
            final isPublic =
                _tryBoolValue(marker.metadata?['isPublic']) ?? marker.isPublic;
            if (!isPublic) {
              return false;
            }
            final distanceKm = distance.as(
              LengthUnit.Kilometer,
              center,
              marker.position,
            );
            return distanceKm <= radiusKm;
          }).toList(growable: false);
          if (limit != null && markers.length > limit) {
            markers = markers.sublist(0, limit);
          }
          return markers;
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getNearbyArtMarkers failed: $e');
      rethrow;
    }
  }

  /// The low-zoom map overview: truthful aggregate nodes for a viewport.
  ///
  /// GET /api/art-markers/overview?minLat=&maxLat=&minLng=&maxLng=&zoom=
  ///
  /// Throws when the endpoint is unavailable (an older backend, an outage) and
  /// never answers from the offline snapshot: the caller falls back to the
  /// detailed bounds query, which does.
  Future<MapMarkerOverview> getMarkerOverview({
    required double minLat,
    required double maxLat,
    required double minLng,
    required double maxLng,
    required double zoom,
  }) async {
    final qp = <String, String>{
      'minLat': minLat.toString(),
      'maxLat': maxLat.toString(),
      'minLng': minLng.toString(),
      'maxLng': maxLng.toString(),
      'zoom': zoom.toStringAsFixed(2),
    };
    return _performPublicRead<MapMarkerOverview>(
      allowSnapshot: false,
      liveRead: (candidateBaseUrl) async {
        final data = await _fetchJsonFromBaseUrl(
          candidateBaseUrl,
          '/api/art-markers/overview',
          queryParameters: qp,
          includeAuth: false,
          allowOrbitFallback: false,
        );
        final overview = MapMarkerOverview.tryParse(data);
        if (overview == null) {
          throw const FormatException('Unrecognised marker overview response');
        }
        return overview;
      },
      snapshotRead: () async =>
          throw UnsupportedError('The marker overview has no snapshot'),
    );
  }

  /// Get art markers that are inside a viewport/bounds.
  ///
  /// Used by map travel mode so we fetch what's visible (instead of a massive radius).
  /// GET /api/art-markers?lat=&lng=&minLat=&maxLat=&minLng=&maxLng=&limit=
  Future<List<ArtMarker>> getArtMarkersInBounds({
    required double latitude,
    required double longitude,
    required double minLat,
    required double maxLat,
    required double minLng,
    required double maxLng,
    int? limit,
    bool allowSnapshot = true,
  }) async {
    try {
      final qp = <String, String>{
        'lat': latitude.toString(),
        'lng': longitude.toString(),
        'minLat': minLat.toString(),
        'maxLat': maxLat.toString(),
        'minLng': minLng.toString(),
        'maxLng': maxLng.toString(),
        if (limit != null) 'limit': limit.toString(),
      };
      return await _performPublicRead<List<ArtMarker>>(
        allowSnapshot: allowSnapshot,
        liveRead: (candidateBaseUrl) async {
          final data = await _readWithOptionalSession(
            (includeAuth) => _fetchJsonFromBaseUrl(
              candidateBaseUrl,
              '/api/art-markers',
              queryParameters: qp,
              includeAuth: includeAuth,
              allowOrbitFallback: true,
            ),
          );
          final dynamic maybeList =
              data['data'] ?? data['markers'] ?? data['artMarkers'];
          final List<dynamic> markerList =
              maybeList is List ? maybeList : const <dynamic>[];

          return markerList
              .map(
                (json) =>
                    _artMarkerFromBackendJson(json as Map<String, dynamic>),
              )
              .toList(growable: false);
        },
        snapshotRead: () async {
          bool withinBounds(ArtMarker marker) {
            final lat = marker.position.latitude;
            final lng = marker.position.longitude;
            if (lat < minLat || lat > maxLat) {
              return false;
            }
            if (minLng <= maxLng) {
              return lng >= minLng && lng <= maxLng;
            }
            return lng >= minLng || lng <= maxLng;
          }

          var markers = (await _loadSnapshotDatasetMaps('markers'))
              .map(_artMarkerFromBackendJson)
              .where(withinBounds)
              .toList(growable: false);
          if (limit != null && markers.length > limit) {
            markers = markers.sublist(0, limit);
          }
          return markers;
        },
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getArtMarkersInBounds failed: $e',
      );
      rethrow;
    }
  }

  /// Get single art marker by ID
  /// GET /api/art-markers/:id
  Future<ArtMarker?> getArtMarker(
    String markerId, {
    bool allowOrbitFallback = true,
  }) async {
    try {
      return await getArtMarkerOrThrow(
        markerId,
        allowOrbitFallback: allowOrbitFallback,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getArtMarker failed: $e');
      return null;
    }
  }

  /// [getArtMarker] for public-entry reads: a failed lookup throws instead of
  /// returning null, so the caller can tell a transient failure from a marker
  /// that does not exist (`PublicEntityLoadOutcome`).
  Future<ArtMarker?> getArtMarkerOrThrow(
    String markerId, {
    bool allowOrbitFallback = true,
  }) async {
    final id = markerId.trim();
    if (id.isEmpty) return null;

    return _performPublicRead<ArtMarker?>(
      // A failed primary and mirror read is an outage, not an absent marker:
      // the snapshot may not hold the marker and must not turn it into null.
      snapshotMissIsFailure: true,
      liveRead: (candidateBaseUrl) async {
        final data = await _readWithOptionalSession(
          (includeAuth) => _fetchJsonFromBaseUrl(
            candidateBaseUrl,
            '/api/art-markers/$id',
            includeAuth: includeAuth,
            allowOrbitFallback: allowOrbitFallback,
            orbitAnswerIsAuthoritative: true,
          ),
        );

        final payload =
            data['data'] ?? data['marker'] ?? data['artMarker'] ?? data;
        if (payload is Map<String, dynamic>) {
          return _artMarkerFromBackendJson(payload);
        }
        if (payload is Map) {
          return _artMarkerFromBackendJson(Map<String, dynamic>.from(payload));
        }
        return null;
      },
      snapshotRead: () async {
        final markers = await _loadSnapshotDatasetMaps('markers');
        for (final entry in markers) {
          if ((entry['id'] ?? '').toString().trim() == id) {
            return _artMarkerFromBackendJson(entry);
          }
        }
        return null;
      },
    );
  }

  /// Get map markers linked through the authoritative artwork relation.
  /// GET /api/art-markers/by-artwork/:artworkId
  @override
  Future<List<ArtMarker>> getArtMarkersByArtwork(String artworkId) =>
      _readArtworkMarkers(artworkId, requireLive: false);

  /// Only a live answer can confirm an empty relation for direct map entry.
  Future<List<ArtMarker>> getArtMarkersByArtworkOrThrow(String artworkId) =>
      _readArtworkMarkers(artworkId, requireLive: true);

  Future<List<ArtMarker>> _readArtworkMarkers(
    String artworkId, {
    required bool requireLive,
  }) async {
    final id = artworkId.trim();
    if (id.isEmpty) return const <ArtMarker>[];

    Future<List<ArtMarker>> readSnapshot() async {
      final markers = await _loadSnapshotDatasetMaps('markers');
      return markers
          .map(_artMarkerFromBackendJson)
          .where(
            (marker) =>
                marker.isPublic &&
                marker.isActive &&
                (marker.artworkId ?? '').trim() == id,
          )
          .toList(growable: false);
    }

    try {
      return await _performPublicRead<List<ArtMarker>>(
        allowSnapshot: !requireLive,
        liveRead: (candidateBaseUrl) async {
          final data = await _readWithOptionalSession(
            (includeAuth) => _fetchJsonFromBaseUrl(
              candidateBaseUrl,
              '/api/art-markers/by-artwork/${Uri.encodeComponent(id)}',
              includeAuth: includeAuth,
              // This additive relation endpoint is not guaranteed to be
              // present on every deployed API version. If it is unavailable,
              // _performPublicRead can deterministically use the public marker
              // snapshot below rather than treating a 404 as an empty result.
              allowOrbitFallback: false,
            ),
          );
          final dynamic payload =
              data['data'] ?? data['markers'] ?? data['artMarkers'];
          if (requireLive && payload is! List) {
            throw const FormatException('Missing artwork marker list');
          }
          final markerList = payload is List ? payload : const <dynamic>[];
          return markerList
              .whereType<Map>()
              .map(
                (entry) =>
                    _artMarkerFromBackendJson(Map<String, dynamic>.from(entry)),
              )
              .toList(growable: false);
        },
        snapshotRead: readSnapshot,
      );
    } catch (e) {
      if (requireLive) rethrow;
      // This endpoint is additive. During a rolling deployment an older API
      // can legitimately not expose it yet, while the public marker snapshot
      // still contains the authoritative artwork relation.
      final status = _tryParseRequestFailedStatus(e);
      if (status == 404 || status == 405 || status == 501) {
        try {
          return await readSnapshot();
        } catch (_) {
          // Fall through to the existing safe empty-state behavior.
        }
      }
      AppConfig.debugPrint(
        'BackendApiService.getArtMarkersByArtwork failed: $e',
      );
      return const <ArtMarker>[];
    }
  }

  /// Get markers owned by the authenticated user (includes drafts/private)
  /// GET /api/art-markers/mine
  @override
  Future<List<ArtMarker>> getMyArtMarkers() async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/art-markers/mine');
      final response = await _get(
        uri,
        headers: _getHeaders(),
        timeout: const Duration(seconds: 15),
      );

      if (response.statusCode == 200) {
        final decoded =
            response.body.isNotEmpty ? jsonDecode(response.body) : null;
        final dynamic payload = decoded is Map<String, dynamic>
            ? (decoded['data'] ?? decoded['markers'] ?? decoded)
            : decoded;
        final List<dynamic> markerList =
            payload is List ? payload : const <dynamic>[];
        return markerList
            .whereType<Map<String, dynamic>>()
            .map(_artMarkerFromBackendJson)
            .toList(growable: false);
      }

      throw Exception(
        'Failed to load markers: ${response.statusCode} ${response.body}',
      );
    } catch (e) {
      AppConfig.debugPrint('BackendeApiService.getMyArtMarkers failed: $e');
      rethrow;
    }
  }

  /// Create a marker record (server assigns ownership).
  /// POST /api/art-markers
  @override
  Future<ArtMarker?> createArtMarkerRecord(Map<String, dynamic> payload) async {
    _throwIfIpfsFallbackUnavailable('Marker publishing');
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/art-markers');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(payload),
        timeout: const Duration(seconds: 15),
      );

      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (response.statusCode == 201 || response.statusCode == 200) {
        if (decoded is Map<String, dynamic>) {
          final marker = decoded['data'] ??
              decoded['marker'] ??
              decoded['artMarker'] ??
              decoded;
          if (marker is Map<String, dynamic>) {
            final parsed = _artMarkerFromBackendJson(marker);
            if (parsed.id.trim().isNotEmpty) return parsed;
          }
        }
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.createArtMarkerRecord failed: $e',
      );
      rethrow;
    }
  }

  /// Update a marker record.
  /// PUT /api/art-markers/:id
  @override
  Future<ArtMarker?> updateArtMarkerRecord(
    String markerId,
    Map<String, dynamic> updates,
  ) async {
    _throwIfIpfsFallbackUnavailable('Marker editing');
    bool markerReflectsUpdates(
      ArtMarker marker,
      Map<String, dynamic> requested,
    ) {
      final requestedName = requested['name'] ?? requested['title'];
      if (requestedName != null && marker.name != requestedName.toString()) {
        return false;
      }

      if (requested.containsKey('description')) {
        final expected = (requested['description'] ?? '').toString();
        if (marker.description != expected) return false;
      }

      if (requested.containsKey('category')) {
        final expected = (requested['category'] ?? '').toString();
        if (expected.isNotEmpty && marker.category != expected) return false;
      }

      if (requested.containsKey('isPublic') &&
          marker.isPublic != (requested['isPublic'] == true)) {
        return false;
      }

      if (requested.containsKey('isActive') &&
          marker.isActive != (requested['isActive'] == true)) {
        return false;
      }

      final latRaw = requested['latitude'] ??
          requested['lat'] ??
          requested['position']?['lat'];
      final lngRaw = requested['longitude'] ??
          requested['lng'] ??
          requested['position']?['lng'];
      final expectedLat = latRaw is num
          ? latRaw.toDouble()
          : double.tryParse(latRaw?.toString() ?? '');
      final expectedLng = lngRaw is num
          ? lngRaw.toDouble()
          : double.tryParse(lngRaw?.toString() ?? '');

      if (expectedLat != null &&
          (marker.position.latitude - expectedLat).abs() > 0.000001) {
        return false;
      }
      if (expectedLng != null &&
          (marker.position.longitude - expectedLng).abs() > 0.000001) {
        return false;
      }

      return true;
    }

    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/art-markers/$markerId');
      final response = await _put(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(updates),
        timeout: const Duration(seconds: 15),
      );

      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      if (kDebugMode) {
        AppConfig.debugPrint(
          'BackendApiService.updateArtMarkerRecord: status=${response.statusCode} bodyLength=${response.body.length}',
        );
      }

      if (response.body.isNotEmpty) {
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            bool looksLikeMarkerMap(Map<String, dynamic> map) {
              final hasId = (map['id'] ?? '').toString().trim().isNotEmpty;
              final hasNameOrTitle = (map['name'] ?? map['title'] ?? '')
                  .toString()
                  .trim()
                  .isNotEmpty;
              final hasCoords = map.containsKey('latitude') ||
                  map.containsKey('lat') ||
                  map['position'] is Map;
              return hasId && (hasNameOrTitle || hasCoords);
            }

            final candidate =
                decoded['data'] ?? decoded['marker'] ?? decoded['artMarker'];
            if (candidate is Map<String, dynamic>) {
              final marker = _artMarkerFromBackendJson(candidate);
              if (markerReflectsUpdates(marker, updates)) {
                return marker;
              }
            }

            if (looksLikeMarkerMap(decoded)) {
              final marker = _artMarkerFromBackendJson(decoded);
              if (markerReflectsUpdates(marker, updates)) {
                return marker;
              }
            }
          }
        } catch (e) {
          if (kDebugMode) {
            AppConfig.debugPrint(
              'BackendApiService.updateArtMarkerRecord: response parse failed, falling back to GET: $e',
            );
          }
        }
      }

      final refreshed = await getArtMarker(markerId, allowOrbitFallback: false);
      if (kDebugMode && refreshed == null) {
        AppConfig.debugPrint(
          'BackendApiService.updateArtMarkerRecord: successful PUT but GET fallback returned null for marker $markerId',
        );
      }
      if (refreshed != null && !markerReflectsUpdates(refreshed, updates)) {
        throw BackendApiRequestException(
          statusCode: 409,
          path: uri.path,
          body:
              'Marker update verification failed: response does not match requested changes',
        );
      }
      return refreshed;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.updateArtMarkerRecord failed: $e',
      );
      rethrow;
    }
  }

  /// Delete a marker record.
  /// DELETE /api/art-markers/:id
  @override
  Future<bool> deleteArtMarkerRecord(String markerId) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/art-markers/$markerId');
      final response = await _delete(
        uri,
        headers: _getHeaders(),
        timeout: const Duration(seconds: 15),
      );
      // Treat deletes as idempotent: if the marker is already gone (404/410),
      // we still want to evict it locally to avoid UI "resurrection".
      if (response.statusCode == 200 || response.statusCode == 204) return true;
      if (response.statusCode == 404 || response.statusCode == 410) return true;

      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.deleteArtMarkerRecord failed: $e',
      );
      rethrow;
    }
  }

  /// Submit a street-art ownership claim for a marker.
  /// POST /api/art-markers/:id/claims
  @override
  Future<StreetArtClaim> submitStreetArtClaim({
    required String markerId,
    required String reason,
    String? evidenceUrl,
    String? claimantProfileName,
  }) async {
    _throwIfIpfsFallbackUnavailable('Street art claims');

    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/art-markers/$markerId/claims');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{
          'reason': reason,
          if (evidenceUrl != null && evidenceUrl.trim().isNotEmpty)
            'evidenceUrl': evidenceUrl.trim(),
          if (claimantProfileName != null &&
              claimantProfileName.trim().isNotEmpty)
            'claimantProfileName': claimantProfileName.trim(),
        }),
        timeout: const Duration(seconds: 20),
      );

      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      final decoded = _decodeResponseMap(response);
      final payload = decoded == null
          ? null
          : (decoded['data'] ?? decoded['claim'] ?? decoded);
      if (payload is Map<String, dynamic>) {
        return StreetArtClaim.fromJson(payload);
      }
      if (payload is Map) {
        return StreetArtClaim.fromJson(Map<String, dynamic>.from(payload));
      }

      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.submitStreetArtClaim failed: $e');
      rethrow;
    }
  }

  /// List street-art claims visible to the requester for a marker.
  /// GET /api/art-markers/:id/claims
  @override
  Future<List<StreetArtClaim>> getStreetArtClaims(String markerId) async {
    _throwIfIpfsFallbackUnavailable('Street art claims');

    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/art-markers/$markerId/claims');
      final response = await _get(
        uri,
        headers: _getHeaders(),
        timeout: const Duration(seconds: 15),
      );

      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      final decoded = _decodeResponseMap(response);
      if (decoded == null) {
        throw const FormatException(
          'The street-art claims response was invalid.',
        );
      }
      final claimList = _requireListPayload(
        decoded,
        path: uri.path,
        keys: const <String>['data', 'claims', 'results'],
      );

      return claimList
          .whereType<Map<String, dynamic>>()
          .map(StreetArtClaim.fromJson)
          .toList(growable: false);
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getStreetArtClaims failed: $e');
      rethrow;
    }
  }

  /// Review an existing street-art claim.
  /// PATCH /api/art-markers/:id/claims/:claimId
  @override
  Future<StreetArtClaim?> reviewStreetArtClaim({
    required String markerId,
    required String claimId,
    required StreetArtClaimReviewAction action,
    String? note,
  }) async {
    _throwIfIpfsFallbackUnavailable('Street art claims');

    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse(
        '$baseUrl/api/art-markers/$markerId/claims/$claimId',
      );
      final response = await _patch(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{
          'action': action.apiValue,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        }),
        timeout: const Duration(seconds: 20),
      );

      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      final decoded = _decodeResponseMap(response);
      final payload = decoded == null
          ? null
          : (decoded['data'] ?? decoded['claim'] ?? decoded);
      if (payload is Map<String, dynamic>) {
        return StreetArtClaim.fromJson(payload);
      }
      if (payload is Map) {
        return StreetArtClaim.fromJson(Map<String, dynamic>.from(payload));
      }

      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.reviewStreetArtClaim failed: $e');
      rethrow;
    }
  }

  /// Create a new art marker
  /// POST /api/art-markers
  Future<ArtMarker> createArtMarker({
    required String title,
    required String description,
    required double latitude,
    required double longitude,
    required String modelCID,
    String? modelURL,
    String? artworkId,
    String storageProvider = 'ipfs',
  }) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/art-markers'),
        headers: _getHeaders(),
        body: jsonEncode({
          'title': title,
          'description': description,
          'latitude': latitude,
          'longitude': longitude,
          'modelCID': modelCID,
          if (modelURL != null) 'modelURL': modelURL,
          if (artworkId != null) 'artworkId': artworkId,
          'storageProvider': storageProvider,
        }),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final payload = (data['data'] ?? data['marker'] ?? data['artMarker'])
            as Map<String, dynamic>;
        return _artMarkerFromBackendJson(payload);
      } else {
        throw Exception('Failed to create marker: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createArtMarker failed: $e');
      rethrow;
    }
  }

  /// Increment marker views
  /// POST /api/art-markers/:id/view
  Future<void> incrementMarkerViews(String markerId) async {
    try {
      await _post(
        Uri.parse('$baseUrl/api/art-markers/$markerId/view'),
        headers: _getHeaders(),
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.incrementMarkerViews failed: $e');
    }
  }

  /// Create a short-lived attendance challenge token for a marker.
  /// GET /api/attendance/challenge?markerId=...
  Future<Map<String, dynamic>> getAttendanceChallenge({
    required String markerId,
    String? walletAddress,
  }) async {
    try {
      await _ensureAuthBeforeRequest(walletAddress: walletAddress);

      final uri = Uri.parse(
        '$baseUrl/api/attestations/attendance/challenge',
      ).replace(queryParameters: <String, String>{'markerId': markerId.trim()});
      final response = await _get(uri, headers: _getHeaders());
      if (response.statusCode == 404 || response.statusCode == 400) {
        final fallbackUri =
            Uri.parse('$baseUrl/api/attendance/challenge').replace(
          queryParameters: <String, String>{'markerId': markerId.trim()},
        );
        final fallback = await _get(fallbackUri, headers: _getHeaders());
        if (fallback.statusCode == 200) {
          return jsonDecode(fallback.body) as Map<String, dynamic>;
        }
        throw BackendApiRequestException(
          statusCode: fallback.statusCode,
          path: fallbackUri.path,
          body: fallback.body,
        );
      }
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getAttendanceChallenge failed: $e',
      );
      rethrow;
    }
  }

  /// Issue a short-lived scan handoff token for marker QR/AR payloads.
  /// POST /api/attestations/scan-handoffs
  Future<Map<String, dynamic>> createScanHandoffToken({
    required String markerId,
    required String subjectType,
    required String subjectId,
    required String proofSource,
    String? walletAddress,
  }) async {
    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse('$baseUrl/api/attestations/scan-handoffs');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({
          'markerId': markerId.trim(),
          'subjectType': subjectType.trim(),
          'subjectId': subjectId.trim(),
          'proofSource': proofSource.trim(),
        }),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.createScanHandoffToken failed: $e',
      );
      rethrow;
    }
  }

  /// Exchange a signed scan handoff token for a short-lived claim proof.
  /// POST /api/attestations/scan-proofs
  Future<Map<String, dynamic>> createScanClaimProof({
    required String markerId,
    required String subjectType,
    required String subjectId,
    required String proofSource,
    required String handoffToken,
    String? walletAddress,
  }) async {
    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse('$baseUrl/api/attestations/scan-proofs');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({
          'markerId': markerId.trim(),
          'subjectType': subjectType.trim(),
          'subjectId': subjectId.trim(),
          'proofSource': proofSource.trim(),
          'handoffToken': handoffToken.trim(),
        }),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createScanClaimProof failed: $e');
      rethrow;
    }
  }

  /// Confirm marker attendance (idempotent).
  /// POST /api/attendance/confirm
  Future<Map<String, dynamic>> confirmAttendance({
    required String markerId,
    required String challengeToken,
    required Map<String, dynamic> clientLocation,
    String? walletAddress,
  }) async {
    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse('$baseUrl/api/attestations/attendance/confirm');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({
          'markerId': markerId.trim(),
          'challengeToken': challengeToken,
          if (clientLocation.isNotEmpty) 'clientLocation': clientLocation,
        }),
      );

      if (response.statusCode == 404 || response.statusCode == 400) {
        final fallbackUri = Uri.parse('$baseUrl/api/attendance/confirm');
        final fallbackResponse = await _post(
          fallbackUri,
          headers: _getHeaders(),
          body: jsonEncode({
            'markerId': markerId.trim(),
            'challengeToken': challengeToken,
            if (clientLocation.isNotEmpty) 'clientLocation': clientLocation,
          }),
        );

        if (fallbackResponse.statusCode == 200) {
          return jsonDecode(fallbackResponse.body) as Map<String, dynamic>;
        }

        throw BackendApiRequestException(
          statusCode: fallbackResponse.statusCode,
          path: fallbackUri.path,
          body: fallbackResponse.body,
        );
      }

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }

      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.confirmAttendance failed: $e');
      rethrow;
    }
  }

  /// Get unified attestation graph for current user.
  /// GET /api/attestations/me
  Future<List<UnifiedAttestation>> getMyAttestations({
    int limit = 100,
    String? walletAddress,
  }) async {
    try {
      await _ensureAuthBeforeRequest(walletAddress: walletAddress);
      final safeLimit = limit.clamp(1, 250);
      final uri = Uri.parse(
        '$baseUrl/api/attestations/me',
      ).replace(queryParameters: <String, String>{'limit': '$safeLimit'});
      final response = await _get(uri, headers: _getHeaders());
      if (response.statusCode != 200) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final payload = decoded['data'] ?? decoded;
      if (payload is! Map<String, dynamic>) return const <UnifiedAttestation>[];
      final raw = payload['attestations'];
      if (raw is! List) return const <UnifiedAttestation>[];
      return raw
          .whereType<Map>()
          .map(
            (entry) =>
                UnifiedAttestation.fromJson(Map<String, dynamic>.from(entry)),
          )
          .toList(growable: false);
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getMyAttestations failed: $e');
      return const <UnifiedAttestation>[];
    }
  }

  /// Claim an exhibition participation attestation (POAP-backed when configured).
  /// POST /api/attestations/exhibitions/:id/claim
  Future<UnifiedAttestation?> claimExhibitionAttestation(
    String exhibitionId, {
    String? attendanceMarkerId,
    String? claimProofToken,
    String? proofSource,
  }) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse(
        '$baseUrl/api/attestations/exhibitions/$exhibitionId/claim',
      );
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({
          if ((attendanceMarkerId ?? '').trim().isNotEmpty)
            'attendanceMarkerId': attendanceMarkerId!.trim(),
          if ((claimProofToken ?? '').trim().isNotEmpty)
            'claimProofToken': claimProofToken!.trim(),
          if ((proofSource ?? '').trim().isNotEmpty)
            'proofSource': proofSource!.trim(),
        }),
      );
      if (response.statusCode != 200) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final payload = decoded['data'] ?? decoded;
      if (payload is! Map<String, dynamic>) return null;
      final attestations = payload['attestations'];
      if (attestations is List && attestations.isNotEmpty) {
        final first = attestations.first;
        if (first is Map) {
          return UnifiedAttestation.fromJson(Map<String, dynamic>.from(first));
        }
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.claimExhibitionAttestation failed: $e',
      );
      rethrow;
    }
  }

  /// Increment marker interactions
  /// POST /api/art-markers/:id/interact
  Future<void> incrementMarkerInteractions(String markerId) async {
    try {
      await _post(
        Uri.parse('$baseUrl/api/art-markers/$markerId/interact'),
        headers: _getHeaders(),
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.incrementMarkerInteractions failed: $e',
      );
    }
  }

  // ==================== Artwork Endpoints ====================

  /// The Nodes that offer their GPU for a job of this size.
  ///
  /// The app asks the account API itself, so the account's session is never
  /// handed to a paired Node for a search.
  Future<List<KubusComputeCandidate>> getAvailableComputeNodes({
    required int inputBytes,
    int minimumVramBytes = 0,
    String type = 'spatial.reconstruct',
  }) async {
    final response = await _fetchJsonFromBaseUrl(
      baseUrl,
      '/api/compute/nodes/available',
      queryParameters: {
        'type': type,
        'inputBytes': '$inputBytes',
        'minimumVramBytes': '$minimumVramBytes',
      },
    );
    final data = response['data'] as Map<String, dynamic>? ?? const {};
    return (data['nodes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(KubusComputeCandidate.fromJson)
        .toList(growable: false);
  }

  /// Get artworks with filters
  /// GET /api/artworks
  @override
  Future<List<Artwork>> getArtworks({
    String? category,
    bool? arEnabled,
    int page = 1,
    int limit = 20,
    String? walletAddress,
    bool includePrivateForWallet = false,
    List<String>? ids,
    bool mine = false,
    String? authorProfileId,
  }) async {
    try {
      final normalizedAuthorProfileId = authorProfileId?.trim().toLowerCase();
      if (normalizedAuthorProfileId != null &&
          !RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
              .hasMatch(normalizedAuthorProfileId)) {
        throw ArgumentError.value(authorProfileId, 'authorProfileId');
      }
      if (includePrivateForWallet || mine) {
        await _ensureAuthBeforeRequest();
      }

      final requestedIds = (ids ?? const <String>[])
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList(growable: false);

      final queryParams = <String, String>{
        'page': page.toString(),
        'limit': requestedIds.isNotEmpty
            ? requestedIds.length.clamp(1, 100).toString()
            : limit.toString(),
      };
      if (requestedIds.isNotEmpty) {
        queryParams['ids'] = requestedIds.take(100).join(',');
      }

      if (category != null) queryParams['category'] = category;
      if (arEnabled != null) queryParams['arEnabled'] = arEnabled.toString();
      final hasWalletFilter = walletAddress != null && walletAddress.isNotEmpty;
      if (hasWalletFilter) {
        queryParams['wallet'] = walletAddress;
        if (includePrivateForWallet) {
          queryParams['publicOnly'] = 'false';
        }
      }
      // ?mine=true: the caller's own artworks, by wallet or, for a walletless
      // account, by account id (creator_id). Private rows included.
      if (mine) {
        queryParams['mine'] = 'true';
      }
      if (normalizedAuthorProfileId != null) {
        queryParams['authorProfileId'] = normalizedAuthorProfileId;
      }

      return await _performPublicRead<List<Artwork>>(
        liveRead: (candidateBaseUrl) async {
          final data = await _fetchJsonFromBaseUrl(
            candidateBaseUrl,
            '/api/artworks',
            queryParameters: queryParams,
            includeAuth: includePrivateForWallet || mine,
            allowOrbitFallback: normalizedAuthorProfileId == null,
          );
          if (normalizedAuthorProfileId != null) {
            final appliedFilters = data['appliedFilters'];
            final appliedAuthorProfileId = appliedFilters is Map
                ? (appliedFilters['authorProfileId'] ??
                        appliedFilters['author_profile_id'])
                    ?.toString()
                    .trim()
                    .toLowerCase()
                : null;
            if (appliedAuthorProfileId != normalizedAuthorProfileId) {
              throw UnsupportedError(
                'Backend did not confirm the requested author profile filter.',
              );
            }
          }
          final dynamic listCandidate =
              data['artworks'] ?? data['data'] ?? data['items'];
          final List<dynamic> artworks =
              listCandidate is List ? listCandidate : <dynamic>[];
          return artworks
              .map(
                (json) =>
                    parseArtworkFromBackendJson(json as Map<String, dynamic>),
              )
              .toList(growable: false);
        },
        snapshotRead: () async {
          if (normalizedAuthorProfileId != null) {
            throw UnsupportedError(
              'Author-filtered artwork lists require a supporting backend.',
            );
          }
          if (includePrivateForWallet || mine) {
            throw Exception(
              'Private artwork data is unavailable in public snapshot fallback.',
            );
          }

          final snapshots = await _loadSnapshotDatasetMaps('artworks');
          final idFilter = requestedIds.toSet();
          var filtered = snapshots.where((entry) {
            if (idFilter.isNotEmpty &&
                !idFilter.contains((entry['id'] ?? '').toString().trim())) {
              return false;
            }
            if (category != null &&
                entry['category']?.toString().trim().toLowerCase() !=
                    category.trim().toLowerCase()) {
              return false;
            }

            if (arEnabled != null) {
              final snapshotArEnabled = _tryBoolValue(
                    entry['arEnabled'] ?? entry['is_ar_enabled'],
                  ) ??
                  false;
              if (snapshotArEnabled != arEnabled) {
                return false;
              }
            }

            if (hasWalletFilter) {
              final candidateWallet = WalletUtils.canonical(
                entry['walletAddress'] ??
                    entry['wallet_address'] ??
                    entry['wallet'],
              );
              if (candidateWallet != WalletUtils.canonical(walletAddress)) {
                return false;
              }
            }

            return _tryBoolValue(entry['isPublic'] ?? entry['is_public']) ??
                true;
          }).toList(growable: false);

          final effectiveLimit = idFilter.isNotEmpty ? idFilter.length : limit;
          final start =
              ((page - 1) * effectiveLimit).clamp(0, filtered.length).toInt();
          final end =
              (start + effectiveLimit).clamp(0, filtered.length).toInt();
          filtered = filtered.sublist(start, end);

          return filtered
              .map(parseArtworkFromBackendJson)
              .toList(growable: false);
        },
        allowSnapshot: normalizedAuthorProfileId == null,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getArtworks failed: $e');
      rethrow;
    }
  }

  /// Get single artwork by ID
  /// GET /api/artworks/:id
  @override
  Future<Artwork> getArtwork(String artworkId) async {
    try {
      return await _performPublicRead<Artwork>(
        liveRead: (candidateBaseUrl) async {
          final data = await _readWithOptionalSession(
            (includeAuth) => _fetchJsonFromBaseUrl(
              candidateBaseUrl,
              '/api/artworks/$artworkId',
              includeAuth: includeAuth,
              allowOrbitFallback: true,
            ),
          );
          final payload = data['artwork'] ?? data['data'] ?? data;
          if (payload is Map<String, dynamic>) {
            return parseArtworkFromBackendJson(payload);
          }
          throw Exception('Invalid artwork payload');
        },
        snapshotRead: () async {
          final artworks = await _loadSnapshotDatasetMaps('artworks');
          for (final entry in artworks) {
            if ((entry['id'] ?? '').toString().trim() == artworkId.trim()) {
              return parseArtworkFromBackendJson(entry);
            }
          }
          throw Exception('Artwork not found');
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getArtwork failed: $e');
      rethrow;
    }
  }

  /// Authenticated detail fetch for owner/collaborator draft preview metadata.
  /// Public detail reads continue to use [getArtwork] and its snapshot fallback.
  @override
  Future<Artwork> getArtworkDetailWithMediaPreview(String artworkId) async {
    final id = artworkId.trim();
    if (id.isEmpty || id.contains('/') || id.contains('\\')) {
      throw ArgumentError.value(artworkId, 'artworkId');
    }
    await ensureAuthLoaded();
    final token = (_authToken ?? '').trim();
    if (token.isEmpty) throw StateError('Authentication required');
    final uri = Uri.parse('$baseUrl/api/artworks/${Uri.encodeComponent(id)}');
    final response = await _request(
      'GET',
      uri,
      includeAuth: true,
      isIdempotent: true,
      timeout: recordReadWait,
    );
    if (!_isSameSession(token)) {
      throw StateError('Authentication session changed');
    }
    if (response.statusCode != 200) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
      );
    }
    final decoded = jsonDecode(response.body);
    final payload = decoded is Map
        ? (decoded['artwork'] ?? decoded['data'] ?? decoded)
        : null;
    if (payload is! Map) throw const FormatException('Invalid artwork payload');
    final artwork = parseArtworkFromBackendJson(
      Map<String, dynamic>.from(payload),
    );
    if (artwork.id != id) throw const FormatException('Artwork id mismatch');
    return artwork;
  }

  /// Reads one current PostgreSQL detail and its media permission together.
  /// This explicit mode never uses shared cache, Orbit, or snapshot fallback.
  @override
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    required bool includeAuth,
  }) async {
    final id = identifier.trim();
    if (id.isEmpty || id.contains('/') || id.contains('\\')) {
      throw ArgumentError.value(identifier, 'identifier');
    }
    if (includeAuth) await ensureAuthLoaded();
    final epoch = _authSessionEpoch;
    final token = (_authToken ?? '').trim();
    bool isCurrent() =>
        includeAuth ? _isSameSession(token) : epoch == _authSessionEpoch;
    final uri = Uri.parse(
      '$baseUrl/api/artworks/${Uri.encodeComponent(id)}?currentMedia=true',
    );
    // No request Cache-Control: browsers preflight it on web and the API's
    // Access-Control-Allow-Headers does not name it, so the request was blocked
    // before reaching the server. The no-store response check below is what
    // keeps this payload out of caches.
    final response = await _request(
      'GET',
      uri,
      includeAuth: includeAuth,
      isIdempotent: true,
      timeout: recordReadWait,
      boundedBody: _BoundedBodyRequest(
        maxBytes: 1024 * 1024,
        isCurrent: isCurrent,
      ),
    );
    if (!isCurrent()) throw StateError('Authentication session changed');
    if (response.statusCode != 200) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
      );
    }
    final cacheControl =
        (response.headers['cache-control'] ?? '').toLowerCase();
    if (!cacheControl.contains('no-store')) {
      throw const FormatException('Current artwork detail is cacheable');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final payload = decoded is Map ? decoded['data'] : null;
    if (decoded is! Map ||
        decoded['success'] != true ||
        decoded['source'] != 'postgresql' ||
        decoded['mode'] != 'current-media' ||
        decoded['current'] != true ||
        decoded['publicMediaAllowed'] is! bool ||
        payload is! Map ||
        payload['id'] is! String) {
      throw const FormatException('Invalid current artwork detail payload');
    }
    final artwork = parseArtworkFromBackendJson(
      Map<String, dynamic>.from(payload),
    );
    final canonicalArtworkUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
    );
    final isUuid = canonicalArtworkUuid.hasMatch(id);
    final resolvedIdIsUuid = canonicalArtworkUuid.hasMatch(artwork.id);
    if (!resolvedIdIsUuid ||
        (isUuid && artwork.id.toLowerCase() != id.toLowerCase()) ||
        (!isUuid && (!artwork.isNft || artwork.nftMintAddress?.trim() != id))) {
      throw const FormatException('Current artwork identifier mismatch');
    }
    if (!isCurrent()) throw StateError('Authentication session changed');
    final publicMediaAllowed = decoded['publicMediaAllowed'] as bool;
    return ArtworkCurrentMediaDetail(
      artwork: artwork.copyWith(
        currentPublicMediaAllowed: publicMediaAllowed,
        viewerIsOwner:
            includeAuth && payload['viewerIsOwner'] == true ? true : null,
      ),
      publicMediaAllowed: publicMediaAllowed,
    );
  }

  /// Loads private preview bytes only from the exact relative route bound to
  /// this artwork and slot in its authenticated descriptor.
  @override
  Future<List<int>> getArtworkPrivateMediaBytes({
    required String artworkId,
    required String slot,
    required String descriptorPath,
  }) async {
    final id = artworkId.trim();
    final validSlot = slot == 'cover' ||
        slot == 'poap' ||
        RegExp(r'^gallery-(?:[0-9]|[1-9][0-9])$').hasMatch(slot);
    final expectedPath = '/api/artworks/${Uri.encodeComponent(id)}/media/$slot';
    if (id.isEmpty ||
        !validSlot ||
        descriptorPath != expectedPath ||
        descriptorPath.contains('?') ||
        descriptorPath.contains('#')) {
      throw const FormatException('Invalid private media descriptor');
    }
    await ensureAuthLoaded();
    final token = (_authToken ?? '').trim();
    if (token.isEmpty) throw StateError('Authentication required');
    // Checked per chunk while the body arrives, so bytes that land after an
    // account switch are dropped rather than collected. The session is the
    // account, not the bearer: see _isSameSession.
    bool isCurrent() => _isSameSession(token);
    final uri = Uri.parse('$baseUrl$descriptorPath');
    final response = await _request(
      'GET',
      uri,
      includeAuth: true,
      isIdempotent: true,
      timeout: recordReadWait,
      boundedBody: _BoundedBodyRequest(
        maxBytes: _privateArtworkMediaMaxBytes,
        isCurrent: isCurrent,
      ),
    );
    if (!isCurrent()) {
      throw StateError('Authentication session changed');
    }
    if (response.statusCode != 200) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
      );
    }
    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    final cacheControl =
        (response.headers['cache-control'] ?? '').toLowerCase();
    if (!const <String>{
      'image/jpeg',
      'image/png',
      'image/gif',
      'image/webp',
    }.contains(contentType)) {
      throw const FormatException('Unsupported private media type');
    }
    if (!cacheControl.contains('private') ||
        !cacheControl.contains('no-store')) {
      throw const FormatException('Private media response is cacheable');
    }
    // The cap was enforced while the bytes arrived. Return the received
    // Uint8List: copying it into an unmodifiable List<int> stores each byte in
    // its own pointer-sized slot, several times the size of the image.
    if (response.bodyBytes.isEmpty) {
      throw const FormatException('Invalid private media size');
    }
    return response.bodyBytes;
  }

  /// Update an artwork
  /// PUT /api/artworks/:id
  ///
  /// Returns the updated artwork on a confirmed write. Returns null **only**
  /// when the backend acknowledged the write with HTTP 200 but sent no usable
  /// artwork and the read-back also failed: the write happened, its result is
  /// unknown. Every failed write throws a [BackendApiRequestException] carrying
  /// the HTTP status (or 504 for a timeout, 0 for a transport failure).
  @override
  Future<Artwork?> updateArtwork(
    String artworkId,
    Map<String, dynamic> updates,
  ) async {
    final path = '/api/artworks/$artworkId';
    try {
      await _ensureAuthWithStoredWallet();
      final uri = Uri.parse('$baseUrl$path');
      final response = await _put(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(updates),
      );
      if (response.statusCode == 200) {
        final payload = _extractSuccessfulEntityMap(
          response,
          preferredKeys: const <String>['artwork'],
        );
        if (payload != null) {
          // A bare acknowledgement ({"success": true}) falls through the
          // entity extraction as the whole envelope; it parses to an artwork
          // with no id. Only an identified artwork is a usable payload.
          final parsed = parseArtworkFromBackendJson(payload);
          if (parsed.id.trim().isNotEmpty) return parsed;
        }
        try {
          return await getArtwork(artworkId);
        } catch (_) {
          // If the backend returned a successful status but an unexpected
          // payload shape, keep the UI from reporting a false failure.
        }
        return null;
      }
      throw ArtworkEditorialHoldException.tryParse(
            statusCode: response.statusCode,
            path: path,
            body: response.body,
          ) ??
          BackendApiRequestException(
            statusCode: response.statusCode,
            path: path,
            body: response.body,
          );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.updateArtwork',
        path: path,
      );
    }
  }

  /// Publish an artwork
  /// POST /api/artworks/:id/publish
  @override
  Future<Artwork?> publishArtwork(String artworkId) async {
    try {
      await _ensureAuthWithStoredWallet();
      final uri = Uri.parse('$baseUrl/api/artworks/$artworkId/publish');
      final response = await _post(uri, headers: _getHeaders());
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (response.statusCode == 200) {
        if (decoded is Map<String, dynamic>) {
          final payload = decoded['data'] ?? decoded['artwork'] ?? decoded;
          if (payload is Map<String, dynamic>) {
            return parseArtworkFromBackendJson(payload);
          }
        }
        try {
          return await getArtwork(artworkId);
        } catch (_) {
          // Keep successful publish operations from surfacing a false failure
          // when the backend returns an empty or non-standard success body.
        }
        return null;
      }
      // An editorial hold is a decision, not a failure to retry.
      final hold = ArtworkEditorialHoldException.tryParse(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
      if (hold != null) throw hold;
      throw Exception(
        'Failed to publish artwork: ${response.statusCode} ${response.body}',
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.publishArtwork failed: $e');
      rethrow;
    }
  }

  /// Unpublish an artwork
  /// POST /api/artworks/:id/unpublish
  @override
  Future<Artwork?> unpublishArtwork(String artworkId) async {
    try {
      await _ensureAuthWithStoredWallet();
      final uri = Uri.parse('$baseUrl/api/artworks/$artworkId/unpublish');
      final response = await _post(uri, headers: _getHeaders());
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (response.statusCode == 200) {
        if (decoded is Map<String, dynamic>) {
          final payload = decoded['data'] ?? decoded['artwork'] ?? decoded;
          if (payload is Map<String, dynamic>) {
            return parseArtworkFromBackendJson(payload);
          }
        }
        try {
          return await getArtwork(artworkId);
        } catch (_) {
          // Keep successful unpublish operations from surfacing a false failure
          // when the backend returns an empty or non-standard success body.
        }
        return null;
      }
      throw Exception(
        'Failed to unpublish artwork: ${response.statusCode} ${response.body}',
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unpublishArtwork failed: $e');
      rethrow;
    }
  }

  /// Soft-delete (deactivate) an artwork
  /// DELETE /api/artworks/:id
  Future<bool> deleteArtwork(String artworkId) async {
    try {
      await _ensureAuthWithStoredWallet();
      final uri = Uri.parse('$baseUrl/api/artworks/$artworkId');
      final response = await _delete(uri, headers: _getHeaders());
      if (response.statusCode == 200 || response.statusCode == 204) return true;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        return true;
      }
      throw Exception(
        'Failed to delete artwork: ${response.statusCode} ${response.body}',
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.deleteArtwork failed: $e');
      rethrow;
    }
  }

  /// Approximate network fee estimate for UX surfaces.
  /// GET /api/fees/estimate?network=...&action=...
  Future<Map<String, dynamic>?> estimateFees({
    required String network,
    required String action,
  }) async {
    final normalizedNetwork = network.trim();
    final normalizedAction = action.trim();
    if (normalizedNetwork.isEmpty || normalizedAction.isEmpty) return null;

    try {
      final uri = Uri.parse('$baseUrl/api/fees/estimate').replace(
        queryParameters: {
          'network': normalizedNetwork,
          'action': normalizedAction,
        },
      );
      final response = await _get(uri, headers: _getHeaders());
      if (response.statusCode != 200) return null;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final data = decoded['data'];
        if (data is Map<String, dynamic>) {
          return data;
        }
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.estimateFees failed: $e');
      return null;
    }
  }

  /// Fetch AR config + linked artwork content (public when artwork is public).
  /// GET /api/ar/:arConfigId/content
  Future<Map<String, dynamic>?> getArContent({
    required String arConfigId,
  }) async {
    final id = arConfigId.trim();
    if (id.isEmpty) return null;

    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final uri = Uri.parse('$baseUrl/api/ar/$id/content');
      final response = await _get(uri, headers: _getHeaders());
      if (response.statusCode != 200) return null;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final data = decoded['data'];
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getArContent failed: $e');
      return null;
    }
  }

  /// Auto-generate a printable AR marker for an artwork.
  /// POST /api/ar/:artworkId/marker/autogenerate
  Future<Map<String, dynamic>?> autogenerateArMarker({
    required String artworkId,
    required String? walletAddress,
    String? subjectColor,
    int? markerSizePx,
    bool regenerate = false,
  }) async {
    final id = artworkId.trim();
    if (id.isEmpty) return null;

    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse('$baseUrl/api/ar/$id/marker/autogenerate');
      final body = <String, dynamic>{
        if (subjectColor != null && subjectColor.trim().isNotEmpty)
          'subjectColor': subjectColor.trim(),
        if (markerSizePx != null) 'markerSizePx': markerSizePx,
        if (regenerate) 'regenerate': true,
      };

      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(body),
        isIdempotent: !regenerate,
      );
      if (response.statusCode != 200) return null;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final data = decoded['data'];
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.autogenerateArMarker failed: $e');
      return null;
    }
  }

  /// Upload a user-provided printable AR marker for an artwork.
  /// POST /api/ar/:artworkId/marker/upload (multipart: file)
  Future<Map<String, dynamic>?> uploadArMarker({
    required String artworkId,
    required String? walletAddress,
    required List<int> fileBytes,
    required String fileName,
  }) async {
    final id = artworkId.trim();
    final safeName = fileName.trim().isEmpty ? 'marker.png' : fileName.trim();
    if (id.isEmpty) return null;
    if (fileBytes.isEmpty) return null;

    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse('$baseUrl/api/ar/$id/marker/upload');
      http.MultipartRequest buildRequest() {
        final request = http.MultipartRequest('POST', uri);
        request.headers.addAll(_getHeaders());
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            fileBytes,
            filename: safeName,
            contentType: MediaType('image', 'png'),
          ),
        );
        return request;
      }

      final response = await _sendMultipart(buildRequest, includeAuth: true);
      if (response.statusCode != 200) return null;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final data = decoded['data'];
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.uploadArMarker failed: $e');
      return null;
    }
  }

  /// Update an existing AR config record.
  /// PUT /api/ar/:arConfigId
  Future<Map<String, dynamic>?> updateArConfig({
    required String arConfigId,
    required String? walletAddress,
    String? status,
    Map<String, dynamic>? markerMeta,
  }) async {
    final id = arConfigId.trim();
    if (id.isEmpty) return null;

    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);
      final uri = Uri.parse('$baseUrl/api/ar/$id');
      final body = <String, dynamic>{
        if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
        if (markerMeta != null) 'markerMeta': markerMeta,
      };
      final response = await _put(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(body),
        isIdempotent: true,
      );
      if (response.statusCode != 200) return null;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final data = decoded['data'];
        if (data is Map<String, dynamic>) return data;
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.updateArConfig failed: $e');
      return null;
    }
  }

  /// Create a new artwork record (cover/model should be uploaded separately)
  /// POST /api/artworks
  Future<Artwork?> createArtworkRecord({
    required String title,
    required String description,
    required String imageUrl,
    required String walletAddress,
    String? imageCid,
    String? artistName,
    // Self-declared authorship of the acting account. A bare flag: the
    // backend resolves the account from the session, no id is ever sent.
    bool? authoredBySelf,
    String? imageAuthor,
    String? imageLicense,
    String? imageAttribution,
    String? imageSourceUrl,
    String category = 'General',
    List<String> tags = const [],
    List<String> galleryUrls = const [],
    List<Map<String, dynamic>>? galleryMeta,
    bool isPublic = true,
    bool enableAR = false,
    String? modelUrl,
    String? modelCid,
    double arScale = 1,
    bool mintAsNFT = false,
    double? price,
    double? royaltyPercent,
    ArtworkPoapMode poapMode = ArtworkPoapMode.none,
    bool poapEnabled = false,
    String? poapEventId,
    String? poapClaimUrl,
    String? poapTitle,
    String? poapDescription,
    String? poapImageUrl,
    DateTime? poapValidFrom,
    DateTime? poapValidTo,
    int poapRewardAmount = 1,
    Map<String, dynamic>? metadata,
    String? locationName,
    double? latitude,
    double? longitude,
  }) async {
    const path = '/api/artworks';
    try {
      await _ensureAuthBeforeWrite(walletAddress: walletAddress);

      final body = {
        'title': title,
        'description': description,
        'imageUrl': imageUrl,
        if (imageCid != null) 'imageCid': imageCid,
        // A walletless account publishes under its session: the backend takes
        // the owner from the token and never needs a wallet in the body.
        if (walletAddress.trim().isNotEmpty) 'walletAddress': walletAddress,
        if (artistName != null && artistName.isNotEmpty)
          'artistName': artistName,
        if (authoredBySelf != null) 'authoredBySelf': authoredBySelf,
        if (imageAuthor != null && imageAuthor.trim().isNotEmpty)
          'imageAuthor': imageAuthor.trim(),
        if (imageLicense != null && imageLicense.trim().isNotEmpty)
          'imageLicense': imageLicense.trim(),
        if (imageAttribution != null && imageAttribution.trim().isNotEmpty)
          'imageAttribution': imageAttribution.trim(),
        if (imageSourceUrl != null && imageSourceUrl.trim().isNotEmpty)
          'imageSourceUrl': imageSourceUrl.trim(),
        'category': category,
        'tags': tags,
        if (galleryUrls.isNotEmpty) 'galleryUrls': galleryUrls,
        if (galleryMeta != null && galleryMeta.isNotEmpty)
          'galleryMeta': galleryMeta,
        'isPublic': isPublic,
        'isAREnabled': enableAR,
        if (modelUrl != null) 'model3DURL': modelUrl,
        if (modelCid != null) 'model3DCID': modelCid,
        'arScale': arScale,
        'isNFT': mintAsNFT,
        if (royaltyPercent != null) 'royaltyPercent': royaltyPercent,
        if (price != null) 'price': price,
        'currency': 'KUB8',
        if (poapMode != ArtworkPoapMode.none) 'poapMode': poapMode.apiValue,
        if (poapMode != ArtworkPoapMode.none || poapEnabled)
          'poapEnabled': (poapMode != ArtworkPoapMode.none) || poapEnabled,
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapEventId != null &&
            poapEventId.trim().isNotEmpty)
          'poapEventId': poapEventId.trim(),
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapClaimUrl != null &&
            poapClaimUrl.trim().isNotEmpty)
          'poapClaimUrl': poapClaimUrl.trim(),
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapTitle != null &&
            poapTitle.trim().isNotEmpty)
          'poapTitle': poapTitle.trim(),
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapDescription != null &&
            poapDescription.trim().isNotEmpty)
          'poapDescription': poapDescription.trim(),
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapImageUrl != null &&
            poapImageUrl.trim().isNotEmpty)
          'poapImageUrl': poapImageUrl.trim(),
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapRewardAmount > 0)
          'poapRewardAmount': poapRewardAmount,
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapValidFrom != null)
          'poapValidFrom': poapValidFrom.toUtc().toIso8601String(),
        if ((poapMode != ArtworkPoapMode.none || poapEnabled) &&
            poapValidTo != null)
          'poapValidTo': poapValidTo.toUtc().toIso8601String(),
        if (locationName != null && locationName.isNotEmpty)
          'locationName': locationName,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (metadata != null) 'metadata': metadata,
      };

      final response = await _post(
        Uri.parse('$baseUrl$path'),
        headers: _getHeaders(),
        body: jsonEncode(body),
        isIdempotent: true,
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        final payload = _extractSuccessfulEntityMap(
          response,
          preferredKeys: const <String>['artwork'],
        );
        if (payload is Map<String, dynamic>) {
          try {
            final artwork = parseArtworkFromBackendJson(payload);
            if (artwork.id.trim().isNotEmpty) {
              return artwork;
            }
          } catch (_) {
            // Re-throw as a request exception below so callers get the HTTP
            // context for malformed mutation responses.
          }
        }
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: path,
          body: response.body,
        );
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } on BackendApiRequestException catch (e) {
      AppConfig.debugPrint('BackendApiService.createArtworkRecord failed: $e');
      rethrow;
    } on TimeoutException catch (e) {
      final error = BackendApiRequestException(
        statusCode: 504,
        path: path,
        body: e.message,
      );
      AppConfig.debugPrint(
        'BackendApiService.createArtworkRecord failed: $error',
      );
      throw error;
    } on http.ClientException catch (e) {
      final error = BackendApiRequestException(
        statusCode: 0,
        path: path,
        body: e.message,
      );
      AppConfig.debugPrint(
        'BackendApiService.createArtworkRecord failed: $error',
      );
      throw error;
    } catch (e) {
      final error = BackendApiRequestException(
        statusCode: 0,
        path: path,
        body: e.toString(),
      );
      AppConfig.debugPrint(
        'BackendApiService.createArtworkRecord failed: $error',
      );
      throw error;
    }
  }

  /// Record artwork discovery
  /// POST /api/artworks/:id/discover
  Future<void> discoverArtwork(String artworkId) async {
    try {
      await _post(
        Uri.parse('$baseUrl/api/artworks/$artworkId/discover'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.discoverArtwork failed: $e');
    }
  }

  /// Like an artwork
  /// POST /api/artworks/:id/like
  @override
  Future<int?> likeArtwork(String artworkId) async {
    try {
      final response = await _sendQueueablePublicAction(
        method: 'POST',
        path: '/api/artworks/$artworkId/like',
        actionType: 'like',
        entityType: 'artwork',
        entityId: artworkId,
        isIdempotent: true,
      );
      if (response == null || !_isSuccessStatus(response.statusCode)) {
        return null;
      }
      return _extractIntFromResponse(response, const <String>['likesCount']);
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.likeArtwork failed: $e');
      rethrow;
    }
  }

  /// Unlike an artwork
  /// DELETE /api/artworks/:id/like
  @override
  Future<int?> unlikeArtwork(String artworkId) async {
    try {
      final response = await _sendQueueablePublicAction(
        method: 'DELETE',
        path: '/api/artworks/$artworkId/like',
        actionType: 'unlike',
        entityType: 'artwork',
        entityId: artworkId,
        isIdempotent: true,
      );
      if (response == null || !_isSuccessStatus(response.statusCode)) {
        return null;
      }
      return _extractIntFromResponse(response, const <String>['likesCount']);
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unlikeArtwork failed: $e');
      rethrow;
    }
  }

  /// Record a view for an artwork
  /// POST /api/artworks/:id/view
  @override
  Future<int?> recordArtworkView(String artworkId) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/artworks/$artworkId/view'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );

      if (response.statusCode == 200) {
        final payload = jsonDecode(response.body);
        if (payload is Map<String, dynamic>) {
          final data = payload['data'] as Map<String, dynamic>? ?? payload;
          return data['viewsCount'] as int?;
        }
        return null;
      }
      throw Exception('Failed to record artwork view (${response.statusCode})');
    } catch (e) {
      // View counting should be non-fatal for the UI.
      AppConfig.debugPrint('BackendApiService.recordArtworkView failed: $e');
      return null;
    }
  }

  /// Record a view for an event
  /// POST /api/events/:id/view
  Future<void> recordEventView(String eventId, {String? source}) async {
    try {
      final uri = Uri.parse('$baseUrl/api/events/$eventId/view').replace(
        queryParameters: (source != null && source.trim().isNotEmpty)
            ? <String, String>{'source': source.trim()}
            : null,
      );

      final response = await _post(
        uri,
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );
      if (response.statusCode == 200) return;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.recordEventView failed: $e');
    }
  }

  /// Record a view for an exhibition
  /// POST /api/exhibitions/:id/view
  Future<void> recordExhibitionView(
    String exhibitionId, {
    String? source,
  }) async {
    try {
      final uri =
          Uri.parse('$baseUrl/api/exhibitions/$exhibitionId/view').replace(
        queryParameters: (source != null && source.trim().isNotEmpty)
            ? <String, String>{'source': source.trim()}
            : null,
      );

      final response = await _post(
        uri,
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );
      if (response.statusCode == 200) return;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.recordExhibitionView failed: $e');
    }
  }

  /// Get comments for an artwork
  /// GET /api/artworks/:id/comments
  @override
  Future<List<ArtworkComment>> getArtworkComments({
    required String artworkId,
    int page = 1,
    int limit = 50,
  }) async {
    return _performPublicRead<List<ArtworkComment>>(
      liveRead: (candidateBaseUrl) async {
        final uri = _buildApiUri(
          candidateBaseUrl,
          '/api/artworks/$artworkId/comments',
          queryParameters: <String, String>{
            'page': page.toString(),
            'limit': limit.toString(),
          },
        );
        final response = await _readWithOptionalSession((includeAuth) async {
          final response = await _request(
            'GET',
            uri,
            includeAuth: includeAuth,
            headers: _getHeaders(includeAuth: includeAuth),
            isIdempotent: true,
          );
          if (response.statusCode != 200) {
            throw BackendApiRequestException(
              statusCode: response.statusCode,
              path: uri.path,
              body: response.body,
            );
          }
          return response;
        });
        final payload = jsonDecode(response.body);
        final raw = payload is Map<String, dynamic>
            ? payload['data'] as List<dynamic>? ?? const <dynamic>[]
            : const <dynamic>[];
        return raw
            .whereType<Map<String, dynamic>>()
            .map(ArtworkComment.fromMap)
            .toList(growable: false);
      },
      snapshotRead: () async {
        final comments = await _loadSnapshotDatasetMaps('comments');
        final matching = comments
            .where((comment) {
              final value =
                  (comment['artworkId'] ?? comment['artwork_id'] ?? '')
                      .toString();
              return value == artworkId;
            })
            .map(ArtworkComment.fromMap)
            .toList(growable: false);
        final start = ((page - 1) * limit).clamp(0, matching.length).toInt();
        final end = (start + limit).clamp(0, matching.length).toInt();
        return matching.sublist(start, end);
      },
    );
  }

  /// Create a comment for an artwork
  /// POST /api/artworks/:id/comments
  @override
  Future<ArtworkComment> createArtworkComment({
    required String artworkId,
    required String content,
    String? parentCommentId,
  }) async {
    _throwIfIpfsFallbackUnavailable('Artwork comments');
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl/api/artworks/$artworkId/comments');
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode({
        'content': content,
        if (parentCommentId != null && parentCommentId.trim().isNotEmpty)
          'parentCommentId': parentCommentId.trim(),
      }),
    );

    if (response.statusCode == 201 || response.statusCode == 200) {
      final payload = jsonDecode(response.body);
      if (payload is Map<String, dynamic>) {
        final data = payload['data'] as Map<String, dynamic>? ?? payload;
        return ArtworkComment.fromMap(data);
      }
      throw Exception(
        'Unexpected createArtworkComment payload: ${response.body}',
      );
    }

    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Edit an artwork comment
  /// PATCH /api/artworks/comments/:commentId
  @override
  Future<ArtworkComment> editArtworkComment({
    required String commentId,
    required String content,
  }) async {
    try {
      await _ensureAuthWithStoredWallet();
    } catch (_) {}
    final uri = Uri.parse('$baseUrl/api/artworks/comments/$commentId');
    final response = await _patch(
      uri,
      headers: _getHeaders(),
      body: jsonEncode({'content': content}),
    );

    if (response.statusCode == 200) {
      final payload = jsonDecode(response.body);
      if (payload is Map<String, dynamic>) {
        final data = payload['data'] as Map<String, dynamic>? ?? payload;
        return ArtworkComment.fromMap(data);
      }
      throw Exception(
        'Unexpected editArtworkComment payload: ${response.body}',
      );
    }

    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Delete an artwork comment
  /// DELETE /api/artworks/comments/:commentId
  /// Returns updated commentsCount when provided by backend.
  @override
  Future<int?> deleteArtworkComment(String commentId) async {
    try {
      await _ensureAuthWithStoredWallet();
    } catch (_) {}
    final uri = Uri.parse('$baseUrl/api/artworks/comments/$commentId');
    final response = await _delete(uri, headers: _getHeaders());
    if (response.statusCode == 200) {
      final payload = jsonDecode(response.body);
      if (payload is Map<String, dynamic>) {
        return payload['commentsCount'] as int?;
      }
      return null;
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Discover an artwork and return updated discovery count if available.
  /// POST /api/artworks/:id/discover
  @override
  Future<int?> discoverArtworkWithCount(String artworkId) async {
    try {
      final response = await _sendQueueablePublicAction(
        method: 'POST',
        path: '/api/artworks/$artworkId/discover',
        actionType: 'discover',
        entityType: 'artwork',
        entityId: artworkId,
        isIdempotent: true,
      );
      if (response == null || !_isSuccessStatus(response.statusCode)) {
        return null;
      }
      return _extractIntFromResponse(response, const <String>[
        'discoveryCount',
      ]);
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.discoverArtworkWithCount failed: $e',
      );
      return null;
    }
  }

  // ==================== Community Endpoints ====================

  bool _isPublicProfilePost(Map<String, dynamic> post) {
    for (final key in const <String>[
      'isPublic',
      'is_public',
      'public',
      'published',
      'isPublished',
      'is_published',
      'isActive',
      'is_active',
    ]) {
      final value = post[key]?.toString().trim().toLowerCase();
      if (const {'false', '0', 'no'}.contains(value)) return false;
    }
    for (final key in const <String>[
      'isPrivate',
      'is_private',
      'private',
      'isDraft',
      'is_draft',
      'draft',
      'isHidden',
      'is_hidden',
      'deleted',
      'isDeleted',
      'is_deleted',
    ]) {
      final value = post[key];
      if (value == true ||
          value == 1 ||
          value?.toString().trim().toLowerCase() == 'true' ||
          value?.toString().trim() == '1') {
        return false;
      }
    }
    final visibility = (post['visibility'] ?? post['privacy'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (visibility.isNotEmpty &&
        visibility != 'public' &&
        visibility != 'published') {
      return false;
    }
    final status = (post['status'] ??
            post['publicationStatus'] ??
            post['publication_status'] ??
            post['moderationStatus'] ??
            post['moderation_status'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();
    return !const <String>{
      'draft',
      'private',
      'unpublished',
      'pending',
      'rejected',
      'hidden',
      'deleted',
    }.contains(status);
  }

  /// Get community posts
  /// GET /api/community/posts
  /// [onRawPageCount] receives the live page length before ID filtering.
  Future<List<CommunityPost>> getCommunityPosts({
    int page = 1,
    int limit = 20,
    bool? arOnly,
    String? authorWallet,
    String? authorUserId,
    bool? followingOnly,
    String? surface,
    String? tag,
    String? sort,
    bool publicOnly = false,
    void Function(int rawPageCount)? onRawPageCount,
  }) async {
    try {
      if (followingOnly == true) {
        await _ensureAuthBeforeRequest();
      }
      final queryParams = <String, String>{
        'page': page.toString(),
        'limit': limit.toString(),
      };

      if (arOnly != null) queryParams['arOnly'] = arOnly.toString();
      if (authorWallet != null) queryParams['authorWallet'] = authorWallet;
      final normalizedAuthorUserId = authorUserId?.trim() ?? '';
      final hasAuthorWallet = (authorWallet ?? '').trim().isNotEmpty;
      final hasAuthorUserId = normalizedAuthorUserId.isNotEmpty;
      final hasAuthorFilter = hasAuthorWallet || hasAuthorUserId;
      if (!publicOnly && hasAuthorFilter && followingOnly != true) {
        try {
          await ensureAuthLoaded();
        } catch (_) {}
      }
      if (normalizedAuthorUserId.isNotEmpty) {
        // Older backends ignore unknown parameters; callers that cannot
        // trust the response must filter client-side.
        queryParams['authorUserId'] = normalizedAuthorUserId;
      }
      if (followingOnly != null) {
        queryParams['followingOnly'] = followingOnly.toString();
      }
      if (surface != null && surface.trim().isNotEmpty) {
        queryParams['surface'] = surface.trim().toLowerCase();
      }
      if (tag != null && tag.trim().isNotEmpty) {
        final normalizedTag = tag.replaceFirst(RegExp(r'^#+'), '').trim();
        if (normalizedTag.isNotEmpty) {
          queryParams['tag'] = normalizedTag;
        }
      }
      if (sort != null && sort.trim().isNotEmpty) {
        final normalizedSort = sort.trim().toLowerCase();
        if (normalizedSort == 'hybrid' ||
            normalizedSort == 'popularity' ||
            normalizedSort == 'popular' ||
            normalizedSort == 'recent') {
          queryParams['sort'] =
              normalizedSort == 'popular' ? 'popularity' : normalizedSort;
        }
      }

      final allowSnapshot = followingOnly != true;
      final normalizedSort = (sort ?? '').trim().toLowerCase();
      final allowOrbitFallback =
          followingOnly != true && normalizedSort == 'recent';
      final authorWalletMatchesSession = !hasAuthorWallet ||
          WalletUtils.sameIdentity(authorWallet, authWalletAddress);
      final authorUserIdMatchesSession = !hasAuthorUserId ||
          WalletUtils.sameIdentity(normalizedAuthorUserId, authAccountKey);
      final authorNamesSession = hasAuthorFilter &&
          authorWalletMatchesSession &&
          authorUserIdMatchesSession;
      return await _performPublicRead<List<CommunityPost>>(
        liveRead: (candidateBaseUrl) async {
          Future<Map<String, dynamic>> fetchPosts(bool includeAuth) =>
              _fetchJsonFromBaseUrl(
                candidateBaseUrl,
                '/api/community/posts',
                queryParameters: queryParams,
                includeAuth: includeAuth,
                allowOrbitFallback: allowOrbitFallback,
              );
          final ownerAuthorRead =
              !publicOnly && authorNamesSession && followingOnly != true;
          final data = ownerAuthorRead
              ? await _readWithOptionalSession(fetchPosts)
              : await fetchPosts(
                  !publicOnly &&
                      (followingOnly == true ||
                          ((surface == 'discover' || tag != null) &&
                              hasAuthSession)),
                );
          final posts = data['data'] as List<dynamic>? ?? <dynamic>[];
          onRawPageCount?.call(posts.length);
          final validPosts = filterRowsWithNonEmptyStringIds(
            posts,
            'community posts page $page',
          );
          final visiblePosts = publicOnly
              ? validPosts.where((row) {
                  if (row is! Map) return false;
                  return _isPublicProfilePost(
                    Map<String, dynamic>.from(row),
                  );
                })
              : validPosts;
          return visiblePosts
              .map(
                (json) =>
                    _communityPostFromBackendJson(json as Map<String, dynamic>),
              )
              .toList(growable: false);
        },
        snapshotRead: () async {
          if (!allowSnapshot) {
            throw Exception(
              'Following feed is unavailable in public snapshot fallback.',
            );
          }

          final snapshots =
              await _loadSnapshotDatasetMapsIfAvailable('communityFeed');
          if (snapshots == null) {
            throw StateError('Community feed snapshot is unavailable.');
          }
          final validSnapshots = filterRowsWithNonEmptyStringIds(
            snapshots,
            'community feed snapshot page $page',
          );
          final visibleSnapshots = publicOnly
              ? validSnapshots.where((row) {
                  if (row is! Map) return false;
                  return _isPublicProfilePost(
                    Map<String, dynamic>.from(row),
                  );
                })
              : validSnapshots;
          var posts = visibleSnapshots
              .map((json) => _communityPostFromBackendJson(
                    json as Map<String, dynamic>,
                  ))
              .where((post) {
            if (arOnly == true &&
                post.category.toLowerCase() != 'art' &&
                post.artwork == null) {
              return false;
            }
            if (authorWallet != null && authorWallet.trim().isNotEmpty) {
              final namedWallet = (post.authorWallet ?? '').trim();
              if (!WalletUtils.looksLikeWallet(namedWallet) ||
                  !WalletUtils.sameIdentity(namedWallet, authorWallet)) {
                return false;
              }
            }
            if (normalizedAuthorUserId.isNotEmpty &&
                (post.authorIdentityData.userId ?? '').trim().toLowerCase() !=
                    normalizedAuthorUserId.toLowerCase()) {
              return false;
            }
            if (tag != null && tag.trim().isNotEmpty) {
              final normalizedTag =
                  tag.replaceFirst(RegExp(r'^#+'), '').trim().toLowerCase();
              if (normalizedTag.isEmpty) {
                return true;
              }
              return post.tags
                  .map((entry) => entry.toLowerCase())
                  .contains(normalizedTag);
            }
            return true;
          }).toList(growable: false);

          final normalizedSort = (sort ?? '').trim().toLowerCase();
          if (normalizedSort == 'hybrid' ||
              normalizedSort == 'popularity' ||
              normalizedSort == 'popular') {
            posts.sort((left, right) {
              final leftScore =
                  left.likeCount + left.commentCount + left.shareCount;
              final rightScore =
                  right.likeCount + right.commentCount + right.shareCount;
              return rightScore.compareTo(leftScore);
            });
          } else {
            posts.sort(
              (left, right) => right.timestamp.compareTo(left.timestamp),
            );
          }

          final start = ((page - 1) * limit).clamp(0, posts.length).toInt();
          final end = (start + limit).clamp(0, posts.length).toInt();
          return posts.sublist(start, end);
        },
        allowSnapshot: allowSnapshot,
      );
    } catch (e) {
      _debugLogThrottled(
        'get_community_posts:error',
        'BackendApiService: getCommunityPosts failed: $e',
      );
      rethrow;
    }
  }

  /// Get trending community tags (real tag counts from community_posts.tags)
  /// GET /api/community/tags/trending
  Future<List<Map<String, dynamic>>> getTrendingCommunityTags({
    int limit = 12,
    int timeframeDays = 30,
    bool preferOrbit = false,
  }) async {
    try {
      final queryParams = <String, String>{
        'limit': limit.toString(),
        'timeframe': timeframeDays.toString(),
      };
      if (preferOrbit) {
        queryParams['source'] = 'orbit';
      }

      final uri = Uri.parse(
        '$baseUrl/api/community/tags/trending',
      ).replace(queryParameters: queryParams);
      final data = await _fetchJson(
        uri,
        includeAuth: false,
        allowOrbitFallback: false,
      );
      final list =
          (data['data'] ?? data['tags'] ?? data['results']) as List<dynamic>?;
      if (list == null) return const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      _debugLogThrottled(
        'get_trending_community_tags:error',
        'BackendApiService: getTrendingCommunityTags failed: $e',
      );
      return const [];
    }
  }

  /// Get a single community post by id
  /// GET /api/community/posts/:id
  Future<CommunityPost> getCommunityPostById(String postId) async {
    try {
      return await _performPublicRead<CommunityPost>(
        liveRead: (candidateBaseUrl) async {
          final data = await _readWithOptionalSession(
            (includeAuth) => _fetchJsonFromBaseUrl(
              candidateBaseUrl,
              '/api/community/posts/$postId',
              includeAuth: includeAuth,
              allowOrbitFallback: true,
            ),
          );
          final payload = data['data'] ?? data;
          if (payload is Map<String, dynamic>) {
            return _communityPostFromBackendJson(payload);
          }
          throw Exception('Unexpected post payload');
        },
        snapshotRead: () async {
          final snapshots = await _loadSnapshotDatasetMaps('communityFeed');
          for (final entry in snapshots) {
            if ((entry['id'] ?? '').toString().trim() == postId.trim()) {
              return _communityPostFromBackendJson(entry);
            }
          }
          throw Exception('Post not found');
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getCommunityPostById failed: $e');
      rethrow;
    }
  }

  /// Batch-hydrate interaction state for visible community entities.
  /// The backend-authenticated result is authoritative; callers may keep a
  /// short-lived optimistic overlay while the request is in flight.
  Future<CommunityInteractionStateBatch> getCommunityInteractionStates({
    void Function()? onDispatch,
    Iterable<String> postIds = const <String>[],
    Iterable<String> commentIds = const <String>[],
    Iterable<String> artworkIds = const <String>[],
  }) async {
    final normalizedPostIds = postIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .take(100)
        .toList(growable: false);
    final normalizedCommentIds = commentIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .take(100)
        .toList(growable: false);
    final normalizedArtworkIds = artworkIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .take(100)
        .toList(growable: false);

    if (normalizedPostIds.isEmpty &&
        normalizedCommentIds.isEmpty &&
        normalizedArtworkIds.isEmpty) {
      return const CommunityInteractionStateBatch();
    }

    try {
      await ensureAuthLoaded();
      if (!hasAuthSession) {
        return const CommunityInteractionStateBatch();
      }

      final queryParams = <String, String>{
        if (normalizedPostIds.isNotEmpty)
          'postIds': normalizedPostIds.join(','),
        if (normalizedCommentIds.isNotEmpty)
          'commentIds': normalizedCommentIds.join(','),
        if (normalizedArtworkIds.isNotEmpty)
          'artworkIds': normalizedArtworkIds.join(','),
      };

      final data = await _fetchJson(
        Uri.parse(
          '$baseUrl/api/community/interactions/state',
        ).replace(queryParameters: queryParams),
        includeAuth: true,
        onDispatch: onDispatch,
      );
      final payload = data['data'] ?? data;
      if (payload is Map<String, dynamic>) {
        return CommunityInteractionStateBatch.fromJson(payload);
      }
      return const CommunityInteractionStateBatch();
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getCommunityInteractionStates failed: $e',
      );
      rethrow;
    }
  }

  /// Create a community post
  /// POST /api/community/posts
  Future<CommunityPost> createCommunityPost({
    required String content,
    String? idempotencyKey,
    String? imageUrl,
    List<String>? mediaUrls,
    List<String>? mediaCids,
    String? artworkId,
    String? subjectType,
    String? subjectId,
    List<CommunitySubjectRef>? subjects,
    String? postType,
    String category = 'post',
    List<String>? tags,
    List<String>? mentions,
    CommunityLocation? location,
    String? locationName,
    double? locationLat,
    double? locationLng,
  }) async {
    final actionScope = AccountCacheScope.capture();
    _throwIfIpfsFallbackUnavailable('Posting');
    try {
      final aggregatedMedia = <String>[];
      if (imageUrl != null && imageUrl.isNotEmpty) {
        aggregatedMedia.add(imageUrl);
      }
      if (mediaUrls != null && mediaUrls.isNotEmpty) {
        aggregatedMedia.addAll(mediaUrls.where((url) => url.trim().isNotEmpty));
      }

      final requestBody = _buildCommunityPostPayload(
        content: content,
        category: category,
        mediaUrls: aggregatedMedia.isEmpty ? null : aggregatedMedia,
        mediaCids: mediaCids,
        artworkId: artworkId,
        subjectType: subjectType,
        subjectId: subjectId,
        subjects: subjects,
        postType: postType,
        tags: tags,
        mentions: mentions,
        location: location,
        locationName: locationName,
        locationLat: locationLat,
        locationLng: locationLng,
      );

      requestBody['idempotencyKey'] = idempotencyKey ?? TelemetryUuid.v4();
      final response = await _post(
        Uri.parse('$baseUrl/api/community/posts'),
        headers: _getHeaders(),
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final createdPost = _communityPostFromBackendJson(
          data['data'] as Map<String, dynamic>,
        );
        final achievementResult = data['achievements'] is Map
            ? achievements_model.AchievementEventResult.fromJson(
                data['achievements'] as Map<String, dynamic>,
              )
            : null;
        final decoratedPost = achievementResult == null
            ? createdPost
            : createdPost.copyWith(achievementResult: achievementResult);
        if (actionScope.isCurrent) {
          unawaited(UserActionLogger.logPostCreated(
            postId: decoratedPost.id,
            content: decoratedPost.content,
            mediaUrls: aggregatedMedia.isNotEmpty
                ? aggregatedMedia
                : (decoratedPost.imageUrl != null
                    ? <String>[decoratedPost.imageUrl!]
                    : null),
            scope: actionScope,
          ));
        }
        return decoratedPost;
      } else {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/posts',
          body: response.body,
          retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createCommunityPost failed: $e');
      rethrow;
    }
  }

  /// Update a community post
  /// PUT /api/community/posts/:id
  Future<void> updateCommunityPost({
    required String postId,
    required String content,
    required List<String> mediaUrls,
    List<String>? mediaCids,
    String? subjectType,
    String? subjectId,
    String? artworkId,
    bool includeSubject = false,
  }) async {
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}

      final shouldIncludeSubject = includeSubject ||
          subjectType != null ||
          subjectId != null ||
          artworkId != null;

      final response = await _put(
        Uri.parse('$baseUrl/api/community/posts/$postId'),
        headers: _getHeaders(),
        body: jsonEncode({
          'content': content,
          'mediaUrls': mediaUrls,
          if (mediaCids != null) 'mediaCids': mediaCids,
          if (shouldIncludeSubject) 'subjectType': subjectType?.trim(),
          if (shouldIncludeSubject) 'subjectId': subjectId?.trim(),
          if (shouldIncludeSubject) 'artworkId': artworkId?.trim(),
        }),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to update post: ${response.statusCode} - ${response.body}',
        );
      }
    } catch (_) {
      rethrow;
    }
  }

  /// Delete a community post
  /// DELETE /api/community/posts/:id
  Future<void> deleteCommunityPost(String postId) async {
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}

      final response = await _delete(
        Uri.parse('$baseUrl/api/community/posts/$postId'),
        headers: _getHeaders(),
      );

      // 200/202/204 all mean the server removed the post. Anything else is
      // surfaced with its status so callers can tell 401/403/404/409/5xx apart.
      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/posts/$postId',
          body: response.body,
        );
      }
    } catch (_) {
      rethrow;
    }
  }

  /// Like a post
  /// POST /api/community/posts/:id/like
  Future<int?> likePost(String postId) async {
    final result = await likePostWithResult(postId);
    return result.likeCount;
  }

  /// Like a post while retaining whether its write was accepted or only queued.
  /// Existing callers of [likePost] keep the optional-count result.
  Future<PostLikeMutationResult> likePostWithResult(String postId) async {
    try {
      final response = await _sendQueueablePublicAction(
        method: 'POST',
        path: '/api/community/posts/$postId/like',
        actionType: 'like',
        entityType: 'post',
        entityId: postId,
        isIdempotent: true,
      );
      if (response == null) {
        return const PostLikeMutationResult(pending: true);
      }
      if (!_isSuccessStatus(response.statusCode)) {
        return const PostLikeMutationResult();
      }
      return PostLikeMutationResult(
        accepted: true,
        likeCount: _extractIntFromResponse(
          response,
          const <String>['likesCount'],
        ),
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.likePost failed: $e');
      rethrow;
    }
  }

  /// Bookmark a public post
  /// POST /api/community/posts/:id/bookmark
  Future<void> bookmarkPost(String postId) async {
    try {
      await _sendQueueablePublicAction(
        method: 'POST',
        path: '/api/community/posts/$postId/bookmark',
        actionType: 'bookmark',
        entityType: 'post',
        entityId: postId,
        isIdempotent: true,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.bookmarkPost failed: $e');
      rethrow;
    }
  }

  /// Remove public post bookmark
  /// DELETE /api/community/posts/:id/bookmark
  Future<void> unbookmarkPost(String postId) async {
    try {
      await _sendQueueablePublicAction(
        method: 'DELETE',
        path: '/api/community/posts/$postId/bookmark',
        actionType: 'unbookmark',
        entityType: 'post',
        entityId: postId,
        isIdempotent: true,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unbookmarkPost failed: $e');
      rethrow;
    }
  }

  /// Share a post (increment share counter)
  /// POST /api/community/posts/:id/share
  /// Throws when the share is not counted (for example a 404 for a post the
  /// caller cannot see) so the caller can roll back its optimistic count.
  Future<void> sharePost(String postId) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/community/posts/$postId/share'),
        headers: _getHeaders(),
      );
      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/posts/$postId/share',
          body: response.body,
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.sharePost failed: $e');
      rethrow;
    }
  }

  /// Create a repost with optional comment
  /// POST /api/community/posts/repost
  Future<CommunityPost> createRepost({
    required String originalPostId,
    String? content,
  }) async {
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _post(
        Uri.parse('$baseUrl/api/community/posts/repost'),
        headers: _getHeaders(),
        body: jsonEncode({
          'originalPostId': originalPostId,
          if (content != null && content.isNotEmpty) 'content': content,
        }),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return _communityPostFromBackendJson(
          data['data'] as Map<String, dynamic>,
        );
      } else {
        throw Exception(
          'Failed to create repost: ${response.statusCode} - ${response.body}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createRepost failed: $e');
      rethrow;
    }
  }

  /// Load art-centric feed filtered by geolocation
  /// [onRawPageCount] receives the live page length before ID filtering.
  Future<List<CommunityPost>> getCommunityArtFeed({
    required double latitude,
    required double longitude,
    double radiusKm = 3,
    int limit = 20,
    int page = 1,
    String sort = 'hybrid',
    bool includeGeneral = false,
    void Function(int rawPageCount)? onRawPageCount,
  }) async {
    try {
      final params = <String, String>{
        'lat': latitude.toString(),
        'lng': longitude.toString(),
        'radiusKm': radiusKm.toStringAsFixed(2),
        'limit': limit.toString(),
        'page': page.toString(),
        'sort': sort.trim().toLowerCase(),
        // Also public posts that are not reviews, drops or events but sit in
        // the area. Servers that predate the flag ignore it.
        if (includeGeneral) 'includeGeneral': 'true',
      };
      final uri = Uri.parse(
        '$baseUrl/api/community/art-feed',
      ).replace(queryParameters: params);
      final data = await _readWithOptionalSession(
        (includeAuth) => _fetchJson(
          uri,
          includeAuth: includeAuth,
          allowOrbitFallback: false,
        ),
      );
      final posts = data['data'] as List<dynamic>? ?? <dynamic>[];
      onRawPageCount?.call(posts.length);
      return filterRowsWithNonEmptyStringIds(
        posts,
        'community art feed page $page',
      )
          .map(
            (json) =>
                _communityPostFromBackendJson(json as Map<String, dynamic>),
          )
          .toList();
    } catch (e) {
      final status = _tryParseRequestFailedStatus(e);
      // Older deployments may not implement /api/community/art-feed yet.
      // Treat as "feature unavailable" instead of a hard error.
      if (status == 404 || status == 501 || status == 503) {
        if (kDebugMode) {
          AppConfig.debugPrint(
            'BackendApiService: art feed unavailable (HTTP $status)',
          );
        }
        return <CommunityPost>[];
      }
      _debugLogThrottled(
        'get_community_art_feed:error',
        'BackendApiService: getCommunityArtFeed failed: $e',
      );
      rethrow;
    }
  }

  /// List community groups with pagination/search
  Future<List<CommunityGroupSummary>> listCommunityGroups({
    int page = 1,
    int limit = 20,
    String? search,
    void Function()? onDispatch,
  }) async {
    try {
      final queryParams = <String, String>{
        'page': page.toString(),
        'limit': limit.toString(),
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      };
      final uri = Uri.parse(
        '$baseUrl/api/groups',
      ).replace(queryParameters: queryParams);
      // Sent with the session token when one exists so isMember/isOwner are
      // answered for the caller; a guest request stays anonymous.
      final jsonData = await _fetchJson(
        uri,
        includeAuth: true,
        allowOrbitFallback: false,
        onDispatch: onDispatch,
      );
      final dynamic payload =
          jsonData['data'] ?? jsonData['groups'] ?? jsonData['results'];
      if (jsonData['success'] == false) {
        throw const FormatException('Group request failed');
      }
      final List<dynamic> rows;
      if (payload is List) {
        rows = payload;
      } else if (payload is Map<String, dynamic> && payload['data'] is List) {
        rows = payload['data'] as List<dynamic>;
      } else {
        throw const FormatException('Missing group list');
      }
      return rows
          .cast<Map<String, dynamic>>()
          .map(_communityGroupSummaryFromJson)
          .toList();
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.listCommunityGroups failed: $e');
      rethrow;
    }
  }

  /// Create a community group
  Future<CommunityGroupSummary?> createCommunityGroup({
    required String name,
    String? description,
    bool isPublic = true,
    String? coverImage,
  }) async {
    try {
      final body = {
        'name': name,
        if (description != null) 'description': description,
        'isPublic': isPublic,
        if (coverImage != null && coverImage.isNotEmpty)
          'coverImage': coverImage,
      };
      final response = await _post(
        Uri.parse('$baseUrl/api/groups'),
        headers: _getHeaders(),
        body: jsonEncode(body),
      );
      if (response.statusCode == 201 || response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final payload = decoded['data'] ?? decoded['group'] ?? decoded;
        if (payload is Map<String, dynamic>) {
          return _communityGroupSummaryFromJson(payload);
        }
        return null;
      }
      throw Exception('Failed to create group: ${response.statusCode}');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createCommunityGroup failed: $e');
      rethrow;
    }
  }

  /// Join a community group
  Future<CommunityGroupSummary?> joinCommunityGroup(String groupId) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/groups/$groupId/join'),
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final payload = decoded['data'];
        if (payload is Map<String, dynamic>) {
          return _communityGroupSummaryFromJson(payload);
        }
        return null;
      }
      throw Exception('Failed to join group: ${response.statusCode}');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.joinCommunityGroup failed: $e');
      rethrow;
    }
  }

  /// Leave a community group
  Future<CommunityGroupSummary?> leaveCommunityGroup(String groupId) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/groups/$groupId/leave'),
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final payload = decoded['data'];
        if (payload is Map<String, dynamic>) {
          return _communityGroupSummaryFromJson(payload);
        }
        return null;
      }
      throw Exception('Failed to leave group: ${response.statusCode}');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.leaveCommunityGroup failed: $e');
      rethrow;
    }
  }

  /// Fetch posts for a specific group
  /// [onRawPageCount] receives the live page length before ID filtering.
  Future<List<CommunityPost>> getGroupPosts(
    String groupId, {
    void Function()? onDispatch,
    int page = 1,
    int limit = 50,
    void Function(int rawPageCount)? onRawPageCount,
  }) async {
    try {
      final qp = {'page': page.toString(), 'limit': limit.toString()};
      final uri = Uri.parse(
        '$baseUrl/api/groups/$groupId/posts',
      ).replace(queryParameters: qp);
      final data = await _fetchJson(
        uri,
        includeAuth: true,
        onDispatch: onDispatch,
        allowOrbitFallback: false,
      );
      final posts = data['data'] as List<dynamic>? ?? <dynamic>[];
      onRawPageCount?.call(posts.length);
      return filterRowsWithNonEmptyStringIds(
        posts,
        'group posts page $page',
      )
          .map(
            (json) =>
                _communityPostFromBackendJson(json as Map<String, dynamic>),
          )
          .toList();
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getGroupPosts failed: $e');
      rethrow;
    }
  }

  /// Create a post inside a group
  Future<CommunityPost> createGroupPost(
    String groupId, {
    required String content,
    String? idempotencyKey,
    String? imageUrl,
    List<String>? mediaUrls,
    List<String>? mediaCids,
    String? artworkId,
    String? subjectType,
    String? subjectId,
    List<CommunitySubjectRef>? subjects,
    String? postType,
    String category = 'post',
    List<String>? tags,
    List<String>? mentions,
    CommunityLocation? location,
    String? locationName,
    double? locationLat,
    double? locationLng,
  }) async {
    final actionScope = AccountCacheScope.capture();
    _throwIfIpfsFallbackUnavailable('Posting');
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final aggregatedMedia = <String>[];
      if (imageUrl != null && imageUrl.isNotEmpty) {
        aggregatedMedia.add(imageUrl);
      }
      if (mediaUrls != null && mediaUrls.isNotEmpty) {
        aggregatedMedia.addAll(mediaUrls.where((url) => url.trim().isNotEmpty));
      }

      final body = _buildCommunityPostPayload(
        content: content,
        category: category,
        mediaUrls: aggregatedMedia.isEmpty ? null : aggregatedMedia,
        mediaCids: mediaCids,
        artworkId: artworkId,
        subjectType: subjectType,
        subjectId: subjectId,
        subjects: subjects,
        postType: postType,
        tags: tags,
        mentions: mentions,
        location: location,
        locationName: locationName,
        locationLat: locationLat,
        locationLng: locationLng,
      );

      body['idempotencyKey'] = idempotencyKey ?? TelemetryUuid.v4();
      final response = await _post(
        Uri.parse('$baseUrl/api/groups/$groupId/posts'),
        headers: _getHeaders(),
        body: jsonEncode(body),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final payload = decoded['data'] ?? decoded['post'] ?? decoded;
        if (payload is Map<String, dynamic>) {
          final created = _communityPostFromBackendJson(payload);
          final achievementResult =
              decoded is Map<String, dynamic> && decoded['achievements'] is Map
                  ? achievements_model.AchievementEventResult.fromJson(
                      decoded['achievements'] as Map<String, dynamic>,
                    )
                  : null;
          final decoratedPost = achievementResult == null
              ? created
              : created.copyWith(achievementResult: achievementResult);
          if (actionScope.isCurrent) {
            unawaited(UserActionLogger.logPostCreated(
              postId: decoratedPost.id,
              content: decoratedPost.content,
              mediaUrls: aggregatedMedia.isNotEmpty
                  ? aggregatedMedia
                  : (decoratedPost.imageUrl != null
                      ? <String>[decoratedPost.imageUrl!]
                      : null),
              scope: actionScope,
            ));
          }
          return decoratedPost;
        }
        throw Exception('Unexpected group post payload');
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: '/api/groups/$groupId/posts',
        body: response.body,
        retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createGroupPost failed: $e');
      rethrow;
    }
  }

  /// Resolve community post subject previews in a batch.
  /// POST /api/community/subjects/resolve
  Future<List<Map<String, dynamic>>> resolveCommunitySubjects({
    required List<Map<String, String>> subjects,
  }) async {
    if (subjects.isEmpty) return const <Map<String, dynamic>>[];
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/community/subjects/resolve'),
        headers: _getHeaders(includeAuth: false),
        body: jsonEncode({'subjects': subjects}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final list = (data['data'] ?? data['subjects'] ?? []) as List<dynamic>;
        return list.whereType<Map<String, dynamic>>().toList(growable: false);
      }
      throw Exception('Failed to resolve subjects: ${response.statusCode}');
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.resolveCommunitySubjects failed: $e',
      );
      return const <Map<String, dynamic>>[];
    }
  }

  /// Share a post via direct message
  /// POST /api/community/messages/share
  Future<void> sharePostViaDM({
    required String postId,
    required String recipientWallet,
    String? message,
  }) async {
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _post(
        Uri.parse('$baseUrl/api/community/messages/share'),
        headers: _getHeaders(),
        body: jsonEncode({
          'postId': postId,
          'recipientWallet': recipientWallet,
          if (message != null && message.isNotEmpty) 'message': message,
        }),
      );

      if (response.statusCode != 201 && response.statusCode != 200) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/messages/share',
          body: response.body,
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.sharePostViaDM failed: $e');
      rethrow;
    }
  }

  /// Share any entity via direct message.
  ///
  /// - Posts: uses the dedicated `postId` flow so chat UIs can render rich cards.
  /// - Other entities: sends a link + metadata (backend accepts `share` payload).
  Future<void> shareEntityViaDM({
    required String recipientWallet,
    required String message,
    required ShareTarget target,
    required String url,
  }) async {
    if (target.type == ShareEntityType.post) {
      await sharePostViaDM(
        postId: target.shareId,
        recipientWallet: recipientWallet,
        message: message,
      );
      return;
    }

    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _post(
        Uri.parse('$baseUrl/api/community/messages/share'),
        headers: _getHeaders(),
        body: jsonEncode({
          'recipientWallet': recipientWallet,
          if (message.isNotEmpty) 'message': message,
          'share': {
            'entityType': target.type.analyticsTargetType,
            'entityId': target.shareId,
            'url': url,
            if ((target.title ?? '').trim().isNotEmpty) 'title': target.title,
          },
        }),
      );

      if (response.statusCode != 201 && response.statusCode != 200) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/messages/share',
          body: response.body,
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.shareEntityViaDM failed: $e');
      rethrow;
    }
  }

  /// Get list of users who reposted a post
  /// GET /api/community/posts/:id/reposts
  Future<List<Map<String, dynamic>>> getPostReposts({
    required String postId,
    int page = 1,
    int limit = 50,
  }) async {
    try {
      final response = await _get(
        Uri.parse(
          '$baseUrl/api/community/posts/$postId/reposts?page=$page&limit=$limit',
        ),
        headers: _getHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final reposts = (data['data'] as List?) ?? [];
        return reposts.map((r) => r as Map<String, dynamic>).toList();
      } else {
        throw Exception('Failed to get reposts: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getPostReposts failed: $e');
      rethrow;
    }
  }

  /// Delete a repost (unrepost)
  /// DELETE /api/community/posts/:id/repost
  Future<void> deleteRepost(String repostId) async {
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _delete(
        Uri.parse('$baseUrl/api/community/posts/$repostId/repost'),
        headers: _getHeaders(),
        isIdempotent: true,
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to delete repost: ${response.statusCode} - ${response.body}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.deleteRepost failed: $e');
      rethrow;
    }
  }

  /// Track analytics event
  /// POST /api/community/analytics/event
  Future<void> trackAnalyticsEvent({
    required String eventType,
    String? postId,
    String? targetType,
    String? targetId,
    String? eventCategory,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/community/analytics/event'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
        body: jsonEncode({
          'eventType': eventType,
          if (postId != null) 'postId': postId,
          if (targetType != null) 'targetType': targetType,
          if (targetId != null) 'targetId': targetId,
          if (eventCategory != null) 'eventCategory': eventCategory,
          if (metadata != null) 'metadata': metadata,
        }),
      );

      if (response.statusCode != 200 && response.statusCode != 201) {
        AppConfig.debugPrint(
          'BackendApiService.trackAnalyticsEvent failed (${response.statusCode})',
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.trackAnalyticsEvent failed: $e');
      // Don't rethrow - analytics failures shouldn't break user experience
    }
  }

  /// Unlike a post
  /// DELETE /api/community/posts/:id/like
  Future<int?> unlikePost(String postId) async {
    try {
      final response = await _sendQueueablePublicAction(
        method: 'DELETE',
        path: '/api/community/posts/$postId/like',
        actionType: 'unlike',
        entityType: 'post',
        entityId: postId,
        isIdempotent: true,
      );
      if (response == null || !_isSuccessStatus(response.statusCode)) {
        return null;
      }
      return _extractIntFromResponse(response, const <String>['likesCount']);
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unlikePost failed: $e');
      rethrow;
    }
  }

  // Only decoding a 2xx acknowledgement is ambiguous. Preflight and
  // rejected requests keep their original error.
  Comment _commentAcknowledgement(http.Response response) {
    try {
      final parsed = jsonDecode(response.body) as Map<String, dynamic>;
      final row = parsed['comment'] ??
          parsed['data'] ??
          parsed['result'] ??
          parsed['payload'] ??
          parsed;
      return _commentFromBackendJson(row as Map<String, dynamic>);
    } catch (_) {
      throw const FormatException('Unreadable comment acknowledgement');
    }
  }

  /// Create a comment on a post
  /// POST /api/community/posts/:id/comments
  Future<Comment> createComment({
    required String postId,
    required String content,
    String? parentCommentId,
  }) async {
    _throwIfIpfsFallbackUnavailable('Comments');
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _post(
        Uri.parse('$baseUrl/api/community/posts/$postId/comments'),
        headers: _getHeaders(),
        body: jsonEncode({
          'content': content,
          if (parentCommentId != null) 'parentCommentId': parentCommentId,
        }),
      );

      if (_isSuccessStatus(response.statusCode)) {
        return _commentAcknowledgement(response);
      }
      throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/posts/$postId/comments',
          body: response.body);
    } catch (e) {
      if (kDebugMode) {
        AppConfig.debugPrint('BackendApiService.createComment failed: $e');
      }
      rethrow;
    }
  }

  /// Edit a comment on a post
  /// PATCH /api/community/comments/:id
  Future<Comment> editComment({
    required String commentId,
    required String content,
  }) async {
    _throwIfIpfsFallbackUnavailable('Comments');
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final uri = Uri.parse('$baseUrl/api/community/comments/$commentId');
      final response = await _patch(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({'content': content}),
      );

      if (_isSuccessStatus(response.statusCode)) {
        return _commentAcknowledgement(response);
      }

      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.editComment failed: $e');
      rethrow;
    }
  }

  /// Get comments for a post
  /// GET /api/community/posts/:id/comments
  Future<List<Comment>> getComments({
    required String postId,
    int page = 1,
    int limit = 50,
    bool allowSnapshot = true,
    void Function()? onSnapshot,
  }) async {
    try {
      return await _performPublicRead<List<Comment>>(
        allowSnapshot: allowSnapshot,
        liveRead: (candidateBaseUrl) async {
          final uri = _buildApiUri(
            candidateBaseUrl,
            '/api/community/posts/$postId/comments',
            queryParameters: <String, String>{
              'page': page.toString(),
              'limit': limit.toString(),
            },
          );
          final response = await _readWithOptionalSession((includeAuth) async {
            final response = await _request(
              'GET',
              uri,
              includeAuth: includeAuth,
              headers: _getHeaders(includeAuth: includeAuth),
              isIdempotent: true,
            );
            if (response.statusCode != 200) {
              throw BackendApiRequestException(
                statusCode: response.statusCode,
                path: uri.path,
                body: response.body,
              );
            }
            return response;
          });
          final parsed = jsonDecode(response.body);
          final raw =
              parsed is Map<String, dynamic> && parsed['success'] != false
                  ? parsed['comments'] ??
                      parsed['data'] ??
                      parsed['result'] ??
                      parsed['payload']
                  : null;
          // A malformed answer is not evidence that a deletion succeeded.
          if (raw is! List ||
              raw.any((row) =>
                  row is! Map<String, dynamic> ||
                  (row['id']?.toString().trim() ?? '').isEmpty)) {
            throw const FormatException('Invalid comment list');
          }
          return _nestComments(
            raw
                .whereType<Map<String, dynamic>>()
                .map(_commentFromBackendJson)
                .toList(growable: false),
          );
        },
        snapshotRead: () async {
          final comments = await _loadSnapshotDatasetMaps('comments');
          final matching = comments
              .where(
                (comment) =>
                    (comment['postId'] ?? comment['post_id'] ?? '')
                        .toString() ==
                    postId,
              )
              .map(_commentFromBackendJson)
              .toList(growable: false);
          if (page == 1 && matching.isEmpty) {
            throw const FormatException('No snapshot for this thread');
          }
          onSnapshot?.call();
          final start = ((page - 1) * limit).clamp(0, matching.length).toInt();
          final end = (start + limit).clamp(0, matching.length).toInt();
          return _nestComments(matching.sublist(start, end));
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getComments failed: $e');
      // Only a successful read can establish that there are no comments.
      rethrow;
    }
  }

  /// Delete a comment
  /// DELETE /api/community/comments/:id
  Future<void> deleteComment(String commentId) async {
    _throwIfIpfsFallbackUnavailable('Comments');
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _delete(
        Uri.parse('$baseUrl/api/community/comments/$commentId'),
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/comments/$commentId',
          body: response.body,
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.deleteComment failed: $e');
      rethrow;
    }
  }

  /// Like a comment
  /// POST /api/community/comments/:id/like
  @override
  Future<int?> likeComment(String commentId) async {
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _post(
        Uri.parse('$baseUrl/api/community/comments/$commentId/like'),
        headers: _getHeaders(),
        isIdempotent: true,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data is Map<String, dynamic> ? data['likesCount'] as int? : null;
      }
      throw Exception('Failed to like comment (${response.statusCode})');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.likeComment failed: $e');
      rethrow;
    }
  }

  /// Unlike a comment
  /// DELETE /api/community/comments/:id/like
  @override
  Future<int?> unlikeComment(String commentId) async {
    try {
      try {
        await _ensureAuthWithStoredWallet();
      } catch (_) {}
      final response = await _delete(
        Uri.parse('$baseUrl/api/community/comments/$commentId/like'),
        headers: _getHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data is Map<String, dynamic> ? data['likesCount'] as int? : null;
      }
      throw Exception('Failed to unlike comment (${response.statusCode})');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unlikeComment failed: $e');
      rethrow;
    }
  }

  /// Get users who liked a post
  Future<List<CommunityLikeUser>> getPostLikes(
    String postId, {
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final uri =
          Uri.parse('$baseUrl/api/community/posts/$postId/likes').replace(
        queryParameters: {
          'limit': limit.toString(),
          'offset': offset.toString(),
        },
      );

      return await _readWithOptionalSession((includeAuth) async {
        final response = await _get(
          uri,
          includeAuth: includeAuth,
          headers: _getHeaders(includeAuth: includeAuth),
        );
        if (response.statusCode == 200) {
          final payload = jsonDecode(response.body);
          if (payload is Map<String, dynamic> && payload['data'] is List) {
            final list = payload['data'] as List<dynamic>;
            return list
                .whereType<Map<String, dynamic>>()
                .map(_communityLikeUserFromBackendJson)
                .toList();
          }
          return <CommunityLikeUser>[];
        }
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: uri.path,
            body: response.body,
          );
        }
        throw Exception('Failed to fetch post likes (${response.statusCode})');
      });
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getPostLikes failed: $e');
      rethrow;
    }
  }

  /// Get users who liked a comment
  Future<List<CommunityLikeUser>> getCommentLikes(
    String commentId, {
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final uri =
          Uri.parse('$baseUrl/api/community/comments/$commentId/likes').replace(
        queryParameters: {
          'limit': limit.toString(),
          'offset': offset.toString(),
        },
      );

      return await _readWithOptionalSession((includeAuth) async {
        final response = await _get(
          uri,
          includeAuth: includeAuth,
          headers: _getHeaders(includeAuth: includeAuth),
        );
        if (response.statusCode == 200) {
          final payload = jsonDecode(response.body);
          if (payload is Map<String, dynamic> && payload['data'] is List) {
            final list = payload['data'] as List<dynamic>;
            return list
                .whereType<Map<String, dynamic>>()
                .map(_communityLikeUserFromBackendJson)
                .toList();
          }
          return <CommunityLikeUser>[];
        }
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: uri.path,
            body: response.body,
          );
        }
        throw Exception(
          'Failed to fetch comment likes (${response.statusCode})',
        );
      });
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getCommentLikes failed: $e');
      rethrow;
    }
  }

  // ==================== Follow Endpoints ====================

  FollowMutationRecord _followMutationRecordFromResponse(
    http.Response? response, {
    required bool fallbackIsFollowing,
    String? fallbackTargetWallet,
  }) {
    final decoded = _backendApiDecodeJsonMap(response?.body);
    final mutation = FollowMutationRecord.fromJson(
      decoded,
      fallbackIsFollowing: fallbackIsFollowing,
      fallbackTargetWallet: fallbackTargetWallet,
    );
    return mutation;
  }

  /// Follow a user
  /// POST /api/community/follow/:walletAddress
  Future<FollowMutationRecord?> followUserWithResponse(
    String walletAddress,
  ) async {
    final encoded = Uri.encodeComponent(walletAddress);
    final canonicalTarget = WalletUtils.canonical(walletAddress);
    try {
      final response = await _sendQueueablePublicAction(
        method: 'POST',
        path: '/api/community/follow/$encoded',
        actionType: 'follow',
        entityType: 'profile',
        entityId: walletAddress,
        isIdempotent: true,
      );
      if (response == null) {
        return FollowMutationRecord.fallback(
          isFollowing: true,
          targetWallet: canonicalTarget,
        );
      }
      if (!_isSuccessStatus(response.statusCode)) {
        // The signed-action transport may queue a transient response and
        // return its original HTTP response. Its body is not confirmation that
        // the follow was applied, even if it contains an `isFollowing` field.
        return FollowMutationRecord.fallback(
          isFollowing: false,
          targetWallet: canonicalTarget,
        );
      }
      final mutation = _followMutationRecordFromResponse(
        response,
        fallbackIsFollowing: true,
        fallbackTargetWallet: canonicalTarget,
      );
      if (mutation.success == false) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/follow/$encoded',
          body: response.body,
        );
      }
      return mutation;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.followUser failed: $e');
      rethrow;
    }
  }

  /// Follow a walletless or wallet-bound account by its canonical users.id.
  Future<FollowMutationRecord?> followAccountWithResponse(String userId) async {
    final targetId = userId.trim().toLowerCase();
    final encoded = Uri.encodeComponent(targetId);
    try {
      final response = await _sendQueueablePublicAction(
        method: 'POST',
        path: '/api/community/follow/account/$encoded',
        actionType: 'follow',
        entityType: 'profile',
        entityId: targetId,
        isIdempotent: true,
      );
      if (response == null || !_isSuccessStatus(response.statusCode)) {
        return FollowMutationRecord.fallback(isFollowing: false);
      }
      final mutation = _followMutationRecordFromResponse(
        response,
        fallbackIsFollowing: true,
      );
      if (mutation.success == false) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/follow/account/$encoded',
          body: response.body,
        );
      }
      return mutation;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.followAccount failed: $e');
      rethrow;
    }
  }

  Future<FollowMutationRecord?> unfollowAccountWithResponse(
    String userId,
  ) async {
    final targetId = userId.trim().toLowerCase();
    final encoded = Uri.encodeComponent(targetId);
    try {
      final response = await _sendQueueablePublicAction(
        method: 'DELETE',
        path: '/api/community/follow/account/$encoded',
        actionType: 'unfollow',
        entityType: 'profile',
        entityId: targetId,
        isIdempotent: true,
      );
      if (response == null || !_isSuccessStatus(response.statusCode)) {
        return FollowMutationRecord.fallback(isFollowing: true);
      }
      final mutation = _followMutationRecordFromResponse(
        response,
        fallbackIsFollowing: false,
      );
      if (mutation.success == false) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/follow/account/$encoded',
          body: response.body,
        );
      }
      return mutation;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unfollowAccount failed: $e');
      rethrow;
    }
  }

  @override
  Future<void> followUser(String walletAddress) async {
    await followUserWithResponse(walletAddress);
  }

  /// Unfollow a user
  /// DELETE /api/community/follow/:walletAddress
  Future<FollowMutationRecord?> unfollowUserWithResponse(
    String walletAddress,
  ) async {
    final encoded = Uri.encodeComponent(walletAddress);
    final canonicalTarget = WalletUtils.canonical(walletAddress);
    try {
      final response = await _sendQueueablePublicAction(
        method: 'DELETE',
        path: '/api/community/follow/$encoded',
        actionType: 'unfollow',
        entityType: 'profile',
        entityId: walletAddress,
        isIdempotent: true,
      );
      if (response == null) {
        return FollowMutationRecord.fallback(
          isFollowing: false,
          targetWallet: canonicalTarget,
        );
      }
      if (!_isSuccessStatus(response.statusCode)) {
        return FollowMutationRecord.fallback(
          isFollowing: true,
          targetWallet: canonicalTarget,
        );
      }
      final mutation = _followMutationRecordFromResponse(
        response,
        fallbackIsFollowing: false,
        fallbackTargetWallet: canonicalTarget,
      );
      if (mutation.success == false) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: '/api/community/follow/$encoded',
          body: response.body,
        );
      }
      return mutation;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unfollowUser failed: $e');
      rethrow;
    }
  }

  @override
  Future<void> unfollowUser(String walletAddress) async {
    await unfollowUserWithResponse(walletAddress);
  }

  Map<String, dynamic> _accountBlockResponse(
    http.Response response, {
    required String path,
  }) {
    final payload = _decodeResponseMap(response);
    if (!_isSuccessStatus(response.statusCode) || payload?['success'] != true) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    }
    return payload!;
  }

  /// Reads the signed-in account's block list.
  Future<Map<String, dynamic>> getAccountBlocks({
    required int limit,
    required int offset,
  }) async {
    final uri = Uri.parse('$baseUrl/api/blocks?limit=$limit&offset=$offset');
    final response = await _get(uri);
    return _accountBlockResponse(response, path: uri.path);
  }

  /// Blocks one active account, named by its id or its wallet.
  Future<Map<String, dynamic>> createAccountBlock(String reference) async {
    const path = '/api/blocks';
    final name =
        WalletUtils.isAccountUuid(reference) ? 'userId' : 'walletAddress';
    final response = await _post(
      Uri.parse('$baseUrl$path'),
      body: jsonEncode(<String, String>{name: reference}),
      isIdempotent: true,
    );
    return _accountBlockResponse(response, path: path);
  }

  /// Imports the signed-in account's previously local blocks.
  Future<Map<String, dynamic>> importAccountBlocks(List<String> entries) async {
    const path = '/api/blocks/import';
    final response = await _post(
      Uri.parse('$baseUrl$path'),
      body: jsonEncode(<String, Object>{'entries': entries}),
      isIdempotent: true,
    );
    return _accountBlockResponse(response, path: path);
  }

  /// Removes one block from the signed-in account's list.
  Future<void> deleteAccountBlock(String reference) async {
    final path = '/api/blocks/${Uri.encodeComponent(reference)}';
    final response = await _delete(
      Uri.parse('$baseUrl$path'),
      isIdempotent: true,
    );
    _accountBlockResponse(response, path: path);
  }

  /// Get user's followers
  /// GET /api/community/followers/:walletAddress
  Future<List<Map<String, dynamic>>> getFollowers({
    required String walletAddress,
    int page = 1,
    int limit = 50,
  }) {
    final int safeLimit = limit.clamp(1, 200).toInt();
    final int safePage = page.clamp(1, 1000000).toInt();
    final int offset = (safePage - 1) * safeLimit;
    final encoded = Uri.encodeComponent(walletAddress);
    final uri = Uri.parse(
      '$baseUrl/api/community/followers/$encoded',
    ).replace(queryParameters: <String, String>{
      'limit': safeLimit.toString(),
      'offset': offset.toString(),
    });
    return _singleFlightCommunityPeopleRead(uri, 'followers');
  }

  /// Get users that a user is following
  /// GET /api/community/following/:walletAddress
  /// The signed-in account's own data as one JSON document (F03). The server
  /// scopes it to the verified account; nothing here selects whose data it is.
  Future<List<int>> fetchAccountDataExport() async {
    final uri = Uri.parse('$baseUrl/api/account/data-export');
    final response = await _get(
      uri,
      includeAuth: true,
      headers: _getHeaders(includeAuth: true),
      timeout: const Duration(seconds: 60),
    );
    if (response.statusCode == 200) return response.bodyBytes;
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
      retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
    );
  }

  Future<List<Map<String, dynamic>>> getFollowing({
    required String walletAddress,
    int page = 1,
    int limit = 50,
  }) {
    final int safeLimit = limit.clamp(1, 200).toInt();
    final int safePage = page.clamp(1, 1000000).toInt();
    final int offset = (safePage - 1) * safeLimit;
    final encoded = Uri.encodeComponent(walletAddress);
    final uri = Uri.parse(
      '$baseUrl/api/community/following/$encoded',
    ).replace(queryParameters: <String, String>{
      'limit': safeLimit.toString(),
      'offset': offset.toString(),
    });
    return _singleFlightCommunityPeopleRead(uri, 'following');
  }

  Future<List<Map<String, dynamic>>> _singleFlightCommunityPeopleRead(
    Uri uri,
    String kind,
  ) {
    final scope = AccountCacheScope.capture();
    final key =
        '${scope.account.length}:${scope.account}:${scope.generation}:$uri';
    final pending = _pendingCommunityPeopleReads[key];
    if (pending != null) return pending;
    final future = _readCommunityPeoplePage(uri, kind, scope);
    _pendingCommunityPeopleReads[key] = future;
    return future.whenComplete(() {
      if (identical(_pendingCommunityPeopleReads[key], future)) {
        _pendingCommunityPeopleReads.remove(key);
      }
    });
  }

  Future<List<Map<String, dynamic>>> _readCommunityPeoplePage(
    Uri uri,
    String kind,
    AccountCacheScope scope,
  ) async {
    try {
      final payload = await _readWithOptionalSession(
        (includeAuth) => _fetchJson(
          uri,
          includeAuth: includeAuth,
          allowOrbitFallback: false,
        ),
      );
      if (!scope.isCurrent) throw StateError('Authentication session changed');
      final raw = payload['data'] ??
          payload[kind] ??
          payload['result'] ??
          payload['payload'] ??
          const <dynamic>[];
      return raw is List
          ? raw.whereType<Map<String, dynamic>>().toList()
          : <Map<String, dynamic>>[];
    } catch (error) {
      AppConfig.debugPrint('BackendApiService.get$kind failed: $error');
      rethrow;
    }
  }

  /// Check if current user is following a user
  /// GET /api/community/follow/:walletAddress/status
  @override
  Future<bool> isFollowing(String walletAddress) async =>
      await isFollowingAuthoritatively(walletAddress) ?? false;

  /// Reads a relationship status for reconciliation. A guest or an
  /// undecodable 200 is unknown, while transport and server failures retain
  /// their exception behavior. [isFollowing] keeps its existing guest=false
  /// contract for ordinary callers.
  Future<bool?> isFollowingAuthoritatively(String walletAddress) async {
    if (walletAddress.trim().isEmpty) return null;
    final encoded = Uri.encodeComponent(walletAddress);
    try {
      await ensureAuthLoaded();
      if (!hasAuthSession) return null;
      final uri = Uri.parse('$baseUrl/api/community/follow/$encoded/status');
      final response = await _get(uri, headers: _getHeaders());

      if (response.statusCode == 200) {
        final decoded = _backendApiDecodeJsonMap(response.body);
        if (decoded == null) {
          final normalized = response.body.trim().toLowerCase();
          if (normalized == 'true') return true;
          if (normalized == 'false') return false;
          return null;
        }
        for (final candidate in _backendApiFollowMutationCandidates(decoded)) {
          final state = _backendApiParseFollowBool(
            candidate['isFollowing'] ??
                candidate['is_following'] ??
                candidate['following'] ??
                candidate['followed'] ??
                candidate['followingState'] ??
                candidate['followState'],
          );
          if (state != null) return state;
        }
        return null;
      }

      if (response.statusCode == 404) {
        throw Exception('User not found when checking follow status');
      }

      throw Exception('Failed to check follow status (${response.statusCode})');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.isFollowing failed: $e');
      rethrow;
    }
  }

  /// Account-id follow state for walletless public profiles (not part of
  /// [ProfileBackendApi], so existing fakes of that interface stay valid).
  Future<bool> isFollowingAccount(String userId) async =>
      await isFollowingAccountAuthoritatively(userId) ?? false;

  Future<bool?> isFollowingAccountAuthoritatively(String userId) async {
    final targetId = userId.trim().toLowerCase();
    if (targetId.isEmpty) return null;
    await ensureAuthLoaded();
    if (!hasAuthSession) return null;
    final uri = Uri.parse(
      '$baseUrl/api/community/follow/account/${Uri.encodeComponent(targetId)}/status',
    );
    final response = await _get(uri, headers: _getHeaders());
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: '/api/community/follow/account/$targetId/status',
        body: response.body,
      );
    }
    final decoded = _backendApiDecodeJsonMap(response.body);
    if (decoded == null) return null;
    for (final candidate in _backendApiFollowMutationCandidates(decoded)) {
      final state = _backendApiParseFollowBool(
        candidate['isFollowing'] ??
            candidate['is_following'] ??
            candidate['following'] ??
            candidate['followed'] ??
            candidate['followingState'] ??
            candidate['followState'],
      );
      if (state != null) return state;
    }
    return null;
  }

  // ==================== Reports / Moderation ====================

  /// Submit a user-generated report.
  /// POST /api/reports
  Future<Map<String, dynamic>> submitReport({
    required String targetType,
    String? targetId,
    String? targetTextId,
    required String reason,
    String? details,
    String? reasonCode,
    bool goodFaithStatement = false,
    String? contactEmail,
  }) async {
    try {
      await _ensureAuthBeforeWrite();

      final payload = <String, dynamic>{
        'targetType': targetType.trim(),
        'reason': reason.trim(),
      };

      final normalizedReasonCode = (reasonCode ?? '').trim();
      if (normalizedReasonCode.isNotEmpty) {
        payload['reasonCode'] = normalizedReasonCode;
      }
      if (goodFaithStatement) payload['goodFaithStatement'] = true;
      final normalizedContactEmail = (contactEmail ?? '').trim();
      if (normalizedContactEmail.isNotEmpty) {
        payload['contactEmail'] = normalizedContactEmail;
      }

      final normalizedTargetId = (targetId ?? '').trim();
      if (normalizedTargetId.isNotEmpty) {
        payload['targetId'] = normalizedTargetId;
      }

      final normalizedTargetTextId = (targetTextId ?? '').trim();
      if (normalizedTargetTextId.isNotEmpty) {
        payload['targetTextId'] = normalizedTargetTextId;
      }

      final normalizedDetails = (details ?? '').trim();
      if (normalizedDetails.isNotEmpty) {
        payload['details'] = normalizedDetails;
      }

      final response = await _post(
        Uri.parse('$baseUrl/api/reports'),
        headers: _getHeaders(),
        body: jsonEncode(payload),
        isIdempotent: false,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final data = decoded['data'];
          if (data is Map<String, dynamic>) {
            return data;
          }
          return <String, dynamic>{};
        }
        return <String, dynamic>{};
      }

      final body =
          response.body.isNotEmpty ? response.body : 'No response body';
      throw Exception(
        'Failed to submit report (${response.statusCode}): $body',
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.submitReport failed: $e');
      rethrow;
    }
  }

  /// The signed-in account's own reports with the recorded decision and its
  /// reasons. GET /api/reports/mine
  Future<List<Map<String, dynamic>>> getMyReports() =>
      _getModerationList('/api/reports/mine');

  /// Decisions that affect the signed-in account's own content, with the
  /// statement of reasons written for them. GET /api/reports/decisions-about-me
  Future<List<Map<String, dynamic>>> getDecisionsAboutMe() =>
      _getModerationList('/api/reports/decisions-about-me');

  Future<List<Map<String, dynamic>>> _getModerationList(String path) async {
    await _ensureAuthBeforeRequest();
    final uri = Uri.parse('$baseUrl$path');
    final response = await _get(
      uri,
      includeAuth: true,
      headers: _getHeaders(includeAuth: true),
    );
    if (response.statusCode != 200) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
      );
    }
    final decoded = jsonDecode(response.body);
    final data = decoded is Map<String, dynamic> ? decoded['data'] : null;
    if (data is! List) return <Map<String, dynamic>>[];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  /// The reporter asks for a decision on their report to be looked at again.
  /// POST /api/reports/:id/reconsideration
  Future<void> requestReportReconsideration(String reportId, {String? note}) =>
      _postModerationRequest('/api/reports/$reportId/reconsideration', note);

  /// The affected person appeals a decision about their content or account.
  /// POST /api/reports/:id/appeal
  Future<void> appealModerationDecision(
    String reportId, {
    required String note,
  }) =>
      _postModerationRequest('/api/reports/$reportId/appeal', note);

  Future<void> _postModerationRequest(String path, String? note) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl$path');
    final trimmed = (note ?? '').trim();
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode(<String, dynamic>{
        if (trimmed.isNotEmpty) 'note': trimmed,
      }),
      isIdempotent: false,
    );
    if (response.statusCode == 200 || response.statusCode == 201) return;
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
    );
  }

  /// Create a support or bug ticket for the signed-in account.
  /// POST /api/support/tickets (Support Center contract, requester endpoint 1)
  ///
  /// [kind] is `support` (default) or `bug`; any other value is sent as
  /// `support`. Failures throw [BackendApiRequestException] carrying the HTTP
  /// status so the Support Center can map 400/401/403/429 to copy.
  Future<Map<String, dynamic>> createSupportTicket({
    required String subject,
    required String message,
    String kind = 'support',
  }) async {
    const path = '/api/support/tickets';
    try {
      final response = await _post(
        Uri.parse('$baseUrl$path'),
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{
          'subject': subject.trim(),
          'message': message.trim(),
          'kind': kind == 'bug' ? 'bug' : 'support',
        }),
        // The contract has no idempotency key: a create that the primary
        // stored but answered with a 5xx or lost must not be sent again to
        // another origin, which would open a duplicate request.
        isIdempotent: false,
      );
      return _asSupportMap(_supportEnvelopeData(response, path: path), path);
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createSupportTicket failed: $e');
      rethrow;
    }
  }

  /// The signed-in account's support requests, newest update first.
  /// GET /api/support/tickets (requester endpoint 2)
  Future<List<Map<String, dynamic>>> getMySupportTickets() async {
    const path = '/api/support/tickets';
    final response = await _get(
      Uri.parse('$baseUrl$path'),
      headers: _getHeaders(),
    );
    final data = _supportEnvelopeData(response, path: path);
    if (data is! List) {
      throw FormatException('Unexpected support response shape for $path');
    }
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  /// One support request with its full `messages` conversation (ascending).
  /// GET /api/support/tickets/:id (requester endpoint 3)
  Future<Map<String, dynamic>> getMySupportTicket(String id) async {
    const path = '/api/support/tickets/:id';
    final response = await _get(
      Uri.parse('$baseUrl/api/support/tickets/${Uri.encodeComponent(id)}'),
      headers: _getHeaders(),
    );
    return _asSupportMap(_supportEnvelopeData(response, path: path), path);
  }

  /// Adds a requester reply; the ticket becomes `open` again.
  /// POST /api/support/tickets/:id/replies (requester endpoint 4)
  ///
  /// Returns the created message. A closed ticket fails with status 409.
  Future<Map<String, dynamic>> replyToSupportTicket(
    String id,
    String message,
  ) async {
    const path = '/api/support/tickets/:id/replies';
    final response = await _post(
      Uri.parse(
        '$baseUrl/api/support/tickets/${Uri.encodeComponent(id)}/replies',
      ),
      headers: _getHeaders(),
      body: jsonEncode(<String, dynamic>{'message': message.trim()}),
      // A reply is appended on every successful POST and the contract has no
      // idempotency key, so it is never resent to another origin. The caller
      // reloads the ticket to show what the server actually stored.
      isIdempotent: false,
    );
    return _asSupportMap(_supportEnvelopeData(response, path: path), path);
  }

  /// Unwraps the `{ success, data }` envelope. Non-2xx responses become
  /// [BackendApiRequestException] with the parsed `Retry-After` delay.
  Object? _supportEnvelopeData(http.Response response, {required String path}) {
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
        retryAfter: parseHttpRetryAfter(response.headers['retry-after']),
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is Map && decoded.containsKey('data')) {
      return decoded['data'];
    }
    throw FormatException('Unexpected support response shape for $path');
  }

  Map<String, dynamic> _asSupportMap(Object? data, String path) {
    if (data is! Map) {
      throw FormatException('Unexpected support response shape for $path');
    }
    return Map<String, dynamic>.from(data);
  }

  // ==================== Achievement Endpoints ====================

  /// Get user achievements
  /// Get user's unlocked achievements and progress
  /// GET /api/achievements/user/:walletAddress
  Future<Map<String, dynamic>> getUserAchievements(String walletAddress) async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/achievements/user/$walletAddress'),
        headers: _getHeaders(),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw Exception(
          'Failed to get user achievements: ${response.statusCode}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getUserAchievements failed: $e');
      return {
        'success': false,
        'unlocked': [],
        'progress': [],
        'totalTokens': 0,
      };
    }
  }

  Future<Map<String, dynamic>> getPublicUserAchievements(
    String walletAddress,
  ) async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/achievements/users/$walletAddress'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw Exception(
        'Failed to get public user achievements: ${response.statusCode}',
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getPublicUserAchievements failed: $e',
      );
      return {
        'success': false,
        'definitions': [],
        'unlocked': [],
        'progress': [],
        'totalKub8Earned': 0,
      };
    }
  }

  Future<Map<String, dynamic>> getMyAchievements() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/achievements/me'),
        headers: _getHeaders(),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw Exception('Failed to get achievements: ${response.statusCode}');
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getMyAchievements failed: $e');
      return {
        'success': false,
        'definitions': [],
        'progress': [],
        'unlocked': [],
        'totalKub8Earned': 0,
      };
    }
  }

  Future<Map<String, dynamic>> recordAchievementEvent({
    required String eventType,
    required String subjectType,
    required String subjectId,
    required String idempotencyKey,
    Map<String, dynamic>? metadata,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/api/achievements/events'),
      headers: _getHeaders(),
      body: jsonEncode({
        'eventType': eventType,
        'subjectType': subjectType,
        'subjectId': subjectId,
        'idempotencyKey': idempotencyKey,
        if (metadata != null) 'metadata': metadata,
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(
      'Failed to record achievement event: ${response.statusCode}',
    );
  }

  /// Unlock an achievement
  /// POST /api/achievements/unlock
  Future<Map<String, dynamic>> unlockAchievement({
    required String achievementType,
    Map<String, dynamic>? data,
  }) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/achievements/unlock'),
        headers: _getHeaders(),
        body: jsonEncode({
          'achievementType': achievementType,
          if (data != null) 'data': data,
        }),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw Exception('Failed to unlock achievement: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.unlockAchievement failed: $e');
      rethrow;
    }
  }

  // ==================== DAO Endpoints (Provisional) ====================

  /// List DAO proposals
  /// GET /api/dao/proposals
  Future<List<Map<String, dynamic>>> getDAOProposals({
    int limit = 50,
    int offset = 0,
    String? status,
  }) =>
      _backendApiGetDAOProposals(
        this,
        limit: limit,
        offset: offset,
        status: status,
      );

  /// Create a DAO proposal
  /// POST /api/dao/proposals
  Future<Map<String, dynamic>?> createDAOProposal({
    required Map<String, dynamic> envelope,
  }) =>
      _backendApiCreateDAOProposal(this, envelope: envelope);

  /// List votes for a proposal or all votes
  /// GET /api/dao/proposals/:id/votes or /api/dao/votes
  Future<List<Map<String, dynamic>>> getDAOVotes({
    String? proposalId,
    int limit = 100,
    int offset = 0,
  }) =>
      _backendApiGetDAOVotes(
        this,
        proposalId: proposalId,
        limit: limit,
        offset: offset,
      );

  /// Submit a DAO vote
  /// POST /api/dao/proposals/:id/votes
  Future<Map<String, dynamic>?> submitDAOVote({
    required String proposalId,
    required Map<String, dynamic> envelope,
  }) =>
      _backendApiSubmitDAOVote(
        this,
        proposalId: proposalId,
        envelope: envelope,
      );

  /// List DAO delegates
  /// GET /api/dao/delegates
  Future<List<Map<String, dynamic>>> getDAODelegates() =>
      _backendApiGetDAODelegates(this);

  /// Delegate voting power
  /// POST /api/dao/delegations
  Future<Map<String, dynamic>?> delegateVotingPower({
    required String delegateId,
    required Map<String, dynamic> envelope,
  }) =>
      _backendApiDelegateVotingPower(
        this,
        delegateId: delegateId,
        envelope: envelope,
      );

  /// List DAO treasury/governance transactions
  /// GET /api/dao/transactions
  Future<List<Map<String, dynamic>>> getDAOTransactions() =>
      _backendApiGetDAOTransactions(this);

  /// Submit a DAO review/application
  /// POST /api/dao/reviews
  // ==================== Institution & Events (Provisional) ====================

  /// List institutions
  /// GET /api/institutions
  ///
  /// [search] filters public listings by name (the backend escapes wildcards
  /// and bounds the length).
  Future<List<Map<String, dynamic>>> listInstitutions({
    int limit = 50,
    int offset = 0,
    String? search,
  }) async {
    try {
      final term = search?.trim() ?? '';
      final uri = Uri.parse('$baseUrl/api/institutions').replace(
        queryParameters: {
          'limit': '$limit',
          'offset': '$offset',
          if (term.isNotEmpty) 'search': term,
        },
      );
      final response = await _get(
        uri,
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );

      if (response.statusCode == 200) {
        _institutionsApiAvailable = true;
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final list = (data['institutions'] ?? data['data'] ?? []) as List;
        return List<Map<String, dynamic>>.from(list);
      } else if (response.statusCode == 404 || response.statusCode == 400) {
        // Some deployments do not expose these provisional endpoints.
        _institutionsApiAvailable = null;
        return [];
      } else {
        throw Exception('Failed to list institutions: ${response.statusCode}');
      }
    } catch (e) {
      // Treat missing/unstable endpoints as optional; avoid noisy logs in release builds.
      AppConfig.debugPrint('BackendApiService.listInstitutions failed: $e');
      return [];
    }
  }

  /// Get institution by id
  /// GET /api/institutions/:id
  ///
  /// Returns null only when the API answers 404. Other failures throw.
  Future<Map<String, dynamic>?> getInstitution(String id) async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/institutions/$id'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return (data['institution'] ?? data['data']) as Map<String, dynamic>;
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw Exception('Failed to get institution: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getInstitution failed: $e');
      // Only the API's 404 above means "not found". Any other failure is
      // surfaced so the screen can offer a retry instead of claiming the
      // institution does not exist.
      rethrow;
    }
  }

  /// Signed-out programme for a public institution. A disabled or missing
  /// public route returns null. A successful empty programme returns a page.
  Future<({List<KubusEvent> events, int? nextOffset})?>
      listInstitutionProgramme(
    String institutionId, {
    int offset = 0,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/api/institutions/${Uri.encodeComponent(institutionId)}/events',
    ).replace(queryParameters: {
      'period': 'upcoming',
      'offset': '$offset',
    });
    final response = await _get(
      uri,
      includeAuth: false,
      headers: _getHeaders(includeAuth: false),
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw StateError('Institution programme HTTP ${response.statusCode}');
    }

    final payload = jsonDecode(response.body);
    if (payload is! Map<String, dynamic> ||
        payload['success'] != true ||
        payload['events'] is! List ||
        payload['pagination'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid institution programme');
    }
    final rows = payload['events'] as List;
    final pagination = payload['pagination'] as Map<String, dynamic>;
    final events = rows
        .whereType<Map<String, dynamic>>()
        .map(KubusEvent.fromJson)
        .where((event) => event.id.isNotEmpty && event.isPublished)
        .toList(growable: false);
    return (
      events: events,
      nextOffset: pagination['hasMore'] == true && rows.isNotEmpty
          ? offset + rows.length
          : null,
    );
  }

  /// Whether this backend currently accepts institution claim requests.
  ///
  /// The backend switches claims on with `FEATURE_ENABLE_INSTITUTION_CLAIMS`
  /// and applies that gate before it asks who the caller is, so an anonymous
  /// `GET /api/institutions/claims/mine` answers 503 while claims are off and
  /// 401 while they are on. The app reads that instead of a build-time guess,
  /// so the claim action appears the moment an operator enables the feature.
  ///
  /// Returns true for a definite "on" (200/401/403), false for a definite
  /// "off" (503, or 404 on a backend that predates the feature) and null when
  /// the answer is unknown (network failure, gateway error). Callers offer the
  /// claim action only on true and say nothing on null, so an outage is never
  /// reported as "claims are closed" and nothing is advertised on a guess.
  Future<bool?> institutionClaimsAvailable() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/institutions/claims/mine'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
        timeout: const Duration(seconds: 8),
      );
      final code = response.statusCode;
      if (code == 200 || code == 401 || code == 403) return true;
      if (code == 503 || code == 404) return false;
      return null;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.institutionClaimsAvailable failed: $e',
      );
      return null;
    }
  }

  /// Ask to claim an imported institution profile.
  /// POST /api/institutions/:id/claims (signed-in account; the backend allows
  /// one open request per account and institution and answers 409 otherwise).
  ///
  /// [message] reaches the reviewing administrator. [evidenceUrl], when given,
  /// is sent as a `document_url` evidence item that the reviewer checks.
  Future<InstitutionClaimSummary> submitInstitutionClaim({
    required String institutionId,
    required String message,
    String? claimantTitle,
    String? evidenceUrl,
  }) async {
    _throwIfIpfsFallbackUnavailable('Institution claims');

    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse(
        '$baseUrl/api/institutions/${Uri.encodeComponent(institutionId)}/claims',
      );
      final title = claimantTitle?.trim() ?? '';
      final evidence = evidenceUrl?.trim() ?? '';
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{
          'kind': 'claim',
          'requestedRole': 'owner',
          if (title.isNotEmpty) 'claimantTitle': title,
          'message': message.trim(),
          if (evidence.isNotEmpty)
            'evidence': <Map<String, String>>[
              <String, String>{'type': 'document_url', 'value': evidence},
            ],
        }),
        timeout: const Duration(seconds: 20),
      );

      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      final decoded = _decodeResponseMap(response);
      final data = decoded?['data'];
      final claim = InstitutionClaimSummary.tryParse(
        data is Map ? (data['claim'] ?? data) : decoded?['claim'],
      );
      if (claim == null) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      return claim;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.submitInstitutionClaim failed: $e',
      );
      rethrow;
    }
  }

  /// The signed-in account's own claim requests (newest first).
  /// GET /api/institutions/claims/mine
  Future<List<InstitutionClaimSummary>> getMyInstitutionClaims() async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/institutions/claims/mine');
      final response = await _get(uri, headers: _getHeaders());
      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = _decodeResponseMap(response);
      final data = decoded?['data'];
      final raw = data is Map ? data['claims'] : decoded?['claims'];
      if (raw is! List) return const <InstitutionClaimSummary>[];
      return raw
          .map(InstitutionClaimSummary.tryParse)
          .whereType<InstitutionClaimSummary>()
          .toList(growable: false);
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getMyInstitutionClaims failed: $e',
      );
      rethrow;
    }
  }

  /// Apply for artist review as a signed-in account. No wallet signature is
  /// needed; the backend keys the application to the account token.
  /// POST /api/dao/artist-applications (201 with the new application).
  ///
  /// Throws [BackendApiRequestException] on 400 (invalid fields), 401 (no
  /// account), 409 (an artist role or an open application already exists).
  Future<ArtistApplicationSummary> submitArtistApplication({
    required String portfolioUrl,
    required String medium,
    required String statement,
  }) async {
    _throwIfIpfsFallbackUnavailable('Artist applications');

    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/dao/artist-applications');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{
          'portfolioUrl': portfolioUrl.trim(),
          'medium': medium.trim(),
          'statement': statement.trim(),
        }),
        timeout: const Duration(seconds: 20),
      );

      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      final decoded = _decodeResponseMap(response);
      final application = ArtistApplicationSummary.tryParse(
        decoded?['data'] ?? decoded,
      );
      if (application == null) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      return application;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.submitArtistApplication failed: $e',
      );
      rethrow;
    }
  }

  /// The signed-in account's own artist application, or null when the account
  /// has never applied. GET /api/dao/artist-applications/mine
  ///
  /// The backend answers 404 with `error: 'Artist application not found'` for
  /// "no application yet"; that is a normal answer and returns null. Any other
  /// non-success status, including a 404 from a backend that predates the
  /// route, throws [BackendApiRequestException] so the caller can show an
  /// "unavailable right now" state.
  Future<ArtistApplicationSummary?> getMyArtistApplication() async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/dao/artist-applications/mine');
      final response = await _get(uri, headers: _getHeaders());
      if (response.statusCode == 404 &&
          _isNoArtistApplicationBody(response.body)) {
        return null;
      }
      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = _decodeResponseMap(response);
      return ArtistApplicationSummary.tryParse(decoded?['data'] ?? decoded);
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getMyArtistApplication failed: $e',
      );
      rethrow;
    }
  }

  /// Everything the server says the signed-in account may do: artist
  /// standing, institution memberships with their permissions, open claims
  /// and presence requests. GET /api/verification/me
  ///
  /// This is the only source the app uses to unlock the Artist Studio or the
  /// Institution Hub. Throws [BackendApiRequestException] on any non-success
  /// status so callers can show an "unavailable right now" state instead of
  /// guessing.
  Future<AccountVerificationState> getAccountVerification() async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/verification/me');
      final response = await _get(uri, headers: _getHeaders());
      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = _decodeResponseMap(response);
      final state = AccountVerificationState.tryParse(
        decoded?['data'] ?? decoded,
      );
      if (state == null) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      return state;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getAccountVerification failed: $e',
      );
      rethrow;
    }
  }

  /// Ask for a NEW institutional presence when no listing exists to claim.
  /// POST /api/institutions/presence-requests (201). Nothing exists until an
  /// administrator approves; approval makes the requester the owner.
  ///
  /// A 409 with `error: possible_duplicate` carries `candidates` (existing
  /// public listings). Resend with [confirmNotDuplicate] once the person has
  /// looked at them and still needs a new presence.
  Future<InstitutionPresenceRequestSummary> submitInstitutionPresenceRequest({
    required String name,
    required String kind,
    required String message,
    String? website,
    String? location,
    String? requesterTitle,
    String? contactEmail,
    String? evidenceUrl,
    bool confirmNotDuplicate = false,
  }) async {
    _throwIfIpfsFallbackUnavailable('Institution applications');

    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/institutions/presence-requests');
      String? clean(String? value) {
        final trimmed = value?.trim() ?? '';
        return trimmed.isEmpty ? null : trimmed;
      }

      final evidence = clean(evidenceUrl);
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{
          'name': name.trim(),
          'kind': kind,
          'message': message.trim(),
          if (clean(website) != null) 'website': clean(website),
          if (clean(location) != null) 'location': clean(location),
          if (clean(requesterTitle) != null)
            'requesterTitle': clean(requesterTitle),
          if (clean(contactEmail) != null) 'contactEmail': clean(contactEmail),
          if (evidence != null)
            'evidence': <Map<String, String>>[
              <String, String>{'type': 'document_url', 'value': evidence},
            ],
          if (confirmNotDuplicate) 'confirmNotDuplicate': true,
        }),
        timeout: const Duration(seconds: 20),
      );

      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }

      final decoded = _decodeResponseMap(response);
      final data = decoded?['data'];
      final request = InstitutionPresenceRequestSummary.tryParse(
        data is Map ? data['request'] : null,
      );
      if (request == null) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      return request;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.submitInstitutionPresenceRequest failed: $e',
      );
      rethrow;
    }
  }

  /// Withdraw the signed-in account's own open presence request.
  /// POST /api/institutions/presence-requests/:id/withdraw
  Future<void> withdrawInstitutionPresenceRequest(String requestId) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse(
        '$baseUrl/api/institutions/presence-requests/${Uri.encodeComponent(requestId)}/withdraw',
      );
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(<String, dynamic>{}),
        timeout: const Duration(seconds: 20),
      );
      if (!_isSuccessStatus(response.statusCode)) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.withdrawInstitutionPresenceRequest failed: $e',
      );
      rethrow;
    }
  }

  /// List events
  ///
  /// - Backend: GET /api/events. The backend serves no institution-event
  ///   relation, so there is no institution filter or institution route.
  ///
  /// Returns a list of event JSON maps (not typed) to preserve backward compatibility
  /// with older parts of the app.
  Future<List<Map<String, dynamic>>> listEvents({
    bool? upcoming,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    String? hostUserId,
    int limit = 50,
    int offset = 0,
  }) =>
      _listEvents(
        upcoming: upcoming,
        from: from,
        to: to,
        lat: lat,
        lng: lng,
        radiusKm: radiusKm,
        hostUserId: hostUserId,
        limit: limit,
        offset: offset,
        preserveFailure: false,
      );

  /// The signed-in account's own events, those it hosts or may edit, drafts
  /// included (`mine=true`). With [hostUserId] the older filter is asked
  /// instead, which knows only the events that account owns.
  ///
  /// Needs a session and throws on failure, so an empty page always means that
  /// there is nothing. `confirmedMine` is false when the server did not say
  /// that it applied `mine`: an older one answers with everybody's events.
  Future<({List<Map<String, dynamic>> events, bool confirmedMine})>
      listManagedEvents({
    String? hostUserId,
    int limit = 100,
    int offset = 0,
  }) async {
    const path = '/api/events';
    await _ensureAuthBeforeRequest();
    if ((_authToken ?? '').trim().isEmpty) {
      throw BackendApiRequestException(statusCode: 401, path: path);
    }
    final uri = _buildApiUri(baseUrl, path, queryParameters: <String, String>{
      if (hostUserId == null) 'mine': 'true' else 'hostUserId': hostUserId,
      'limit': '$limit',
      'offset': '$offset',
    });
    final response = await _get(uri, headers: _getHeaders());
    if (response.statusCode != 200) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    }
    final decoded = jsonDecode(response.body);
    final data = decoded is Map ? decoded['data'] : null;
    final events = data is Map ? data['events'] : null;
    if (events is! List) throw const FormatException('Invalid events response');
    return (
      events: List<Map<String, dynamic>>.from(events),
      confirmedMine: data['mine'] == true,
    );
  }

  /// Home needs to distinguish an empty programme from an unavailable read.
  /// Other callers keep [listEvents]'s established empty-on-failure contract.
  Future<List<Map<String, dynamic>>> listEventsForHome({
    bool? upcoming,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    String? hostUserId,
    int limit = 50,
    int offset = 0,
  }) =>
      _listEvents(
        upcoming: upcoming,
        from: from,
        to: to,
        lat: lat,
        lng: lng,
        radiusKm: radiusKm,
        hostUserId: hostUserId,
        limit: limit,
        offset: offset,
        preserveFailure: true,
      );

  /// Profile showcases must tell a successful empty programme from an
  /// unanswered read. The general [listEvents] contract keeps its established
  /// empty-on-failure behavior for its other callers.
  Future<List<Map<String, dynamic>>> listEventsForProfile({
    int limit = 100,
    String? hostUserId,
  }) =>
      _eventPages(
        limit: limit,
        // The list is oldest first: one host's newest events are on its last
        // page. The list of everybody is not read to its end for one profile.
        maxPages: hostUserId == null ? 1 : 10,
        read: (offset) => _listEvents(
          hostUserId: hostUserId,
          limit: limit,
          offset: offset,
          preserveFailure: true,
        ),
      );

  /// Every event that is not over at [from], or, with [to], every event that
  /// had started by then. A page that is not answered fails the whole read,
  /// so half a list is never taken for the whole one.
  Future<List<Map<String, dynamic>>> listEventsThrough({
    String? from,
    String? to,
  }) =>
      _eventPages(
        limit: 100,
        maxPages: 5,
        read: (offset) => _listEvents(
          from: from,
          to: to,
          limit: 100,
          offset: offset,
          preserveFailure: true,
        ),
      );

  static Future<List<Map<String, dynamic>>> _eventPages({
    required int limit,
    required int maxPages,
    required Future<List<Map<String, dynamic>>> Function(int offset) read,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (var page = 0; page < maxPages; page++) {
      final next = await read(page * limit);
      rows.addAll(next);
      if (next.length < limit) break;
    }
    return rows;
  }

  Future<List<Map<String, dynamic>>> _listEvents({
    bool? upcoming,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    String? hostUserId,
    required int limit,
    required int offset,
    required bool preserveFailure,
  }) async {
    try {
      final query = <String, String>{'limit': '$limit', 'offset': '$offset'};
      if (upcoming != null) query['upcoming'] = '$upcoming';
      if (from != null && from.trim().isNotEmpty) query['from'] = from.trim();
      if (to != null && to.trim().isNotEmpty) query['to'] = to.trim();
      if (lat != null) query['lat'] = lat.toString();
      if (lng != null) query['lng'] = lng.toString();
      if (radiusKm != null) query['radiusKm'] = radiusKm.toString();
      if (hostUserId != null && hostUserId.trim().isNotEmpty) {
        query['hostUserId'] = hostUserId.trim();
      }
      return await _performPublicRead<List<Map<String, dynamic>>>(
        liveRead: (candidateBaseUrl) async {
          final uri = Uri.parse(
            '${_normalizeApiBaseUrl(candidateBaseUrl)}/api/events',
          ).replace(queryParameters: query);
          final response = await _get(
            uri,
            includeAuth: false,
            headers: _getHeaders(includeAuth: false),
          );

          if (response.statusCode == 200) {
            _eventsApiAvailable = true;
            final decoded = jsonDecode(response.body);
            if (decoded is Map<String, dynamic>) {
              final dynamic data = decoded['data'] ?? decoded;
              if (data is Map<String, dynamic>) {
                final list = (data['events'] ??
                    data['items'] ??
                    data['results'] ??
                    const []) as dynamic;
                if (list is List) return List<Map<String, dynamic>>.from(list);
              }
              final list = decoded['events'] ??
                  (decoded['data'] is List ? decoded['data'] : null);
              if (list is List) return List<Map<String, dynamic>>.from(list);
            }
            if (preserveFailure) {
              throw StateError('Unexpected events response shape');
            }
            return [];
          }

          if (response.statusCode == 404) {
            _eventsApiAvailable = null;
            if (preserveFailure) {
              throw BackendApiRequestException(
                statusCode: response.statusCode,
                path: uri.path,
                body: response.body,
              );
            }
            return [];
          }

          if (response.statusCode == 400) {
            final page = (offset ~/ (limit <= 0 ? 1 : limit)) + 1;
            final retryQuery = <String, String>{
              'limit': '$limit',
              'page': '$page',
            };
            if (upcoming != null) retryQuery['upcoming'] = '$upcoming';
            if (from != null && from.trim().isNotEmpty) {
              retryQuery['from'] = from.trim();
            }
            if (to != null && to.trim().isNotEmpty) {
              retryQuery['to'] = to.trim();
            }
            if (lat != null) retryQuery['lat'] = lat.toString();
            if (lng != null) retryQuery['lng'] = lng.toString();
            if (radiusKm != null) retryQuery['radiusKm'] = radiusKm.toString();
            if (hostUserId != null && hostUserId.trim().isNotEmpty) {
              retryQuery['hostUserId'] = hostUserId.trim();
            }
            final retryUri = _buildApiUri(
              candidateBaseUrl,
              '/api/events',
              queryParameters: retryQuery,
            );
            final retryRes = await _get(
              retryUri,
              includeAuth: false,
              headers: _getHeaders(includeAuth: false),
            );
            if (retryRes.statusCode == 200) {
              _eventsApiAvailable = true;
              final decoded = jsonDecode(retryRes.body);
              if (decoded is Map<String, dynamic>) {
                final dynamic data = decoded['data'] ?? decoded;
                if (data is Map<String, dynamic>) {
                  final list = (data['events'] ??
                      data['items'] ??
                      data['results'] ??
                      const []) as dynamic;
                  if (list is List) {
                    return List<Map<String, dynamic>>.from(list);
                  }
                }
                final list = decoded['events'] ??
                    (decoded['data'] is List ? decoded['data'] : null);
                if (list is List) {
                  return List<Map<String, dynamic>>.from(list);
                }
              }
              if (preserveFailure) {
                throw StateError('Unexpected events response shape');
              }
              return [];
            }

            _eventsApiAvailable = null;
            if (preserveFailure) {
              throw BackendApiRequestException(
                statusCode: retryRes.statusCode,
                path: retryUri.path,
                body: retryRes.body,
              );
            }
            return [];
          }

          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: uri.path,
            body: response.body,
          );
        },
        snapshotRead: () async {
          var events = await _loadSnapshotDatasetMaps('events');
          events = events.where((entry) {
            if (hostUserId != null &&
                hostUserId.trim().isNotEmpty &&
                (entry['hostUserId'] ?? entry['host_user_id'] ?? '')
                        .toString()
                        .trim() !=
                    hostUserId.trim()) {
              return false;
            }

            if (upcoming == true) {
              final startsAt = DateTime.tryParse(
                (entry['startsAt'] ?? entry['starts_at'] ?? '').toString(),
              );
              if (startsAt != null && startsAt.isBefore(DateTime.now())) {
                return false;
              }
            }

            return true;
          }).toList(growable: false);

          final start = offset.clamp(0, events.length).toInt();
          final end = (start + limit).clamp(0, events.length).toInt();
          final rows = events.sublist(start, end);
          // Empty past the first page only means the list has ended.
          if (preserveFailure && offset == 0 && rows.isEmpty) {
            throw StateError('No events snapshot');
          }
          return rows;
        },
        allowSnapshot: true,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.listEvents failed: $e');
      if (preserveFailure) rethrow;
      return [];
    }
  }

  static final Object _optionalSessionZoneKey = Object();
  static const String _closurePendingRefusal =
      'Account closure is pending for this account';

  static const String _authUnavailableRefusal =
      'The session could not be checked';
  static const String _expiredSessionRefusal = 'The session has expired';

  /// A public read made as the signed-in account when there is one, so that a
  /// manager gets their draft and their role; a guest stays anonymous. A
  /// session that is refused is read around once as a guest: it never turns a
  /// public page into an error and never opens a sign-in prompt.
  Future<T> _readWithOptionalSession<T>(
    Future<T> Function(bool includeAuth) read,
  ) async {
    try {
      await ensureAuthLoaded();
    } catch (_) {}
    // While another account's sign-in is being stored, the live token is the
    // previous account's: it no longer speaks for the reader.
    if (!hasAuthSession || hasPendingAccountSwitch) return read(false);
    final sent = (_authToken ?? '').trim();
    try {
      return await runZoned<Future<T>>(
        () => read(true),
        zoneValues: <Object, Object>{_optionalSessionZoneKey: true},
      );
    } catch (refusal) {
      final closurePending =
          refusal is StateError && refusal.message == _closurePendingRefusal;
      final status = refusal is BackendApiRequestException
          ? refusal.statusCode
          : _tryParseRequestFailedStatus(refusal);
      final refused = closurePending ||
          status == 401 ||
          status == 403 ||
          refusal is StateError &&
              (refusal.message == 'Authentication session changed' ||
                  refusal.message == _authUnavailableRefusal);
      if (!refused) {
        // The server reads a token it cannot accept as no token at all, so
        // "not found" after an expired one says nothing about the record. A
        // token renewed on the way did speak for the account.
        if (sent.isNotEmpty &&
            !AuthGatingService.isAccessTokenValid(sent) &&
            !AuthGatingService.isAccessTokenValid((_authToken ?? '').trim()) &&
            isEntityNotFoundError(refusal)) {
          throw StateError(_expiredSessionRefusal);
        }
        rethrow;
      }
      try {
        return await read(false);
      } catch (guestError) {
        // Missing for a guest is not missing for the account that asked, unless
        // that account can only be a guest until its closure is settled.
        if (!closurePending && isEntityNotFoundError(guestError)) throw refusal;
        rethrow;
      }
    }
  }

  /// Get a single event
  /// GET /api/events/:id
  Future<KubusEvent?> getEvent(String id) async {
    try {
      return await _performPublicRead<KubusEvent?>(
        liveRead: (candidateBaseUrl) async {
          final decoded = await _readWithOptionalSession(
            (includeAuth) => _fetchJsonFromBaseUrl(
              candidateBaseUrl,
              '/api/events/$id',
              includeAuth: includeAuth,
              allowOrbitFallback: false,
            ),
          );
          final payload = decoded['data'] ?? decoded;
          final eventRaw = (payload is Map<String, dynamic>)
              ? (payload['event'] ?? payload['data'] ?? payload)
              : null;
          if (eventRaw is Map<String, dynamic>) {
            return KubusEvent.fromJson(eventRaw);
          }
          return null;
        },
        snapshotRead: () async {
          final events = await _loadSnapshotDatasetMaps('events');
          for (final entry in events) {
            if ((entry['id'] ?? '').toString().trim() == id.trim()) {
              return KubusEvent.fromJson(entry);
            }
          }
          return null;
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getEvent failed: $e');
      rethrow;
    }
  }

  /// Create an event
  /// POST /api/events
  Future<KubusEvent?> createEvent(Map<String, dynamic> payload) async {
    _throwIfIpfsFallbackUnavailable('Event publishing');
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/events');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(payload),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final eventRaw = _extractSuccessfulEntityMap(
          response,
          preferredKeys: const <String>['event'],
        );
        if (eventRaw != null) {
          return KubusEvent.fromJson(eventRaw);
        }
        return null;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createEvent failed: $e');
      rethrow;
    }
  }

  /// Update an event
  /// PUT /api/events/:id
  Future<KubusEvent?> updateEvent(
    String id,
    Map<String, dynamic> updates,
  ) async {
    _throwIfIpfsFallbackUnavailable('Event editing');
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/events/$id');
      final response = await _put(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(updates),
        isIdempotent: true,
      );
      if (response.statusCode == 200) {
        final eventRaw = _extractSuccessfulEntityMap(
          response,
          preferredKeys: const <String>['event'],
        );
        if (eventRaw != null) {
          return KubusEvent.fromJson(eventRaw);
        }
        try {
          return await getEvent(id);
        } catch (_) {
          // Keep save flows from surfacing a false failure if the update
          // succeeded but the response payload shape was unexpected.
        }
        return null;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.updateEvent failed: $e');
      rethrow;
    }
  }

  /// Delete an event
  /// DELETE /api/events/:id
  Future<bool> deleteEvent(String id) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/events/$id');
      final response = await _delete(
        uri,
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (response.statusCode == 200 || response.statusCode == 204) return true;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        return true;
      }
      throw Exception(
        'Failed to delete event: ${response.statusCode} ${response.body}',
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.deleteEvent failed: $e');
      rethrow;
    }
  }

  /// List exhibitions for an event
  /// GET /api/events/:id/exhibitions
  Future<List<Exhibition>> listEventExhibitions(
    String eventId, {
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/api/events/$eventId/exhibitions',
      ).replace(queryParameters: {'limit': '$limit', 'offset': '$offset'});
      final decoded = await _readWithOptionalSession(
        (includeAuth) => _fetchJson(
          uri,
          includeAuth: includeAuth,
          allowOrbitFallback: false,
        ),
      );
      final payload = decoded['data'] ?? decoded;
      if (payload is Map<String, dynamic>) {
        final list = payload['exhibitions'];
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(Exhibition.fromJson)
              .toList();
        }
      }
      return const [];
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.listEventExhibitions failed: $e');
      rethrow;
    }
  }

  // ==================== Exhibitions (Events v2) ====================

  /// List exhibitions
  /// GET /api/exhibitions
  Future<List<Exhibition>> listExhibitions({
    String? eventId,
    bool? mine,
    String? from,
    String? to,
    double? lat,
    double? lng,
    double? radiusKm,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      if (mine == true) {
        await _ensureAuthBeforeRequest();
      }
      final qp = <String, String>{'limit': '$limit', 'offset': '$offset'};
      if (eventId != null && eventId.trim().isNotEmpty) {
        qp['eventId'] = eventId.trim();
      }
      if (mine == true) qp['mine'] = 'true';
      if (from != null && from.trim().isNotEmpty) qp['from'] = from.trim();
      if (to != null && to.trim().isNotEmpty) qp['to'] = to.trim();
      if (lat != null) qp['lat'] = lat.toString();
      if (lng != null) qp['lng'] = lng.toString();
      if (radiusKm != null) qp['radiusKm'] = radiusKm.toString();
      return await _performPublicRead<List<Exhibition>>(
        liveRead: (candidateBaseUrl) async {
          final decoded = await _fetchJsonFromBaseUrl(
            candidateBaseUrl,
            '/api/exhibitions',
            queryParameters: qp,
            includeAuth: mine == true,
            allowOrbitFallback: false,
          );
          final payload = decoded['data'] ?? decoded;
          if (payload is Map<String, dynamic>) {
            final list = payload['exhibitions'] ?? payload['items'];
            if (list is List) {
              return list
                  .whereType<Map<String, dynamic>>()
                  .map(Exhibition.fromJson)
                  .toList(growable: false);
            }
          }
          return const <Exhibition>[];
        },
        snapshotRead: () async {
          var exhibitions = (await _loadSnapshotDatasetMaps('exhibitions'))
              .map(Exhibition.fromJson)
              .where((entry) {
            if (eventId != null &&
                eventId.trim().isNotEmpty &&
                (entry.eventId ?? '').trim() != eventId.trim()) {
              return false;
            }
            return true;
          }).toList(growable: false);

          final start = offset.clamp(0, exhibitions.length).toInt();
          final end = (start + limit).clamp(0, exhibitions.length).toInt();
          return exhibitions.sublist(start, end);
        },
        // The public copy is not an account's own list: a failed read of
        // that list stays a failed read.
        allowSnapshot: mine != true,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.listExhibitions failed: $e');
      rethrow;
    }
  }

  /// Get exhibition by id
  /// GET /api/exhibitions/:id
  Future<Exhibition?> getExhibition(String id) async {
    try {
      return await _performPublicRead<Exhibition?>(
        liveRead: (candidateBaseUrl) async {
          final decoded = await _readWithOptionalSession(
            (includeAuth) => _fetchJsonFromBaseUrl(
              candidateBaseUrl,
              '/api/exhibitions/$id',
              includeAuth: includeAuth,
              allowOrbitFallback: false,
            ),
          );
          final payload = decoded['data'] ?? decoded;
          final exhibitionRaw = (payload is Map<String, dynamic>)
              ? (payload['exhibition'] ?? payload['data'] ?? payload)
              : null;
          if (exhibitionRaw is Map<String, dynamic>) {
            return Exhibition.fromJson(exhibitionRaw);
          }
          return null;
        },
        snapshotRead: () async {
          final exhibitions = await _loadSnapshotDatasetMaps('exhibitions');
          for (final entry in exhibitions) {
            if ((entry['id'] ?? '').toString().trim() == id.trim()) {
              return Exhibition.fromJson(entry);
            }
          }
          return null;
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getExhibition failed: $e');
      rethrow;
    }
  }

  /// Reads the public map projection for an exact institution record.
  /// The response is accepted only when the returned venue repeats that ID.
  /// With [throwOnFailure], only a successful empty roster returns null.
  Future<PublicVenueProjection?> getPublicVenueProjection(
    String institutionId, {
    bool throwOnFailure = false,
  }) async {
    PublicVenueProjection? unavailable() {
      if (throwOnFailure) throw StateError('Public venue unavailable');
      return null;
    }

    final id = institutionId.trim();
    if (id.isEmpty) return unavailable();
    final uri = Uri.parse('$baseUrl/api/public-map/venues').replace(
      queryParameters: <String, String>{'institutionId': id},
    );
    final response = await _get(
      uri,
      includeAuth: false,
      headers: _getHeaders(includeAuth: false),
    );
    if (response.statusCode != 200) return unavailable();
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['success'] == false) return unavailable();
    final data = decoded['data'];
    if (data is! Map || data['venues'] is! List) return unavailable();
    if ((data['venues'] as List).isEmpty) return null;
    final venues = (data['venues'] as List)
        .whereType<Map>()
        .map((venue) => PublicVenueProjection.fromJson(
              venue,
              expectedInstitutionId: id,
            ))
        .whereType<PublicVenueProjection>()
        .toList(growable: false);
    return venues.length == 1 ? venues.single : unavailable();
  }

  /// Public programme venues read per request (the route's maximum).
  static const int publicVenuePageSize = 200;

  /// Most pages one viewport read follows: 5 x 200 = 1000 venues. A viewport
  /// holding more than this is cut here, and says so once in debug output.
  static const int publicVenueMaxPages = 5;

  int _publicVenueCeilingHits = 0;
  bool _publicVenueCeilingLogged = false;

  /// How often a viewport read stopped at [publicVenueMaxPages] with venues
  /// left over (so flags for the rest are missing). For tests and debugging.
  @visibleForTesting
  int get debugPublicVenueCeilingHits => _publicVenueCeilingHits;

  /// Reads the public programme venues inside one settled viewport, following
  /// the route's pages until it is exhausted or [publicVenueMaxPages] is hit.
  /// World scale views are deliberately rejected to prevent a global scan.
  ///
  /// [isSuperseded] is asked before each further page: a viewport that has
  /// since been replaced stops costing requests. [onTruncated] is called when
  /// the read stops at [publicVenueMaxPages] with venues left over, so the
  /// caller does not take the result as complete.
  Future<List<PublicVenueProjection>> getPublicVenueProjectionsInBounds(
    GeoBounds bounds, {
    bool Function()? isSuperseded,
    void Function()? onTruncated,
  }) async {
    final longitudeSpan = bounds.crossesDateline
        ? 360 - bounds.west + bounds.east
        : bounds.east - bounds.west;
    if (!bounds.south.isFinite ||
        !bounds.north.isFinite ||
        !bounds.west.isFinite ||
        !bounds.east.isFinite ||
        bounds.south < -90 ||
        bounds.north > 90 ||
        bounds.south >= bounds.north ||
        bounds.west < -180 ||
        bounds.west > 180 ||
        bounds.east < -180 ||
        bounds.east > 180 ||
        longitudeSpan <= 0 ||
        !isPublicVenueBoundsReadable(bounds)) {
      return const [];
    }
    final venues = <PublicVenueProjection>[];
    final seenMarkers = <String>{};
    var offset = 0;
    for (var page = 0; page < publicVenueMaxPages; page++) {
      if (page > 0 && (isSuperseded?.call() ?? false)) return venues;
      final uri = Uri.parse('$baseUrl/api/public-map/venues').replace(
        queryParameters: <String, String>{
          'minLat': '${bounds.south}',
          'maxLat': '${bounds.north}',
          'minLng': '${bounds.west}',
          'maxLng': '${bounds.east}',
          'limit': '$publicVenuePageSize',
          'offset': '$offset',
        },
      );
      final response = await _get(uri,
          includeAuth: false, headers: _getHeaders(includeAuth: false));
      if (response.statusCode != 200) {
        throw BackendApiRequestException(
          statusCode: response.statusCode,
          path: uri.path,
          body: response.body,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map ||
          decoded['data'] is! Map ||
          decoded['data']['venues'] is! List) {
        throw BackendApiRequestException(
          statusCode: 502,
          path: uri.path,
          body: response.body,
        );
      }
      final data = decoded['data'] as Map;
      final received = data['venues'] as List;
      for (final venue in PublicVenueProjection.listFromJson(received)) {
        if (seenMarkers.add(venue.markerId)) venues.add(venue);
      }
      final pagination = data['pagination'];
      final bool hasMore;
      final int nextOffset;
      if (pagination is Map && pagination['hasMore'] is bool) {
        hasMore = pagination['hasMore'] as bool;
        final next = pagination['nextOffset'];
        nextOffset = next is int ? next : offset + publicVenuePageSize;
      } else {
        // A response without pagination: a full page may have more behind it.
        hasMore = received.length >= publicVenuePageSize;
        nextOffset = offset + publicVenuePageSize;
      }
      if (!hasMore || received.isEmpty) return venues;
      if (nextOffset <= offset) return venues;
      offset = nextOffset;
      if (page == publicVenueMaxPages - 1) {
        onTruncated?.call();
        _publicVenueCeilingHits += 1;
        if (!_publicVenueCeilingLogged) {
          _publicVenueCeilingLogged = true;
          AppConfig.debugPrint(
            'BackendApiService: public venue read stopped at '
            '$publicVenueMaxPages pages (${venues.length} venues); venues '
            'beyond that get no programme flags in this viewport.',
          );
        }
      }
    }
    return venues;
  }

  /// Create exhibition
  /// POST /api/exhibitions
  Future<Exhibition?> createExhibition(Map<String, dynamic> payload) async {
    _throwIfIpfsFallbackUnavailable('Exhibition publishing');
    const path = '/api/exhibitions';
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl$path');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(payload),
      );
      if (_isSuccessStatus(response.statusCode)) {
        final exhibition = _parseIdentifiedExhibition(response);
        if (exhibition != null) return exhibition;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.createExhibition',
        path: path,
      );
    }
  }

  /// Parse an exhibition from a successful mutation response.
  ///
  /// Returns `null` when the envelope is unexpected *or* when it decodes to an
  /// exhibition without a usable id. `_extractSuccessfulEntityMap` falls back to
  /// the whole decoded body when no preferred key matches, so a bare
  /// `{"success": true}` would otherwise yield an `Exhibition` with an empty id
  /// and be reported to callers as a completed mutation.
  Exhibition? _parseIdentifiedExhibition(http.Response response) {
    final raw = _extractSuccessfulEntityMap(
      response,
      preferredKeys: const <String>['exhibition'],
    );
    if (raw == null) return null;
    final exhibition = Exhibition.fromJson(raw);
    if (exhibition.id.trim().isEmpty) return null;
    return exhibition;
  }

  /// Update exhibition
  /// PUT /api/exhibitions/:id
  Future<Exhibition?> updateExhibition(
    String id,
    Map<String, dynamic> updates,
  ) async {
    _throwIfIpfsFallbackUnavailable('Exhibition editing');
    final path = '/api/exhibitions/$id';
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl$path');
      if (kDebugMode && AppConfig.enableNetworkLogging) {
        final cover = updates['coverUrl'] ??
            updates['cover_url'] ??
            updates['coverImageUrl'] ??
            updates['cover_image_url'];
        if (cover != null) {
          AppConfig.networkLog(
            'PUT',
            uri.toString(),
            data: <String, dynamic>{'coverUrl': cover},
          );
        }
      }
      final response = await _put(
        uri,
        headers: _getHeaders(),
        body: jsonEncode(updates),
        isIdempotent: true,
      );
      if (_isSuccessStatus(response.statusCode)) {
        final exhibition = _parseIdentifiedExhibition(response);
        if (exhibition != null) return exhibition;
        // Deliberately no re-read fallback here. `getExhibition` is a public
        // read: it is unauthenticated and falls back to the public snapshot
        // dataset, so it can return a stale or pre-update record. Treating
        // that as confirmation would report "Saved" for an update that never
        // landed, which is the exact failure this contract exists to remove.
        // The backend returns the updated exhibition on every success
        // (`exhibitionsService.updateExhibition` -> `ok({ exhibition })`), so
        // an unparseable 2xx is genuinely unconfirmed.
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.updateExhibition',
        path: path,
      );
    }
  }

  /// Delete exhibition
  /// DELETE /api/exhibitions/:id
  Future<bool> deleteExhibition(String id) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/exhibitions/$id');
      final response = await _delete(
        uri,
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (response.statusCode == 200 || response.statusCode == 204) return true;
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        return true;
      }
      throw Exception(
        'Failed to delete exhibition: ${response.statusCode} ${response.body}',
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.deleteExhibition failed: $e');
      rethrow;
    }
  }

  /// Link artworks to an exhibition
  /// POST /api/exhibitions/:id/artworks { artworkIds: [...] }
  Future<Map<String, dynamic>> linkExhibitionArtworks(
    String exhibitionId,
    List<String> artworkIds,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl/api/exhibitions/$exhibitionId/artworks');
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode({'artworkIds': artworkIds}),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw Exception(
      'Failed to link exhibition artworks: ${response.statusCode} ${response.body}',
    );
  }

  /// Unlink a single artwork from an exhibition
  /// DELETE /api/exhibitions/:id/artworks/:artworkId
  Future<Map<String, dynamic>> unlinkExhibitionArtwork(
    String exhibitionId,
    String artworkId,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse(
      '$baseUrl/api/exhibitions/$exhibitionId/artworks/$artworkId',
    );
    final response = await _delete(
      uri,
      headers: _getHeaders(),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw Exception(
      'Failed to unlink exhibition artwork: ${response.statusCode} ${response.body}',
    );
  }

  /// Link markers to an exhibition
  /// POST /api/exhibitions/:id/markers { markerIds: [...] }
  Future<Map<String, dynamic>> linkExhibitionMarkers(
    String exhibitionId,
    List<String> markerIds,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl/api/exhibitions/$exhibitionId/markers');
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode({'markerIds': markerIds}),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw Exception(
      'Failed to link exhibition markers: ${response.statusCode} ${response.body}',
    );
  }

  /// Unlink a single marker from an exhibition
  /// DELETE /api/exhibitions/:id/markers/:markerId
  Future<Map<String, dynamic>> unlinkExhibitionMarker(
    String exhibitionId,
    String markerId,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse(
      '$baseUrl/api/exhibitions/$exhibitionId/markers/$markerId',
    );
    final response = await _delete(
      uri,
      headers: _getHeaders(),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw Exception(
      'Failed to unlink exhibition marker: ${response.statusCode} ${response.body}',
    );
  }

  /// Fetch exhibition POAP status
  /// GET /api/exhibitions/:id/poap
  Future<ExhibitionPoapStatus?> getExhibitionPoap(String exhibitionId) async {
    try {
      try {
        await ensureAuthLoaded();
      } catch (_) {}
      final includeAuth = hasAuthSession;
      final uri = Uri.parse('$baseUrl/api/exhibitions/$exhibitionId/poap');
      final decoded = await _fetchJson(
        uri,
        includeAuth: includeAuth,
        allowOrbitFallback: false,
      );
      final payload = decoded['data'] ?? decoded;
      if (payload is Map<String, dynamic>) {
        return ExhibitionPoapStatus.fromJson(payload);
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getExhibitionPoap failed: $e');
      rethrow;
    }
  }

  /// Claim exhibition POAP
  /// POST /api/exhibitions/:id/poap/claim
  Future<ExhibitionPoapStatus?> claimExhibitionPoap(
    String exhibitionId, {
    String? attendanceMarkerId,
    String? claimProofToken,
    String? proofSource,
  }) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse(
        '$baseUrl/api/exhibitions/$exhibitionId/poap/claim',
      );
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({
          if ((attendanceMarkerId ?? '').trim().isNotEmpty)
            'attendanceMarkerId': attendanceMarkerId!.trim(),
          if ((claimProofToken ?? '').trim().isNotEmpty)
            'claimProofToken': claimProofToken!.trim(),
          if ((proofSource ?? '').trim().isNotEmpty)
            'proofSource': proofSource!.trim(),
        }),
      );
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (_isSuccessStatus(response.statusCode)) {
        if (decoded is Map<String, dynamic>) {
          final payload = decoded['data'] ?? decoded;
          if (payload is Map<String, dynamic>) {
            return ExhibitionPoapStatus.fromJson(payload);
          }
        }
        return null;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.claimExhibitionPoap failed: $e');
      rethrow;
    }
  }

  /// List linked program events for an exhibition
  /// GET /api/exhibitions/:id/events
  Future<List<KubusEvent>> listExhibitionEvents(
    String exhibitionId, {
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/api/exhibitions/$exhibitionId/events',
      ).replace(queryParameters: {'limit': '$limit', 'offset': '$offset'});
      final decoded = await _readWithOptionalSession(
        (includeAuth) => _fetchJson(
          uri,
          includeAuth: includeAuth,
          allowOrbitFallback: false,
        ),
      );
      final payload = decoded['data'] ?? decoded;
      if (payload is Map<String, dynamic>) {
        final list = payload['events'];
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(KubusEvent.fromJson)
              .toList();
        }
      }
      return const [];
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.listExhibitionEvents failed: $e');
      rethrow;
    }
  }

  /// Link events to an exhibition program
  /// POST /api/exhibitions/:id/events { eventIds, relationType?, sortOrder? }
  Future<Map<String, dynamic>> linkExhibitionEvents(
    String exhibitionId,
    List<String> eventIds, {
    String? relationType,
    int? sortOrder,
  }) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl/api/exhibitions/$exhibitionId/events');
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode({
        'eventIds': eventIds,
        if ((relationType ?? '').trim().isNotEmpty)
          'relationType': relationType!.trim(),
        if (sortOrder != null) 'sortOrder': sortOrder,
      }),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Unlink an event from an exhibition program
  /// DELETE /api/exhibitions/:id/events/:eventId
  Future<Map<String, dynamic>> unlinkExhibitionEvent(
    String exhibitionId,
    String eventId,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse(
      '$baseUrl/api/exhibitions/$exhibitionId/events/$eventId',
    );
    final response = await _delete(
      uri,
      headers: _getHeaders(),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Link exhibitions to an event
  /// POST /api/events/:id/exhibitions { exhibitionIds, relationType? }
  Future<Map<String, dynamic>> linkEventExhibitions(
    String eventId,
    List<String> exhibitionIds, {
    String? relationType,
  }) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl/api/events/$eventId/exhibitions');
    final response = await _post(
      uri,
      headers: _getHeaders(),
      body: jsonEncode({
        'exhibitionIds': exhibitionIds,
        if ((relationType ?? '').trim().isNotEmpty)
          'relationType': relationType!.trim(),
      }),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Unlink an exhibition from an event
  /// DELETE /api/events/:id/exhibitions/:exhibitionId
  Future<Map<String, dynamic>> unlinkEventExhibition(
    String eventId,
    String exhibitionId,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse(
      '$baseUrl/api/events/$eventId/exhibitions/$exhibitionId',
    );
    final response = await _delete(
      uri,
      headers: _getHeaders(),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Fetch first-class event POAP status
  /// GET /api/events/:id/poap
  Future<EventPoapStatus?> getEventPoap(String eventId) async {
    try {
      try {
        await ensureAuthLoaded();
      } catch (_) {}
      final includeAuth = hasAuthSession;
      final uri = Uri.parse('$baseUrl/api/events/$eventId/poap');
      final decoded = await _fetchJson(
        uri,
        includeAuth: includeAuth,
        allowOrbitFallback: false,
      );
      final payload = decoded['data'] ?? decoded;
      if (payload is Map<String, dynamic>) {
        return EventPoapStatus.fromJson(payload);
      }
      return null;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getEventPoap failed: $e');
      rethrow;
    }
  }

  /// Claim event POAP
  /// POST /api/events/:id/poap/claim
  Future<EventPoapStatus?> claimEventPoap(
    String eventId, {
    String? attendanceMarkerId,
    String? claimProofToken,
    String? proofSource,
  }) async {
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl/api/events/$eventId/poap/claim');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({
          if ((attendanceMarkerId ?? '').trim().isNotEmpty)
            'attendanceMarkerId': attendanceMarkerId!.trim(),
          if ((claimProofToken ?? '').trim().isNotEmpty)
            'claimProofToken': claimProofToken!.trim(),
          if ((proofSource ?? '').trim().isNotEmpty)
            'proofSource': proofSource!.trim(),
        }),
      );
      final decoded =
          response.body.isNotEmpty ? jsonDecode(response.body) : null;
      if (_isSuccessStatus(response.statusCode)) {
        if (decoded is Map<String, dynamic>) {
          final payload = decoded['data'] ?? decoded;
          if (payload is Map<String, dynamic>) {
            return EventPoapStatus.fromJson(payload);
          }
        }
        return null;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.claimEventPoap failed: $e');
      rethrow;
    }
  }

  /// Configure event POAP badge (owner/editor only)
  /// PUT /api/events/:id/poap
  Future<Map<String, dynamic>> upsertEventPoap(
    String eventId,
    Map<String, dynamic> payload,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl/api/events/$eventId/poap');
    final response = await _put(
      uri,
      headers: _getHeaders(),
      body: jsonEncode(payload),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// Configure exhibition POAP badge (owner/editor only)
  /// PUT /api/exhibitions/:id/poap
  Future<Map<String, dynamic>> upsertExhibitionPoap(
    String exhibitionId,
    Map<String, dynamic> payload,
  ) async {
    await _ensureAuthBeforeWrite();
    final uri = Uri.parse('$baseUrl/api/exhibitions/$exhibitionId/poap');
    final response = await _put(
      uri,
      headers: _getHeaders(),
      body: jsonEncode(payload),
      isIdempotent: true,
    );
    if (_isSuccessStatus(response.statusCode)) {
      return response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {'success': true};
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  // ==================== Collaboration ====================

  /// Invite a collaborator
  /// POST /api/collab/:entityType/:entityId/invites { invited, role }
  Future<CollabInvite?> inviteCollaborator(
    String entityType,
    String entityId,
    String invitedIdentifier,
    String role,
  ) async {
    final path = '/api/collab/$entityType/$entityId/invites';
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl$path');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({'invited': invitedIdentifier, 'role': role}),
      );
      // Whether an address has an account is never told, so an older server
      // that names the reason gives the same answer as one that does not.
      final byAddress = invitedIdentifier.contains('@');
      if (_isSuccessStatus(response.statusCode)) {
        final responseMap = _decodeResponseMap(response);
        final data = responseMap?['data'];
        final genericInvite = data is Map ? data['invite'] : null;
        if (byAddress &&
            response.statusCode == 200 &&
            responseMap?['success'] == true &&
            genericInvite is Map &&
            (genericInvite['id'] ?? '').toString().trim().isEmpty &&
            genericInvite['entityType'] == entityType &&
            genericInvite['entityId'] == entityId &&
            (genericInvite['role'] ?? 'viewer').toString() == role) {
          return null;
        }

        final inviteRaw = _extractSuccessfulEntityMap(
          response,
          preferredKeys: const <String>['invite'],
        );
        if (inviteRaw != null) {
          final invite = CollabInvite.fromJson(inviteRaw);
          if (invite.id.trim().isNotEmpty) return invite;
        }
      } else if (byAddress &&
          const <String>{'USER_NOT_FOUND', 'Already a member'}
              .contains(_decodeResponseMap(response)?['error'])) {
        return null;
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.inviteCollaborator',
        path: path,
      );
    }
  }

  /// List collaborators for an entity
  /// GET /api/collab/:entityType/:entityId/members
  Future<List<CollabMember>> listCollaborators(
    String entityType,
    String entityId,
  ) async {
    try {
      try {
        await ensureAuthLoaded();
      } catch (_) {}
      final includeAuth = hasAuthSession;
      final uri = Uri.parse(
        '$baseUrl/api/collab/$entityType/$entityId/members',
      );
      final decoded = await _fetchJson(
        uri,
        includeAuth: includeAuth,
        allowOrbitFallback: false,
      );
      final payload = decoded['data'] ?? decoded;
      if (payload is Map<String, dynamic>) {
        final list = payload['members'] ?? payload['data'];
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(CollabMember.fromJson)
              .toList();
        }
      }
      return const [];
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.listCollaborators failed: $e');
      rethrow;
    }
  }

  /// List invites for current user
  /// GET /api/collab/invites
  Future<List<CollabInvite>> listMyCollabInvites() async {
    try {
      await _ensureAuthBeforeRequest();
      final uri = Uri.parse('$baseUrl/api/collab/invites');
      final response = await _get(uri, headers: _getHeaders(includeAuth: true));
      if (_isSuccessStatus(response.statusCode)) {
        final decoded = response.body.isNotEmpty
            ? jsonDecode(response.body)
            : const <String, dynamic>{};
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException(
            'The collaboration invites response was invalid.',
          );
        }
        if (decoded['success'] == false) {
          throw FormatException('The ${uri.path} list request was refused.');
        }
        final nested = decoded['data'];
        final payload = nested is Map<String, dynamic> ? nested : decoded;
        final list = _requireListPayload(
          payload,
          path: uri.path,
          keys: nested is List
              ? const <String>['data']
              : const <String>['invites', 'data'],
        );
        return list
            .whereType<Map<String, dynamic>>()
            .map(CollabInvite.fromJson)
            .toList(growable: false);
      }
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Accept an invite
  /// POST /api/collab/invites/:inviteId/accept
  Future<bool> acceptInvite(String inviteId) async {
    final path = '/api/collab/invites/$inviteId/accept';
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl$path');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (_isSuccessStatus(response.statusCode)) return true;
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.acceptInvite',
        path: path,
      );
    }
  }

  /// Decline an invite
  /// POST /api/collab/invites/:inviteId/decline
  Future<bool> declineInvite(String inviteId) async {
    final path = '/api/collab/invites/$inviteId/decline';
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl$path');
      final response = await _post(
        uri,
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (_isSuccessStatus(response.statusCode)) return true;
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.declineInvite',
        path: path,
      );
    }
  }

  /// Update collaborator role
  /// PATCH /api/collab/:entityType/:entityId/members/:memberUserId
  Future<bool> updateCollaboratorRole(
    String entityType,
    String entityId,
    String memberUserId,
    String role,
  ) async {
    final path = '/api/collab/$entityType/$entityId/members/$memberUserId';
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl$path');
      final response = await _patch(
        uri,
        headers: _getHeaders(),
        body: jsonEncode({'role': role}),
        isIdempotent: true,
      );
      if (_isSuccessStatus(response.statusCode)) return true;
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.updateCollaboratorRole',
        path: path,
      );
    }
  }

  /// Remove a collaborator
  /// DELETE /api/collab/:entityType/:entityId/members/:memberUserId
  Future<bool> removeCollaborator(
    String entityType,
    String entityId,
    String memberUserId,
  ) async {
    final path = '/api/collab/$entityType/$entityId/members/$memberUserId';
    try {
      await _ensureAuthBeforeWrite();
      final uri = Uri.parse('$baseUrl$path');
      final response = await _delete(
        uri,
        headers: _getHeaders(),
        isIdempotent: true,
      );
      if (_isSuccessStatus(response.statusCode)) return true;
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: path,
        body: response.body,
      );
    } catch (error, stackTrace) {
      _throwTypedMutationFailure(
        error: error,
        stackTrace: stackTrace,
        operation: 'BackendApiService.removeCollaborator',
        path: path,
      );
    }
  }

  /// Get all available achievements
  /// GET /api/achievements
  Future<List<Map<String, dynamic>>> getAchievements() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/achievements'),
        headers: _getHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return List<Map<String, dynamic>>.from(data['achievements'] ?? []);
      } else {
        throw Exception('Failed to get achievements: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getAchievements failed: $e');
      return [];
    }
  }

  /// Update achievement progress
  /// POST /api/achievements/progress
  Future<Map<String, dynamic>> updateAchievementProgress({
    required String achievementId,
    required int progress,
  }) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/achievements/progress'),
        headers: _getHeaders(),
        isIdempotent: true,
        body: jsonEncode({
          'achievementId': achievementId,
          'progress': progress,
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw Exception(
          'Failed to update achievement progress: ${response.statusCode}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.updateAchievementProgress failed: $e',
      );
      rethrow;
    }
  }

  /// Get achievement statistics for a user
  /// GET /api/achievements/stats/:walletAddress
  Future<Map<String, dynamic>> getAchievementStats(String walletAddress) async {
    try {
      final uri = Uri.parse('$baseUrl/api/achievements/stats/$walletAddress');
      return await _readWithOptionalSession((includeAuth) async {
        final response = await _get(
          uri,
          includeAuth: includeAuth,
          headers: _getHeaders(includeAuth: includeAuth),
        );
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          return data['stats'] as Map<String, dynamic>;
        }
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: uri.path,
            body: response.body,
          );
        }
        throw Exception(
          'Failed to get achievement stats: ${response.statusCode}',
        );
      });
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getAchievementStats failed: $e');
      return {
        'total': 0,
        'unlocked': 0,
        'totalTokens': 0,
        'byRarity': [],
        'recent': [],
      };
    }
  }

  /// Get achievement leaderboard
  /// GET /api/achievements/leaderboard
  Future<List<Map<String, dynamic>>> getAchievementLeaderboard({
    int limit = 10,
    String type = 'tokens',
  }) async {
    try {
      final response = await _get(
        Uri.parse(
          '$baseUrl/api/achievements/leaderboard?limit=$limit&type=$type',
        ),
        headers: _getHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return List<Map<String, dynamic>>.from(data['leaderboard'] ?? []);
      } else {
        throw Exception('Failed to get leaderboard: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getAchievementLeaderboard failed: $e',
      );
      return [];
    }
  }

  // ==================== Storage Endpoints ====================

  /// Upload a file to backend storage
  /// POST /api/upload
  Future<Map<String, dynamic>> uploadFile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
    String? walletAddress,
    String targetStorage = 'http',
    bool compress = true,
    UploadCompressionPolicy? compressionPolicy,
    void Function(UploadCompressionProgress progress)? onCompressionProgress,
  }) async {
    return _backendApiUploadFileImpl(
      this,
      fileBytes: fileBytes,
      fileName: fileName,
      fileType: fileType,
      metadata: metadata,
      walletAddress: walletAddress,
      targetStorage: targetStorage,
      compress: compress,
      compressionPolicy: compressionPolicy,
      onCompressionProgress: onCompressionProgress,
    );
  }

  /// Upload a marker cover image and return the best available storage URL.
  Future<String?> uploadMarkerCoverImage({
    required List<int> fileBytes,
    required String fileName,
    String fileType = 'image',
    String? walletAddress,
    String source = 'map_marker',
    bool compress = true,
    UploadCompressionPolicy? compressionPolicy,
    void Function(UploadCompressionProgress progress)? onCompressionProgress,
  }) async {
    return _backendApiUploadMarkerCoverImageImpl(
      this,
      fileBytes: fileBytes,
      fileName: fileName,
      fileType: fileType,
      walletAddress: walletAddress,
      source: source,
      compress: compress,
      compressionPolicy: compressionPolicy,
      onCompressionProgress: onCompressionProgress,
    );
  }

  /// Upload avatar specifically to profile avatars endpoint
  /// POST /api/profiles/avatars
  @override
  Future<Map<String, dynamic>> uploadAvatarToProfile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
    bool compress = true,
    UploadCompressionPolicy? compressionPolicy,
    void Function(UploadCompressionProgress progress)? onCompressionProgress,
  }) async {
    return _backendApiUploadAvatarToProfileImpl(
      this,
      fileBytes: fileBytes,
      fileName: fileName,
      fileType: fileType,
      metadata: metadata,
      compress: compress,
      compressionPolicy: compressionPolicy,
      onCompressionProgress: onCompressionProgress,
    );
  }

  // ==================== Health Check ====================

  /// Ingest app client telemetry in batches (best-effort; non-blocking).
  ///
  /// POST /api/analytics/app
  Future<http.Response?> postAppTelemetry(
    String jsonBody, {
    int? consentGeneration,
    int? accountSessionEpoch,
  }) async {
    final consent = OptionalAnalyticsConsent.instance;
    final generation = consentGeneration ?? consent.generation;
    final accountEpoch = accountSessionEpoch ?? authSessionEpoch;
    try {
      if (isPrivacySignalActive() ||
          !await consent.refresh() ||
          generation != consent.generation) {
        return null;
      }
      if (accountEpoch != authSessionEpoch) return null;
      final claims = getCurrentAuthTokenClaims();
      final actor = (claims?['id'] ?? claims?['sub'])?.toString();
      final payload = jsonDecode(jsonBody) as Map;
      final events = payload['events'];
      if (events is! List ||
          events.any(
            (event) => event is! Map || event['actor_user_id'] != actor,
          )) {
        return null;
      }
      final uri = Uri.parse('$baseUrl/api/analytics/app');
      // Optional measurement does not replay authenticated requests. The final
      // permission check precedes network handoff.
      if (!consent.granted ||
          generation != consent.generation ||
          isPrivacySignalActive()) {
        return null;
      }
      return await _client
          .post(uri, headers: _getHeaders(includeAuth: false), body: jsonBody)
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      return null;
    }
  }

  /// Check backend health
  /// GET /health
  Future<bool> checkHealth() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/health'),
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
        timeout: const Duration(seconds: 5),
      );

      return response.statusCode == 200;
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.checkHealth failed: $e');
      return false;
    }
  }

  // ==================== Collections Endpoints ====================

  /// Get user's collections
  /// GET /api/collections?walletAddress=xxx
  ///
  /// [walletAddress] is the owner key: a profile/account id (`ownerId`) or a
  /// wallet. Collections created before the account became their owner have no
  /// `owner_id` (the backend never guessed legacy ownership), so an id lookup
  /// alone would hide them from a wallet artist. [legacyWalletAddress] is that
  /// same profile's own wallet: when the key is an id, the wallet lookup is
  /// merged in (deduplicated by collection id). It is never taken from anyone
  /// else, and a walletless profile simply has none.
  ///
  /// Throws on a failed read: an empty list always means there is nothing.
  Future<List<Map<String, dynamic>>> getCollections({
    String? walletAddress,
    int page = 1,
    int limit = 20,
    String? legacyWalletAddress,
  }) =>
      _getOwnerCollections(
        walletAddress: walletAddress,
        page: page,
        limit: limit,
        legacyWalletAddress: legacyWalletAddress,
      );

  Future<List<Map<String, dynamic>>> _getOwnerCollections({
    required String? walletAddress,
    required int page,
    required int limit,
    required String? legacyWalletAddress,
  }) async {
    final key = (walletAddress ?? '').trim();
    final legacy = (legacyWalletAddress ?? '').trim();
    final hasLegacyWalletLookup = key.isNotEmpty &&
        legacy.isNotEmpty &&
        collectionsOwnerQueryKey(key) == 'ownerId' &&
        collectionsOwnerQueryKey(legacy) == 'walletAddress';
    var primary = const <Map<String, dynamic>>[];
    (Object, StackTrace)? primaryFailure;
    try {
      primary = await _getCollectionsByKey(
        walletAddress: walletAddress,
        page: page,
        limit: limit,
      );
    } catch (error, stack) {
      // The same profile still has its own legacy wallet key to check.
      if (!hasLegacyWalletLookup) rethrow;
      primaryFailure = (error, stack);
    }
    if (!hasLegacyWalletLookup) {
      return primary;
    }
    final legacyRows = await _getCollectionsByKey(
      walletAddress: legacy,
      page: page,
      limit: limit,
    );
    // A failed account read with nothing under the wallet is a failure, never
    // a profile without collections.
    if (primaryFailure != null && legacyRows.isEmpty) {
      Error.throwWithStackTrace(primaryFailure.$1, primaryFailure.$2);
    }
    return mergeCollectionLists(primary, legacyRows, limit: limit);
  }

  /// The first page of what one profile shows.
  Future<List<Map<String, dynamic>>> getCollectionsForProfile({
    required String walletAddress,
    int limit = 20,
    String? legacyWalletAddress,
  }) =>
      _getOwnerCollections(
        walletAddress: walletAddress,
        page: 1,
        limit: limit,
        legacyWalletAddress: legacyWalletAddress,
      );

  Future<List<Map<String, dynamic>>> _getCollectionsByKey({
    String? walletAddress,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final requestedWallet = (walletAddress ?? '').trim();

      // Explicit wallet filters are public profile reads. Omitting the wallet
      // means "my collections" only when a real session already exists.
      final isImplicitSelfRequest = requestedWallet.isEmpty;
      final snapshotWalletFilter = requestedWallet.isNotEmpty
          ? requestedWallet
          : (isImplicitSelfRequest
              ? (_preferredWalletCanonical ?? _authWalletCanonical ?? '')
              : '');

      if (isImplicitSelfRequest) {
        await ensureAuthLoaded();
      }
      final includeAuth = isImplicitSelfRequest && hasAuthSession;
      final queryParams = <String, String>{
        'page': page.toString(),
        'limit': limit.toString(),
      };

      if (requestedWallet.isNotEmpty) {
        // A walletless artist is addressed by profile or account id (a UUID);
        // a wallet address is never UUID-shaped.
        queryParams[collectionsOwnerQueryKey(requestedWallet)] =
            requestedWallet;
      }

      return await _performPublicRead<List<Map<String, dynamic>>>(
        liveRead: (candidateBaseUrl) async {
          final jsonData = await _fetchJsonFromBaseUrl(
            candidateBaseUrl,
            '/api/collections',
            queryParameters: queryParams,
            includeAuth: includeAuth,
            allowOrbitFallback: true,
          );

          final rawData = jsonData['data'];
          if (rawData is List) {
            return rawData
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList(growable: false);
          }
          if (rawData is Map<String, dynamic> && rawData['data'] is List) {
            return (rawData['data'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList(growable: false);
          }
          throw Exception('Unexpected collections response shape');
        },
        snapshotRead: () async {
          if (isImplicitSelfRequest && snapshotWalletFilter.isEmpty) {
            // The public copy cannot say which collections are this account's.
            throw StateError('No collections snapshot');
          }

          var collections = await _loadSnapshotDatasetMaps('collections');
          if (snapshotWalletFilter.isNotEmpty &&
              collectionsOwnerQueryKey(snapshotWalletFilter) == 'ownerId') {
            // A profile/account id is never a wallet: compare it with the
            // snapshot's owner id fields, exactly as the live query does.
            collections = collections
                .where(
                  (entry) =>
                      snapshotCollectionOwnedBy(entry, snapshotWalletFilter),
                )
                .toList(growable: false);
          } else if (snapshotWalletFilter.isNotEmpty) {
            final canonicalRequested = WalletUtils.canonical(
              snapshotWalletFilter,
            );
            collections = collections.where((entry) {
              final candidate = WalletUtils.canonical(
                entry['walletAddress'] ??
                    entry['wallet_address'] ??
                    entry['ownerWalletAddress'] ??
                    entry['owner_wallet_address'],
              );
              return candidate == canonicalRequested;
            }).toList(growable: false);
          }

          final start =
              ((page - 1) * limit).clamp(0, collections.length).toInt();
          final end = (start + limit).clamp(0, collections.length).toInt();
          final rows = collections.sublist(start, end);
          // A snapshot that holds nothing of this owner is not an answer.
          if (page == 1 && rows.isEmpty) {
            throw StateError('No collections snapshot');
          }
          return rows;
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getCollections failed: $e');
      rethrow;
    }
  }

  /// Get collection by ID with artworks
  /// GET /api/collections/:id
  Future<Map<String, dynamic>> getCollection(String collectionId) async {
    try {
      return await _performPublicRead<Map<String, dynamic>>(
        liveRead: (candidateBaseUrl) async {
          Future<Map<String, dynamic>> read(bool includeAuth) =>
              _fetchJsonFromBaseUrl(
                candidateBaseUrl,
                '/api/collections/$collectionId',
                includeAuth: includeAuth,
                allowOrbitFallback: true,
              );
          // The owner's private collection answers only to their session. A
          // rejected session still reads what anyone may read.
          final signedIn = hasAuthSession;
          Map<String, dynamic> jsonData;
          try {
            jsonData = await read(signedIn);
          } catch (error) {
            if (!signedIn || _tryParseRequestFailedStatus(error) != 401) {
              rethrow;
            }
            jsonData = await read(false);
          }

          final data = jsonData['data'];
          if (data is Map<String, dynamic>) {
            return data;
          }
          if (data is Map) {
            return Map<String, dynamic>.from(data);
          }
          throw Exception('Unexpected collection response shape');
        },
        snapshotRead: () async {
          final collections = await _loadSnapshotDatasetMaps('collections');
          for (final entry in collections) {
            if ((entry['id'] ?? '').toString().trim() == collectionId.trim()) {
              return entry;
            }
          }
          throw Exception('Collection not found');
        },
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getCollection failed: $e');
      rethrow;
    }
  }

  /// Create new collection
  /// POST /api/collections
  Future<Map<String, dynamic>> createCollection({
    required String name,
    String? description,
    bool isPublic = true,
    String? thumbnailUrl,
  }) async {
    _throwIfIpfsFallbackUnavailable('Collection publishing');
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/collections'),
        headers: _getHeaders(),
        body: jsonEncode({
          'name': name,
          if (description != null) 'description': description,
          'isPublic': isPublic,
          if (thumbnailUrl != null) 'thumbnailUrl': thumbnailUrl,
        }),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        final payload = _extractSuccessfulEntityMap(
              response,
              preferredKeys: const <String>['collection'],
            ) ??
            _decodeResponseMap(response) ??
            const <String, dynamic>{};
        return payload;
      } else {
        throw Exception('Failed to create collection: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.createCollection failed: $e');
      rethrow;
    }
  }

  /// Update collection
  /// PUT /api/collections/:id
  Future<Map<String, dynamic>> updateCollection({
    required String collectionId,
    String? name,
    String? description,
    bool? isPublic,
    String? thumbnailUrl,
  }) async {
    _throwIfIpfsFallbackUnavailable('Collection editing');
    try {
      await _ensureAuthBeforeWrite();
      final payload = <String, dynamic>{
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (isPublic != null) 'isPublic': isPublic,
        if (thumbnailUrl != null) 'thumbnailUrl': thumbnailUrl,
      };

      if (kDebugMode &&
          AppConfig.enableNetworkLogging &&
          payload.containsKey('thumbnailUrl')) {
        AppConfig.networkLog(
          'PUT',
          '$baseUrl/api/collections/$collectionId',
          data: <String, dynamic>{'thumbnailUrl': payload['thumbnailUrl']},
        );
      }

      final response = await _put(
        Uri.parse('$baseUrl/api/collections/$collectionId'),
        headers: _getHeaders(),
        body: jsonEncode(payload),
        isIdempotent: true,
      );

      if (response.statusCode == 200) {
        final payload = _extractSuccessfulEntityMap(
              response,
              preferredKeys: const <String>['collection'],
            ) ??
            _decodeResponseMap(response) ??
            const <String, dynamic>{};
        return payload;
      }
      throw Exception(
        'Failed to update collection: ${response.statusCode} ${response.body}',
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Delete collection
  /// DELETE /api/collections/:id
  Future<void> deleteCollection(String collectionId) async {
    try {
      final response = await _delete(
        Uri.parse('$baseUrl/api/collections/$collectionId'),
        headers: _getHeaders(),
        isIdempotent: true,
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to delete collection: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.deleteCollection failed: $e');
      rethrow;
    }
  }

  /// Add artwork to collection
  /// POST /api/collections/:id/artworks
  Future<void> addArtworkToCollection({
    required String collectionId,
    required String artworkId,
    String? notes,
  }) async {
    try {
      final response = await _post(
        Uri.parse('$baseUrl/api/collections/$collectionId/artworks'),
        headers: _getHeaders(),
        isIdempotent: true,
        body: jsonEncode({
          'artworkId': artworkId,
          if (notes != null) 'notes': notes,
        }),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to add artwork to collection: ${response.statusCode}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.addArtworkToCollection failed: $e',
      );
      rethrow;
    }
  }

  /// Remove artwork from collection
  /// DELETE /api/collections/:id/artworks/:artworkId
  Future<void> removeArtworkFromCollection({
    required String collectionId,
    required String artworkId,
  }) async {
    try {
      final response = await _delete(
        Uri.parse('$baseUrl/api/collections/$collectionId/artworks/$artworkId'),
        headers: _getHeaders(),
        isIdempotent: true,
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to remove artwork from collection: ${response.statusCode}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.removeArtworkFromCollection failed: $e',
      );
      rethrow;
    }
  }

  // ==================== Notifications Endpoints ====================

  /// Get user notifications
  /// GET /api/notifications
  Future<List<Map<String, dynamic>>> getNotifications({
    int page = 1,
    int limit = 50,
    bool unreadOnly = false,
    String? type,
  }) async {
    try {
      return await getNotificationsOrThrow(
        page: page,
        limit: limit,
        unreadOnly: unreadOnly,
        type: type,
      );
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.getNotifications failed: $e');
      return [];
    }
  }

  /// Get user notifications while preserving request and response failures.
  ///
  /// Most callers use [getNotifications] and keep its historical empty-on-
  /// failure contract. State owners that need to distinguish an empty list
  /// from an unavailable read use this method.
  Future<List<Map<String, dynamic>>> getNotificationsOrThrow({
    int page = 1,
    int limit = 50,
    bool unreadOnly = false,
    String? type,
  }) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
      'unreadOnly': unreadOnly.toString(),
    };

    if (type != null) {
      queryParams['type'] = type;
    }

    final uri = Uri.parse(
      '$baseUrl/api/notifications',
    ).replace(queryParameters: queryParams);
    final response = await _get(uri, headers: _getHeaders());

    if (response.statusCode == 200) {
      final jsonData = jsonDecode(response.body) as Map<String, dynamic>;
      final notifications = jsonData['data'] as List<dynamic>;
      return notifications.map((e) => e as Map<String, dynamic>).toList();
    } else {
      throw Exception(
        'Failed to fetch notifications: ${response.statusCode}',
      );
    }
  }

  /// Get unread notification count
  /// GET /api/notifications/unread-count
  Future<int> getUnreadNotificationCount() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/notifications/unread-count'),
        headers: _getHeaders(),
      );

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body) as Map<String, dynamic>;
        return jsonData['unreadCount'] as int? ?? 0;
      } else {
        return 0;
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getUnreadNotificationCount failed: $e',
      );
      return 0;
    }
  }

  /// Fetches the authoritative account-scoped notification and message
  /// unread totals. A null result means the snapshot could not be fetched;
  /// callers should retain their last known values rather than display zero.
  /// GET /api/notifications/unread-summary
  Future<NotificationUnreadSummary?> getUnreadNotificationSummary() async {
    try {
      final response = await _get(
        Uri.parse('$baseUrl/api/notifications/unread-summary'),
        headers: _getHeaders(),
      );
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      return NotificationUnreadSummary.fromJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.getUnreadNotificationSummary failed: $e',
      );
      return null;
    }
  }

  /// Mark notification as read
  /// PUT /api/notifications/:id/read
  Future<void> markNotificationAsRead(String notificationId) async {
    try {
      final response = await _put(
        Uri.parse('$baseUrl/api/notifications/$notificationId/read'),
        headers: _getHeaders(),
        isIdempotent: true,
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to mark notification as read: ${response.statusCode}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.markNotificationAsRead failed: $e',
      );
      rethrow;
    }
  }

  /// Mark all notifications as read
  /// PUT /api/notifications/read-all
  Future<void> markAllNotificationsAsRead() async {
    try {
      final response = await _put(
        Uri.parse('$baseUrl/api/notifications/read-all'),
        headers: _getHeaders(),
        isIdempotent: true,
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to mark all notifications as read: ${response.statusCode}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.markAllNotificationsAsRead failed: $e',
      );
      rethrow;
    }
  }

  /// Delete notification
  /// DELETE /api/notifications/:id
  Future<void> deleteNotification(String notificationId) async {
    try {
      final response = await _delete(
        Uri.parse('$baseUrl/api/notifications/$notificationId'),
        headers: _getHeaders(),
        isIdempotent: true,
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to delete notification: ${response.statusCode}',
        );
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.deleteNotification failed: $e');
      rethrow;
    }
  }

  /// An invalid or unbound receipt fails closed instead of silently removing
  /// the only local evidence of an uncertain account closure.
  // The receipt is read once and then served from memory: every authenticated
  // request consults it, and a platform round trip per request is neither
  // cheap nor needed. Every write path below updates or invalidates it.
  String? _closureReceiptRaw;
  bool _closureReceiptLoaded = false;
  final Set<String> _acceptedClosureOperationIds = <String>{};

  @visibleForTesting
  Duration closureReceiptStorageTimeout = const Duration(seconds: 10);

  @visibleForTesting
  Duration? closureDeleteTimeoutForTesting;

  Future<T> _closureStorage<T>(Future<T> operation) =>
      operation.timeout(closureReceiptStorageTimeout);

  Future<AccountClosureReceipt?> _storedClosureReceipt() async {
    if (!_closureReceiptLoaded) {
      try {
        _closureReceiptRaw = await _closureStorage(
          _credentialStore.readClosureReceipt(),
        );
        _closureReceiptLoaded = true;
      } on MissingPluginException {
        // No secure-storage plugin on this platform: no receipt can have been
        // stored (saving requires the same plugin), so there is none to honour.
        return null;
      }
    }
    final raw = _closureReceiptRaw;
    if (raw == null) return null;
    final receipt = AccountClosureReceipt.tryDecodeStored(raw);
    if (receipt == null) throw StateError('Closure receipt is unavailable');
    return receipt;
  }

  /// Whether a stored receipt quarantines [token]'s account.
  Future<bool> _isClosurePendingFor(String token) async {
    final stored = await _storedClosureReceipt();
    final accountKey = _accountKeyOf(token);
    return stored != null &&
        accountKey.isNotEmpty &&
        stored.accountId == accountKey;
  }

  /// A pending closure keeps its account out of the app: a session for that
  /// account is refused while the receipt remains unresolved. Another
  /// account can sign in without destroying the originating receipt.
  Future<void> _reconcileClosureReceiptFor(String accountKey) async {
    if (_credentialStore.receiptCleanupPending) _closureReceiptLoaded = false;
    final stored = await _storedClosureReceipt();
    if (stored == null) return;
    if (accountKey.isNotEmpty && stored.accountId == accountKey) {
      throw _AuthSessionClosureRefusal();
    }
  }

  /// Read the separately stored, status-only account closure capability.
  ///
  /// Signed out, the receipt is returned so its status stays recoverable after
  /// closure. While signed in, it is returned only to the account that
  /// requested it. Another account's receipt is never recovered or displayed.
  Future<AccountClosureReceipt?> loadAccountClosureReceipt() async {
    final receipt = await _storedClosureReceipt();
    if (receipt == null) return null;
    final session = (_authToken ?? '').trim();
    if (session.isEmpty) return receipt;
    final current = _accountKeyOf(session);
    return current.isNotEmpty && current == receipt.accountId ? receipt : null;
  }

  /// Stores a receipt. While signed in, it must belong to that account.
  Future<void> saveAccountClosureReceipt(
    AccountClosureReceipt receipt, {
    AccountClosureReceipt? replacing,
  }) async {
    final epoch = _authSessionEpoch;
    final session = (_authToken ?? '').trim();
    if (session.isNotEmpty && _accountKeyOf(session) != receipt.accountId) {
      throw StateError('Closure receipt belongs to another account');
    }
    final previous = await _storedClosureReceipt();
    if (epoch != _authSessionEpoch) {
      throw StateError('Account closure session changed');
    }
    AuthAttempt.active?.check();
    final sameReceipt = previous?.sameStatusCapability(receipt) ?? false;
    final sameReplacement = previous != null &&
        replacing != null &&
        previous.sameStatusCapability(replacing);
    if (previous != null && !sameReceipt && !sameReplacement) {
      throw StateError('Another account has an unresolved closure receipt');
    }
    // The device already holds this receipt, accepted: nothing to write, and
    // nothing a failed write could take back.
    if (sameReceipt && previous!.accepted) return;
    _closureReceiptLoaded = false;
    try {
      await _closureStorage(
          _credentialStore.saveClosureReceipt(receipt.encode()));
    } catch (_) {
      _closureReceiptLoaded = false;
      unawaited(_settleClosureReceiptFailure(receipt, replacing));
      rethrow;
    }
    _closureReceiptRaw = receipt.encode();
    _closureReceiptLoaded = true;
  }

  /// An uncertain closure must never regain authority by deleting its receipt.
  Future<void> clearAccountClosureReceipt() async {
    if (await _storedClosureReceipt() != null) {
      throw StateError('Closure status must remain available');
    }
  }

  /// The device keeps one receipt. Another account's gives way only once the
  /// server has said what became of that closure; without an answer it stays.
  Future<AccountClosureReceipt?> _makeRoomForClosureReceipt() async {
    final previous = await _storedClosureReceipt();
    if (previous == null) return null;
    try {
      await _requestAccountClosureStatus(previous);
      return previous.copyWith(accepted: true);
    } on BackendApiRequestException catch (error) {
      if (!_isClosureNotFound(error)) rethrow;
      // A receipt that once received DELETE 200 remains the predecessor even
      // if a later status read says missing. B's refusal must restore A.
      if (previous.accepted ||
          _acceptedClosureOperationIds.contains(previous.operationId)) {
        return previous.copyWith(accepted: true);
      }
      await _discardClosureReceipt(previous);
      return null;
    }
  }

  /// Removes exactly [receipt], restoring only its own predecessor when the
  /// slot is empty after removal.
  Future<void> _discardClosureReceipt(
    AccountClosureReceipt receipt, {
    AccountClosureReceipt? replacedReceipt,
  }) async {
    _closureReceiptLoaded = false;
    await _closureStorage(_credentialStore.settleClosureReceipt(
      receipt.encode(),
      replacement: replacedReceipt?.encode(),
    ));
    _closureReceiptLoaded = false;
  }

  Future<void> _settleClosureReceiptFailure(
    AccountClosureReceipt receipt,
    AccountClosureReceipt? replacedReceipt,
  ) async {
    try {
      await _discardClosureReceipt(
        receipt,
        replacedReceipt: replacedReceipt,
      );
    } catch (_) {
      // The credential store queue still runs this cleanup after the timeout.
    }
  }

  Future<void> _settleClosureDeleteResponse(
    http.Response response,
    AccountClosureReceipt receipt,
    AccountClosureReceipt? replacedReceipt,
    String path,
  ) async {
    if (response.statusCode == 200 || response.statusCode == 204) {
      await _recordClosureAccepted(receipt, restoreIfMissing: true);
      return;
    }
    if (_refusedDelete(BackendApiRequestException(
      statusCode: response.statusCode,
      path: path,
      body: response.body,
    ))) {
      try {
        await _discardClosureReceipt(
          receipt,
          replacedReceipt: replacedReceipt,
        );
      } catch (_) {
        // The refusal result is final; cleanup remains queued by the store.
      }
    }
  }

  Future<void> _recordClosureAccepted(
    AccountClosureReceipt receipt, {
    required bool restoreIfMissing,
  }) async {
    _acceptedClosureOperationIds.add(receipt.operationId);
    if (receipt.accepted) return;
    _closureReceiptLoaded = false;
    try {
      await _closureStorage(
        _credentialStore.restoreClosureReceiptIfEmpty(
          receipt.copyWith(accepted: true).encode(),
          replacing: receipt.encode(),
          restoreIfMissing: restoreIfMissing,
        ),
      );
    } catch (_) {
      // The serialized store operation may finish after this bounded wait.
    }
    _closureReceiptLoaded = false;
  }

  /// A client error the server answered definitively, which cannot be the
  /// result of an earlier committed attempt. 401 and 404 can mean the account
  /// is already gone, and 408 and 409 can mean an earlier attempt is still
  /// running. Those stay ambiguous, so they are not refusals.
  static bool _refusedDelete(BackendApiRequestException refusal) {
    if (refusal.statusCode == 401) return isRecentSignInRequired(refusal);
    if (refusal.statusCode == 503) {
      // Only the explicit pre-handler failure envelopes prove refusal.
      // A bare code or an unrecognised database failure is ambiguous.
      try {
        final body = jsonDecode(refusal.body ?? '');
        return body is Map &&
            body['success'] == false &&
            (body['errorCode'] == 'AUTH_UNAVAILABLE' ||
                body['code'] == 'NODE_NOT_WRITABLE' ||
                body['code'] == 'NODE_WRITABLE_CHECK_FAILED');
      } on FormatException {
        return false;
      }
    }
    return _isDefinitiveClosureRefusal(refusal.statusCode);
  }

  static bool _isDefinitiveClosureRefusal(int statusCode) =>
      statusCode >= 400 &&
      statusCode < 500 &&
      statusCode != 401 &&
      statusCode != 404 &&
      statusCode != 408 &&
      statusCode != 409;

  static bool _isClosureNotFound(BackendApiRequestException error) {
    if (error.statusCode != 404) return false;
    try {
      final body = jsonDecode(error.body ?? '');
      return body is Map && body['errorCode'] == 'CLOSURE_NOT_FOUND';
    } on FormatException {
      return false;
    }
  }

  Future<AccountClosureStatus> _requestAccountClosureStatus(
    AccountClosureReceipt receipt,
  ) async {
    final response = await _post(
      Uri.parse('$baseUrl/api/auth/account-closure/status'),
      includeAuth: false,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${receipt.statusToken}',
      },
      body: jsonEncode({'operationId': receipt.operationId}),
      isIdempotent: true,
    );
    if (response.statusCode != 200) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: '/api/auth/account-closure/status',
        body: response.body,
      );
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final status = AccountClosureStatus.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
    await _recordClosureAccepted(receipt, restoreIfMissing: true);
    return status;
  }

  /// The state of the closure [receipt] belongs to.
  ///
  /// With [allowNotStarted], a stored receipt the server knows no closure for is
  /// removed and [AccountClosureNotStartedException] is thrown. Only a check the
  /// person asked for may do that: right after the request, a slow DELETE can
  /// still be on its way.
  Future<AccountClosureStatus> getAccountClosureStatus(
    AccountClosureReceipt receipt, {
    bool allowNotStarted = false,
    AccountClosureReceipt? replacedReceipt,
  }) async {
    final session = (_authToken ?? '').trim();
    if (session.isNotEmpty && _accountKeyOf(session) != receipt.accountId) {
      throw StateError('Closure receipt belongs to another account');
    }
    try {
      return await _requestAccountClosureStatus(receipt);
    } on BackendApiRequestException catch (error) {
      if (!allowNotStarted || !_isClosureNotFound(error)) rethrow;
      if (receipt.accepted ||
          _acceptedClosureOperationIds.contains(receipt.operationId)) {
        rethrow;
      }
      final stored = await _storedClosureReceipt();
      if (stored?.sameStatusCapability(receipt) == true) {
        await _discardClosureReceipt(
          receipt,
          replacedReceipt: replacedReceipt,
        );
      }
      throw const AccountClosureNotStartedException();
    }
  }

  /// Delete the authenticated account (`users.id` from the JWT).
  ///
  /// This is the only correct way to delete an account from settings. It
  /// requires a valid backend token and never selects the account by wallet
  /// address. Throws when unauthenticated or when the backend rejects the
  /// request.
  ///
  /// [onStage] reports progress with the session epoch in effect, so the
  /// caller can tell a failure before DELETE from one after it. Returns the
  /// session epoch left by the local sign-out.
  /// DELETE /api/auth/me
  @override
  Future<int> deleteMyAccount({
    AccountClosureStageListener? onStage,
    AccountClosureReceiptListener? onReceipt,
  }) async {
    if (!_credentialStore.closureReceiptPersistenceAvailable) {
      throw StateError('Secure closure receipt storage unavailable');
    }
    final owner = AuthAttempt.active;
    owner?.check();
    final initialEpoch = _authSessionEpoch;
    final token = (_authToken ?? '').trim();
    if (token.isEmpty) {
      await loadAuthToken();
      owner?.check();
      if (initialEpoch != _authSessionEpoch) {
        throw StateError('Account closure session changed');
      }
    }
    if ((_authToken ?? '').trim().isEmpty) {
      throw Exception(
        'Authentication required: sign in again before deleting your account.',
      );
    }
    final closureEpoch = _authSessionEpoch;
    final closureToken = _authToken!;
    // The receipt is bound to this account. Without an account key it could
    // not be bound, so nothing is prepared or sent.
    final closureAccountId = _accountKeyOf(closureToken);
    if (closureAccountId.isEmpty) {
      throw StateError('Account closure needs an account-scoped session');
    }
    void requireSameSession() {
      owner?.check();
      if (_authSessionEpoch != closureEpoch || _authToken != closureToken) {
        throw StateError('Account closure session changed');
      }
    }

    if (await _isClosurePendingFor(closureToken)) {
      throw StateError(_closurePendingRefusal);
    }
    requireSameSession();

    final closureHeaders = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $closureToken',
    };
    onStage?.call(AccountClosureStage.preparing, closureEpoch);
    requireSameSession();
    try {
      // Obtain and verify storage of a status-only receipt before revoking login.
      // If DELETE commits but the response is lost, this capability still works.
      final prepared = await _post(
        Uri.parse('$baseUrl/api/auth/account-closure/prepare'),
        includeAuth: false,
        headers: closureHeaders,
        body: '{}',
        isIdempotent: true,
      );
      if (prepared.statusCode != 200) {
        throw BackendApiRequestException(
          statusCode: prepared.statusCode,
          path: '/api/auth/account-closure/prepare',
          body: null,
        );
      }
      requireSameSession();
      final preparedBody = jsonDecode(prepared.body) as Map<String, dynamic>;
      final receipt = AccountClosureReceipt.fromPrepared(
        Map<String, dynamic>.from(preparedBody['closure'] as Map),
        accountId: closureAccountId,
      );
      AccountClosureReceipt? replacedReceipt;
      var receiptSaved = false;
      try {
        replacedReceipt = await _makeRoomForClosureReceipt();
        requireSameSession();
        await saveAccountClosureReceipt(receipt, replacing: replacedReceipt);
        receiptSaved = true;
        requireSameSession();
        onReceipt?.call(receipt, replacedReceipt);
      } catch (_) {
        // No DELETE left: this receipt closes nothing and must not keep the
        // account out.
        if (receiptSaved) {
          await _discardClosureReceipt(
            receipt,
            replacedReceipt: replacedReceipt,
          );
        }
        rethrow;
      }
      try {
        final response = await _request(
          'DELETE',
          Uri.parse('$baseUrl/api/auth/me'),
          closureReceipt: receipt,
          replacedClosureReceipt: replacedReceipt,
          includeAuth: false,
          headers: closureHeaders,
          isIdempotent: false,
          expectedSessionEpoch: closureEpoch,
          timeout: closureDeleteTimeoutForTesting ?? AppConfig.requestTimeout,
          onDispatch: () => onStage?.call(
            AccountClosureStage.deleting,
            closureEpoch,
          ),
        );
        if (response.statusCode != 200 && response.statusCode != 204) {
          throw BackendApiRequestException(
            statusCode: response.statusCode,
            path: '/api/auth/me',
            body: response.body,
          );
        }
      } on BackendApiRequestException catch (refusal) {
        if (_refusedDelete(refusal)) {
          requireSameSession();
          onStage?.call(AccountClosureStage.refused, closureEpoch);
        }
        rethrow;
      }
      requireSameSession();
      // Revoke the in-memory session synchronously. The coordinator can now
      // report acceptance from the receipt, while the settings flow starts
      // the shared local cleanup without holding the status page closed.
      final clearedEpoch = _invalidateAuthSession();
      onStage?.call(AccountClosureStage.committed, clearedEpoch);
      return clearedEpoch;
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.deleteMyAccount failed (${e.runtimeType})',
      );
      rethrow;
    }
  }

  /// Existing wallet-scoped entry point for account closure.
  ///
  /// This closes the authenticated account through [deleteMyAccount], including
  /// its receipt protocol. The optional wallet only validates the current
  /// signed-in wallet; it never selects an account or changes authentication.
  /// Wallet-signed authority remains required for callers of this old entry.
  Future<void> deleteMyWalletScopedData({String? walletAddress}) async {
    if ((_authToken ?? '').trim().isEmpty) await loadAuthToken();
    final payload = _tryDecodeJwtPayload((_authToken ?? '').trim());
    final currentWallet = _tryExtractWalletFromToken(_authToken) ?? '';
    final requestedWallet = WalletUtils.canonical(walletAddress);
    final level = (payload?['authLevel'] ?? payload?['walletAuthority'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final provider =
        (payload?['authProvider'] ?? '').toString().trim().toLowerCase();
    if (currentWallet.isEmpty ||
        (level != 'wallet_signed' && provider != 'wallet_signature')) {
      throw StateError('Wallet-signed account authentication is required');
    }
    if (requestedWallet.isNotEmpty && requestedWallet != currentWallet) {
      throw StateError(
        'Account closure wallet does not match the signed-in account',
      );
    }
    await deleteMyAccount();
  }

  /// Existing deprecated name; this closes the authenticated account.
  @Deprecated('Use deleteMyAccount for account closure and its status receipt.')
  Future<void> deleteMyAccountData({String? walletAddress}) =>
      deleteMyWalletScopedData(walletAddress: walletAddress);

  // ==================== Search Endpoints ====================

  /// Universal search
  /// GET /api/search?q=xxx&type=all
  Future<Map<String, dynamic>> search({
    required String query,
    String type =
        'all', // all, profiles, artworks, institutions, collections, posts
    int limit = 20,
    int page = 1,
  }) async {
    try {
      final queryParams = <String, String>{
        'q': query,
        'type': type,
        'limit': limit.toString(),
        'page': page.toString(),
      };

      final uri = Uri.parse(
        '$baseUrl/api/search',
      ).replace(queryParameters: queryParams);
      final response = await _get(
        uri,
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw Exception('Search failed: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.search failed: $e');
      return {
        'success': false,
        'query': query,
        'totalResults': 0,
        'results': {},
      };
    }
  }

  /// Get search suggestions (autocomplete)
  /// GET /api/search/suggestions?q=xxx
  Future<List<Map<String, dynamic>>> getSearchSuggestions({
    required String query,
    int limit = 10,
    bool includeCollections = false,
    bool throwOnFailure = false,
  }) async {
    try {
      final queryParams = <String, String>{
        'q': query,
        'limit': limit.toString(),
        // Collection suggestions are opt-in on the backend so that clients
        // without the collection result kind never receive them.
        if (includeCollections) 'include': 'collections',
      };

      final uri = Uri.parse(
        '$baseUrl/api/search/suggestions',
      ).replace(queryParameters: queryParams);
      final key = _rateLimitKey('GET', uri);
      if (_isRateLimited(key)) {
        throw Exception(_rateLimitMessage(key));
      }

      final headers = _getHeaders(includeAuth: true);
      dynamic data;

      Future<dynamic> tryFetch(Uri target) async {
        final response = await _get(
          target,
          headers: headers,
          includeAuth: true,
        );
        if (_isSuccessStatus(response.statusCode)) {
          return jsonDecode(response.body);
        }
        if (response.statusCode == 429) {
          _markRateLimited(key, response, defaultWindowMs: 900000);
          throw Exception(_rateLimitMessage(key));
        }
        return null;
      }

      // Primary request (may return List or Map)
      data = await tryFetch(uri);

      // Orbit fallback when primary fails or returns empty
      if (data == null) {
        final fallbackUri = _withOrbitSource(uri);
        data = await tryFetch(fallbackUri);
      }

      if (data is List) {
        return data.whereType<Map<String, dynamic>>().toList();
      }
      if (data is Map<String, dynamic>) {
        final dynamic suggestions =
            data['suggestions'] ?? data['data'] ?? data['results'];
        if (suggestions is List) {
          return suggestions.whereType<Map<String, dynamic>>().toList();
        }
      }
      throw const FormatException('Missing search suggestions');
    } catch (e) {
      if (throwOnFailure) rethrow;
      AppConfig.debugPrint(
        'BackendApiService.getSearchSuggestions failed for "$query": $e',
      );
      return const [];
    }
  }

  /// Get trending search terms
  /// GET /api/search/trending
  Future<List<Map<String, dynamic>>> getTrendingSearches({
    int limit = 10,
    bool throwOnFailure = false,
  }) async {
    try {
      final queryParams = <String, String>{'limit': limit.toString()};

      final uri = Uri.parse(
        '$baseUrl/api/search/trending',
      ).replace(queryParameters: queryParams);
      final response = await _get(
        uri,
        includeAuth: false,
        headers: _getHeaders(includeAuth: false),
      );

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body) as Map<String, dynamic>;
        final trending = jsonData['trending'] as List<dynamic>;
        return trending.map((e) => e as Map<String, dynamic>).toList();
      } else {
        if (throwOnFailure) {
          throw StateError('Trending searches did not load.');
        }
        return [];
      }
    } catch (e) {
      if (throwOnFailure) rethrow;
      AppConfig.debugPrint('BackendApiService.getTrendingSearches failed: $e');
      return [];
    }
  }

  // ==================== Message Reactions ====================

  /// Add a reaction to a message
  /// POST /api/messages/:conversationId/messages/:messageId/reactions
  Future<void> addMessageReaction(
    String conversationId,
    String messageId,
    String emoji,
  ) async {
    try {
      final response = await _post(
        Uri.parse(
          '$baseUrl/api/messages/$conversationId/messages/$messageId/reactions',
        ),
        headers: _getHeaders(),
        isIdempotent: true,
        body: jsonEncode({'emoji': emoji}),
      );

      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Failed to add reaction: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint('BackendApiService.addMessageReaction failed: $e');
      rethrow;
    }
  }

  /// Remove a reaction from a message
  /// DELETE /api/messages/:conversationId/messages/:messageId/reactions
  Future<void> removeMessageReaction(
    String conversationId,
    String messageId,
    String emoji,
  ) async {
    try {
      final response = await _delete(
        Uri.parse(
          '$baseUrl/api/messages/$conversationId/messages/$messageId/reactions',
        ),
        headers: _getHeaders(),
        body: jsonEncode({'emoji': emoji}),
        isIdempotent: true,
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to remove reaction: ${response.statusCode}');
      }
    } catch (e) {
      AppConfig.debugPrint(
        'BackendApiService.removeMessageReaction failed: $e',
      );
      rethrow;
    }
  }
}

// Helper functions for model conversions
ArtMarker _artMarkerFromBackendJson(Map<String, dynamic> json) {
  String? stringVal(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  double doubleVal(dynamic v, double fallback) {
    if (v is num) return v.toDouble();
    final s = (v ?? '').toString().trim();
    if (s.isEmpty) return fallback;
    final parsed = double.tryParse(s);
    return parsed ?? fallback;
  }

  int intVal(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    final s = (v ?? '').toString().trim();
    if (s.isEmpty) return fallback;
    final parsed = int.tryParse(s);
    return parsed ?? fallback;
  }

  final mergedMeta = _mergeMarkerMetadata(json);
  final subjectType = stringVal(
    json['subjectType'] ??
        json['subject_type'] ??
        mergedMeta?['subjectType'] ??
        mergedMeta?['subject_type'],
  )?.toLowerCase();
  final subjectId = stringVal(
    json['subjectId'] ??
        json['subject_id'] ??
        mergedMeta?['subjectId'] ??
        mergedMeta?['subject_id'],
  );
  final markerType = stringVal(
    json['markerType'] ??
        json['type'] ??
        json['category'] ??
        mergedMeta?['markerType'] ??
        mergedMeta?['type'],
  )?.toLowerCase();

  // Expand artwork ID resolution beyond bare `artworkId` to include common metadata fallbacks.
  String? artworkId = stringVal(json['artworkId'] ?? json['artwork_id']);
  if (artworkId == null || artworkId.isEmpty) {
    final metaArtwork = mergedMeta ?? {};
    artworkId = stringVal(
      metaArtwork['linkedArtworkId'] ??
          metaArtwork['linked_artwork_id'] ??
          metaArtwork['artworkId'] ??
          metaArtwork['artwork_id'],
    );
  }
  final allowSubjectIdAsArtworkId = subjectId != null &&
      subjectId.isNotEmpty &&
      ((subjectType != null && subjectType.contains('artwork')) ||
          ((subjectType == null || subjectType.isEmpty) &&
              (markerType != null && markerType.contains('artwork'))));
  if ((artworkId == null || artworkId.isEmpty) && allowSubjectIdAsArtworkId) {
    artworkId = subjectId;
  }
  if ((artworkId == null || artworkId.isEmpty) &&
      json['artwork'] is Map<String, dynamic>) {
    artworkId = stringVal((json['artwork'] as Map<String, dynamic>)['id']);
  }

  final normalized = <String, dynamic>{
    'id': json['id'] ?? json['_id'] ?? '',
    'name': json['name'] ?? json['title'] ?? json['label'] ?? '',
    'description': json['description'] ?? json['summary'] ?? '',
    'latitude': doubleVal(json['latitude'] ?? json['lat'], 0.0),
    'longitude': doubleVal(json['longitude'] ?? json['lng'], 0.0),
    'artworkId': artworkId,
    'modelCID': json['modelCID'] ?? json['model_cid'],
    'modelURL': json['modelURL'] ?? json['model_url'],
    'storageProvider':
        json['storageProvider'] ?? json['storage_provider'] ?? 'hybrid',
    'scale': doubleVal(json['scale'], 1.0),
    'rotation': json['rotation'],
    'enableAnimation': json['enableAnimation'] ?? json['animate'] ?? false,
    'animationName': json['animationName'] ?? json['animation_name'],
    'enablePhysics': json['enablePhysics'] ?? false,
    'enableInteraction': json['enableInteraction'] ?? true,
    'metadata': mergedMeta,
    'tags': json['tags'],
    'category':
        json['category'] ?? json['markerType'] ?? json['type'] ?? 'General',
    'createdAt': json['createdAt'] ??
        json['created_at'] ??
        DateTime.now().toIso8601String(),
    'updatedAt': json['updatedAt'] ?? json['updated_at'],
    'createdBy': json['createdBy'] ??
        json['created_by'] ??
        json['ownerWalletAddress'] ??
        json['owner_wallet_address'] ??
        mergedMeta?['ownerWalletAddress'] ??
        mergedMeta?['owner_wallet_address'] ??
        'system',
    'ownerWalletAddress': json['ownerWalletAddress'] ??
        json['owner_wallet_address'] ??
        mergedMeta?['ownerWalletAddress'] ??
        mergedMeta?['owner_wallet_address'],
    'viewCount': intVal(json['viewCount'] ?? json['views'], 0),
    'interactionCount': intVal(
      json['interactionCount'] ?? json['interactions'],
      0,
    ),
    'activationRadius': doubleVal(
      json['activationRadius'] ?? json['activation_radius'],
      50.0,
    ),
    'requiresProximity':
        json['requiresProximity'] ?? json['requires_proximity'] ?? true,
    'isPublic': json['isPublic'] ?? json['is_public'] ?? true,
    'isActive': json['isActive'] ?? json['is_active'] ?? true,
    'markerType': json['markerType'] ?? json['type'],
    'promotion': PromotionMetadata.readFrom(
      json,
      fallbackMaps: <Map<String, dynamic>?>[mergedMeta],
    ).toJson(),
  };

  return ArtMarker.fromMap(normalized);
}

Map<String, dynamic>? _mergeMarkerMetadata(Map<String, dynamic> json) {
  Map<String, dynamic>? metadata;

  void merge(dynamic source) {
    if (source is Map<String, dynamic>) {
      metadata ??= <String, dynamic>{};
      metadata!.addAll(source);
    } else if (source is Map) {
      metadata ??= <String, dynamic>{};
      metadata!.addAll(Map<String, dynamic>.from(source));
    }
  }

  merge(json['metadata']);
  merge(json['meta']);
  merge(json['marker_data'] ?? json['markerData']);
  if (json['promotion'] is Map) {
    merge({'promotion': json['promotion']});
  }

  final subjectType = json['subjectType'] ?? json['subject_type'];
  final subjectId = json['subjectId'] ?? json['subject_id'];
  final subjectTitle = json['subjectTitle'] ?? json['subject_title'];
  final subjectLabel = json['subjectLabel'] ?? json['subject_label'];
  final subjectCategory = json['subjectCategory'] ?? json['subject_category'];
  if (subjectType != null &&
      (metadata?['subjectType'] ?? metadata?['subject_type']) == null) {
    merge({'subjectType': subjectType});
  }
  if (subjectId != null &&
      (metadata?['subjectId'] ?? metadata?['subject_id']) == null) {
    merge({'subjectId': subjectId});
  }
  if (subjectTitle != null &&
      (metadata?['subjectTitle'] ?? metadata?['subject_title']) == null) {
    merge({'subjectTitle': subjectTitle});
  }
  if (subjectLabel != null &&
      (metadata?['subjectLabel'] ?? metadata?['subject_label']) == null) {
    merge({'subjectLabel': subjectLabel});
  }
  if (subjectCategory != null &&
      (metadata?['subjectCategory'] ?? metadata?['subject_category']) == null) {
    merge({'subjectCategory': subjectCategory});
  }

  final artworkPreview = json['artwork'];
  if (artworkPreview is Map) {
    merge({'artwork': artworkPreview});
  }

  return metadata;
}

Artwork parseArtworkFromBackendJson(Map<String, dynamic> json) {
  String stringVal(dynamic v, [String fallback = '']) {
    if (v == null) return fallback;
    return v.toString();
  }

  String? nullableString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  double? doubleVal(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value);
    }
    return null;
  }

  int? intVal(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      return int.tryParse(value);
    }
    return null;
  }

  bool? boolVal(dynamic value) {
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (['true', '1', 'yes', 'y', 'on'].contains(normalized)) return true;
      if (['false', '0', 'no', 'n', 'off'].contains(normalized)) return false;
    }
    return null;
  }

  DateTime? parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value);
    }
    if (value is int) {
      // Assume milliseconds since epoch
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return null;
  }

  Map<String, double>? normalizeRotation(dynamic raw) {
    Map<String, double>? convert(Map source) {
      final result = <String, double>{};
      source.forEach((key, value) {
        final parsed = doubleVal(value);
        if (parsed != null) {
          result[key.toString()] = parsed;
        }
      });
      return result.isEmpty ? null : result;
    }

    if (raw is Map<String, dynamic>) {
      return convert(raw);
    }
    if (raw is Map) {
      return convert(
        raw.cast<dynamic, dynamic>().map(
              (key, value) => MapEntry(key.toString(), value),
            ),
      );
    }
    return null;
  }

  Map<String, dynamic> extractMetadata() {
    final metadata = <String, dynamic>{};
    void addMeta(String key, dynamic value) {
      if (value == null) return;
      metadata[key] = value;
    }

    if (json['metadata'] is Map<String, dynamic>) {
      metadata.addAll(json['metadata'] as Map<String, dynamic>);
    }

    addMeta('walletAddress', json['walletAddress'] ?? json['wallet_address']);
    addMeta('creatorId', json['creatorId'] ?? json['creator_id']);
    addMeta('creators', json['artists'] ?? json['creators']);
    addMeta(
      'creatorWallets',
      json['creatorWallets'] ?? json['creatorWalletAddresses'],
    );
    addMeta(
      'artist_name_byline',
      json['artist_name_byline'] ??
          json['artistNameByline'] ??
          json['artist_byline'] ??
          json['artistByline'],
    );
    // Artwork reads carry the written place inside `location`.
    final place = json['location'];
    addMeta(
      'locationName',
      json['locationName'] ?? (place is Map ? place['name'] : null),
    );
    addMeta('nft', json['nft']);
    addMeta('price', json['price']);
    addMeta('currency', json['currency']);
    addMeta('isForSale', json['isForSale']);
    addMeta('imageCID', json['imageCID'] ?? json['image_cid']);
    addMeta('publicRef', json['publicRef'] ?? json['public_ref']);
    addMeta(
      'canonicalSource',
      json['canonicalSource'] ?? json['canonical_source'],
    );
    addMeta(
      'publicManifestCid',
      json['publicManifestCid'] ?? json['public_manifest_cid'],
    );
    addMeta(
      'publicRecordCid',
      json['publicRecordCid'] ?? json['public_record_cid'],
    );
    addMeta(
      'publicRegistry',
      json['publicRegistry'] ?? json['public_registry'],
    );
    addMeta('cidRegistry', json['cidRegistry'] ?? json['cid_registry']);
    addMeta('poap', json['poap']);
    addMeta('promotion', json['promotion']);
    // Image attribution (photographer / licence), surfaced in detail screens.
    addMeta('imageAuthor', json['imageAuthor'] ?? json['image_author']);
    addMeta('imageLicense', json['imageLicense'] ?? json['image_license']);
    addMeta(
      'imageAttribution',
      json['imageAttribution'] ?? json['image_attribution'],
    );
    addMeta(
      'imageSourceUrl',
      json['imageSourceUrl'] ?? json['image_source_url'],
    );
    addMeta('attributionNote', json['attributionNote']);
    addMeta('pageHeading', json['pageHeading']);
    addMeta('canonicalId', json['canonicalId']);
    if (place is Map) {
      addMeta('locationIsApproximate', place['isApproximate']);
    }

    return metadata;
  }

  String? pickString(List<dynamic> candidates) {
    for (final candidate in candidates) {
      final value = nullableString(candidate);
      if (value != null) return value;
    }
    return null;
  }

  final stats = json['stats'] as Map<String, dynamic>?;
  final locationJson = json['location'] as Map<String, dynamic>?;

  final id = stringVal(json['id'] ?? json['_id'] ?? '');
  final title = stringVal(json['title'] ?? json['name'] ?? '');
  // Cultural authorship is the explicit artist only. The uploader/owner wallet
  // (`walletAddress`) is a different role and is never promoted to the artist;
  // an unattributed artwork carries an empty artist and is rendered as the
  // localized "Unknown artist" by the surfaces that show it.
  final artist =
      pickString([json['artist'], json['artistName'], json['artist_name']]) ??
          '';

  final rawImage = pickString([
    json['imageUrl'],
    json['imageURL'],
    json['image_url'],
    json['coverUrl'],
    json['coverURL'],
    json['cover_url'],
    json['coverImage'],
    json['cover_image'],
    json['coverImageUrl'],
    json['cover_image_url'],
    json['mediaUrl'],
    json['media_url'],
  ]);

  final nftJson = json['nft'] is Map<String, dynamic>
      ? (json['nft'] as Map<String, dynamic>)
      : (json['nft'] is Map
          ? Map<String, dynamic>.from(json['nft'] as Map)
          : null);

  final arAsset =
      (json['arAsset'] ?? json['ar_asset']) as Map<String, dynamic>?;
  final rawModelUrl = pickString([
    json['model3DURL'],
    json['model3dURL'],
    json['model3dUrl'],
    json['model_url'],
    json['modelURL'],
    json['model_3d_url'],
    arAsset?['url'],
    arAsset?['modelUrl'],
  ]);
  final modelUrl = MediaUrlResolver.resolve(rawModelUrl);
  final modelCid = pickString([
    json['model3DCID'],
    json['model3dCID'],
    json['model3dCid'],
    json['model_cid'],
    json['model_3d_cid'],
    arAsset?['cid'],
  ]);

  final latCandidate = doubleVal(json['latitude'] ?? json['lat']);
  final lngCandidate = doubleVal(json['longitude'] ?? json['lng']);
  final locationLat = locationJson != null
      ? doubleVal(locationJson['lat'] ?? locationJson['latitude'])
      : null;
  final locationLng = locationJson != null
      ? doubleVal(locationJson['lng'] ?? locationJson['longitude'])
      : null;
  final hasLocation = (latCandidate != null && lngCandidate != null) ||
      (locationLat != null && locationLng != null);
  double lat = latCandidate ?? locationLat ?? 0.0;
  double lng = lngCandidate ?? locationLng ?? 0.0;

  final likesCount = intVal(json['likesCount']) ??
      intVal(json['likes']) ??
      intVal(json['likes_count']) ??
      intVal(stats?['likes']) ??
      intVal(stats?['likesCount']);

  final commentsCount = intVal(json['commentsCount']) ??
      intVal(json['comments']) ??
      intVal(json['comments_count']) ??
      intVal(stats?['comments']) ??
      intVal(stats?['commentsCount']);

  final viewsCount = intVal(json['viewsCount']) ??
      intVal(json['viewCount']) ??
      intVal(json['views']) ??
      intVal(stats?['views']) ??
      intVal(stats?['viewCount']);

  final discoveryCount = intVal(json['discoveryCount']) ??
      intVal(json['discoveries']) ??
      intVal(stats?['discoveries']);

  final resolvedTags = () {
    final rawTags = json['tags'];
    if (rawTags is List) {
      return rawTags.map((e) => e.toString()).toList();
    }
    if (rawTags is String && rawTags.isNotEmpty) {
      return rawTags
          .split(',')
          .map((tag) => tag.trim())
          .where((tag) => tag.isNotEmpty)
          .toList();
    }
    return <String>[];
  }();

  final metadata = extractMetadata();
  metadata['hasLocation'] = hasLocation;
  final imageCid = pickString([
    json['imageCID'],
    json['image_cid'],
    metadata['imageCID'],
    metadata['image_cid'],
    json['cid'],
  ]);
  // Cover chain: the image field first, then the stored CID as an IPFS
  // reference (gateway chain). An unsafe or unresolvable field is skipped, and
  // nothing is passed through raw.
  final normalizedImageUrl = MediaUrlResolver.firstDisplayUrl(<String?>[
    rawImage,
    MediaUrlResolver.ipfsReferenceForCid(imageCid),
  ]);
  final arScale = doubleVal(
    json['arScale'] ?? json['ar_scale'] ?? arAsset?['scale'],
  );
  final arRotation = normalizeRotation(
    json['arRotation'] ??
        json['ar_rotation'] ??
        json['rotation'] ??
        arAsset?['rotation'],
  );

  final markerIdCandidate = nullableString(
    json['arMarkerId'] ?? json['markerId'] ?? json['marker_id'],
  );

  final arConfigId = nullableString(
    json['arConfigId'] ??
        json['ar_config_id'] ??
        (json['arConfig'] is Map<String, dynamic>
            ? (json['arConfig'] as Map<String, dynamic>)['id']
            : null) ??
        (json['ar_config'] is Map<String, dynamic>
            ? (json['ar_config'] as Map<String, dynamic>)['id']
            : null),
  );

  final arStatusRaw = nullableString(json['arStatus'] ?? json['ar_status']);
  final arStatus = ArtworkArStatusApi.fromApiValue(arStatusRaw);

  List<String> parseStringList(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return <String>[];
      if (trimmed.startsWith('[')) {
        try {
          final parsed = jsonDecode(trimmed);
          if (parsed is List) {
            return parsed
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        } catch (_) {}
      }
      return trimmed
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return <String>[];
  }

  final galleryUrls = parseStringList(
    json['galleryUrls'] ??
        json['gallery_urls'] ??
        json['gallery'] ??
        json['mediaGallery'],
  )
      .map((u) => MediaUrlResolver.resolveDisplayUrl(u))
      .whereType<String>()
      .toList();

  List<Map<String, dynamic>> parseGalleryMeta(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return const <Map<String, dynamic>>[];
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          return decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false);
        }
      } catch (_) {
        return const <Map<String, dynamic>>[];
      }
    }
    return const <Map<String, dynamic>>[];
  }

  final legacyGalleryMeta = parseGalleryMeta(
    json['galleryMeta'] ?? json['gallery_meta'],
  );

  // Match photos by the same URL the gallery displays. Dart's Uri normalizes
  // host case, default ports and path segments without discarding the query.
  String? imageKey(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    final resolved = MediaUrlResolver.resolveDisplayUrl(raw.trim());
    if (resolved == null || resolved.isEmpty) return null;
    final uri = Uri.tryParse(resolved);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return uri.normalizePath().toString();
  }

  // The first appearance fixes the position. Only nonempty fields supplied
  // for this exact photo can supersede an earlier credit.
  final photos = <String, Map<String, dynamic>>{};
  for (final image in parseGalleryMeta(json['images'])) {
    final url = imageKey(image['url']);
    if (url == null) continue;
    final entry = photos.putIfAbsent(url, () => {'url': url});
    for (final field in image.entries) {
      final value = field.value;
      if (field.key == 'url' ||
          value == null ||
          (value is String && value.trim().isEmpty)) {
        continue;
      }
      entry.putIfAbsent(field.key, () => value);
    }
  }
  final galleryMeta = <Map<String, dynamic>>[];
  if (photos.isEmpty) {
    galleryMeta.addAll(legacyGalleryMeta);
  } else {
    final urls = {...photos.keys, ...galleryUrls};
    galleryUrls
      ..clear()
      ..addAll(urls);
    galleryMeta.addAll(photos.values);
    for (final legacy in legacyGalleryMeta) {
      final photo = photos[imageKey(legacy['url'])];
      if (photo == null) {
        galleryMeta.add(legacy);
      } else {
        for (final field in legacy.entries) {
          photo.putIfAbsent(field.key, () => field.value);
        }
      }
    }
  }

  final coverPhotoKey = imageKey(normalizedImageUrl);
  final coverPhoto = coverPhotoKey == null ? null : photos[coverPhotoKey];
  if (coverPhoto != null) {
    void copyCoverField(String target, List<String> sources) {
      final existing = metadata[target];
      if (existing is String && existing.trim().isNotEmpty) return;
      for (final source in sources) {
        final value = coverPhoto[source];
        if (value is String && value.trim().isNotEmpty) {
          metadata[target] = value.trim();
          return;
        }
      }
    }

    copyCoverField('imageAuthor', const ['imageAuthor', 'author']);
    copyCoverField('imageLicense', const ['imageLicense', 'license']);
    copyCoverField(
        'imageAttribution', const ['imageAttribution', 'creditText']);
    copyCoverField('imageSourceUrl',
        const ['imageSourceUrl', 'sourceUrl', 'sourceRevisionUrl']);
  }
  final poapJson = json['poap'] is Map<String, dynamic>
      ? (json['poap'] as Map<String, dynamic>)
      : (json['poap'] is Map
          ? Map<String, dynamic>.from(json['poap'] as Map)
          : null);
  final poapModeRaw = pickString([
    json['poapMode'],
    json['poap_mode'],
    poapJson?['mode'],
    poapJson?['poapMode'],
  ]);
  final poapMode = ArtworkPoapModeApi.fromApiValue(poapModeRaw);
  final poapEnabled = boolVal(
        poapJson?['enabled'] ?? json['poapEnabled'] ?? json['poap_enabled'],
      ) ??
      (poapMode != ArtworkPoapMode.none);
  final poapEventId = pickString([
    poapJson?['eventId'],
    poapJson?['event_id'],
    json['poapEventId'],
    json['poap_event_id'],
  ]);
  final poapClaimUrl = pickString([
    poapJson?['claimUrl'],
    poapJson?['claim_url'],
    json['poapClaimUrl'],
    json['poap_claim_url'],
  ]);
  final poapValidFrom = parseDate(
    poapJson?['validFrom'] ??
        poapJson?['valid_from'] ??
        json['poapValidFrom'] ??
        json['poap_valid_from'],
  );
  final poapValidTo = parseDate(
    poapJson?['validTo'] ??
        poapJson?['valid_to'] ??
        json['poapValidTo'] ??
        json['poap_valid_to'],
  );
  final poapRewardAmount = intVal(
    poapJson?['rewardAmount'] ??
        poapJson?['reward_amount'] ??
        json['poapRewardAmount'] ??
        json['poap_reward_amount'],
  );
  final poapTitle = pickString([
    poapJson?['title'],
    poapJson?['poapTitle'],
    json['poapTitle'],
    json['poap_title'],
  ]);
  final poapDescription = pickString([
    poapJson?['description'],
    poapJson?['poapDescription'],
    json['poapDescription'],
    json['poap_description'],
  ]);
  final poapImageRaw = pickString([
    poapJson?['imageUrl'],
    poapJson?['image_url'],
    poapJson?['poapImageUrl'],
    json['poapImageUrl'],
    json['poap_image_url'],
  ]);
  // An unresolvable POAP image is no image: the raw string is never passed on.
  final poapImageUrl = MediaUrlResolver.resolveDisplayUrl(poapImageRaw);

  final walletAddress = nullableString(
    json['walletAddress'] ?? json['wallet_address'],
  );
  final isPublic = boolVal(json['isPublic'] ?? json['is_public']) ?? true;
  final isActive = boolVal(json['isActive'] ?? json['is_active']) ?? true;
  final editorialState = nullableString(
    json['editorialState'] ?? json['editorial_state'],
  )?.toLowerCase();
  final isForSale = boolVal(json['isForSale'] ?? json['is_for_sale']) ?? false;
  final price = doubleVal(json['price']);
  final currency = nullableString(json['currency']);
  final isNft =
      boolVal(json['isNft'] ?? json['is_nft'] ?? nftJson) ?? (nftJson != null);
  final nftMintAddress = pickString([
    json['nftMintAddress'],
    json['nft_mint_address'],
    nftJson?['mintAddress'],
    nftJson?['mint_address'],
  ]);
  final nftMetadataUri = pickString([
    json['nftMetadataUri'],
    json['nft_metadata_uri'],
    nftJson?['metadataUri'],
    nftJson?['metadata_uri'],
    nftJson?['uri'],
  ]);
  final createdAt = parseDate(json['createdAt'] ?? json['created_at']);
  final updatedAt = parseDate(json['updatedAt'] ?? json['updated_at']);
  final discoveredAt = parseDate(json['discoveredAt'] ?? json['discovered_at']);
  final discoveryUserId = nullableString(
    json['discoveryUserId'] ?? json['discovery_user_id'],
  );
  final isFavoriteByCurrentUser =
      boolVal(json['isFavoriteByCurrentUser'] ?? json['isFavorited']) ?? false;
  final discoveredFlag = boolVal(
        json['isDiscovered'] ?? json['discovered'] ?? json['is_discovered'],
      ) ??
      false;

  ArtworkStatus status = ArtworkStatus.undiscovered;
  final statusRaw = nullableString(
    json['status'] ?? json['artworkStatus'] ?? json['artwork_status'],
  );
  if (statusRaw != null) {
    final normalized = statusRaw.toLowerCase().trim().replaceAll(
          RegExp(r'[^a-z]'),
          '',
        );

    if (normalized == 'favorite' || normalized == 'favourite') {
      status = ArtworkStatus.favorite;
    } else if (normalized == 'undiscovered' || normalized == 'notdiscovered') {
      status = ArtworkStatus.undiscovered;
    } else if (normalized == 'discovered' || normalized == 'discover') {
      status = ArtworkStatus.discovered;
    } else if (normalized.contains('favorite')) {
      status = ArtworkStatus.favorite;
    } else if (normalized.contains('undiscover') ||
        normalized.contains('notdiscover')) {
      status = ArtworkStatus.undiscovered;
    } else if (normalized.contains('discover')) {
      status = ArtworkStatus.discovered;
    }
  }
  if (isFavoriteByCurrentUser) {
    status = ArtworkStatus.favorite;
  } else if (status != ArtworkStatus.favorite &&
      (discoveredFlag || discoveredAt != null)) {
    status = ArtworkStatus.discovered;
  }
  final promotion = PromotionMetadata.readFrom(
    json,
    fallbackMaps: <Map<String, dynamic>?>[metadata],
  );

  return Artwork(
    id: id,
    walletAddress: walletAddress,
    title: title,
    artist: artist,
    authorProfile: ArtworkAuthorProfile.tryParse(
      json['authorProfile'] ?? json['author_profile'],
    ),
    description: stringVal(json['description'] ?? json['summary'] ?? '', ''),
    imageUrl: normalizedImageUrl,
    galleryUrls: galleryUrls,
    galleryMeta: galleryMeta,
    position: LatLng(lat, lng),
    status: status,
    rewards: json['rewards'] as int? ?? intVal(json['reward']) ?? 10,
    category: stringVal(json['category'] ?? json['collection'], 'General'),
    model3DURL: modelUrl,
    model3DCID: modelCid,
    spatialCaptureCount: intVal(
          json['spatialCaptureCount'] ?? json['spatial_capture_count'],
        ) ??
        0,
    arEnabled: boolVal(json['arEnabled']) ??
        boolVal(json['isAREnabled']) ??
        boolVal(json['isArEnabled']) ??
        boolVal(json['is_ar_enabled']) ??
        (arAsset != null),
    arMarkerId: markerIdCandidate,
    arConfigId: arConfigId,
    arStatus: arStatus,
    arScale: arScale,
    arRotation: arRotation,
    arEnableAnimation: boolVal(
      json['arEnableAnimation'] ??
          json['enableAnimation'] ??
          json['animationEnabled'] ??
          arAsset?['enableAnimation'],
    ),
    arAnimationName: nullableString(
      json['arAnimationName'] ?? json['animationName'] ?? arAsset?['animation'],
    ),
    isPublic: isPublic,
    isActive: isActive,
    editorialState: editorialState,
    isForSale: isForSale,
    price: price,
    currency: currency,
    isNft: isNft,
    nftMintAddress: nftMintAddress,
    nftMetadataUri: nftMetadataUri,
    createdAt: createdAt ?? DateTime.now(),
    hasCreatedAt: createdAt != null,
    averageRating: doubleVal(json['averageRating'] ??
        json['average_rating'] ??
        stats?['averageRating']),
    ratingsCount: intVal(json['ratingsCount'] ??
        json['ratings_count'] ??
        stats?['ratingsCount']),
    updatedAt: updatedAt,
    discoveredAt: discoveredAt,
    discoveryUserId: discoveryUserId,
    tags: resolvedTags,
    likesCount: likesCount,
    commentsCount: commentsCount,
    viewsCount: viewsCount,
    discoveryCount: discoveryCount,
    isLikedByCurrentUser:
        boolVal(json['isLikedByCurrentUser'] ?? json['isLiked']) ?? false,
    isFavoriteByCurrentUser: isFavoriteByCurrentUser,
    poapMode: poapMode,
    poapEnabled: poapEnabled,
    poapEventId: poapEventId,
    poapClaimUrl: poapClaimUrl,
    poapValidFrom: poapValidFrom,
    poapValidTo: poapValidTo,
    poapRewardAmount: poapRewardAmount,
    poapTitle: poapTitle,
    poapDescription: poapDescription,
    poapImageUrl: poapImageUrl,
    metadata: metadata.isEmpty ? null : metadata,
    mediaPreview: ArtworkMediaPreviewDescriptor.tryParse(json['mediaPreview']),
    mediaPreviewProvided: json.containsKey('mediaPreview'),
    promotion: promotion,
  );
}

CommunityLikeUser _communityLikeUserFromBackendJson(Map<String, dynamic> json) {
  return _backendApiCommunityLikeUserFromBackendJson(json);
}

Map<String, dynamic> _buildCommunityPostPayload({
  required String content,
  String category = 'post',
  List<String>? mediaUrls,
  List<String>? mediaCids,
  String? artworkId,
  String? subjectType,
  String? subjectId,
  List<CommunitySubjectRef>? subjects,
  String? postType,
  List<String>? tags,
  List<String>? mentions,
  CommunityLocation? location,
  String? locationName,
  double? locationLat,
  double? locationLng,
}) {
  return _backendApiBuildCommunityPostPayload(
    content: content,
    category: category,
    mediaUrls: mediaUrls,
    mediaCids: mediaCids,
    artworkId: artworkId,
    subjectType: subjectType,
    subjectId: subjectId,
    subjects: subjects,
    postType: postType,
    tags: tags,
    mentions: mentions,
    location: location,
    locationName: locationName,
    locationLat: locationLat,
    locationLng: locationLng,
  );
}

/// Keeps list rows with a usable raw string ID before strict model parsing.
/// Non-map rows remain for each caller's existing shape validation to handle.
List<dynamic> filterRowsWithNonEmptyStringIds(
  List<dynamic> rows,
  String label,
) {
  final kept = <dynamic>[];
  var dropped = 0;
  for (final row in rows) {
    if (row is! Map) {
      kept.add(row);
      continue;
    }
    final id = row['id'];
    if (id is String && id.trim().isNotEmpty) {
      kept.add(row);
    } else {
      dropped++;
    }
  }
  if (dropped > 0) {
    AppConfig.debugPrint(
      'BackendApiService: $label dropped $dropped rows with invalid IDs',
    );
  }
  return kept;
}

CommunityPost _communityPostFromBackendJson(Map<String, dynamic> json) {
  return _backendApiCommunityPostFromBackendJson(json);
}

GroupPostPreview? _groupPostPreviewFromJson(dynamic raw) {
  return _backendApiGroupPostPreviewFromJson(raw);
}

CommunityGroupSummary _communityGroupSummaryFromJson(
  Map<String, dynamic> json,
) {
  return _backendApiCommunityGroupSummaryFromJson(json);
}

Comment _commentFromBackendJson(Map<String, dynamic> json) {
  return _backendApiCommentFromBackendJson(json);
}

List<Comment> _nestComments(List<Comment> comments) {
  return _backendApiNestComments(comments);
}
