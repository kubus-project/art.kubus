import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/exhibition.dart';
import '../../providers/exhibitions_provider.dart';
import '../../services/share/share_service.dart';
import '../../services/share/share_types.dart';
import '../../utils/app_color_utils.dart';
import '../../utils/creator_shell_navigation.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/common/subject_options_sheet.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/kubus_snackbar.dart';
import '../desktop/desktop_shell_scope.dart';
import 'exhibition_workspace_role.dart';

/// The account's hosted and collaborating exhibitions share one Shows workspace.
/// Can be embedded as a tab in Institution Hub or Artist Studio.
class ExhibitionListScreen extends StatefulWidget {
  /// If true, shows as embedded content (no Scaffold/AppBar).
  final bool embedded;

  /// If true, permits opening the exhibition creator.
  final bool canCreate;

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
        content:
            Text(l10n.exhibitionDetailDeleteDialogContent(exhibition.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: scheme.error),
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
        icon: Icons.visibility_outlined,
        label: l10n.commonViewDetails,
        onSelected: () => _openExhibition(exhibition),
      ),
      if (canManage)
        SubjectOptionsAction(
          id: 'edit',
          icon: Icons.edit_outlined,
          label: l10n.commonEdit,
          onSelected: () =>
              CreatorShellNavigation.openExhibitionCreatorWorkspace(
            context,
            initialExhibition: exhibition,
          ),
        ),
      SubjectOptionsAction(
        id: 'share',
        icon: Icons.share_outlined,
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
          icon: exhibition.isPublished
              ? Icons.visibility_off_outlined
              : Icons.publish_outlined,
          label: exhibition.isPublished
              ? l10n.commonUnpublish
              : l10n.commonPublish,
          onSelected: () => _togglePublish(exhibition, !exhibition.isPublished),
        ),
      if (canManage)
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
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
      return Center(
          child: ListTile(
        leading: const Icon(AppColorUtils.exhibitionIcon),
        title: Text(l10n.exhibitionListDisabledTitle),
        subtitle: Text(l10n.exhibitionListDisabledSubtitle),
      ));
    }

    final provider = context.watch<ExhibitionsProvider>();
    final all = provider.myExhibitions;
    final mine = all.where((e) => e.isHostedByMe).toList(growable: false);
    final others =
        all.where((e) => e.isMyCollaboration).toList(growable: false);
    final surface = Theme.of(context).colorScheme.surface;
    final leadingHeader = widget.leadingHeader;
    final content = DefaultTabController(
      length: 2,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          if (leadingHeader != null) SliverToBoxAdapter(child: leadingHeader),
          SliverToBoxAdapter(
            child: Material(
              color: surface,
              child: _ShowsHeading(
                counts: provider.isMyExhibitionsLoading && all.isEmpty ||
                        provider.error != null && all.isEmpty
                    ? null
                    : l10n.exhibitionListCounts(mine.length, others.length),
                onCreate: widget.canCreate ? _createExhibition : null,
                onRefresh: _refresh,
              ),
            ),
          ),
        ],
        body: Material(
          color: surface,
          child: TabBarView(children: [
            for (final hosted in [true, false])
              _ShowsList(
                key: PageStorageKey(hosted),
                actionsFor: _actionsFor,
                shows: hosted ? mine : others,
                loading: provider.isMyExhibitionsLoading,
                failed: provider.error != null,
                emptyTitle: hosted
                    ? l10n.exhibitionListEmptyMineTitle
                    : l10n.exhibitionListEmptyCollaboratingTitle,
                emptyBody: hosted
                    ? widget.canCreate
                        ? l10n.exhibitionListEmptyMineDescriptionCanCreate
                        : l10n.exhibitionListEmptyMineDescriptionReadonly
                    : l10n.exhibitionListEmptyCollaboratingDescription,
                onRefresh: _refresh,
                onOpen: _openExhibition,
                onOptions: _showExhibitionOptions,
              ),
          ]),
        ),
      ),
    );
    return widget.embedded ? content : Scaffold(body: SafeArea(child: content));
  }
}

class _ShowsHeading extends StatelessWidget {
  const _ShowsHeading(
      {required this.counts, required this.onCreate, required this.onRefresh});

