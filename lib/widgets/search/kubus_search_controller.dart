import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_interactions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/institution.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/institution_provider.dart';
import '../../providers/navigation_provider.dart';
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
    TextEditingController? textController,
  })  : _searchService = searchService ?? SearchService(),
        textController = textController ?? TextEditingController() {
    _ownsTextController = textController == null;
  }

  final KubusSearchConfig config;
  final SearchService _searchService;
  final TextEditingController textController;

  late final bool _ownsTextController;
  final Set<LayerLink> _focusedFieldLinks = <LayerLink>{};
  final Map<LayerLink, double> _fieldWidths = <LayerLink, double>{};

  Timer? _debounce;
  int _requestToken = 0;
  bool _disposed = false;
  LayerLink? _activeFieldLink;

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
    var events = const <Event>[];
    var screenRecords = const <SearchScreenRecord>[];

    try {
      artworks = List<Artwork>.of(context.read<ArtworkProvider>().artworks);
    } catch (_) {}

    try {
      institutions = List<Institution>.of(
        context.read<InstitutionProvider>().institutions,
      );
      events = List<Event>.of(context.read<InstitutionProvider>().events);
    } catch (_) {}

    try {
      if (config.scope == KubusSearchScope.community ||
          config.scope == KubusSearchScope.home) {
        communityPosts = List<CommunityPost>.of(
          context.read<CommunityHubProvider>().artFeedPosts,
        );
      }
    } catch (_) {}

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

  /// Width of the search field currently anchoring the results panel, so the
  /// panel can match it instead of running past the screen edge.
  double? get activeFieldWidth =>
      _activeFieldLink == null ? null : _fieldWidths[_activeFieldLink];

  /// Records a field's laid-out width. Does not notify: the value is read
  /// when the overlay next builds.
  void reportFieldWidth(LayerLink link, double width) {
    if (_disposed || !width.isFinite || width <= 0) return;
    _fieldWidths[link] = width;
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

  void onQueryChanged(BuildContext context, String value) {
    final nextQuery = value;
    final trimmed = nextQuery.trim();
    final snapshot = _captureSnapshot(context);

    _debounce?.cancel();
    _debounce = null;

    _setState(
      _state.copyWith(
        query: nextQuery,
        isOverlayVisible: _shouldShowOverlayFor(nextQuery),
        failed: false,
        isFetching: trimmed.length >= config.minChars &&
            (config.scope == KubusSearchScope.map || _state.isFetching),
        results: trimmed.length >= config.minChars ? _state.results : const [],
      ),
    );

    if (trimmed.length < config.minChars) {
      _requestToken += 1;
      return;
    }

    final myToken = ++_requestToken;
    _debounce = Timer(config.debounceDuration, () {
      unawaited(_fetchResults(snapshot, trimmed, token: myToken));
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
    _debounce?.cancel();
    unawaited(_fetchResults(_captureSnapshot(context), _state.query.trim(),
        token: ++_requestToken));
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
      _setState(
        _state.copyWith(
          isFetching: false,
          results: results,
          isOverlayVisible: _shouldShowOverlayFor(trimmedQuery),
        ),
      );
    } catch (error) {
      if (_disposed || token != _requestToken) return;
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
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _requestToken += 1;
    _focusedFieldLinks.clear();
    _activeFieldLink = null;
    if (_ownsTextController) {
      textController.dispose();
    }
    super.dispose();
  }
}
