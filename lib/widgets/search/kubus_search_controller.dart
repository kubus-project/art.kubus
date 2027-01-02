import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/event.dart';
import '../../models/institution.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/events_provider.dart';
import '../../providers/institution_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../services/account_identity.dart';
import '../../services/search_service.dart';
import 'kubus_search_config.dart';
import 'kubus_search_result.dart';

@immutable
class KubusSearchState {
  const KubusSearchState({
    required this.query,
    required this.isFetching,
    this.failed = false,
    required this.isOverlayVisible,
    required this.results,
  });

  final String query;
  final bool isFetching;
  final bool failed;
  final bool isOverlayVisible;
  final List<KubusSearchResult> results;

  KubusSearchState copyWith({
    String? query,
    bool? isFetching,
    bool? failed,
    bool? isOverlayVisible,
    List<KubusSearchResult>? results,
  }) {
    return KubusSearchState(
      query: query ?? this.query,
      isFetching: isFetching ?? this.isFetching,
      failed: failed ?? this.failed,
      isOverlayVisible: isOverlayVisible ?? this.isOverlayVisible,
      results: results ?? this.results,
    );
  }
}

class KubusSearchController extends ChangeNotifier {
  KubusSearchController({
    required this.config,
    SearchService? searchService,
  }) : _searchService = searchService ?? SearchService() {
    // Profile refreshes use ProfileProvider; only session identity changes
    // should invalidate this account-scoped result state.
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    AccountIdentity.addSessionStartListener(_handleAccountIdentityChanged);
  }

  final KubusSearchConfig config;
  final SearchService _searchService;
  final TextEditingController textController = TextEditingController();

  final Set<LayerLink> _focusedFieldLinks = <LayerLink>{};
  final Map<LayerLink, double> _fieldWidths = <LayerLink, double>{};
  final Map<LayerLink, double? Function()> _fieldBottoms =
      <LayerLink, double? Function()>{};

  Timer? _debounce;
  int _requestToken = 0;
  bool _disposed = false;
  LayerLink? _activeFieldLink;
  BuildContext? _latestContext;
  // The query the shown results (or failure) answer, and what to ask with.
  String? _answered;
  SearchContextSnapshot? _snapshot;
  InstitutionProvider? _institutions;
  EventsProvider? _events;

  KubusSearchState _state = const KubusSearchState(
    query: '',
    isFetching: false,
    isOverlayVisible: false,
    results: <KubusSearchResult>[],
  );

  KubusSearchState get state => _state;
  LayerLink? get activeFieldLink => _activeFieldLink;
  bool get hasFocusedField => _focusedFieldLinks.isNotEmpty;

  void _setState(KubusSearchState next) {
    if (_disposed) return;
    if (identical(next, _state)) return;
    _state = next;
    notifyListeners();
  }

  bool _shouldShowOverlayFor(String query) {
    final trimmed = query.trim();
    if (hasFocusedField) {
      return config.showOverlayOnFocus || trimmed.isNotEmpty;
    }
    return _state.isOverlayVisible && trimmed.isNotEmpty;
  }

  SearchContextSnapshot _captureSnapshot(BuildContext context) {
    var artworks = const <Artwork>[];
    var communityPosts = const <CommunityPost>[];
    var institutions = const <Institution>[];
    var events = const <KubusEvent>[];
    var screenRecords = const <SearchScreenRecord>[];

    try {
      artworks = List<Artwork>.of(context.read<ArtworkProvider>().artworks);
    } catch (_) {
      // Search continues with the other captured sources.
    }

    try {
      institutions = List<Institution>.of(
        context.read<InstitutionProvider>().institutions,
      );
    } catch (_) {
      // Missing institution data leaves the other captured sources available.
    }

    try {
      events = context.read<EventsProvider>().searchableEvents;
    } catch (_) {
      // Missing events leave the other captured sources available.
    }

    try {
      if (config.scope == KubusSearchScope.community ||
          config.scope == KubusSearchScope.home) {
        communityPosts = List<CommunityPost>.of(
          context.read<CommunityHubProvider>().artFeedPosts,
        );
      }
    } catch (_) {
      // The snapshot keeps an empty community feed when it is unavailable.
    }

    if (config.effectiveKinds.contains(KubusSearchResultKind.screen)) {
      final l10n = AppLocalizations.of(context);
      if (l10n != null) {
        screenRecords = NavigationProvider.screenDefinitions.entries
            .map(
              (entry) => SearchScreenRecord(
                key: entry.key,
                label: entry.value.labelKey.resolve(l10n),
                icon: entry.value.icon,
              ),
            )
            .toList(growable: false);
      }
    }

    return SearchContextSnapshot(
      artworks: artworks,
      communityPosts: communityPosts,
      institutions: institutions,
      events: events,
      screenRecords: screenRecords,
    );
  }

