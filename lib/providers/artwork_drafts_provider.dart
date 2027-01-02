import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../l10n/app_localizations.dart';
import '../config/config.dart';
import '../models/artwork.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/profile_package_mutation_tracker.dart';
import '../services/telemetry/contribution_type.dart';
import '../services/telemetry/telemetry_service.dart';

class ArtworkDraftGalleryItem {
  final Uint8List bytes;
  final String fileName;
  final int? width;
  final int? height;
  final String? mimeType;
  final int? sizeBytes;

  const ArtworkDraftGalleryItem({
    required this.bytes,
    required this.fileName,
    this.width,
    this.height,
    this.mimeType,
    this.sizeBytes,
  });
}

class DraftCollaborationInvite {
  final String invitedIdentifier;
  final String? displayName;
  final String? username;
  final String? avatarUrl;
  final String role;

  const DraftCollaborationInvite({
    required this.invitedIdentifier,
    this.displayName,
    this.username,
    this.avatarUrl,
    required this.role,
  });

  String get identityKey {
    final normalized = invitedIdentifier.trim().toLowerCase();
    return normalized.startsWith('@') ? normalized.substring(1) : normalized;
  }

  DraftCollaborationInvite copyWith({
    String? invitedIdentifier,
    String? displayName,
    String? username,
    String? avatarUrl,
    String? role,
  }) {
    return DraftCollaborationInvite(
      invitedIdentifier: invitedIdentifier ?? this.invitedIdentifier,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      role: role ?? this.role,
    );
  }
}

class ArtworkDraftState {
  /// Whose words these are; empty for a visitor.
  String accountKey = AccountIdentity.accountKey;

  String title = '';

  /// The cultural author of the work, exactly as the user typed it. It is
  /// never prefilled from the signed-in account: authorship is an explicit
  /// statement, and blank means unattributed.
  String artistName = '';

  /// "I am the creator": the signed-in account declares itself the author.
  /// Only this flag is sent, never an account id.
  bool authoredBySelf = false;
  String description = '';
  String category = 'Digital Art';
  String tagsCsv = '';

  bool isPublic = true;

  bool locationEnabled = false;
  String? locationName;
  double? latitude;
  double? longitude;

  Uint8List? coverBytes;
  String? coverFileName;
  int? coverWidth;
  int? coverHeight;

  final List<ArtworkDraftGalleryItem> gallery = [];

  ArtworkPoapMode poapMode = ArtworkPoapMode.none;
  String poapEventId = '';
  String poapClaimUrl = '';
  String poapTitle = '';
  String poapDescription = '';
  int poapClaimDurationDays = 7;
  Uint8List? poapImageBytes;
  String? poapImageFileName;
  int? poapImageWidth;
  int? poapImageHeight;
  int poapRewardAmount = 1;
  DateTime? poapValidFrom;
  DateTime? poapValidTo;

  bool arEnabled = false;

  bool mintNftAfterPublish = false;
  String nftSeriesName = '';
  String nftSeriesDescription = '';
  int nftTotalSupply = 100;
  double nftMintPrice = 50.0;
  double nftRoyaltyPercent = 10.0;

  int currentStep = 0;
  bool isSubmitting = false;
  double uploadProgress = 0;
  String? submitError;

  final List<DraftCollaborationInvite> collaborationInvites =
      <DraftCollaborationInvite>[];

  /// The work this draft became. Once set, the draft is never sent again.
  Artwork? createdArtwork;

  /// Something was typed, chosen or attached, so leaving would lose it.
  bool get hasInput =>
      title.trim().isNotEmpty ||
      artistName.trim().isNotEmpty ||
      authoredBySelf ||
      description.trim().isNotEmpty ||
      tagsCsv.trim().isNotEmpty ||
      category != 'Digital Art' ||
      locationEnabled ||
      coverBytes != null ||
      gallery.isNotEmpty ||
      poapMode != ArtworkPoapMode.none ||
      arEnabled ||
      mintNftAfterPublish ||
      collaborationInvites.isNotEmpty;
}

class ArtworkDraftsProvider extends ChangeNotifier {
  final BackendApiService _api;
  final Map<String, ArtworkDraftState> _drafts = {};
  final Map<String, Map<String, dynamic>> _feeCache = {};
  final Map<String, DateTime> _feeCacheUpdatedAt = {};

