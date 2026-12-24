import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/config.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/event.dart';
import '../../../providers/events_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../screens/auth/sign_in_screen.dart';
import '../../../screens/desktop/desktop_shell_scope.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/share/share_service.dart';
import '../../../services/share/share_types.dart';
import '../../../utils/app_color_utils.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/design_tokens.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_flat_panel.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/kubus_offset_block.dart';
import '../../../widgets/common/subject_options_sheet.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/home/home_programme.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/states/kubus_product_states.dart';

class EventManager extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const EventManager({
    super.key,
    this.embedded = false,
    this.column = false,
  });

  /// The desktop shell owns its rail and Back when this page is hosted there.
  final bool embedded;

  /// The institution Hub can place this list beside its own content. The Hub
  /// supplies the single scroll surface in that layout.
  final bool column;

  @override
  KubusPlace? get desktopPlace => KubusPlace.institution;

  @override
  DesktopHeadOwner desktopHeadOwner(double availableWidth) =>
      DesktopHeadOwner.page;

  @override
  State<EventManager> createState() => _EventManagerState();
}

class _EventManagerState extends State<EventManager> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final Set<String> _deleteDialogOpenEventIds = <String>{};
  final Set<String> _deleteInFlightEventIds = <String>{};

  String? _accountId;
  String _selectedFilter = 'upcoming';
  String _searchQuery = '';
  bool _searchOpen = false;
  bool _optionsOpen = false;
  int _accountEpoch = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = context.watch<ProfileProvider>();
    final value = profile.currentUser?.accountId?.trim();
    final nextAccountId = value == null || value.isEmpty ? null : value;
    if (nextAccountId == _accountId) return;

    final hadAccount = _accountId != null;
    _accountId = nextAccountId;
    _accountEpoch += 1;
    _selectedFilter = 'upcoming';
    _searchOpen = false;
    _searchQuery = '';
    _searchController.clear();
    _searchFocus.unfocus();

    if (hadAccount && (_optionsOpen || _deleteDialogOpenEventIds.isNotEmpty)) {
      _optionsOpen = false;
      _deleteDialogOpenEventIds.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(Navigator.of(context, rootNavigator: true).maybePop());
        }
      });
    }

    if (nextAccountId != null) {
      final events = context.read<EventsProvider>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _accountId != nextAccountId) return;
        unawaited(events.loadManaged(accountId: nextAccountId));
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _refreshEvents() async {
    final accountId = _accountId;
    if (accountId == null) return;
    await context.read<EventsProvider>().loadManaged(accountId: accountId);
  }

  void _openSearch() {
    setState(() => _searchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    setState(() {
      _searchOpen = false;
      _searchQuery = '';
      _searchController.clear();
    });
    _searchFocus.unfocus();
  }

  void _setSearch(String value) => setState(() => _searchQuery = value);

  /// [flush] starts the button's ink on the column's own left edge.
  ButtonStyle _textActionStyle({bool flush = false}) => TextButton.styleFrom(
        padding: flush ? const EdgeInsets.only(right: KubusSpace.s13) : null,
        foregroundColor: KubusFamilyColors.of(context).active,
        textStyle: KubusFamilyType.of(context).link.copyWith(
              decoration: TextDecoration.underline,
            ),
      );

  void _createEvent() {
    if (!AppConfig.isFeatureEnabled('events')) return;
    unawaited(CreatorShellNavigation.openEventCreatorWorkspace(context));
  }

  void _editEvent(KubusEvent event) {
    unawaited(
      CreatorShellNavigation.openEventCreatorWorkspace(
        context,
        initialEvent: event,
      ),
    );
  }

  void _viewEvent(KubusEvent event) {
    unawaited(
      CreatorShellNavigation.openEventDetailWorkspace(
        context,
        eventId: event.id,
        initialEvent: event,
      ),
    );
  }

  void _shareEvent(KubusEvent event) {
    if (!event.isPublished) return;
    ShareService().showShareSheet(
      context,
      target: ShareTarget.event(eventId: event.id, title: event.title),
      sourceScreen: 'institution_event_manager',
    );
  }

  void _createLinkedExhibition(KubusEvent event) {
    unawaited(
      CreatorShellNavigation.openExhibitionCreatorWorkspace(
        context,
        eventId: event.id,
      ),
    );
  }

  bool _canManageEvent(KubusEvent event) {
    final accountId = _accountId?.toLowerCase();
    final hostId = event.host?.id.trim().toLowerCase() ?? '';
    if (accountId != null && hostId.isNotEmpty && hostId == accountId) {
      return true;
    }
    final role = (event.myRole ?? '').trim().toLowerCase();
    return role == 'owner' ||
        role == 'admin' ||
        role == 'publisher' ||
        role == 'editor';
  }

  Future<void> _showEventOptions(KubusEvent event) async {
    if (_optionsOpen) return;
    final l10n = AppLocalizations.of(context)!;
    final accountEpoch = _accountEpoch;
    final actions = _eventActions(event, l10n);
    _optionsOpen = true;
    try {
      final selected = await _showFlatManagerDialog<SubjectOptionsAction>(
        (dialogContext) => _eventOptionsPanel(
          dialogContext,
          title: event.title,
          subtitle: l10n.eventManagerOptionsSubtitle,
          actions: actions,
        ),
      );
      if (selected != null && mounted && accountEpoch == _accountEpoch) {
        selected.onSelected();
      }
    } finally {
      _optionsOpen = false;
    }
  }

  List<SubjectOptionsAction> _eventActions(
    KubusEvent event,
    AppLocalizations l10n,
  ) {
    final canManage = _canManageEvent(event);
    final canCreateExhibition =
        canManage && AppConfig.isFeatureEnabled('exhibitions');
    return [
      if (canManage)
        SubjectOptionsAction(
          id: 'edit',
          icon: Icons.edit_outlined,
          label: l10n.commonEdit,
          onSelected: () => _editEvent(event),
        ),
      SubjectOptionsAction(
        id: 'view',
        icon: Icons.visibility_outlined,
        label: l10n.commonViewDetails,
        onSelected: () => _viewEvent(event),
      ),
      if (event.isPublished)
        SubjectOptionsAction(
          id: 'share',
          icon: Icons.share_outlined,
          label: l10n.commonShare,
          onSelected: () => _shareEvent(event),
        ),
      if (canCreateExhibition)
        SubjectOptionsAction(
          id: 'linked_exhibition',
          icon: AppColorUtils.exhibitionIcon,
          label: l10n.eventCreatorCreateExhibitionForEvent,
          onSelected: () => _createLinkedExhibition(event),
        ),
      if (canManage)
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: l10n.commonDelete,
          isDestructive: true,
          onSelected: () => _deleteEvent(event),
        ),
    ];
  }

  Widget _eventOptionsPanel(
    BuildContext dialogContext, {
    required String title,
    required String subtitle,
    required List<SubjectOptionsAction> actions,
  }) {
    final roles = KubusColorRoles.of(dialogContext);
    final type = KubusFamilyType.of(dialogContext);
    return Dialog(
      backgroundColor: roles.surface,
      elevation: 0,
      insetPadding: const EdgeInsets.all(KubusSpace.s21),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: KubusSizes.dialogWidthMd,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.82,
        ),
        child: KubusFlatPanel(
          borderRadius: BorderRadius.zero,
          padding: EdgeInsets.zero,
          child: Focus(
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                Navigator.of(dialogContext).pop();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(KubusSpace.s21),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(title, style: type.rowTitle)),
                          IconButton(
                            tooltip:
                                AppLocalizations.of(dialogContext)!.commonClose,
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: KubusIcon(
                              KubusGlyph.close,
                              color: roles.foreground,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        subtitle,
                        style: type.small.copyWith(color: roles.secondary),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: roles.rule),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final action in actions)
                          Semantics(
                            button: true,
                            label: action.label,
                            child: InkWell(
                              onTap: () => Navigator.of(dialogContext)
                                  .pop<SubjectOptionsAction>(action),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: KubusSpace.s21,
                                    vertical: KubusSpace.s13,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        action.icon,
                                        color: action.isDestructive
                                            ? roles.destructive
                                            : roles.foreground,
                                      ),
                                      const SizedBox(width: KubusSpace.s13),
                                      Expanded(
                                        child: Text(
                                          action.label,
                                          style: type.control.copyWith(
                                            color: action.isDestructive
                                                ? roles.destructive
                                                : roles.foreground,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<T?> _showFlatManagerDialog<T>(WidgetBuilder builder) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Theme.of(context)
          .colorScheme
          .scrim
          .withValues(alpha: KubusGlassEffects.backdropDimming),
      transitionDuration: Duration.zero,
      pageBuilder: (dialogContext, _, __) => SafeArea(
        child: Builder(builder: builder),
      ),
    );
  }

  Future<void> _deleteEvent(KubusEvent event) async {
    if (!_canManageEvent(event) ||
        _deleteDialogOpenEventIds.contains(event.id) ||
        _deleteInFlightEventIds.contains(event.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final scheme = Theme.of(context).colorScheme;
    final accountEpoch = _accountEpoch;
    _deleteDialogOpenEventIds.add(event.id);
    bool? confirmed;
    try {
      confirmed = await _showFlatManagerDialog<bool>(
        (dialogContext) => _eventDeletePanel(
          dialogContext,
          event: event,
          l10n: l10n,
          roles: roles,
          foregroundColor: scheme.onError,
        ),
      );
    } finally {
      _deleteDialogOpenEventIds.remove(event.id);
    }

    if (confirmed != true || !mounted || accountEpoch != _accountEpoch) {
      return;
    }
    await _performEventDelete(event, accountEpoch);
  }

  Widget _eventDeletePanel(
    BuildContext dialogContext, {
    required KubusEvent event,
    required AppLocalizations l10n,
    required KubusColorRoles roles,
    required Color foregroundColor,
  }) {
    final type = KubusFamilyType.of(dialogContext);
    return Dialog(
      backgroundColor: roles.surface,
      elevation: 0,
      insetPadding: const EdgeInsets.all(KubusSpace.s21),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: KubusSizes.dialogWidthMd),
        child: KubusFlatPanel(
          borderRadius: BorderRadius.zero,
          padding: const EdgeInsets.all(KubusSpace.s21),
          child: Focus(
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                Navigator.of(dialogContext).pop(false);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.eventManagerDeleteTitle, style: type.rowTitle),
                const SizedBox(height: KubusSpace.s13),
                Text(
                  l10n.eventManagerDeleteBody(event.title),
                  style: type.body.copyWith(color: roles.secondary),
                ),
                const SizedBox(height: KubusSpace.s21),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: KubusSpace.s13,
                  runSpacing: KubusSpace.s8,
                  children: [
                    TextButton(
                      style: _textActionStyle(),
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: Text(l10n.commonCancel),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: roles.destructive,
                        foregroundColor: foregroundColor,
                      ),
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: Text(l10n.commonDelete),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _performEventDelete(
    KubusEvent event,
    int accountEpoch,
  ) async {
    if (_deleteInFlightEventIds.contains(event.id)) return;
    _deleteInFlightEventIds.add(event.id);
    if (mounted) setState(() {});
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<EventsProvider>().deleteEvent(event.id);
      if (!mounted || accountEpoch != _accountEpoch) return;
      _showDeleteNotice(
        messenger,
        l10n.eventManagerDeletedToast(event.title),
        failed: false,
      );
    } catch (error) {
      if (!mounted || accountEpoch != _accountEpoch) return;
      final message = error is BackendApiRequestException
          ? error.userMessage
          : l10n.commonActionFailedToast;
      _showDeleteNotice(messenger, message, failed: true);
    } finally {
      _deleteInFlightEventIds.remove(event.id);
      if (mounted) setState(() {});
    }
  }

  void _showDeleteNotice(
    ScaffoldMessengerState messenger,
    String message, {
    required bool failed,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final type = KubusFamilyType.of(context);
    final tone = failed ? roles.destructive : roles.success;
    final spoken = failed && message != l10n.commonActionFailedToast
        ? '${l10n.commonActionFailedToast} $message'
        : message;
    final depth = KubusOffsetBlock.depthOf(context);

    messenger.showSnackBar(
      SnackBar(
        content: Semantics(
          liveRegion: true,
          label: spoken,
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.only(right: depth, bottom: depth),
              child: KubusOffsetBlock(
                child: Container(
                  color: roles.ground,
                  padding: const EdgeInsets.all(KubusSpace.s13),
                  child: Row(
                    children: [
                      Container(
                        width: KubusSpace.s13,
                        height: KubusSpace.s13,
                        color: tone,
                      ),
                      const SizedBox(width: KubusSpace.s13),
                      Expanded(
                        child: Text(
                          message,
                          style: type.body.copyWith(color: roles.foreground),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(KubusSpace.s21),
        padding: EdgeInsets.zero,
        backgroundColor: roles.ground,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
    );
  }

  void _openSignIn() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<EventsProvider>();
    final unauthorized = _isUnauthorized(provider.managedError);

    if (widget.column) return _buildColumn(provider, l10n, unauthorized);

    return KubusPage(
      title: l10n.eventManagerWord,
      place: KubusPlace.institution,
      embedded: widget.embedded,
      shellMenu: widget.embedded,
      actions: _accountId == null || unauthorized ? null : _searchAction(l10n),
      underHighEnd: _accountId != null &&
              !unauthorized &&
              provider.managedState == ManagedEventsState.ready
          ? _buildCounts(provider, l10n)
          : null,
      side: _pageSide(provider, l10n, unauthorized),
      onRefresh: _accountId == null || unauthorized ? null : _refreshEvents,
      slivers: [
        SliverToBoxAdapter(
          child: _accountId == null
              ? _signInState()
              : unauthorized
                  ? _signInState()
                  : LayoutBuilder(
                      builder: (context, _) => _buildRecordContent(
                        provider,
                        l10n,
                        wide: MediaQuery.sizeOf(context).width >= 1200,
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildColumn(
    EventsProvider provider,
    AppLocalizations l10n,
    bool unauthorized,
  ) {
    if (_accountId == null || unauthorized) {
      return Padding(
        padding: const EdgeInsets.all(KubusSpace.s21),
        child: _signInState(),
      );
    }

    final failed = provider.managedState == ManagedEventsState.failed;
    final ready = provider.managedState == ManagedEventsState.ready;
    return Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      l10n.eventManagerTitle,
                      style: KubusFamilyType.of(context).rowTitle,
                    ),
                  ),
                  if (!failed)
                    TextButton(
                      style: _textActionStyle(),
                      onPressed: _refreshEvents,
                      child: Text(l10n.commonRefresh),
                    ),
                  _searchAction(l10n),
                ],
              ),
              if (_searchOpen) ...[
                const SizedBox(height: KubusSpace.s13),
                _searchField(l10n),
              ],
              if (ready) ...[
                const SizedBox(height: KubusSpace.s21),
                _buildCounts(provider, l10n),
              ],
              const SizedBox(height: KubusSpace.s21),
              _buildRecordContent(provider, l10n, wide: false),
            ],
          ),
        ));
  }

  Widget _signInState() => KubusStateView(
        kind: KubusFailureKind.authentication,
        onSignIn: _openSignIn,
      );

  bool _isUnauthorized(Object? error) =>
      error is BackendApiRequestException && error.statusCode == 401;

  List<Widget> _pageSide(
    EventsProvider provider,
    AppLocalizations l10n,
    bool unauthorized,
  ) {
    if (_accountId == null || unauthorized) return const [];
    final widgets = <Widget>[];
    if (_searchOpen) {
      widgets.add(_searchField(l10n));
      widgets.add(const SizedBox(height: KubusSpace.s13));
    }
    final showDesktopActions = MediaQuery.sizeOf(context).width >= 1200 &&
        provider.managedState != ManagedEventsState.failed &&
        provider.managedState != ManagedEventsState.loading;
    if (showDesktopActions) {
      widgets.add(
        Wrap(
          spacing: KubusSpace.s13,
          runSpacing: KubusSpace.s8,
          children: [
            if (AppConfig.isFeatureEnabled('events') &&
                provider.managedEvents.isNotEmpty)
              TextButton.icon(
                style: _textActionStyle(flush: true),
                onPressed: _createEvent,
                icon: KubusIcon(
                  KubusGlyph.add,
                  color: Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
                label: Text(l10n.hubNewEvent),
              ),
            TextButton(
              style: _textActionStyle(),
              onPressed: _refreshEvents,
              child: Text(l10n.commonRefresh),
            ),
          ],
        ),
      );
    }
    return widgets;
  }

  Widget _searchAction(AppLocalizations l10n) => IconButton(
        key: const Key('event-manager-search-toggle'),
        tooltip: _searchOpen ? l10n.commonClose : l10n.commonSearch,
        onPressed: _searchOpen ? _closeSearch : _openSearch,
        icon: KubusIcon(
          _searchOpen ? KubusGlyph.close : KubusGlyph.search,
          color: KubusFamilyColors.of(context).ink,
        ),
      );

  Widget _searchField(AppLocalizations l10n) => Focus(
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _closeSearch();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: TextField(
            key: const Key('event-manager-search-field'),
            controller: _searchController,
            focusNode: _searchFocus,
            onChanged: _setSearch,
            textInputAction: TextInputAction.search,
            style: KubusFamilyType.of(context).body,
            decoration: InputDecoration(
              isDense: true,
              constraints: const BoxConstraints(
                minHeight: 48,
                maxHeight: 48,
              ),
              hintText: l10n.eventManagerSearchHint,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: KubusSpace.s13,
                vertical: KubusSpace.s8,
              ),
              suffixIconConstraints: const BoxConstraints.tightFor(
                width: 48,
                height: 48,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: KubusBorders.hairlineSide(context),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: KubusBorders.focusSide(context),
              ),
              suffixIcon: IconButton(
                tooltip: l10n.commonClose,
                onPressed: _closeSearch,
                icon: KubusIcon(
                  KubusGlyph.close,
                  color: KubusFamilyColors.of(context).ink,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _buildCounts(EventsProvider provider, AppLocalizations l10n) {
    final events = _sortedEvents(provider.managedEvents);
    final active = events
        .where((event) =>
            event.isPublished &&
            homeEventIncludesInstant(event, DateTime.now()))
        .length;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);

    Widget count(String value, String label, String semanticLabel, String key) {
      return Semantics(
        label: semanticLabel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(value, key: Key(key), style: type.numeral),
            Text(
              label,
              style: type.small.copyWith(color: colors.secondary),
              textAlign: TextAlign.end,
            ),
          ],
        ),
      );
    }

    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: KubusSpace.s21,
      runSpacing: KubusSpace.s8,
      children: [
        count(
          events.length.toString(),
          l10n.eventManagerCountEventsLabel,
          l10n.eventManagerCountEvents(events.length),
          'event-manager-count-events',
        ),
        count(
          active.toString(),
          l10n.eventManagerCountOnNow,
          '$active ${l10n.eventManagerCountOnNow}',
          'event-manager-count-on-now',
        ),
      ],
    );
  }

  Widget _buildRecordContent(
    EventsProvider provider,
    AppLocalizations l10n, {
    required bool wide,
  }) {
    final all = _sortedEvents(provider.managedEvents);
    final filtered = _filterEvents(all);
    final state = provider.managedState;
    final failed = state == ManagedEventsState.failed;
    final loading = state == ManagedEventsState.loading;
    final ready = state == ManagedEventsState.ready;
    final searching = _searchQuery.trim().isNotEmpty;
    final startingSoon =
        failed ? const <KubusEvent>[] : _startingSoon(_searchEvents(all));

    return Column(
      key: wide ? const Key('event-manager-wide-layout') : null,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (failed) _failedRead(l10n),
        if (loading)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s21),
            child: InlineLoading(tileSize: 4),
          ),
        if (all.isEmpty && ready) _emptyList(l10n, searching: searching),
        if (all.isNotEmpty) ...[
          if (!wide && startingSoon.isNotEmpty) ...[
            _startingSoonSection(startingSoon, l10n),
            const SizedBox(height: KubusSpace.s21),
          ],
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    key: const Key('event-manager-wide-list-column'),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _filterWords(l10n),
                      const SizedBox(height: KubusSpace.s21),
                      _eventRows(
                        filtered,
                        l10n,
                        searching: searching,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: KubusSpace.s34),
                SizedBox(
                  key: const Key('event-manager-starting-soon'),
                  width: 245,
                  child: startingSoon.isEmpty
                      ? const SizedBox.shrink()
                      : _startingSoonSection(startingSoon, l10n),
                ),
              ],
            )
          else ...[
            _filterWords(l10n),
            const SizedBox(height: KubusSpace.s21),
            _eventRows(
              filtered,
              l10n,
              searching: searching,
            ),
          ],
          if (!widget.column &&
              !wide &&
              !failed &&
              filtered.isNotEmpty &&
              AppConfig.isFeatureEnabled('events')) ...[
            const SizedBox(height: KubusSpace.s21),
            _newEventButton(l10n, dashed: true),
          ],
        ],
      ],
    );
  }

  Widget _emptyList(
    AppLocalizations l10n, {
    required bool searching,
  }) {
    final hasNewEvent =
        !searching && !widget.column && AppConfig.isFeatureEnabled('events');
    final body = searching
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.eventManagerNothingFound,
                style: KubusFamilyType.of(context).body,
              ),
              TextButton(
                style: _textActionStyle(),
                onPressed: _closeSearch,
                child: Text(l10n.commonClear),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.eventManagerEmptyDescription,
                style: KubusFamilyType.of(context).body,
              ),
              if (hasNewEvent) ...[
                const SizedBox(height: KubusSpace.s21),
                _newEventButton(l10n, dashed: true),
              ],
            ],
          );
    return Padding(
      padding: EdgeInsets.only(
        bottom: hasNewEvent ? 0 : KubusSpace.s21,
      ),
      child: body,
    );
  }

  Widget _eventRows(
    List<KubusEvent> events,
    AppLocalizations l10n, {
    required bool searching,
  }) {
    if (events.isEmpty) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            searching
                ? l10n.eventManagerNothingFound
                : l10n.eventManagerEmptyTitle,
            style: KubusFamilyType.of(context).body,
          ),
          if (searching)
            TextButton(
              style: _textActionStyle(),
              onPressed: _closeSearch,
              child: Text(l10n.commonClear),
            ),
        ],
      );
    }
    return Column(
      key: const Key('event-manager-event-list'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final event in events) _eventRow(event, l10n)],
    );
  }

  Widget _failedRead(AppLocalizations l10n) => Padding(
        padding: const EdgeInsets.only(bottom: KubusSpace.s21),
        child: Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  l10n.hubLoadFailed,
                  style: KubusFamilyType.of(context).body,
                ),
              ),
              TextButton(
                style: _textActionStyle(),
                key: const Key('event-manager-retry'),
                onPressed: _refreshEvents,
                child: Text(l10n.commonRetry),
              ),
            ],
          ),
        ),
      );

  Widget _filterWords(AppLocalizations l10n) {
    final filters = <(String, String)>[
      ('upcoming', l10n.eventManagerFilterUpcoming),
      ('active', l10n.eventManagerFilterActive),
      ('completed', l10n.eventManagerFilterCompleted),
      ('all', l10n.eventManagerFilterAll),
    ];
    final selected =
        filters.indexWhere((filter) => filter.$1 == _selectedFilter);
    return HomeChoices(
      filters.map((filter) => filter.$2).toList(growable: false),
      selected < 0 ? 0 : selected,
      (index) => setState(() => _selectedFilter = filters[index].$1),
      key: const Key('event-manager-filters'),
      fillRow: true,
      choiceKeyPrefix: 'event-manager-filter',
      gap: KubusSpace.s13,
      minimumHeight: 48,
    );
  }

  Widget _eventRow(KubusEvent event, AppLocalizations l10n) {
    final date = event.startWall;
    final time = _startTimeLabel(event);
    final status = _statusLabel(event, l10n);
    final place = (event.locationName ?? '').trim();
    final meta = event.status?.toLowerCase() == 'draft'
        ? [
            if (time.isNotEmpty) time,
          ].join(' \u00b7 ')
        : [
            if (time.isNotEmpty) time,
            if (place.isNotEmpty) place,
          ].join(' \u00b7 ');
    final dateLabel = date == null
        ? l10n.eventManagerNoDate
        : MaterialLocalizations.of(context).formatFullDate(date);
    final spokenMeta = meta.isEmpty ? status : '$status, $meta';
    final label = '$dateLabel, ${event.title}, $spokenMeta';
    final moreLabel = l10n.eventManagerMoreActions(
      _eventActions(event, l10n).map((action) => action.label).join(', '),
    );
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);

    Widget dateColumn({bool stacked = false}) {
      if (date == null) {
        return SizedBox(
          key: Key('event-manager-date-column-${event.id}'),
          width: stacked ? double.infinity : 77,
          child: Text(
            l10n.eventManagerNoDate,
            style: type.small.copyWith(color: colors.secondary),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
          ),
        );
      }
      return SizedBox(
        key: Key('event-manager-date-column-${event.id}'),
        width: stacked ? double.infinity : 77,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat.E(l10n.localeName).format(date),
              key: Key('event-manager-date-day-${event.id}'),
              style: type.small.copyWith(color: colors.secondary),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
            ),
            Text(
              MaterialLocalizations.of(context).formatDecimal(date.day),
              key: Key('event-manager-date-number-${event.id}'),
              style: type.numeral,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
            ),
          ],
        ),
      );
    }

    final rowText = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          event.title,
          style: type.rowTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          semanticsLabel: event.title,
        ),
        const SizedBox(height: KubusSpace.s8),
        if (status.isNotEmpty)
          Text(
            status,
            key: Key('event-manager-status-${event.id}'),
            style: type.small.copyWith(color: colors.secondary),
          ),
        if (meta.isNotEmpty)
          Text(
            meta,
            style: type.small.copyWith(color: colors.secondary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackDate = constraints.maxWidth < 320;
          return Row(
            key: Key('event-manager-row-${event.id}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: label,
                  child: InkWell(
                    onTap: () => _viewEvent(event),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: KubusSpace.s8,
                      ),
                      child: stackDate
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                dateColumn(stacked: true),
                                const SizedBox(height: KubusSpace.s8),
                                rowText,
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                dateColumn(),
                                const SizedBox(width: KubusSpace.s13),
                                Expanded(child: rowText),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
              Semantics(
                button: true,
                enabled: !_deleteInFlightEventIds.contains(event.id),
                label: moreLabel,
                child: IconButton(
                  key: Key('event-manager-more-${event.id}'),
                  tooltip: moreLabel,
                  alignment: Alignment.centerRight,
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(48),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: _deleteInFlightEventIds.contains(event.id)
                      ? null
                      : () => _showEventOptions(event),
                  icon: KubusIcon(
                    KubusGlyph.more,
                    key: Key('event-manager-more-icon-${event.id}'),
                    color: colors.ink,
                    size: 20,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _startTimeLabel(KubusEvent event) {
    final schedule = event.startSchedule;
    final date = event.startWall;
    if (schedule == null || date == null || !schedule.hasTime) return '';
    return MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }

  String _statusLabel(KubusEvent event, AppLocalizations l10n) {
    if ((event.status ?? '').trim().toLowerCase() == 'draft') {
      return l10n.eventManagerDraft;
    }
    if (event.startSchedule == null) return '';
    if (homeEventIncludesInstant(event, DateTime.now())) {
      return l10n.eventManagerFilterActive;
    }
    if (_eventIsUpcoming(event)) return l10n.eventManagerFilterUpcoming;
    return l10n.eventManagerFilterCompleted;
  }

  List<KubusEvent> _searchEvents(List<KubusEvent> events) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return events;
    return events.where((event) {
      return event.title.toLowerCase().contains(query) ||
          (event.description ?? '').toLowerCase().contains(query) ||
          (event.locationName ?? '').toLowerCase().contains(query);
    }).toList();
  }

  List<KubusEvent> _filterEvents(List<KubusEvent> events) {
    final filtered = _searchEvents(events);
    return switch (_selectedFilter) {
      'upcoming' => filtered.where(_eventIsUpcoming).toList(),
      'active' => filtered
          .where((event) =>
              event.isPublished &&
              homeEventIncludesInstant(event, DateTime.now()))
          .toList(),
      'completed' => filtered.where(_eventIsDone).toList(),
      _ => filtered,
    };
  }

  bool _eventIsDone(KubusEvent event) =>
      event.isPublished &&
      event.startSchedule != null &&
      !_eventIsUpcoming(event) &&
      !homeEventIncludesInstant(event, DateTime.now());

  List<KubusEvent> _sortedEvents(List<KubusEvent> events) {
    final sorted = List<KubusEvent>.of(events);
    sorted.sort((a, b) {
      final left = a.startWall;
      final right = b.startWall;
      if (left == null && right == null) return a.title.compareTo(b.title);
      if (left == null) return 1;
      if (right == null) return -1;
      final order = left.compareTo(right);
      return order == 0 ? a.title.compareTo(b.title) : order;
    });
    return sorted;
  }

  List<KubusEvent> _startingSoon(List<KubusEvent> events) {
    final now = DateTime.now();
    final result = <KubusEvent>[];
    for (final event in events) {
      if (!_eventIsUpcoming(event) || homeEventIncludesInstant(event, now)) {
        continue;
      }
      final start = event.startInstant ?? event.startWall;
      if (start == null) continue;
      final startForComparison = event.startInstant == null
          ? DateUtils.dateOnly(start.copyWith(isUtc: false))
          : start;
      final nowForComparison = event.startInstant == null
          ? DateUtils.dateOnly(
              EventScheduleTime.wall(
                    now.toUtc(),
                    timeZone: event.hasUnknownZone ? null : event.timeZone,
                  ) ??
                  now.toLocal(),
            )
          : now;
      final difference = startForComparison.difference(nowForComparison);
      if (!difference.isNegative && difference <= const Duration(hours: 48)) {
        result.add(event);
      }
    }
    result.sort((a, b) {
      final left = a.startInstant ?? a.startWall;
      final right = b.startInstant ?? b.startWall;
      if (left == null && right == null) return 0;
      if (left == null) return 1;
      if (right == null) return -1;
      return left.compareTo(right);
    });
    return result.take(6).toList();
  }

  Widget _startingSoonSection(
    List<KubusEvent> events,
    AppLocalizations l10n,
  ) {
    if (events.isEmpty) return const SizedBox.shrink();
    final type = KubusFamilyType.of(context);
    final now = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.eventManagerStartingSoon, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s13),
        for (final event in events)
          Padding(
            padding: const EdgeInsets.only(bottom: KubusSpace.s13),
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: () => _viewEvent(event),
                // The hour stands at the end, so the sentence is never cut.
                child: Text(
                  l10n.eventManagerStartsSoonAlert(
                    event.title,
                    _timeUntil(event, now),
                  ),
                  key: Key('event-manager-starting-soon-${event.id}'),
                  style: type.link.copyWith(
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _timeUntil(KubusEvent event, DateTime now) {
    final start = event.startInstant ?? event.startWall;
    if (start == null) return '1\u00a0min';
    final schedule = event.startSchedule;
    final referenceWall = EventScheduleTime.wall(
          now.toUtc(),
          timeZone: event.hasUnknownZone ? null : event.timeZone,
        ) ??
        now.toLocal();
    final remaining = event.startInstant != null
        ? start.difference(now)
        : schedule != null && !schedule.hasTime
            ? DateUtils.dateOnly(start.copyWith(isUtc: false)).difference(
                DateUtils.dateOnly(referenceWall.copyWith(isUtc: false)),
              )
            : start.difference(referenceWall);
    final minutes = math.max(1, (remaining.inSeconds / 60).ceil());
    if (minutes < 60) return '$minutes\u00a0min';
    return '${minutes ~/ 60}\u00a0h';
  }

  Widget _newEventButton(AppLocalizations l10n, {required bool dashed}) {
    final button = TextButton.icon(
      style: _textActionStyle(),
      key: const Key('event-manager-new-event'),
      onPressed: _createEvent,
      icon: KubusIcon(
        KubusGlyph.add,
        color: Theme.of(context).colorScheme.primary,
        size: 20,
      ),
      label: Text(l10n.hubNewEvent),
    );
    if (!dashed) return button;
    return CustomPaint(
      key: const Key('event-manager-new-event-dashed'),
      painter: _DashedOutlinePainter(KubusFamilyColors.of(context).secondary),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: Center(child: button),
      ),
    );
  }
}

class _DashedOutlinePainter extends CustomPainter {
  const _DashedOutlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = KubusBorders.outlineWidth;
    final dash = KubusSpace.s8;
    final step = KubusSpace.s21;
    for (var x = 0.0; x < size.width; x += step) {
      final end = math.min(x + dash, size.width);
      canvas.drawLine(Offset(x, 0), Offset(end, 0), paint);
      canvas.drawLine(
        Offset(x, size.height),
        Offset(end, size.height),
        paint,
      );
    }
    for (var y = 0.0; y < size.height; y += step) {
      final end = math.min(y + dash, size.height);
      canvas.drawLine(Offset(0, y), Offset(0, end), paint);
      canvas.drawLine(
        Offset(size.width, y),
        Offset(size.width, end),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedOutlinePainter oldDelegate) =>
      oldDelegate.color != color;
}

bool _eventIsUpcoming(KubusEvent event) {
  final schedule = event.startSchedule;
  final startWall = event.startWall;
  if (schedule == null || startWall == null) return false;
  final now = DateTime.now();
  if (!schedule.hasTime) {
    final today = EventScheduleTime.wall(
          now.toUtc(),
          timeZone: event.hasUnknownZone ? null : event.timeZone,
        ) ??
        now.toLocal();
    return DateUtils.dateOnly(today.copyWith(isUtc: false))
        .isBefore(DateUtils.dateOnly(startWall.copyWith(isUtc: false)));
  }
  final startInstant = event.startInstant;
  if (startInstant != null) return now.isBefore(startInstant);
  final nowWall = EventScheduleTime.wall(
        now.toUtc(),
        timeZone: event.hasUnknownZone ? null : event.timeZone,
      ) ??
      now.toLocal();
  return nowWall.isBefore(startWall);
}
