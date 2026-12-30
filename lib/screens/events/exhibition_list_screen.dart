import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/exhibition.dart';
import '../../providers/exhibitions_provider.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_problem_line.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/common/programme_cover_fallback.dart';
import 'exhibition_workspace_heading.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/kubus_snackbar.dart';
import '../desktop/desktop_shell_scope.dart';
import 'exhibition_workspace_role.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/profile/family_page_measure.dart';

/// The account's hosted and collaborating exhibitions share one Shows workspace.
/// Can be embedded as a tab in Institution Hub or Artist Studio.
class ExhibitionListScreen extends StatefulWidget with DesktopPageHead {
  /// If true, shows as embedded content (no Scaffold/AppBar).
  final bool embedded;

  /// If true, permits opening the exhibition creator.
  final bool canCreate;

  /// True where the list is a section of a page that has its own title and
  /// offers the way to make a new exhibition (Studio). It then draws no head
  /// and no plus, and the host scrolls it and offers the pull to read again.
  final bool hosted;

  /// Header shared with the host's other tabs, when opened inside a dashboard.
  ///
  /// The header and Shows share one vertical scroll coordinator.
  final Widget? leadingHeader;

  /// Optional override to open exhibition details (desktop shell, etc.).
  final ValueChanged<Exhibition>? onOpenExhibition;

  /// Optional override to open the exhibition creator (desktop shell, etc.).
  final VoidCallback? onCreateExhibition;

  const ExhibitionListScreen({
    super.key,
    this.embedded = false,
    this.hosted = false,
    this.canCreate = true,
    this.leadingHeader,
    this.onOpenExhibition,
    this.onCreateExhibition,
  });

  @override
  State<ExhibitionListScreen> createState() => _ExhibitionListScreenState();
}

class _ExhibitionListScreenState extends State<ExhibitionListScreen> {
  final Set<String> _deleteDialogOpenExhibitionIds = <String>{};
  final Set<String> _deleteInFlightExhibitionIds = <String>{};

