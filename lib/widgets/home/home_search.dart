import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/public_entry_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/search_service.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_personal_page.dart';
import '../navigation/kubus_island.dart';
import '../search/kubus_general_search.dart' show groupSearchResults;
import '../search/kubus_search_config.dart';
import '../search/kubus_search_controller.dart';
import '../search/kubus_search_result_list.dart';
import '../search/kubus_search_result.dart';
import 'home_parts.dart';

/// Autocomplete collapses transport errors into an empty list. When there
/// are neither suggestions nor local hits, full search supplies a success
/// flag as well as matches that autocomplete may not have indexed.
class HomeSearchService extends SearchService {
  HomeSearchService({BackendApiService? api})
      : _api = api ?? BackendApiService(),
        super(backendApi: api);
  final BackendApiService _api;
  bool failed = false;
  int _latest = 0;
  @override
  Future<List<KubusSearchResult>> fetchResults(
      {required SearchContextSnapshot snapshot,
      required String query,
      required KubusSearchConfig config}) async {
    final request = ++_latest;
    failed = false;
    try {
      List<KubusSearchResult> hits;
      // The fallback knows no events, exhibitions or places: its silence
      // after a failed read is not "nothing found" (R61.1).
      var refused = false;
      try {
        hits = await super
            .fetchResults(snapshot: snapshot, query: query, config: config);
      } on MapSearchFailure catch (failure) {
        if (failure.localResults.isNotEmpty) rethrow;
        refused = true;
        hits = const [];
      }
      if (hits.isNotEmpty ||
          request != _latest ||
          query.trim().length < config.minChars) {
        return hits;
      }
      final data = await _api.search(query: query, limit: config.limit);
      if (request != _latest) return [];
      final results = data['results'];
      if (data['success'] == false || results is! Map) {
        failed = true;
        return [];
      }
      final output = <KubusSearchResult>[];
      for (final kind in config.effectiveKinds) {
        final rows = results['${kind.wireName}s'];
        if (rows is! List) continue;
        for (final row in rows.whereType<Map>()) {
          final item = KubusSearchResult.tryFromMap(
              {...Map<String, dynamic>.from(row), 'type': kind.wireName});
          if (item == null ||
              item.label.isEmpty ||
              ((item.id ?? '').isEmpty &&
                  item.position == null &&
                  item.markerId == null)) {
            continue;
          }
          output.add(item);
        }
      }
      final found = output.take(config.limit).toList();
      // What the fallback did find stays under the line.
      failed = refused;
      return found;
    } on MapSearchFailure catch (failure) {
      if (request == _latest) {
        failed = true;
      }
      return failure.localResults;
    } catch (_) {
      if (request == _latest) {
        failed = true;
      }
      return [];
    }
  }
}

class HomeSearch extends StatefulWidget {
  const HomeSearch(
      {super.key, required this.select, required this.close, this.service});
  final ValueChanged<KubusSearchResult> select;
  final VoidCallback close;
  final HomeSearchService? service;
  @override
  State<HomeSearch> createState() => _HomeSearchState();
}

class _HomeSearchState extends State<HomeSearch> {
  late final service = widget.service ?? HomeSearchService();
  late final controller = KubusSearchController(
      config: const KubusSearchConfig(scope: KubusSearchScope.home, limit: 8),
      searchService: service);
  bool pending = false;
  // What had the focus before the search opened takes it back.
  final FocusNode? _opener = FocusManager.instance.primaryFocus;
  // The field takes the focus, also from the button that opened the search.
  final FocusNode field = FocusNode(debugLabel: 'home search');
  // The system's Back closes the search before it leaves the page.
  LocalHistoryEntry? _history;
  ModalRoute<Object?>? _route;
  NavigatorState? _navigator;
  // Only Escape, Back and the close button hand the focus back: a chosen
  // result opens a page, and the opener is hidden behind it.
  bool _returnFocus = false;

  void _close() {
    _returnFocus = true;
    widget.close();
  }

  // The desktop shell's rail, where the search puts its one Back (R65).
  void Function(Object, VoidCallback?)? _setRailStep;
  bool _railStepShown = false, _visible = true;

