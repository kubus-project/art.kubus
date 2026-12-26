import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/artwork_wall.dart';
import '../../widgets/common/kubus_personal_page.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/search/kubus_search_result_list.dart';
import '../../widgets/search/kubus_search_result_row.dart';
import '../../widgets/settings_confirmation.dart';
import '../desktop/desktop_shell_scope.dart';

/// The works opened on this device, newest first, by the local day.
class ViewHistoryScreen extends StatefulWidget implements DesktopStripTitle {
  const ViewHistoryScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  String desktopStripTitle(BuildContext context) =>
      AppLocalizations.of(context)!.viewHistoryHeading;

  @override
  State<ViewHistoryScreen> createState() => _ViewHistoryScreenState();
}

class _ViewHistoryScreenState extends State<ViewHistoryScreen> {
  bool _hydrating = false;
  bool _loading = false;
  // The last read of the works failed; a work that is gone is no failure.
  bool _readFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  /// Reads the list, then asks for the works this session does not hold yet.
  Future<void> _load() async {
    if (_loading || !mounted) return;
    _loading = true;
    try {
      await _read();
    } finally {
      _loading = false;
    }
    // The account may have changed while the read ran.
    if (mounted) setState(() {});
  }

  Future<void> _read() async {
    final provider = context.read<ArtworkProvider>();
    await provider.ensureHistoryLoaded();
    if (!mounted) return;
    final missing = [
      for (final entry in provider.viewHistoryEntries)
        if (provider.getArtworkById(entry.artworkId) == null) entry.artworkId
    ];
    if (missing.isEmpty) {
      _readFailed = false;
      return;
    }
    setState(() => _hydrating = true);
    var failed = false;
    try {
      await provider.fetchArtworksByIds(missing,
          onReadFailure: () => failed = true);
    } catch (_) {
      failed = true;
    }
    if (mounted) {
      setState(() {
        _hydrating = false;
        _readFailed = failed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<ArtworkProvider>();
    // Another account's sign-in leaves the list unread.
    if (!_loading && !provider.historyLoaded && !provider.historyUnreadable) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
    }
    final entries = provider.viewHistoryEntries;
    final rows = <(ViewHistoryEntry, Artwork)>[
      for (final entry in entries)
        if (provider.getArtworkById(entry.artworkId) case final artwork?)
          (entry, artwork)
    ];
    final desktop = KubusGrid.of(context).isDesktop;

    HomeMessage notLoaded() =>
        HomeMessage(l10n.commonDidNotLoad, retry: () => unawaited(_load()));
    // Entries whose works cannot be shown can be cleared too.
    Widget clear() => HomeLink(l10n.viewHistoryClearOnDevice,
        () => unawaited(_clearOnDevice(provider)));
    final List<Widget> children;
    if (provider.historyUnreadable) {
      children = [notLoaded()];
    } else if (!provider.historyLoaded || (rows.isEmpty && _hydrating)) {
      children = const [KubusSearchLoading()];
    } else if (rows.isEmpty && _readFailed) {
      children = [notLoaded()];
    } else if (rows.isEmpty) {
      children = [
        HomeMessage(l10n.viewHistoryEmptyBody,
            action: HomeLink(
                l10n.homeIntroExploreMapAction, () => openMapDiscovery(context),
                ink: true)),
        if (entries.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s34),
          clear(),
        ],
      ];
    } else if (desktop) {
      final type = KubusFamilyType.of(context);
      children = [
        ArtworkWall(
          maxColumns: 4,
          items: [
            for (final (entry, artwork) in rows)
              ArtworkWallItem(
                id: artwork.id,
                title: artwork.title,
                imageUrl: ArtworkMediaResolver.resolveCover(artwork: artwork),
                aspectRatio: 4 / 5,
                below: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s8),
                  child: Text(
                    l10n.viewHistoryElapsed(_midSentence(
                        KubusDateFormat.relative(l10n, entry.viewedAt))),
                    style: type.small,
                  ),
                ),
                onOpen: () => openArtwork(
                  context,
                  artwork.id,
                  source: 'view_history',
                ),
              ),
          ],
        ),
        if (_readFailed && !_hydrating) ...[
          const SizedBox(height: KubusSpace.s34),
          notLoaded(),
        ],
      ];
    } else {
      children = [
        ..._days(l10n, rows),
        const SizedBox(height: KubusSpace.s34),
        // Nothing that removes stands beside a part that was not read.
        if (_readFailed && !_hydrating) notLoaded() else clear(),
      ];
    }

    return KubusPersonalPage(
      title: l10n.viewHistoryHeading,
      place: KubusPlace.profile,
      embedded: widget.embedded,
      children: children,
    );
  }

  /// "Just now" stands inside a sentence here.
  String _midSentence(String words) => words.isEmpty
      ? words
      : words.substring(0, 1).toLowerCase() + words.substring(1);

  List<Widget> _days(
      AppLocalizations l10n, List<(ViewHistoryEntry, Artwork)> rows) {
    final type = KubusFamilyType.of(context);
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    String day(DateTime date) => DateUtils.isSameDay(date, now)
        ? l10n.homeBoardToday
        : DateUtils.isSameDay(date, yesterday)
            ? l10n.viewHistoryYesterday
            : DateFormat.yMMMMd(l10n.localeName).format(date);

    final children = <Widget>[];
    String? current;
    for (final (entry, artwork) in rows) {
      final name = day(entry.viewedAt.toLocal());
      if (name != current) {
        if (current != null) {
          children.add(const SizedBox(height: KubusSpace.s34));
        }
        current = name;
        children.add(
            Semantics(header: true, child: Text(name, style: type.subheading)));
      }
      final cover = ArtworkMediaResolver.resolveCover(artwork: artwork);
      children
        ..add(const SizedBox(height: KubusSpace.s13))
        ..add(KubusSearchResultRow(
          key: ValueKey<String>('history:${artwork.id}'),
          title: artwork.title,
          detail: l10n.viewHistoryElapsed(
              _midSentence(KubusDateFormat.relative(l10n, entry.viewedAt))),
          size: kubusSearchPagePicture,
          leading: HomePhoto(cover, recordId: artwork.id, artwork: true),
          onTap: () => openArtwork(context, artwork.id, source: 'view_history'),
        ));
    }
    return children;
  }

  Future<void> _clearOnDevice(ArtworkProvider artworkProvider) async {
    final l10n = AppLocalizations.of(context)!;
    final agreed = await showSettingsConfirmation<bool>(
      context,
      (dialogContext) => SettingsConfirmation(
        title: l10n.viewHistoryClearOnDeviceConfirmTitle,
        body: l10n.settingsActivityHistoryConfirmBody,
        confirm: l10n.viewHistoryClearOnDevice,
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (!mounted || agreed != true) return;
    await artworkProvider.clearViewHistory();
  }
}