  final String? counts;
  final VoidCallback? onCreate;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final canGoBack = (DesktopShellScope.of(context)?.canPop ?? false) ||
        Navigator.canPop(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 21),
      child: LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        final compact =
            width < 295 || MediaQuery.textScalerOf(context).scale(17) > 22;
        final title = KubusSquareTitle(
          title: l10n.exhibitionListTitle,
          stopColor: Theme.of(context).brightness == Brightness.dark
              ? KubusProductPalette.appMemberDark
              : KubusProductPalette.appMemberLight,
          maxWidth: width.clamp(1, 300).toDouble(),
        );
        final count = counts == null
            ? null
            : Text(counts!,
                textAlign: TextAlign.end,
                style: KubusTypography.content(
                    fontSize: 15,
                    height: 1.4,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurfaceVariant));
        final controls = Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: canGoBack ? l10n.commonBack : l10n.commonRefresh,
              icon: Icon(canGoBack ? Icons.arrow_back : Icons.refresh),
              onPressed:
                  canGoBack ? () => popDesktopShellAware(context) : onRefresh,
            ),
            if (onCreate != null)
              IconButton(
                  tooltip: l10n.exhibitionListCreateTitle,
                  icon: const Icon(Icons.add, size: 30),
                  onPressed: onCreate),
          ],
        );
        final tabs = TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelPadding: EdgeInsets.zero,
          dividerHeight: 0,
          labelColor: scheme.surface,
          unselectedLabelColor: scheme.onSurfaceVariant,
          labelStyle: KubusTypography.content(
              fontSize: 17, fontWeight: FontWeight.w800),
          unselectedLabelStyle: KubusTypography.content(
              fontSize: 17, fontWeight: FontWeight.w600),
          indicatorSize: TabBarIndicatorSize.tab,
          indicatorWeight: 0,
          indicator: BoxDecoration(color: scheme.onSurface),
          splashBorderRadius: BorderRadius.zero,
          tabs: [
            for (final label in [
              l10n.exhibitionListMyExhibitionsTab,
              l10n.exhibitionListCollaboratingTab
            ])
              Tab(
                  height: 44,
                  child: Padding(
                      padding: EdgeInsetsDirectional.only(
                          start: label == l10n.exhibitionListMyExhibitionsTab
                              ? 13
                              : 21,
                          end: 13),
                      child: Text(label))),
          ],
        );
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                controls,
                title,
                if (count != null) count,
                const SizedBox(height: 21),
              ] else
                SizedBox(
                    height: 276,
                    child: Stack(clipBehavior: Clip.none, children: [
                      // The board reserves 40px beyond the ink's advance on the rising ramp.
                      Positioned(left: 0, top: 32, child: title),
                      if (count != null)
                        Positioned(
                            right: 0,
                            top: 151,
                            width: width * .49,
                            child: count),
                      Positioned(
                          left: -12, right: -12, top: 7, child: controls),
                    ])),
              tabs,
            ]);
      }),
    );
  }
}

class _ShowsList extends StatelessWidget {
  const _ShowsList(
      {super.key,
      required this.shows,
      required this.actionsFor,
      required this.loading,
      required this.failed,
      required this.emptyTitle,
      required this.emptyBody,
      required this.onRefresh,
      required this.onOpen,
      required this.onOptions});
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
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        semanticChildCount: shows.length,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(21, 34, 21, 0),
            sliver: shows.isEmpty
                ? SliverToBoxAdapter(
                    child: loading
                        ? const Center(
                            child: InlineLoading(width: 40, height: 40))
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Text(
                                    failed
                                        ? l10n.commonFailedToLoadLabel
                                        : emptyTitle,
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                if (!failed) Text(emptyBody),
                              ]))
                : SliverLayoutBuilder(builder: (context, constraints) {
                    Widget cell(int index) {
                      final show = shows[index];
                      return IndexedSemantics(
                        index: index,
                        child: _ShowRow(
                          exhibition: show,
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
                            if (index != first) const SizedBox(width: 34),
                            Expanded(
                              child: index < shows.length
                                  ? cell(index)
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ]);
                      },
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 21),
                    );
                  }),
          ),
          if (!loading)
            SliverPadding(
                padding: const EdgeInsets.fromLTRB(21, 21, 21, 34),
                sliver: SliverToBoxAdapter(
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (shows.isNotEmpty)
                      Text(
                          l10n.exhibitionListMoreActions({
                            for (final show in shows)
                              for (final action in actionsFor(show))
                                action.label,
                          }.join(', ')),
                          style: KubusTypography.content(
                              fontSize: 15,
                              height: 1.4,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)),
                    TextButton.icon(
                        onPressed: onRefresh,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                            failed ? l10n.commonRetry : l10n.commonRefresh)),
                  ],
                ))),
        ],
      ),
    );
  }
}

class _ShowRow extends StatelessWidget {
  const _ShowRow(
      {required this.exhibition,
      required this.onOpen,
      required this.onOptions});
  final Exhibition exhibition;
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fallback = ColoredBox(
        color: dark
            ? KubusProductPalette.mediaPlaceholderDark
            : KubusProductPalette.mediaPlaceholderLight);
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
                              child: ColoredBox(color: roles.achievementGold)),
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
                        Text(exhibition.title,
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
      IconButton(
          tooltip: l10n.commonMore,
          onPressed: onOptions,
          icon: const Icon(Icons.more_horiz),
          constraints: const BoxConstraints.tightFor(width: 48, height: 48)),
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
        if (start != null) dates.formatShortDate(start.toLocal()),
        if (end != null) dates.formatShortDate(end.toLocal())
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
    return l10n.exhibitionListEnded(dates.formatShortDate(end.toLocal()));
  }
  final location = exhibition.locationName?.trim();
  final status = start == null
      ? l10n.commonPublished
      : start.isAfter(now)
          ? dates.formatShortDate(start.toLocal())
          : end != null
              ? l10n.exhibitionListOnNow
              : l10n.commonPublished;
  return [if (location != null && location.isNotEmpty) location, status]
      .join(' · ');
}
