import 'package:flutter/foundation.dart';

import '../community/community_interactions.dart';
import '../models/community_group.dart';
import '../models/community_subject.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../utils/page_progress.dart';
import '../services/profile_package_mutation_tracker.dart';
import 'community_subject_provider.dart';

class CommunityPostDraft {
  final String category;
  final List<String> tags;
  final List<String> mentions;
  final CommunityGroupSummary? targetGroup;
  final CommunityArtworkReference? artwork;
  final String? subjectType;
  final String? subjectId;
  final List<CommunitySubjectRef> subjects;
  final CommunityLocation? location;
  final String? locationLabel;

  const CommunityPostDraft({
    this.category = 'post',
    this.tags = const [],
    this.mentions = const [],
    this.targetGroup,
    this.artwork,
    this.subjectType,
    this.subjectId,
    this.subjects = const <CommunitySubjectRef>[],
    this.location,
    this.locationLabel,
  });

  CommunityPostDraft copyWith({
    String? category,
    List<String>? tags,
    List<String>? mentions,
    CommunityGroupSummary? targetGroup,
    bool clearGroup = false,
    CommunityArtworkReference? artwork,
    bool clearArtwork = false,
    String? subjectType,
    String? subjectId,
    List<CommunitySubjectRef>? subjects,
    bool clearSubject = false,
    CommunityLocation? location,
    bool clearLocation = false,
    String? locationLabel,
    bool clearLocationLabel = false,
  }) {
    return CommunityPostDraft(
      category: category ?? this.category,
      tags:
          tags != null ? List<String>.from(tags) : List<String>.from(this.tags),
      mentions: mentions != null
          ? List<String>.from(mentions)
          : List<String>.from(this.mentions),
      targetGroup: clearGroup ? null : (targetGroup ?? this.targetGroup),
      artwork: clearArtwork ? null : (artwork ?? this.artwork),
      subjectType: clearSubject ? null : (subjectType ?? this.subjectType),
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      subjects: clearSubject
          ? const <CommunitySubjectRef>[]
          : (subjects != null
              ? List<CommunitySubjectRef>.from(subjects)
              : List<CommunitySubjectRef>.from(this.subjects)),
      location: clearLocation ? null : (location ?? this.location),
      locationLabel:
          clearLocationLabel ? null : (locationLabel ?? this.locationLabel),
    );
  }
}

class CommunityHubProvider extends ChangeNotifier {
  CommunityHubProvider({BackendApiService? apiService})
      : _apiService = apiService ?? BackendApiService() {
    AccountIdentity.addListener(_handleAccountIdentityChanged);
  }