  final TelemetryService _telemetry;

  ArtworkDraftsProvider({BackendApiService? api, TelemetryService? telemetry})
      : _api = api ?? BackendApiService(),
        _telemetry = telemetry ?? TelemetryService() {
    AccountIdentity.addSessionStartListener(_adoptVisitorDrafts);
    AccountIdentity.addAnotherAccountListener(_forgetDrafts);
  }

  /// What a visitor wrote stays with them when they sign in.
  void _adoptVisitorDrafts() {
    for (final draft in _drafts.values) {
      if (draft.accountKey.isEmpty) {
        draft.accountKey = AccountIdentity.accountKey;
      }
    }
  }

  /// Another person took over. After an expired session its own person finds
  /// the words again.
  void _forgetDrafts() {
    _drafts.removeWhere(
        (_, draft) => draft.accountKey != AccountIdentity.accountKey);
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeSessionStartListener(_adoptVisitorDrafts);
    AccountIdentity.removeAnotherAccountListener(_forgetDrafts);
    super.dispose();
  }

  String createDraft() {
    final now = DateTime.now().microsecondsSinceEpoch;
    // Random.secure() is not supported on Flutter web.
    // On Flutter web, Random.nextInt(max) has a max range constraint and
    // passing 2^32 (or values that may coerce to 0) can throw RangeError.
    // A 31-bit range is sufficient for entropy when combined with the timestamp.
    final rand = Random().nextInt(1 << 31);
    final id = 'draft_${now}_$rand';
    _drafts[id] = ArtworkDraftState();
    notifyListeners();
    return id;
  }

  ArtworkDraftState? getDraft(String draftId) => _drafts[draftId];

  int get accountGeneration => AccountIdentity.accountEpoch;

  bool isAccountGenerationCurrent(int generation) =>
      generation == AccountIdentity.accountEpoch;

  void clearSubmitError(String draftId) {
    final draft = _drafts[draftId];
    if (draft == null || draft.submitError == null) return;
    draft.submitError = null;
    notifyListeners();
  }

  void disposeDraft(String draftId) {
    _drafts.remove(draftId);
    notifyListeners();
  }