  /// The chosen list of a hosted section: 0 is mine, 1 is with others.
  int _hostedChoice = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh();
    });
  }

  Future<void> _refresh() async {
    final provider = context.read<ExhibitionsProvider>();
    try {
      // The list screen renders the user's own/collaborating exhibitions, so
      // load the "mine" list instead of the public discovery list.
      await provider.loadExhibitions(mine: true, refresh: true);
    } catch (_) {
      // Provider keeps error state
    }
  }

  Future<void> _openExhibition(Exhibition exhibition) async {
    final handler = widget.onOpenExhibition;
    if (handler != null) {
      handler(exhibition);
      return;
    }

    await CreatorShellNavigation.openExhibitionDetailWorkspace(
      context,
      exhibitionId: exhibition.id,
      initialExhibition: exhibition,
      titleOverride: exhibition.title,
    );
  }

  Future<void> _createExhibition() async {
    final handler = widget.onCreateExhibition;
    if (handler != null) {
      handler();
      return;
    }

    await CreatorShellNavigation.openExhibitionCreatorWorkspace(context);
  }

  Future<void> _togglePublish(Exhibition exhibition, bool publish) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<ExhibitionsProvider>();
    final nextStatus = publish ? 'published' : 'draft';
    if ((exhibition.status ?? '').trim().toLowerCase() == nextStatus) return;

    try {
      await provider.updateExhibition(
        exhibition.id,
        <String, dynamic>{'status': nextStatus},
      );
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSavedToast)),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<void> _deleteExhibition(Exhibition exhibition) async {
    if (_deleteDialogOpenExhibitionIds.contains(exhibition.id) ||
        _deleteInFlightExhibitionIds.contains(exhibition.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final provider = context.read<ExhibitionsProvider>();

    _deleteDialogOpenExhibitionIds.add(exhibition.id);
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        backgroundColor: scheme.surfaceContainerHighest,
        title: Text(l10n.exhibitionDetailDeleteDialogTitle),
        content: KubusFamilyBrandText(
          l10n.exhibitionDetailDeleteDialogContent(exhibition.title),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
                backgroundColor: KubusColorRoles.of(context).destructive),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    ).whenComplete(() {
      _deleteDialogOpenExhibitionIds.remove(exhibition.id);
    });
    if (confirmed != true) return;
    if (_deleteInFlightExhibitionIds.contains(exhibition.id)) return;

    _deleteInFlightExhibitionIds.add(exhibition.id);
    try {
      await provider.deleteExhibition(exhibition.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionDetailDeletedToast)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    } finally {
      _deleteInFlightExhibitionIds.remove(exhibition.id);
    }
  }

  List<SubjectOptionsAction> _actionsFor(Exhibition exhibition) {
    final l10n = AppLocalizations.of(context)!;
    final canManage = exhibition.canManage;
    final canPublish = exhibition.canPublish;
    return [
      SubjectOptionsAction(
        id: 'open',
        label: l10n.commonViewDetails,
        onSelected: () => _openExhibition(exhibition),
      ),
      if (canManage)
        SubjectOptionsAction(
          id: 'edit',
          label: l10n.commonEdit,
          onSelected: () =>
              CreatorShellNavigation.openExhibitionCreatorWorkspace(
            context,
            initialExhibition: exhibition,
          ),
        ),
      SubjectOptionsAction(
        id: 'share',
        label: l10n.commonShare,
        onSelected: () {
          ShareService().showShareSheet(
            context,
            target: ShareTarget.exhibition(
              exhibitionId: exhibition.id,
              title: exhibition.title,
            ),
            sourceScreen: 'exhibition_list',
          );
        },
      ),
      if (canPublish)
        SubjectOptionsAction(
          id: exhibition.isPublished ? 'unpublish' : 'publish',
          label: exhibition.isPublished
              ? l10n.commonUnpublish
              : l10n.commonPublish,
          onSelected: () => _togglePublish(exhibition, !exhibition.isPublished),
        ),
      if (canManage)
        SubjectOptionsAction(
          id: 'delete',
          label: l10n.commonDelete,
          isDestructive: true,
          onSelected: () => _deleteExhibition(exhibition),
        ),
    ];
  }

  Future<void> _showExhibitionOptions(Exhibition exhibition) =>
      showSubjectOptionsSheet(
        context: context,
        title: exhibition.title,
        subtitle: _showFacts(context, exhibition).join(' · '),
        actions: _actionsFor(exhibition),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (!AppConfig.isFeatureEnabled('exhibitions')) {
      final type = KubusFamilyType.of(context);
      final colors = KubusFamilyColors.of(context);
      final notice = Padding(
        padding: EdgeInsets.symmetric(
            horizontal: widget.hosted ? 0 : KubusSpace.s21,
            vertical: KubusSpace.s13),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.exhibitionListDisabledTitle,
                style: type.rowTitle.copyWith(color: colors.ink)),
            Text(l10n.exhibitionListDisabledSubtitle,
                style: type.small.copyWith(color: colors.secondary)),
          ],
        ),
      );
      return widget.hosted ? notice : Center(child: notice);
    }

    final provider = context.watch<ExhibitionsProvider>();
    final all = provider.myExhibitions;
    final mine = all.where((e) => e.isHostedByMe).toList(growable: false);
    final others =
        all.where((e) => e.isMyCollaboration).toList(growable: false);
    // A count nobody read is not said.
    final counts = provider.isMyExhibitionsLoading && all.isEmpty ||
            provider.error != null && all.isEmpty
        ? null
        : l10n.exhibitionListCounts(mine.length, others.length);
    final labels = [
      l10n.exhibitionListMyExhibitionsTab,
      l10n.exhibitionListCollaboratingTab,
    ];
    _ShowsList list(bool isMine) => _ShowsList(
          key: PageStorageKey(isMine),
          hosted: widget.hosted,
          actionsFor: _actionsFor,
          shows: isMine ? mine : others,
          loading: provider.isMyExhibitionsLoading,
          failed: provider.error != null,
          emptyTitle: isMine
              ? l10n.exhibitionListEmptyMineTitle
              : l10n.exhibitionListEmptyCollaboratingTitle,
          emptyBody: isMine
              ? widget.canCreate
                  ? l10n.exhibitionListEmptyMineDescriptionCanCreate
                  : l10n.exhibitionListEmptyMineDescriptionReadonly
              : l10n.exhibitionListEmptyCollaboratingDescription,
          onRefresh: _refresh,
          onOpen: _openExhibition,
          onOptions: _showExhibitionOptions,
        );

    if (widget.hosted) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: KubusSpace.s21,
            runSpacing: KubusSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              HomeChoices(
                labels,
                _hostedChoice,
                (choice) => setState(() => _hostedChoice = choice),
                choiceKeyPrefix: 'shows-list',
              ),
              if (counts != null) _Counts(counts),
            ],
          ),
          list(_hostedChoice == 0),
        ],
      );
    }

    final surface = KubusFamilyColors.of(context).ground;
    final leadingHeader = widget.leadingHeader;
    final content = DefaultTabController(
      length: 2,
      child: Builder(builder: (context) {
        final tabs = DefaultTabController.of(context);
        return NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            if (leadingHeader != null) SliverToBoxAdapter(child: leadingHeader),
            SliverToBoxAdapter(
              child: Material(
                color: surface,
                child: _ShowsHeading(
                  counts: counts,
                  onCreate: widget.canCreate ? _createExhibition : null,
                  choices: AnimatedBuilder(
                    animation: tabs,
                    builder: (context, _) => HomeChoices(
                      labels,
                      tabs.index,
                      tabs.animateTo,
                      choiceKeyPrefix: 'shows-list',
                    ),
                  ),
                ),
              ),
            ),
          ],
          body: Material(
            color: surface,
            child: TabBarView(children: [list(true), list(false)]),
          ),
        );
      }),
    );
    return widget.embedded
        ? content
        : Scaffold(
            body: SafeArea(child: FamilyPageMeasure(child: content)),
          );
  }
}