  /// Places and events are not read at start for a guest: the first search
  /// asks for them, and is not held up by them.
  void _readProgramme(BuildContext context) {
    if (_institutions != null || _events != null || !context.mounted) return;
    final kinds = config.effectiveKinds;
    if (kinds.contains(KubusSearchResultKind.institution)) {
      _institutions = context.read<InstitutionProvider?>()
        ?..addListener(_askForNewProgramme);
      unawaited(_institutions?.ensureLoaded());
    }
    if (kinds.contains(KubusSearchResultKind.event)) {
      _events = context.read<EventsProvider?>()
        ?..addListener(_askForNewProgramme);
      unawaited(_events?.ensureSearchableLoaded());
    }
  }

  /// Asks the open query once more when places or events came in or changed
  /// after it was asked. A read still under way delivers its own answer first.
  void _askForNewProgramme() {
    final asked = _snapshot;
    final context = _latestContext;
    final query = _state.query.trim();
    if (_disposed ||
        (_institutions?.isLoading ?? false) ||
        (_events?.isSearchableLoading ?? false) ||
        asked == null ||
        context == null ||
        !context.mounted ||
        _state.isFetching ||
        !(config.scope == KubusSearchScope.home || _state.isOverlayVisible) ||
        query.length < config.minChars) {
      return;
    }
    final snapshot = _captureSnapshot(context);
    if (listEquals([for (final e in asked.events) (e.id, e.updatedAt)],
            [for (final e in snapshot.events) (e.id, e.updatedAt)]) &&
        listEquals([for (final i in asked.institutions) i.id],
            [for (final i in snapshot.institutions) i.id])) {
      return;
    }
    _snapshot = snapshot;
    unawaited(_fetchResults(snapshot, query, token: ++_requestToken));
  }

  /// Width of the search field currently anchoring the results panel, so the
  /// panel can match it instead of running past the screen edge.
  double? get activeFieldWidth =>
      _activeFieldLink == null ? null : _fieldWidths[_activeFieldLink];

  /// Where that field ends on the screen, so the panel knows its room below.
  double? get activeFieldBottom => _fieldBottoms[_activeFieldLink]?.call();

  /// Records a field's laid-out width and how to ask where it ends. Does not
  /// notify: the values are read when the overlay next builds.
  void reportFieldWidth(LayerLink link, double width,
      {double? Function()? bottom}) {
    if (_disposed || !width.isFinite || width <= 0) return;
    _fieldWidths[link] = width;
    if (bottom != null) _fieldBottoms[link] = bottom;
  }

  void updateFieldFocus(LayerLink link, bool hasFocus) {
    if (_disposed) return;
    final previousActiveFieldLink = _activeFieldLink;
    if (hasFocus) {
      _focusedFieldLinks.add(link);
      _activeFieldLink = link;
    } else {
      _focusedFieldLinks.remove(link);
      if (_activeFieldLink == link) {
        // IMPORTANT: Do not clear the active anchor link while the overlay is
        // still visible.
        //
        // On desktop/web, clicking a suggestion causes the text field to lose
        // focus *before* the ListTile tap is resolved. If we null out the
        // anchor link immediately, the overlay disappears (link == null) and
        // the tap never reaches the result item.
        _activeFieldLink =
            _focusedFieldLinks.isEmpty ? link : _focusedFieldLinks.last;
      }
    }
    final shouldShow = _shouldShowOverlayFor(_state.query);
    if (hasFocus && shouldShow) _askAgain();

    // If there are no focused fields and the overlay should not remain
    // visible, clear the anchor link to avoid keeping a stale LayerLink.
    if (_focusedFieldLinks.isEmpty && !shouldShow) {
      _activeFieldLink = null;
    }

    if (shouldShow != _state.isOverlayVisible) {
      _setState(_state.copyWith(isOverlayVisible: shouldShow));
      return;
    }

    if (previousActiveFieldLink != _activeFieldLink) {
      notifyListeners();
    }
  }

  /// A search dismissed before its answer has no "nothing found" to show:
  /// coming back to it asks again.
  void _askAgain() {
    final query = _state.query.trim();
    final snapshot = _snapshot;
    if (snapshot == null ||
        query.length < config.minChars ||
        query == _answered ||
        _state.isFetching ||
        (_debounce?.isActive ?? false)) {
      return;
    }
    _setState(_state.copyWith(
        isFetching: true,
        failed: false,
        isOverlayVisible: true,
        results: const []));
    unawaited(_fetchResults(snapshot, query, token: ++_requestToken));
  }

  void onQueryChanged(BuildContext context, String value) {
    _latestContext = context;
    final nextQuery = value;
    final trimmed = nextQuery.trim();
    final snapshot = _snapshot = _captureSnapshot(context);

    _debounce?.cancel();
    _debounce = null;

    // A row found for another query is never shown, or pressed, under this one.
    final changed = trimmed != _state.query.trim();
    final long = trimmed.length >= config.minChars;
    // A failed read answered nothing: a space after it asks again.
    if (changed || _state.failed) _answered = null;
    _setState(
      _state.copyWith(
        query: nextQuery,
        isOverlayVisible: _shouldShowOverlayFor(nextQuery),
        failed: false,
        isFetching: long && (_answered != trimmed || _state.isFetching),
        results: long && !changed ? _state.results : const [],
      ),
    );

    if (trimmed.length < config.minChars) {
      _requestToken += 1;
      return;
    }

    final myToken = ++_requestToken;
    _debounce = Timer(config.debounceDuration, () {
      unawaited(_fetchResults(snapshot, trimmed, token: myToken));
      _readProgramme(context);
    });
  }