  void setStep(String draftId, int step) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    if (draft.currentStep == step) return;
    draft.currentStep = step;
    // A publish error belongs to the step it was pressed on.
    draft.submitError = null;
    notifyListeners();
  }

  void updateBasics({
    required String draftId,
    String? title,
    String? artistName,
    bool? authoredBySelf,
    String? description,
    String? category,
    String? tagsCsv,
    bool? isPublic,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    if (title != null) draft.title = title;
    if (artistName != null) draft.artistName = artistName;
    if (authoredBySelf != null) draft.authoredBySelf = authoredBySelf;
    if (description != null) draft.description = description;
    if (category != null) draft.category = category;
    if (tagsCsv != null) draft.tagsCsv = tagsCsv;
    if (isPublic != null) draft.isPublic = isPublic;
    notifyListeners();
  }

  void updateLocation({
    required String draftId,
    bool? enabled,
    String? locationName,
    double? latitude,
    double? longitude,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    if (enabled != null) draft.locationEnabled = enabled;
    if (!draft.locationEnabled) {
      draft.locationName = null;
      draft.latitude = null;
      draft.longitude = null;
      notifyListeners();
      return;
    }
    draft.locationName = locationName;
    draft.latitude = latitude;
    draft.longitude = longitude;
    notifyListeners();
  }

  void setCover({
    required String draftId,
    required Uint8List bytes,
    required String fileName,
    int? width,
    int? height,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    draft.coverBytes = bytes;
    draft.coverFileName = fileName;
    draft.coverWidth = width;
    draft.coverHeight = height;
    notifyListeners();
  }

  void clearCover(String draftId) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    draft.coverBytes = null;
    draft.coverFileName = null;
    draft.coverWidth = null;
    draft.coverHeight = null;
    notifyListeners();
  }

  void addGalleryItems(String draftId, List<ArtworkDraftGalleryItem> items) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    if (items.isEmpty) return;
    draft.gallery.addAll(items);
    notifyListeners();
  }

  void removeGalleryItem(String draftId, int index) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    if (index < 0 || index >= draft.gallery.length) return;
    draft.gallery.removeAt(index);
    notifyListeners();
  }

  void reorderGallery(String draftId, int oldIndex, int newIndex) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    if (oldIndex < 0 || oldIndex >= draft.gallery.length) return;
    var targetIndex = newIndex;
    if (targetIndex < 0) targetIndex = 0;
    if (targetIndex > draft.gallery.length) targetIndex = draft.gallery.length;
    if (oldIndex < targetIndex) targetIndex -= 1;
    final item = draft.gallery.removeAt(oldIndex);
    draft.gallery.insert(targetIndex, item);
    notifyListeners();
  }

  void updateOptionalFeatures({
    required String draftId,
    ArtworkPoapMode? poapMode,
    String? poapEventId,
    String? poapClaimUrl,
    String? poapTitle,
    String? poapDescription,
    int? poapClaimDurationDays,
    int? poapRewardAmount,
    DateTime? poapValidFrom,
    DateTime? poapValidTo,
    bool? arEnabled,
    bool? mintNftAfterPublish,
    String? nftSeriesName,
    String? nftSeriesDescription,
    int? nftTotalSupply,
    double? nftMintPrice,
    double? nftRoyaltyPercent,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    if (poapMode != null) draft.poapMode = poapMode;
    if (poapEventId != null) draft.poapEventId = poapEventId;
    if (poapClaimUrl != null) draft.poapClaimUrl = poapClaimUrl;
    if (poapTitle != null) draft.poapTitle = poapTitle;
    if (poapDescription != null) draft.poapDescription = poapDescription;
    if (poapClaimDurationDays != null) {
      draft.poapClaimDurationDays =
          poapClaimDurationDays < 1 ? 1 : poapClaimDurationDays;
    }
    if (poapRewardAmount != null) draft.poapRewardAmount = poapRewardAmount;
    draft.poapValidFrom = poapValidFrom ?? draft.poapValidFrom;
    draft.poapValidTo = poapValidTo ?? draft.poapValidTo;
    if (arEnabled != null) draft.arEnabled = arEnabled;
    if (mintNftAfterPublish != null) {
      draft.mintNftAfterPublish = mintNftAfterPublish;
    }
    if (nftSeriesName != null) draft.nftSeriesName = nftSeriesName;
    if (nftSeriesDescription != null) {
      draft.nftSeriesDescription = nftSeriesDescription;
    }
    if (nftTotalSupply != null && nftTotalSupply >= 1) {
      draft.nftTotalSupply = nftTotalSupply;
    }
    if (nftMintPrice != null && nftMintPrice >= 0) {
      draft.nftMintPrice = nftMintPrice;
    }
    if (nftRoyaltyPercent != null) {
      draft.nftRoyaltyPercent = nftRoyaltyPercent.clamp(0, 100).toDouble();
    }
    notifyListeners();
  }

  void setPoapImage({
    required String draftId,
    required Uint8List bytes,
    required String fileName,
    int? width,
    int? height,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    draft.poapImageBytes = bytes;
    draft.poapImageFileName = fileName;
    draft.poapImageWidth = width;
    draft.poapImageHeight = height;
    notifyListeners();
  }

  void clearPoapImage(String draftId) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    draft.poapImageBytes = null;
    draft.poapImageFileName = null;
    draft.poapImageWidth = null;
    draft.poapImageHeight = null;
    notifyListeners();
  }

  void addDraftCollaborationInvite({
    required String draftId,
    required DraftCollaborationInvite invite,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    final identityKey = invite.identityKey;
    if (identityKey.isEmpty) return;
    final role = _normalizeCollabRole(invite.role);
    final next = invite.copyWith(
      invitedIdentifier:
          invite.invitedIdentifier.trim().replaceFirst(RegExp(r'^@+'), ''),
      role: role,
    );
    final existingIndex = draft.collaborationInvites
        .indexWhere((item) => item.identityKey == identityKey);
    if (existingIndex >= 0) {
      draft.collaborationInvites[existingIndex] = next;
    } else {
      draft.collaborationInvites.add(next);
    }
    notifyListeners();
  }

  void updateDraftCollaborationInviteRole({
    required String draftId,
    required String invitedIdentifier,
    required String role,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    final identityKey = invitedIdentifier.trim().toLowerCase();
    if (identityKey.isEmpty) return;
    final index = draft.collaborationInvites
        .indexWhere((item) => item.identityKey == identityKey);
    if (index < 0) return;
    draft.collaborationInvites[index] = draft.collaborationInvites[index]
        .copyWith(role: _normalizeCollabRole(role));
    notifyListeners();
  }

  void removeDraftCollaborationInvite({
    required String draftId,
    required String invitedIdentifier,
  }) {
    final draft = _drafts[draftId];
    if (draft == null) return;
    final identityKey = invitedIdentifier.trim().toLowerCase();
    if (identityKey.isEmpty) return;
    draft.collaborationInvites
        .removeWhere((item) => item.identityKey == identityKey);
    notifyListeners();
  }

  void clearDraftCollaborationInvites(String draftId) {
    final draft = _drafts[draftId];
    if (draft == null || draft.collaborationInvites.isEmpty) return;
    draft.collaborationInvites.clear();
    notifyListeners();
  }

  String _normalizeCollabRole(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'admin':
      case 'publisher':
      case 'editor':
      case 'curator':
      case 'viewer':
        return raw.trim().toLowerCase();
      default:
        return 'viewer';
    }
  }

  Future<Map<String, dynamic>?> estimatePoapFees(ArtworkPoapMode mode) async {
    if (mode == ArtworkPoapMode.none) return null;
    if (!AppConfig.web3Enabled) return null;
    final action =
        mode == ArtworkPoapMode.kubusPoap ? 'kubus_poap_create' : 'poap_claim';
    final cacheKey = 'fees:none:$action';
    final now = DateTime.now();
    final cachedAt = _feeCacheUpdatedAt[cacheKey];
    if (cachedAt != null &&
        now.difference(cachedAt) < const Duration(minutes: 10)) {
      return _feeCache[cacheKey];
    }

    final result = await _api.estimateFees(network: 'none', action: action);
    if (result == null) return null;
    _feeCache[cacheKey] = result;
    _feeCacheUpdatedAt[cacheKey] = now;
    return result;
  }

  List<String> _parseTagsCsv(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return <String>[];
    return trimmed
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
  }

  Future<Artwork?> submitDraft({
    required String draftId,
    required String walletAddress,
    required AppLocalizations l10n,
  }) async {
    final draft = _drafts[draftId];
    if (draft == null) return null;
    if (draft.createdArtwork case final made?) return made;
    if (draft.isSubmitting) return null;

    // An empty wallet is a walletless account publishing under its session:
    // the backend takes the owner from the token. The caller decides whether
    // a session exists (a guest never reaches this point).
    final wallet = walletAddress.trim();
    // Each step asks again: once this person's session has ended, nothing more
    // of the work is sent.
    final epoch = AccountIdentity.accountEpoch;

    draft.isSubmitting = true;
    draft.submitError = null;
    draft.uploadProgress = 0;
    notifyListeners();

    // The publish operation itself is starting. Opening the creator, creating
    // the draft and editing its fields all happen before this line and are
    // deliberately not attempts — counting them would make the
    // started -> submitted ratio measure browsing rather than publishing.
    _noteContributionStarted();

    try {
      final coverBytes = draft.coverBytes;
      if (coverBytes == null) {
        draft.submitError = l10n.artworkDraftCoverRequired;
        return null;
      }

      await _api.ensureAuthLoaded(walletAddress: wallet);
      if (epoch != AccountIdentity.accountEpoch) return null;

      draft.uploadProgress = 0.05;
      notifyListeners();

      final coverUpload = await _api
          .uploadFile(
            fileBytes: coverBytes,
            fileName: draft.coverFileName ?? 'artwork_cover.png',
            fileType: 'image',
            metadata: {
              'source': 'artwork_creator',
              'folder': 'artworks/covers',
            },
            walletAddress: wallet,
          )
          .timeout(const Duration(minutes: 3));
      if (epoch != AccountIdentity.accountEpoch) return null;

      final coverUrl = coverUpload['uploadedUrl'] as String? ??
          coverUpload['data']?['url'] as String?;
      if (coverUrl == null || coverUrl.trim().isEmpty) {
        draft.submitError = l10n.artworkDraftCoverUploadFailed;
        return null;
      }

      final galleryUrls = <String>[];
      final galleryMeta = <Map<String, dynamic>>[];
      final totalGallery = draft.gallery.length;
      for (var i = 0; i < totalGallery; i++) {
        final item = draft.gallery[i];
        final baseProgress = 0.10 + (0.75 * (i / max(1, totalGallery)));
        draft.uploadProgress = baseProgress;
        notifyListeners();

        final uploaded = await _api
            .uploadFile(
              fileBytes: item.bytes,
              fileName: item.fileName,
              fileType: 'image',
              metadata: {
                'source': 'artwork_creator',
                'folder': 'artworks/gallery',
                'index': i.toString(),
              },
              walletAddress: wallet,
            )
            .timeout(const Duration(minutes: 3));
        if (epoch != AccountIdentity.accountEpoch) return null;

        final url = uploaded['uploadedUrl'] as String? ??
            uploaded['data']?['url'] as String?;
        if (url == null || url.trim().isEmpty) {
          draft.submitError = l10n.artworkDraftGalleryUploadFailed;
          return null;
        }
        galleryUrls.add(url);
        galleryMeta.add({
          'url': url,
          if (item.width != null) 'width': item.width,
          if (item.height != null) 'height': item.height,
          if (item.mimeType != null) 'mimeType': item.mimeType,
          if (item.sizeBytes != null) 'sizeBytes': item.sizeBytes,
          'fileName': item.fileName,
          'order': i,
        });
      }

      draft.uploadProgress = 0.88;
      notifyListeners();

      final title = draft.title.trim();
      final description = draft.description.trim();
      // Explicit authorship only: blank is sent as nothing, never as the
      // uploader. Same trim-and-blank-is-unknown rule as the edit screen.
      final artistName = draft.artistName.trim();
      if (title.isEmpty || description.isEmpty) {
        draft.submitError = l10n.artworkDraftTitleDescriptionRequired;
        return null;
      }

      final poapMode =
          !AppConfig.web3Enabled && draft.poapMode == ArtworkPoapMode.kubusPoap
              ? ArtworkPoapMode.none
              : draft.poapMode;
      final poapEventId = draft.poapEventId.trim();
      final poapClaimUrl = draft.poapClaimUrl.trim();
      final poapRewardAmount =
          AppConfig.web3Enabled ? max(1, draft.poapRewardAmount) : 0;

      if (poapMode == ArtworkPoapMode.existingPoap) {
        if (!AppConfig.isFeatureEnabled('attendance')) {
          draft.submitError = l10n.artworkDraftAttendanceUnavailable;
          return null;
        }
        if (poapEventId.isEmpty && poapClaimUrl.isEmpty) {
          draft.submitError = l10n.artworkDraftAttendanceIdOrUrlRequired;
          return null;
        }
      }

      if (poapMode == ArtworkPoapMode.kubusPoap &&
          !AppConfig.isFeatureEnabled('attendance')) {
        draft.submitError = l10n.artworkDraftAttendanceUnavailable;
        return null;
      }

      final lat = draft.locationEnabled ? draft.latitude : null;
      final lng = draft.locationEnabled ? draft.longitude : null;
      if (draft.locationEnabled && (lat != null || lng != null)) {
        if (lat == null || lng == null) {
          draft.submitError = l10n.artworkDraftCoordinatesRequired;
          return null;
        }
        if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
          draft.submitError = l10n.artworkDraftCoordinatesInvalid;
          return null;
        }
      }

      final locationName = draft.locationEnabled
          ? (draft.locationName?.trim().isNotEmpty == true
              ? draft.locationName!.trim()
              : null)
          : null;

      String? poapImageUrl;
      final wantsPoap = poapMode != ArtworkPoapMode.none;
      if (wantsPoap) {
        final poapBytes = draft.poapImageBytes;
        if (poapBytes != null && poapBytes.isNotEmpty) {
          draft.uploadProgress = max(draft.uploadProgress, 0.90);
          notifyListeners();
          final uploaded = await _api
              .uploadFile(
                fileBytes: poapBytes,
                fileName: draft.poapImageFileName ?? 'poap_badge.png',
                fileType: 'image',
                metadata: {
                  'source': 'artwork_creator',
                  'folder': 'poap/images',
                },
                walletAddress: wallet,
              )
              .timeout(const Duration(minutes: 3));
          if (epoch != AccountIdentity.accountEpoch) return null;
          poapImageUrl = uploaded['uploadedUrl'] as String? ??
              uploaded['data']?['url'] as String?;
          if (poapImageUrl == null || poapImageUrl.trim().isEmpty) {
            draft.submitError = l10n.artworkDraftAttendanceImageUploadFailed;
            return null;
          }
        } else {
          poapImageUrl = coverUrl;
        }
      }

      DateTime? poapValidFrom = draft.poapValidFrom;
      DateTime? poapValidTo = draft.poapValidTo;
      if (poapMode == ArtworkPoapMode.kubusPoap) {
        final claimDays = max(1, draft.poapClaimDurationDays);
        poapValidFrom ??= DateTime.now().toUtc();
        poapValidTo ??= poapValidFrom.add(Duration(days: claimDays));
      }

      final poapTitle =
          draft.poapTitle.trim().isNotEmpty ? draft.poapTitle.trim() : title;
      final poapDescription = draft.poapDescription.trim().isNotEmpty
          ? draft.poapDescription.trim()
          : description;

      draft.uploadProgress = max(draft.uploadProgress, 0.95);
      notifyListeners();

      final artwork = await _api.createArtworkRecord(
        title: title,
        description: description,
        imageUrl: coverUrl,
        walletAddress: wallet,
        artistName: artistName.isEmpty ? null : artistName,
        authoredBySelf: draft.authoredBySelf ? true : null,
        category: draft.category,
        tags: _parseTagsCsv(draft.tagsCsv),
        galleryUrls: galleryUrls,
        galleryMeta: galleryMeta.isEmpty ? null : galleryMeta,
        isPublic: draft.isPublic,
        enableAR: draft.arEnabled && AppConfig.isFeatureEnabled('ar'),
        // AR model is managed separately; do not attach model here.
        poapMode: poapMode,
        poapEnabled: poapMode != ArtworkPoapMode.none,
        poapEventId:
            poapMode == ArtworkPoapMode.existingPoap ? poapEventId : null,
        poapClaimUrl:
            poapMode == ArtworkPoapMode.existingPoap ? poapClaimUrl : null,
        poapTitle: wantsPoap ? poapTitle : null,
        poapDescription: wantsPoap ? poapDescription : null,
        poapImageUrl: poapImageUrl,
        poapValidFrom: poapValidFrom,
        poapValidTo: poapValidTo,
        poapRewardAmount: poapRewardAmount,
        locationName: locationName,
        latitude: lat,
        longitude: lng,
        metadata: {
          'source': 'artwork_creator_v2',
        },
      );
      if (epoch != AccountIdentity.accountEpoch) return null;

      if (artwork == null) {
        draft.submitError = l10n.artworkDraftPublishFailed;
        return null;
      }

      ProfilePackageMutationTracker.artworkChanged(
        artwork,
        kind: ProfilePackageMutationKind.artworkCreated,
      );

      // A durable artwork now exists. This is the activation boundary for an
      // artist arriving from an open-call campaign: reaching it requires no map
      // marker, and everything before it — uploaded cover, uploaded gallery,
      // validated fields — is not activation on its own.
      _noteContributionPublished();

      draft.createdArtwork = artwork;
      draft.uploadProgress = 1;
      notifyListeners();

      return artwork;
    } on BackendApiRequestException catch (e) {
      AppConfig.debugPrint('ArtworkDraftsProvider: submitDraft failed: $e');
      // Trying again cannot help these two, so they are named.
      draft.submitError = e.apiCode == 'CREATOR_CAPABILITY_REQUIRED'
          ? l10n.artworkDraftPublishNotAllowed
          : e.statusCode == 401
              ? l10n.artworkDraftPublishSignedOut
              : l10n.artworkDraftPublishFailed;
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ArtworkDraftsProvider: submitDraft failed: $e');
      }
      draft.submitError = l10n.artworkDraftPublishFailed;
      return null;
    } finally {
      draft.isSubmitting = false;
      notifyListeners();
    }
  }

  /// Telemetry is observability, never part of the publish transaction: it is
  /// fired and forgotten so a failed queue write, an unavailable
  /// SharedPreferences or a dead sender cannot turn a published artwork into a
  /// failed one.
  void _noteContributionStarted() {
    unawaited(
      _telemetry
          .trackContributionStarted(type: ContributionType.artwork)
          .catchError((_) {}),
    );
  }

  void _noteContributionPublished() {
    unawaited(
      _telemetry
          .trackSuccessfulContribution(ContributionType.artwork)
          .catchError((_) {}),
    );
  }
}