  void _syncRailStep() {
    final report = _setRailStep;
    if (report == null || _visible == _railStepShown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _visible == _railStepShown) return;
      _railStepShown = _visible;
      report(this, _railStepShown ? _close : null);
    });
  }

  @override
  void initState() {
    super.initState();
    controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) field.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setRailStep =
        KubusIslandScope.maybeOf(context)?.setRailStep ?? _setRailStep;
    // Behind another place Home is kept but not shown.
    _visible = TickerMode.valuesOf(context).enabled;
    _syncRailStep();
    _route = ModalRoute.of(context);
    _navigator = Navigator.maybeOf(context);
    _syncHistory();
  }

  /// Back closes the search only where it is seen: behind another place the
  /// entry is taken off the route, and put back on return.
  void _syncHistory() {
    if (_visible == (_history != null)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _visible == (_history != null)) return;
      final held = _history;
      if (held != null) {
        _history = null;
        held.remove();
        return;
      }
      final route = _route;
      if (route == null) return;
      _history = BackStepEntry.open(route, onRemove: (entry) {
        // An entry this state has already let go of closes nothing.
        if (!identical(_history, entry)) return;
        _history = null;
        if (mounted) _close();
      });
    });
  }

  void _changed() {
    if (controller.state.isFetching) {
      pending = false;
    }
    setState(() {});
  }

  void query(String value) {
    controller.onQueryChanged(context, value);
    pending = value.trim().length >= controller.config.minChars;
  }

  @override
  void dispose() {
    final history = _history;
    _history = null;
    final opener = _returnFocus ? _opener : null;
    final navigator = _navigator;
    final report = _railStepShown ? _setRailStep : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      report?.call(this, null);
      // Removing an entry rebuilds the route, so not while unmounting.
      if (navigator?.mounted ?? false) history?.remove();
      if (opener?.context != null) opener!.requestFocus();
    });
    controller.removeListener(_changed);
    controller.dispose();
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final loading = pending || state.isFetching;
    return CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: HomeSearchView(
            text: controller.textController,
            focus: field,
            close: _close,
            backOnRail: _setRailStep != null,
            query: query,
            clear: () {
              pending = false;
              controller.clearQueryWithContext(context);
            },
            openMap: () {
              openMapDiscovery(context);
              widget.close();
            },
            select: widget.select,
            loading: loading,
            failed: service.failed && !loading,
            results: loading ? const [] : state.results));
  }
}

/// The 2 px focus outline of the field inside its block.
class _FocusEdge extends StatefulWidget {
  const _FocusEdge({required this.child});
  final Widget child;
  @override
  State<_FocusEdge> createState() => _FocusEdgeState();
}

class _FocusEdgeState extends State<_FocusEdge> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) => setState(() => focused = value),
      child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
              border: focused
                  ? Border.all(
                      color: KubusColorRoles.of(context).focus, width: 2)
                  : null),
          child: widget.child));
}

class HomeSearchView extends StatelessWidget {
  const HomeSearchView(
      {super.key,
      required this.text,
      this.focus,
      required this.close,
      required this.query,
      required this.clear,
      required this.openMap,
      required this.select,
      required this.loading,
      required this.failed,
      required this.results,
      this.backOnRail = false});

  /// The desktop rail holds the Back; none stands beside the field.
  final bool backOnRail;
  final TextEditingController text;
  final FocusNode? focus;
  final VoidCallback close, clear, openMap;
  final ValueChanged<String> query;
  final ValueChanged<KubusSearchResult> select;
  final bool loading, failed;
  final List<KubusSearchResult> results;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final grid = KubusGrid.of(context);
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final typed = text.text.trim();
    final short = typed.isNotEmpty && typed.length < 2;
    return ColoredBox(
        color: colors.ground,
        child: SafeArea(
            bottom: false,
            child: Padding(
                padding: EdgeInsets.only(
                    left: grid.isPhone ? KubusSpace.s8 : grid.readingX,
                    right: grid.isPhone ? KubusSpace.s8 : grid.gutter,
                    top: grid.isPhone ? KubusSpace.s21 : KubusSpace.s34),
                child: Column(children: [
                  Row(children: [
                    if (!backOnRail) ...[
                      HomeSquare(KubusGlyph.back, l.commonBack, close),
                      const SizedBox(width: KubusSpace.s13),
                    ],
                    Expanded(
                        child: KubusOffsetBlock(
                            child: _FocusEdge(
                                child: Row(children: [
                      const SizedBox(width: KubusSpace.s13),
                      const KubusIcon(KubusGlyph.search),
                      const SizedBox(width: KubusSpace.s13),
                      Expanded(
                          child: TextField(
                              autofocus: true,
                              focusNode: focus,
                              controller: text,
                              onChanged: query,
                              onSubmitted: (_) {
                                // The first row shown, not the best ranked.
                                if (!loading && results.isNotEmpty) {
                                  select(groupSearchResults(results)
                                      .first
                                      .results
                                      .first);
                                }
                              },
                              style: type.body,
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                  hintText: l.homeBoardSearch,
                                  hintStyle: type.body
                                      .copyWith(color: colors.secondary),
                                  hintMaxLines: text.text.isEmpty ? 3 : 1,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                      vertical: KubusSpace.s13),
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  errorBorder: InputBorder.none,
                                  focusedErrorBorder: InputBorder.none))),
                      if (text.text.isNotEmpty)
                        HomeSquare(
                            KubusGlyph.close,
                            MaterialLocalizations.of(context)
                                .deleteButtonTooltip,
                            clear)
                    ])))),
                    const SizedBox(width: KubusSpace.s13)
                  ]),
                  Expanded(
                      child: ListView(
                          padding: EdgeInsets.fromLTRB(
                              typed.isEmpty && !grid.isPhone
                                  ? homeNoSpacing
                                  : KubusSpace.s13,
                              typed.isEmpty ? KubusSpace.s34 : KubusSpace.s55,
                              typed.isEmpty && !grid.isPhone
                                  ? homeNoSpacing
                                  : KubusSpace.s13,
                              KubusIslandMetrics.contentClearance(context)),
                          children: [
                        if (typed.isEmpty)
                          _RecentSearchHistory(select: select)
                        else if (short)
                          KubusSearchSentence(l.mapSearchMinCharsHint)
                        else if (loading)
                          const KubusSearchLoading()
                        else ...[
                          if (failed)
                            KubusSearchFailure(
                                partly: results.isNotEmpty,
                                retry: () => query(text.text))
                          else if (results.isEmpty) ...[
                            KubusSearchSentence(l.searchNothingFor(typed)),
                            const SizedBox(height: KubusSpace.s8),
                            KubusSearchSentence(l.searchNothingHint),
                            const SizedBox(height: KubusSpace.s13),
                            Align(
                                alignment: Alignment.centerLeft,
                                child: HomeLink(l.searchOpenMap, openMap,
                                    ink: true)),
                          ],
                          // Local matches stay under a failed search.
                          if (failed && results.isNotEmpty)
                            const SizedBox(height: KubusSpace.s21),
                          ...kubusSearchGroups(context, results,
                              pictureSize: kubusSearchPagePicture,
                              onTap: select),
                        ]
                      ]))
                ]))));
  }
}