  final BackendApiService _apiService;
  CommunitySubjectProvider? _subjectProvider;
  // The account the group state was loaded for. Bumped by [_accountEpoch] on
  // every account change, so a response still in flight for the previous
  // account is dropped instead of written into the new account's state.
  String _heldAccountKey = AccountIdentity.accountKey;
  int _accountEpoch = 0;

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    super.dispose();
  }

  // ---------- Group directory state ----------
  static const int _groupsPageSize = 20;
  final List<CommunityGroupSummary> _groups = [];
  bool _groupsLoading = false;
  bool _groupsInitialized = false;
  PageProgress _groupsProgress = const PageProgress();
  int _nextGroupsPage = 1;
  String _currentSearchQuery = '';
  String? _groupsError;

  List<CommunityGroupSummary> get groups => List.unmodifiable(_groups);
  bool get groupsLoading => _groupsLoading;
  bool get groupsInitialized => _groupsInitialized;
  bool get hasMoreGroups => _groupsProgress.hasMore;
  String? get groupsError => _groupsError;
  String get currentGroupSearchQuery => _currentSearchQuery;

  /// Groups the caller belongs to or owns.
  List<CommunityGroupSummary> get joinedGroups =>
      _groups.where((g) => g.isMember || g.isOwner).toList(growable: false);

  /// Public groups the caller has not joined yet.
  List<CommunityGroupSummary> get discoverableGroups => _groups
      .where((g) => g.isPublic && !g.isMember && !g.isOwner)
      .toList(growable: false);

  Future<void> loadGroups({bool refresh = false, String? search}) async {
    if (_groupsLoading) return;
    final normalizedSearch = search?.trim() ?? _currentSearchQuery;
    final shouldReset = refresh || normalizedSearch != _currentSearchQuery;
    if (!shouldReset && !_groupsProgress.hasMore) return;
    final targetPage = shouldReset ? 1 : _nextGroupsPage;
    final epoch = _accountEpoch;

    if (shouldReset) {
      _groupsProgress = const PageProgress();
      _nextGroupsPage = 1;
    }

    _heldAccountKey = AccountIdentity.accountKey;
    _groupsLoading = true;
    _groupsError = null;
    notifyListeners();

    try {
      if (kDebugMode) {
        debugPrint(
            'CommunityHubProvider: groups fetch page=$targetPage refresh=$refresh search=${normalizedSearch.isNotEmpty}');
      }
      final results = await _apiService.listCommunityGroups(
        page: targetPage,
        limit: _groupsPageSize,
        search: normalizedSearch.isEmpty ? null : normalizedSearch,
      );
      if (epoch != _accountEpoch) return;
      final knownIds = targetPage == 1
          ? <String>{}
          : _groups.map((group) => group.id).toSet();
      final newGroups = <CommunityGroupSummary>[];
      var newGroupCount = 0;
      for (final summary in results) {
        if (!knownIds.add(summary.id)) {
          if (targetPage != 1) {
            final index = _groups.indexWhere((group) => group.id == summary.id);
            if (index != -1) _groups[index] = summary;
          }
          continue;
        }
        newGroups.add(summary);
        newGroupCount++;
      }
      if (targetPage == 1) {
        _groups
          ..clear()
          ..addAll(newGroups);
      } else {
        _groups.addAll(newGroups);
      }
      _groupsProgress = _groupsProgress.afterPage(
        succeeded: true,
        returnedCount: results.length,
        newItemCount: newGroupCount,
        pageSize: _groupsPageSize,
      );
      _nextGroupsPage = _groupsProgress.hasMore ? targetPage + 1 : targetPage;
      _currentSearchQuery = normalizedSearch;
      _groupsInitialized = true;
    } catch (e) {
      if (epoch != _accountEpoch) return;
      _groupsError = e.toString();
      // Avoid noisy logs in release; failing to load groups is non-fatal.
      if (kDebugMode) {
        debugPrint('CommunityHubProvider.loadGroups failed: $e');
      }
      // Still mark initialized so the UI can render an empty state instead
      // of blocking forever on a missing backend capability.
      _groupsInitialized = true;
    } finally {
      if (epoch == _accountEpoch) {
        _groupsLoading = false;
        notifyListeners();
      }
    }
  }

  void _replaceGroupSummary(CommunityGroupSummary summary) {
    final idx = _groups.indexWhere((g) => g.id == summary.id);
    if (idx != -1) {
      _groups[idx] = summary;
    } else {
      _groups.insert(0, summary);
    }
    notifyListeners();
  }

  Future<CommunityGroupSummary?> createGroup({
    required String name,
    String? description,
    bool isPublic = true,
    String? coverImage,
  }) async {
    final summary = await _apiService.createCommunityGroup(
      name: name,
      description: description,
      isPublic: isPublic,
      coverImage: coverImage,
    );
    if (summary != null) {
      _replaceGroupSummary(summary);
    }
    return summary;
  }

  /// A successful join always leaves the caller a member, even when the
  /// response carries no group row to replace the cached one with.
  Future<void> joinGroup(String groupId) async {
    final epoch = _accountEpoch;
    final summary = await _apiService.joinCommunityGroup(groupId);
    if (epoch != _accountEpoch) return;
    if (summary != null) {
      _replaceGroupSummary(summary.copyWith(isMember: true));
      return;
    }
    final idx = _groups.indexWhere((g) => g.id == groupId);
    if (idx != -1 && !_groups[idx].isMember) {
      _groups[idx] = _groups[idx].copyWith(
        isMember: true,
        memberCount: _groups[idx].memberCount + 1,
      );
      notifyListeners();
    }
  }

  Future<void> leaveGroup(String groupId) async {
    final epoch = _accountEpoch;
    final summary = await _apiService.leaveCommunityGroup(groupId);
    if (epoch != _accountEpoch) return;
    if (summary != null) {
      _replaceGroupSummary(summary);
    } else {
      final idx = _groups.indexWhere((g) => g.id == groupId);
      if (idx != -1) {
        _groups[idx] = _groups[idx].copyWith(isMember: false);
        notifyListeners();
      }
    }
  }

  // A group's membership and feed are the signed-in account's view. A switch
  // to another account (or sign-out) must not leave them on screen.
  void _handleAccountIdentityChanged() {
    final key = AccountIdentity.accountKey;
    // A same-account change (wallet link, re-issued token) keeps the state.
    if (key.isNotEmpty && key == _heldAccountKey) return;
    _clearAccountState();
  }

  void _clearAccountState() {
    _accountEpoch++;
    _heldAccountKey = AccountIdentity.accountKey;
    _groups.clear();
    _groupsLoading = false;
    _groupsInitialized = false;
    _groupsProgress = const PageProgress();
    _nextGroupsPage = 1;
    _currentSearchQuery = '';
    _groupsError = null;
    _groupPosts.clear();
    _groupPostsLoading.clear();
    _groupPostsProgress.clear();
    _groupPostsPage.clear();
    _groupPostsError.clear();
    if (_draft.targetGroup != null) {
      _draft = _draft.copyWith(clearGroup: true);
    }
    notifyListeners();
  }

  // ---------- Group posts state ----------
  static const int _groupPostsPageSize = 30;
  final Map<String, List<CommunityPost>> _groupPosts = {};
  final Map<String, bool> _groupPostsLoading = {};
  final Map<String, PageProgress> _groupPostsProgress = {};
  final Map<String, int> _groupPostsPage = {};
  final Map<String, String?> _groupPostsError = {};

  List<CommunityPost> groupPosts(String groupId) =>
      List.unmodifiable(_groupPosts[groupId] ?? const []);
  bool groupPostsLoading(String groupId) =>
      _groupPostsLoading[groupId] ?? false;
  bool groupPostsHasMore(String groupId) =>
      _groupPostsProgress[groupId]?.hasMore ?? true;
  String? groupPostsError(String groupId) => _groupPostsError[groupId];

  Future<void> loadGroupPosts(String groupId, {bool refresh = false}) async {
    if (_groupPostsLoading[groupId] == true) return;
    final progress = refresh
        ? const PageProgress()
        : (_groupPostsProgress[groupId] ?? const PageProgress());
    if (!refresh && !progress.hasMore) return;
    final targetPage = refresh ? 1 : (_groupPostsPage[groupId] ?? 1);
    final epoch = _accountEpoch;

    if (refresh) _groupPostsPage[groupId] = 1;
    _groupPostsProgress[groupId] = progress;

    _groupPostsLoading[groupId] = true;
    _groupPostsError[groupId] = null;
    notifyListeners();

    try {
      final posts = await _apiService.getGroupPosts(
        groupId,
        page: targetPage,
        limit: _groupPostsPageSize,
      );
      if (epoch != _accountEpoch) return;
      final existing = targetPage == 1
          ? <CommunityPost>[]
          : List<CommunityPost>.from(_groupPosts[groupId] ?? const []);
      final ids = existing.map((post) => post.id).toSet();
      var newPostCount = 0;
      for (final post in posts) {
        if (post.id.isEmpty || !ids.add(post.id)) continue;
        existing.add(post);
        newPostCount++;
      }
      _groupPosts[groupId] = existing;
      _subjectProvider?.primeFromPosts(_groupPosts[groupId] ?? const []);
      final nextProgress = progress.afterPage(
        succeeded: true,
        returnedCount: posts.length,
        newItemCount: newPostCount,
        pageSize: _groupPostsPageSize,
      );
      _groupPostsProgress[groupId] = nextProgress;
      _groupPostsPage[groupId] =
          nextProgress.hasMore ? targetPage + 1 : targetPage;
    } catch (e) {
      if (epoch != _accountEpoch) return;
      _groupPostsError[groupId] = e.toString();
      debugPrint('CommunityHubProvider.loadGroupPosts failed: $e');
    } finally {
      if (epoch == _accountEpoch) {
        _groupPostsLoading[groupId] = false;
        notifyListeners();
      }
    }
  }

  Future<CommunityPost?> submitGroupPost(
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
    String? locationLabel,
  }) async {
    final created = await _apiService.createGroupPost(
      groupId,
      content: content,
      idempotencyKey: idempotencyKey,
      imageUrl: imageUrl,
      mediaUrls: mediaUrls,
      mediaCids: mediaCids,
      artworkId: artworkId,
      subjectType: subjectType,
      subjectId: subjectId,
      subjects: subjects ??
          (subjectType != null && subjectId != null
              ? <CommunitySubjectRef>[
                  CommunitySubjectRef(type: subjectType, id: subjectId),
                ]
              : null),
      postType: postType,
      category: category,
      tags: tags,
      mentions: mentions,
      location: location,
      locationName: locationLabel ?? location?.name,
    );
    final existing = _groupPosts[groupId] ?? const [];
    _groupPosts[groupId] = [created, ...existing];
    ProfilePackageMutationTracker.postCreated(post: created);
    _subjectProvider?.primeFromPosts([created]);
    _groupPostsProgress[groupId] = const PageProgress();
    final preview = GroupPostPreview(
      id: created.id,
      content: created.content,
      createdAt: created.timestamp,
    );
    final idx = _groups.indexWhere((g) => g.id == groupId);
    if (idx != -1) {
      _groups[idx] = _groups[idx].copyWith(latestPost: preview);
    }
    notifyListeners();
    return created;
  }

  void removeGroupPost(String groupId, String postId) {
    final existing = _groupPosts[groupId];
    if (existing == null || existing.isEmpty) return;
    final updated = existing.where((post) => post.id != postId).toList();
    if (updated.length == existing.length) return;
    _groupPosts[groupId] = updated;
    CommunityPost? removed;
    for (final post in existing) {
      if (post.id == postId) {
        removed = post;
        break;
      }
    }
    if (removed != null) {
      ProfilePackageMutationTracker.postDeleted(
        authorWallet: removed.authorWallet ?? removed.authorId,
      );
    }
    notifyListeners();
  }

  // ---------- Art feed state ----------
  List<CommunityPost> _artFeed = const [];
  bool _artFeedLoading = false;
  String? _artFeedError;
  CommunityLocation? _artFeedCenter;
  double _artFeedRadiusKm = 3;
  PageProgress _artFeedProgress = const PageProgress();
  int _nextArtFeedPage = 1;
  int _artFeedPageSize = 20;
  String _artFeedSort = 'hybrid';

  List<CommunityPost> get artFeedPosts => _artFeed;
  bool get artFeedLoading => _artFeedLoading;
  String? get artFeedError => _artFeedError;
  CommunityLocation? get artFeedCenter => _artFeedCenter;
  double get artFeedRadiusKm => _artFeedRadiusKm;
  bool get artFeedHasMore => _artFeedProgress.hasMore;
  int get artFeedPageSize => _artFeedPageSize;

  void removeArtFeedPost(String postId) {
    if (_artFeed.isEmpty) return;
    final updated = _artFeed.where((post) => post.id != postId).toList();
    if (updated.length == _artFeed.length) return;
    _artFeed = updated;
    notifyListeners();
  }

  Future<void> loadArtFeed({
    required double latitude,
    required double longitude,
    double radiusKm = 3,
    int limit = 20,
    String sort = 'hybrid',
    bool refresh = false,
  }) async {
    if (_artFeedLoading) return;
    final pageSize = limit > 0 ? limit : _artFeedPageSize;
    final filtersChanged = _artFeedCenter == null ||
        _artFeedCenter!.lat != latitude ||
        _artFeedCenter!.lng != longitude ||
        _artFeedRadiusKm != radiusKm ||
        _artFeedPageSize != pageSize ||
        _artFeedSort != sort;
    final shouldReset = refresh || filtersChanged;
    if (!shouldReset && !_artFeedProgress.hasMore) return;
    final targetPage = shouldReset ? 1 : _nextArtFeedPage;
    if (shouldReset) {
      _artFeedProgress = const PageProgress();
      _nextArtFeedPage = 1;
    }
    _artFeedLoading = true;
    _artFeedError = null;
    notifyListeners();
    try {
      final incoming = await _apiService.getCommunityArtFeed(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
        limit: pageSize,
        page: targetPage,
        sort: sort,
      );

      final merged =
          targetPage == 1 ? <CommunityPost>[] : <CommunityPost>[..._artFeed];
      final existingIds = merged.map((post) => post.id).toSet();
      var newPostCount = 0;
      for (final post in incoming) {
        if (post.id.isEmpty || !existingIds.add(post.id)) continue;
        merged.add(post);
        newPostCount++;
      }
      _artFeed = merged;
      _subjectProvider?.primeFromPosts(_artFeed);

      _artFeedCenter = CommunityLocation(lat: latitude, lng: longitude);
      _artFeedRadiusKm = radiusKm;

      _artFeedProgress = _artFeedProgress.afterPage(
        succeeded: true,
        returnedCount: incoming.length,
        newItemCount: newPostCount,
        pageSize: pageSize,
      );
      _nextArtFeedPage = _artFeedProgress.hasMore ? targetPage + 1 : targetPage;
      _artFeedPageSize = pageSize;
      _artFeedSort = sort;
    } catch (e) {
      _artFeedError = e.toString();
      if (kDebugMode) {
        debugPrint('CommunityHubProvider.loadArtFeed failed: $e');
      }
    } finally {
      _artFeedLoading = false;
      notifyListeners();
    }
  }

  // ---------- Composer draft state ----------
  CommunityPostDraft _draft = const CommunityPostDraft();
  CommunityPostDraft get draft => _draft;

  int _composerOpenNonce = 0;
  int get composerOpenNonce => _composerOpenNonce;

  void resetDraft() {
    _draft = const CommunityPostDraft();
    notifyListeners();
  }

  void bindSubjectProvider(CommunitySubjectProvider? provider) {
    if (_subjectProvider == provider) return;
    _subjectProvider = provider;
  }

  void setDraftCategory(String category) {
    if (category.trim().isEmpty) return;
    if (_draft.category == category) return;
    _draft = _draft.copyWith(category: category);
    notifyListeners();
  }

  void setDraftGroup(CommunityGroupSummary? group) {
    _draft = _draft.copyWith(targetGroup: group, clearGroup: group == null);
    notifyListeners();
  }

  void setDraftArtwork(CommunityArtworkReference? artwork) {
    _draft = _draft.copyWith(artwork: artwork, clearArtwork: artwork == null);
    notifyListeners();
  }

  void setDraftSubject({String? type, String? id}) {
    final nextType = type?.trim();
    final nextId = id?.trim();
    if ((nextType == null || nextType.isEmpty) ||
        (nextId == null || nextId.isEmpty)) {
      _draft = _draft.copyWith(clearSubject: true);
      notifyListeners();
      return;
    }
    final ref = CommunitySubjectRef(type: nextType, id: nextId);
    final subjects = <CommunitySubjectRef>[..._draft.subjects];
    final existingIndex =
        subjects.indexWhere((subject) => subject.key == ref.key);
    if (existingIndex == -1) {
      subjects.add(ref);
    } else {
      subjects[existingIndex] = ref;
    }
    _draft = _draft.copyWith(
      subjectType: _draft.subjectType ?? nextType,
      subjectId: _draft.subjectId ?? nextId,
      subjects: subjects,
      clearSubject: false,
    );
    notifyListeners();
  }

  void removeDraftSubject(CommunitySubjectRef ref) {
    final subjects =
        _draft.subjects.where((subject) => subject.key != ref.key).toList();
    _draft = _draft.copyWith(
      subjectType: subjects.isEmpty ? null : subjects.first.normalizedType,
      subjectId: subjects.isEmpty ? null : subjects.first.id,
      subjects: subjects,
      clearSubject: subjects.isEmpty,
    );
    notifyListeners();
  }

  void setDraftLocation(CommunityLocation? location, {String? label}) {
    _draft = _draft.copyWith(
      location: location,
      clearLocation: location == null,
      locationLabel: label,
      clearLocationLabel: label == null,
    );
    notifyListeners();
  }

  void addTag(String tag) {
    final normalized = tag.trim();
    if (normalized.isEmpty) return;
    if (_draft.tags.contains(normalized)) return;
    final updated = [..._draft.tags, normalized];
    _draft = _draft.copyWith(tags: updated);
    notifyListeners();
  }

  void removeTag(String tag) {
    final updated = _draft.tags.where((t) => t != tag).toList();
    _draft = _draft.copyWith(tags: updated);
    notifyListeners();
  }

  void addMention(String handle) {
    final normalized = handle.trim();
    if (normalized.isEmpty) return;
    if (_draft.mentions.contains(normalized)) return;
    final updated = [..._draft.mentions, normalized];
    _draft = _draft.copyWith(mentions: updated);
    notifyListeners();
  }

  void removeMention(String handle) {
    final updated = _draft.mentions.where((m) => m != handle).toList();
    _draft = _draft.copyWith(mentions: updated);
    notifyListeners();
  }

  CommunityComposeIntent? _pendingComposeIntent;
  DateTime? _pendingComposeIntentAt;

  /// Remember which creation surface a guest asked for before they went
  /// through sign-in, so Community can reopen it once they are signed in.
  void rememberComposeIntentForAuth(CommunityComposeIntent intent) {
    _pendingComposeIntent = intent;
    _pendingComposeIntentAt = DateTime.now();
  }

  /// Returns and clears a remembered creation surface. Intents older than
  /// [maxAge] are dropped so an abandoned sign-in never opens a composer
  /// much later.
  CommunityComposeIntent? takeComposeIntent({
    Duration maxAge = const Duration(minutes: 30),
  }) {
    final intent = _pendingComposeIntent;
    final at = _pendingComposeIntentAt;
    _pendingComposeIntent = null;
    _pendingComposeIntentAt = null;
    if (intent == null || at == null) return null;
    if (DateTime.now().difference(at) >= maxAge) return null;
    return intent;
  }

  bool get hasPendingComposeIntent => _pendingComposeIntent != null;

  String? _pendingCommentDraftPostId;
  String? _pendingCommentDraft;
  DateTime? _pendingCommentDraftAt;

  /// Keeps a comment the guest typed on [postId] while they go through
  /// sign-in. A sign-in route can replace the feed the comment was typed in,
  /// so the text is held here until the post's composer picks it up.
  void rememberCommentDraftForAuth(String postId, String text) {
    if (text.trim().isEmpty) return;
    _pendingCommentDraftPostId = postId;
    _pendingCommentDraft = text;
    _pendingCommentDraftAt = DateTime.now();
  }

  /// Returns and clears the comment kept for [postId]. A draft for another
  /// post stays put; an abandoned one expires after [maxAge].
  String? takeCommentDraftForAuth(
    String postId, {
    Duration maxAge = const Duration(minutes: 30),
  }) {
    if (_pendingCommentDraftPostId != postId) return null;
    final draft = _pendingCommentDraft;
    final at = _pendingCommentDraftAt;
    _pendingCommentDraftPostId = null;
    _pendingCommentDraft = null;
    _pendingCommentDraftAt = null;
    if (draft == null || at == null) return null;
    if (DateTime.now().difference(at) >= maxAge) return null;
    return draft;
  }

  /// Request that a community composer opens (mobile sheet or desktop inline),
  /// optionally pre-seeded with a linked subject.
  void requestComposerOpen({
    String? presetCategory,
    CommunityGroupSummary? presetGroup,
    CommunityArtworkReference? presetArtwork,
    String? subjectType,
    String? subjectId,
  }) {
    final nextCategory = presetCategory?.trim();
    if (nextCategory != null && nextCategory.isNotEmpty) {
      _draft = _draft.copyWith(category: nextCategory);
    }
    if (presetGroup != null) {
      _draft = _draft.copyWith(targetGroup: presetGroup, clearGroup: false);
    }
    if (presetArtwork != null) {
      _draft = _draft.copyWith(artwork: presetArtwork, clearArtwork: false);
    }
    final nextSubjectType = subjectType?.trim();
    final nextSubjectId = subjectId?.trim();
    if (nextSubjectType != null &&
        nextSubjectType.isNotEmpty &&
        nextSubjectId != null &&
        nextSubjectId.isNotEmpty) {
      _draft = _draft.copyWith(
        subjectType: nextSubjectType,
        subjectId: nextSubjectId,
        subjects: <CommunitySubjectRef>[
          CommunitySubjectRef(type: nextSubjectType, id: nextSubjectId),
        ],
        clearSubject: false,
      );
    }

    _composerOpenNonce++;
    notifyListeners();
  }
}

/// Creation surfaces in Community that a guest can request before signing in.
enum CommunityComposeIntent {
  post,
  groupPost,
  artDrop,
  review,
  createGroup,
  startChat
}