  void onSubmitted() {
    dismissOverlay();
  }

  void dismissOverlay({bool clearResults = false}) {
    _debounce?.cancel();
    _debounce = null;
    _requestToken += 1;

    // If nothing is focused, drop the anchor link once the overlay is hidden.
    // This prevents retaining a LayerLink to a disposed field.
    if (_focusedFieldLinks.isEmpty) {
      _activeFieldLink = null;
    }
    if (clearResults) _answered = null;

    _setState(
      _state.copyWith(
        isOverlayVisible: false,
        isFetching: false,
        results: clearResults ? const <KubusSearchResult>[] : _state.results,
      ),
    );
  }

  void clearQueryWithContext(BuildContext context) {
    textController.clear();
    _requestToken += 1;
    onQueryChanged(context, '');
    dismissOverlay(clearResults: true);
  }

  void setQuery(BuildContext context, String value) {
    textController.text = value;
    textController.selection = TextSelection.collapsed(offset: value.length);
    onQueryChanged(context, value);
  }

  void commitSelection(String value) {
    _debounce?.cancel();
    _debounce = null;
    _requestToken += 1;
    textController.text = value;
    textController.selection = TextSelection.collapsed(offset: value.length);
    if (value.trim() != _state.query.trim()) _answered = null;

    if (_focusedFieldLinks.isEmpty) {
      _activeFieldLink = null;
    }

    _setState(
      _state.copyWith(
        query: value,
        failed: false,
        isFetching: false,
        isOverlayVisible: false,
      ),
    );
  }

  void retry(BuildContext context) {
    if (_disposed || !_state.failed || _state.isFetching) return;
    _latestContext = context;
    _debounce?.cancel();
    // The failure answered nothing: dismissed now, focus asks once more.
    _answered = null;
    final snapshot = _snapshot = _captureSnapshot(context);
    unawaited(
        _fetchResults(snapshot, _state.query.trim(), token: ++_requestToken));
  }

  Future<void> _fetchResults(
    SearchContextSnapshot snapshot,
    String trimmedQuery, {
    required int token,
  }) async {
    if (_disposed || token != _requestToken) return;

    _setState(_state.copyWith(isFetching: true, failed: false));

    try {
      final results = await _searchService.fetchResults(
        snapshot: snapshot,
        query: trimmedQuery,
        config: config,
      );
      if (_disposed || token != _requestToken) return;
      _answered = trimmedQuery;
      _setState(
        _state.copyWith(
          isFetching: false,
          results: results,
          isOverlayVisible: _shouldShowOverlayFor(trimmedQuery),
        ),
      );
    } catch (error) {
      if (_disposed || token != _requestToken) return;
      _answered = trimmedQuery;
      _setState(
        _state.copyWith(
          isFetching: false,
          failed: true,
          results: error is MapSearchFailure
              ? error.localResults
              : const <KubusSearchResult>[],
          isOverlayVisible: _shouldShowOverlayFor(trimmedQuery),
        ),
      );
    }
    _askForNewProgramme();
  }

  void _handleAccountIdentityChanged() {
    if (_disposed) return;
    _debounce?.cancel();
    _debounce = null;
    final changeToken = ++_requestToken;
    _snapshot = null;
    _answered = null;

    _setState(_state.copyWith(
      isFetching: false,
      failed: false,
      results: const <KubusSearchResult>[],
    ));

    // Let every account-scoped provider finish its synchronous clear before
    // the replacement snapshot is captured.
    scheduleMicrotask(() {
      if (_disposed || changeToken != _requestToken) return;
      final query = _state.query.trim();
      final searchIsOpen = config.scope == KubusSearchScope.home ||
          hasFocusedField ||
          _state.isOverlayVisible;
      final context = _latestContext;
      if (!searchIsOpen ||
          query.length < config.minChars ||
          context == null ||
          !context.mounted) {
        return;
      }

      final snapshot = _snapshot = _captureSnapshot(context);
      unawaited(_fetchResults(snapshot, query, token: ++_requestToken));
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _institutions?.removeListener(_askForNewProgramme);
    _events?.removeListener(_askForNewProgramme);
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    AccountIdentity.removeSessionStartListener(_handleAccountIdentityChanged);
    _debounce?.cancel();
    _requestToken += 1;
    _latestContext = null;
    _focusedFieldLinks.clear();
    _activeFieldLink = null;
    textController.dispose();
    super.dispose();
  }
}
