import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../services/backend_api_service.dart';
import '../../services/search_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/programme_cover_fallback.dart';
import '../common/kubus_offset_block.dart';
import '../common/kubus_pressable.dart';
import '../navigation/kubus_island.dart';
import '../search/kubus_search_config.dart';
import '../search/kubus_search_result_portrait.dart';
import '../search/kubus_search_controller.dart';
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
      final hits = await super
          .fetchResults(snapshot: snapshot, query: query, config: config);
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
      return output.take(config.limit).toList();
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
  @override
  void initState() {
    super.initState();
    controller.addListener(_changed);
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
    controller.removeListener(_changed);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final loading = pending || state.isFetching;
    return HomeSearchView(
        text: controller.textController,
        close: widget.close,
        query: query,
        clear: () {
          pending = false;
          controller.clearQueryWithContext(context);
        },
        select: widget.select,
        loading: loading,
        failed: service.failed && !loading,
        results: loading ? const [] : state.results);
  }
}

class HomeSearchView extends StatelessWidget {
  Widget _resultPhoto(KubusSearchResult item, bool desktop) {
    final person = item.kind == KubusSearchResultKind.profile;
    final size = desktop || person ? 55.0 : 77.0;
    return SizedBox.square(
        dimension: size,
        child: person || item.kind == KubusSearchResultKind.institution
            ? KubusSearchResultPortrait(result: item, size: size, flat: true)
            : HomePhoto(item.previewImageUrl ?? item.avatarUrl,
                recordId: item.id,
                programme: switch (item.kind) {
                  KubusSearchResultKind.event => ProgrammeCoverKind.event,
                  KubusSearchResultKind.exhibition =>
                    ProgrammeCoverKind.exhibition,
                  _ => null,
                }));
  }

  const HomeSearchView(
      {super.key,
      required this.text,
      required this.close,
      required this.query,
      required this.clear,
      required this.select,
      required this.loading,
      required this.failed,
      required this.results});
  final TextEditingController text;
  final VoidCallback close, clear;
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
    final groups = <String, List<KubusSearchResult>>{};
    for (final item in results) {
      final name = switch (item.kind) {
        KubusSearchResultKind.marker ||
        KubusSearchResultKind.institution =>
          l.communitySearchTypePlaces,
        KubusSearchResultKind.profile => l.homeBoardPeople,
        KubusSearchResultKind.collection => l.communitySearchTypeCollections,
        KubusSearchResultKind.event => l.homeRailEventsTitle,
        KubusSearchResultKind.exhibition => l.homeRailExhibitionsTitle,
        _ =>
          grid.isPhone ? l.exhibitionCreatorWorksStep : l.homeRailArtworksTitle,
      };
      (groups[name] ??= []).add(item);
    }
    final short = text.text.trim().length < 2;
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
                    HomeSquare(KubusGlyph.back, l.commonBack, close),
                    const SizedBox(width: KubusSpace.s13),
                    Expanded(
                        child: KubusOffsetBlock(
                            child: Row(children: [
                      const SizedBox(width: KubusSpace.s13),
                      const KubusIcon(KubusGlyph.search),
                      const SizedBox(width: KubusSpace.s13),
                      Expanded(
                          child: TextField(
                              autofocus: true,
                              controller: text,
                              onChanged: query,
                              onSubmitted: (_) {
                                if (!loading && results.isNotEmpty) {
                                  select(results.first);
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
                    ]))),
                    const SizedBox(width: KubusSpace.s13)
                  ]),
                  Expanded(
                      child: ListView(
                          padding: EdgeInsets.fromLTRB(
                              KubusSpace.s13,
                              KubusSpace.s55,
                              KubusSpace.s13,
                              KubusIslandMetrics.contentClearance(context)),
                          children: [
                        if (short)
                          HomeMessage(l.mapSearchMinCharsHint)
                        else if (loading)
                          HomeMessage(l.commonLoading)
                        else if (failed)
                          HomeMessage(l.desktopCommunitySearchFailedTryAgain,
                              retry: () => query(text.text))
                        else if (groups.isEmpty)
                          HomeMessage(l.commonNoSuggestions),
                        for (final group in groups.entries) ...[
                          Text(group.key, style: type.subheading),
                          const SizedBox(height: KubusSpace.s13),
                          for (final item in group.value)
                            Padding(
                                padding: const EdgeInsets.only(
                                    bottom: KubusSpace.s21),
                                child: KubusPressable(
                                    label: [item.label, item.subtitleText(l)]
                                        .join(', '),
                                    onPressed: () => select(item),
                                    child: Row(children: [
                                      _resultPhoto(item, grid.isDesktop),
                                      const SizedBox(width: KubusSpace.s13),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text(item.subtitleText(l),
                                                style: type.small),
                                            Text(item.label,
                                                style: type.rowTitle)
                                          ]))
                                    ])))
                        ]
                      ]))
                ]))));
  }
}