class _Counts extends StatelessWidget {
  const _Counts(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: KubusFamilyType.of(context)
              .small
              .copyWith(color: KubusFamilyColors.of(context).secondary),
        ),
      );
}

/// The head of the list opened as its own page.
class _ShowsHeading extends StatelessWidget {
  const _ShowsHeading(
      {required this.counts, required this.onCreate, required this.choices});

  final String? counts;
  final VoidCallback? onCreate;
  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ink = KubusFamilyColors.of(context).ink;
    final canGoBack = !KubusIslandScope.railHasBackOf(context) &&
        ((DesktopShellScope.of(context)?.canPop ?? false) ||
            Navigator.canPop(context));
    final controls = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (canGoBack && DesktopPagePresentation.maybeOf(context) == null)
          IconButton(
            tooltip: l10n.commonBack,
            icon: KubusIcon(KubusGlyph.back, color: ink),
            onPressed: () => popDesktopShellAware(context),
          )
        else
          const SizedBox.shrink(),
        if (onCreate != null)
          IconButton(
              tooltip: l10n.exhibitionListCreateTitle,
              icon: KubusIcon(KubusGlyph.add, color: ink),
              onPressed: onCreate),
      ],
    );
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExhibitionWorkspaceHeading(caption: counts, controls: controls),
          choices,
        ]));
  }
}