/// A small, device-local preview while the search field is still empty.
class _RecentSearchHistory extends StatefulWidget {
  const _RecentSearchHistory({required this.select});

  final ValueChanged<KubusSearchResult> select;

  @override
  State<_RecentSearchHistory> createState() => _RecentSearchHistoryState();
}

class _RecentSearchHistoryState extends State<_RecentSearchHistory> {
  bool _loading = false;
  bool _loaded = false;
  bool _failed = false;
  int _generation = 0;
  String _account = AccountIdentity.accountKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<ArtworkProvider?>(context);
    if (_account != AccountIdentity.accountKey) {
      _account = AccountIdentity.accountKey;
      _generation++;
      _loaded = false;
      _loading = false;
      _failed = false;
    }
    if (provider != null && !_loaded && !_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(provider);
      });
    }
  }

  Future<void> _load(ArtworkProvider provider) async {
    if (_loading || !mounted) return;
    final account = AccountIdentity.accountKey;
    final generation = _generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    var failed = false;
    try {
      await provider.ensureHistoryLoaded();
      if (account != AccountIdentity.accountKey || generation != _generation) {
        return;
      }
      if (provider.historyUnreadable) {
        failed = true;
      } else {
        final missing = [
          for (final entry in provider.viewHistoryEntries)
            if (provider.getArtworkById(entry.artworkId) == null)
              entry.artworkId,
        ];
        if (missing.isNotEmpty) {
          await provider.fetchArtworksByIds(
            missing,
            onReadFailure: () => failed = true,
          );
        }
      }
    } catch (_) {
      failed = true;
    }
    if (!mounted ||
        account != AccountIdentity.accountKey ||
        generation != _generation) {
      return;
    }
    setState(() {
      _loading = false;
      _loaded = true;
      _failed = failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<ArtworkProvider?>();
    if (provider == null) return const SizedBox.shrink();
    final rows = <Artwork>[
      for (final entry in provider.viewHistoryEntries)
        if (provider.getArtworkById(entry.artworkId) case final artwork?)
          artwork,
    ];
    if (provider.historyUnreadable || (_failed && rows.isEmpty)) {
      return HomeMessage(l10n.commonDidNotLoad, retry: () {
        _loaded = false;
        _load(provider);
      });
    }
    if ((_loading || !provider.historyLoaded) && rows.isEmpty) {
      return const KubusSearchLoading();
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failed) ...[
          HomeMessage(l10n.commonDidNotLoad, retry: () {
            _loaded = false;
            _load(provider);
          }),
          const SizedBox(height: KubusSpace.s21),
        ],
        HomeHeading(l10n.searchRecentHeading),
        const SizedBox(height: KubusSpace.s8),
        ArtworkWall(
          maxColumns: 3,
          step: KubusSpace.s34,
          tileRatio: 4 / 5,
          items: [
            for (final artwork in rows.take(3))
              ArtworkWallItem(
                id: artwork.id,
                title: artwork.title,
                imageUrl: ArtworkMediaResolver.resolveCover(artwork: artwork),
                aspectRatio: 4 / 5,
                below: artwork.artist.trim().isEmpty
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(top: KubusSpace.s8),
                        child: Text(artwork.artist, style: type.small),
                      ),
                onOpen: () => widget.select(
                  KubusSearchResult(
                    id: artwork.id,
                    label: artwork.title,
                    kind: KubusSearchResultKind.artwork,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