class _ShowsList extends StatelessWidget {
  const _ShowsList(
      {super.key,
      required this.hosted,
      required this.shows,
      required this.actionsFor,
      required this.loading,
      required this.failed,
      required this.emptyTitle,
      required this.emptyBody,
      required this.onRefresh,
      required this.onOpen,
      required this.onOptions});
  final bool hosted;
  final List<Exhibition> shows;
  final List<SubjectOptionsAction> Function(Exhibition) actionsFor;
  final bool loading;
  final bool failed;
  final String emptyTitle;
  final String emptyBody;
  final RefreshCallback onRefresh;
  final ValueChanged<Exhibition> onOpen;
  final ValueChanged<Exhibition> onOptions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final side = hosted ? 0.0 : KubusSpace.s21;
    final desktop = KubusGrid.forWidth(View.of(context).physicalSize.width /
            View.of(context).devicePixelRatio)
        .isDesktop;
    final list = CustomScrollView(
      shrinkWrap: hosted,
      physics: hosted
          ? const NeverScrollableScrollPhysics()
          : const AlwaysScrollableScrollPhysics(),
      semanticChildCount: shows.length,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
              side, hosted ? KubusSpace.s21 : KubusSpace.s34, side, 0),
          sliver: SliverMainAxisGroup(slivers: [
            if (failed)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(
                      bottom: shows.isEmpty ? 0 : KubusSpace.s21),
                  child: KubusProblemLine(
                    l10n.commonDidNotLoad,
                    retryLabel: l10n.commonRetry,
                    onRetry: onRefresh,
                  ),
                ),
              ),
            if (shows.isEmpty && !failed)
              SliverToBoxAdapter(
                child: loading
                    ? const Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: InlineLoading(width: 40, height: 40))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(emptyTitle, style: type.rowTitle),
                          Text(emptyBody, style: type.body),
                        ],
                      ),
              )
            else if (shows.isNotEmpty)
              SliverLayoutBuilder(builder: (context, constraints) {
                Widget cell(int index) {
                  final show = shows[index];
                  return IndexedSemantics(
                    index: index,
                    child: _ShowRow(
                      exhibition: show,
                      actions: actionsFor(show),
                      onOpen: () => onOpen(show),
                      onOptions: () => onOptions(show),
                    ),
                  );
                }

                final width = constraints.crossAxisExtent;
                final useColumns = width >= 858 &&
                    MediaQuery.textScalerOf(context).scale(17) <= 21;
                final columns = useColumns ? (width >= 1278 ? 3 : 2) : 1;
                return SliverList.separated(
                  // Each exhibition keeps its own index, even in a shared row.
                  addSemanticIndexes: false,
                  itemCount: (shows.length + columns - 1) ~/ columns,
                  itemBuilder: (context, rowIndex) {
                    final first = rowIndex * columns;
                    if (columns == 1) return cell(first);
                    return Row(children: [
                      for (var index = first;
                          index < first + columns;
                          index++) ...[
                        if (index != first)
                          const SizedBox(width: KubusSpace.s34),
                        Expanded(
                          child: index < shows.length
                              ? cell(index)
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ]);
                  },
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: KubusSpace.s21),
                );
              }),
          ]),
        ),
        // A phone pulls to read again; a desktop has one quiet link.
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
              side, KubusSpace.s21, side, hosted ? 0 : KubusSpace.s34),
          sliver: SliverToBoxAdapter(
            child: desktop && !loading && !failed
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: HomeLink(l10n.commonRefresh, onRefresh,
                        key: const ValueKey<String>('shows-refresh'),
                        start: true),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
    return hosted ? list : RefreshIndicator(onRefresh: onRefresh, child: list);
  }
}

class _ShowRow extends StatelessWidget {
  const _ShowRow(
      {required this.exhibition,
      required this.actions,
      required this.onOpen,
      required this.onOptions});
  final Exhibition exhibition;
  final List<SubjectOptionsAction> actions;
  final VoidCallback onOpen;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final url = MediaUrlResolver.resolveDisplayUrl(exhibition.coverUrl,
        maxWidth: MediaUrlResolver.cardMaxWidth);
    final facts = _showFacts(context, exhibition);
    final caption = _rowCaption(context, exhibition);
    final roles = KubusColorRoles.of(context);
    final fallback = ProgrammeCoverFallback(
      kind: ProgrammeCoverKind.exhibition,
      recordId: exhibition.id,
    );
    return Row(children: [
      Expanded(
          child: Tooltip(
              message: facts.join(' · '),
              child: InkWell(
                onTap: onOpen,
                child: Row(children: [
                  SizedBox.square(
                      key: ValueKey('show-cover-${exhibition.id}'),
                      dimension: 77,
                      child: url == null || url.isEmpty
                          ? fallback
                          : KubusCachedImage(
                              imageUrl: url,
                              fit: BoxFit.cover,
                              placeholderBuilder: (_) => fallback,
                              errorBuilder: (_, __, ___) => fallback,
                            )),
                  const SizedBox(width: 13),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Row(children: [
                          SizedBox.square(
                              dimension: 13,
                              child: ColoredBox(color: roles.exhibition)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(caption,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: KubusTypography.content(
                                      fontSize: 15,
                                      height: 19 / 15,
                                      color: scheme.onSurfaceVariant))),
                        ]),
                        KubusFamilyBrandText(exhibition.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: KubusTypography.content(
                                fontSize: 17,
                                height: 21 / 17,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface)),
                      ])),
                ]),
              ))),
      const SizedBox(width: 13),
      // A screen reader hears what the three dots hold.
      MergeSemantics(
        child: Semantics(
          hint: l10n.exhibitionListMoreActions(
              actions.map((action) => action.label).join(', ')),
          child: IconButton(
              tooltip: l10n.commonMore,
              onPressed: onOptions,
              icon: KubusIcon(KubusGlyph.more,
                  color: KubusFamilyColors.of(context).ink),
              constraints:
                  const BoxConstraints.tightFor(width: 48, height: 48)),
        ),
      ),
    ]);
  }
}

List<String> _showFacts(BuildContext context, Exhibition exhibition) {
  final l10n = AppLocalizations.of(context)!;
  final dates = MaterialLocalizations.of(context);
  final host = exhibition.host;
  final start = exhibition.startsAt;
  final end = exhibition.endsAt;
  final role = switch (exhibition.myRole?.trim().toLowerCase()) {
    'curator' => l10n.collabRoleCurator,
    'editor' => l10n.collabRoleEditor,
    'publisher' => l10n.collabRolePublisher,
    'viewer' => l10n.collabRoleViewer,
    _ => l10n.exhibitionListRoleHost,
  };
  return [
    exhibition.isPublished ? l10n.commonPublished : l10n.commonDraft,
    role,
    if (start != null || end != null)
      [
        if (start != null) dates.formatShortDate(exhibition.startWall!),
        if (end != null) dates.formatShortDate(exhibition.endWall!)
      ].join(' – '),
    if (exhibition.locationName?.trim().isNotEmpty ?? false)
      exhibition.locationName!.trim(),
    if (host != null)
      l10n.exhibitionDetailHostedBy(
          host.displayName ?? host.username ?? l10n.commonUnknown),
  ];
}

String _rowCaption(BuildContext context, Exhibition exhibition) {
  final l10n = AppLocalizations.of(context)!;
  if (!exhibition.isPublished) return l10n.commonDraft;
  final end = exhibition.endsAt;
  final start = exhibition.startsAt;
  final now = DateTime.now();
  final dates = MaterialLocalizations.of(context);
  if (end != null && end.isBefore(now)) {
    return l10n.exhibitionListEnded(dates.formatShortDate(exhibition.endWall!));
  }
  final location = exhibition.locationName?.trim();
  final status = start == null
      ? l10n.commonPublished
      : start.isAfter(now)
          ? dates.formatShortDate(exhibition.startWall!)
          : end != null
              ? l10n.exhibitionListOnNow
              : l10n.commonPublished;
  return [if (location != null && location.isNotEmpty) location, status]
      .join(' · ');
}
