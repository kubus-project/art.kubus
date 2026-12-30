import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_localizations.dart';
import '../../models/recent_activity.dart';
import '../../providers/recent_activity_provider.dart';
import '../../utils/activity_navigation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/home_day_clock.dart';
import '../common/kubus_icon.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_place.dart';
import '../navigation/kubus_island.dart';
import 'home_parts.dart';
import '../../utils/kubus_date_format.dart';

KubusGlyph activityGlyph(RecentActivity a) {
  final kind = (a.metadata['type'] ?? a.metadata['entityType'] ?? '')
      .toString()
      .toLowerCase();
  if (kind.contains('event')) return KubusGlyph.event;
  if (kind.contains('institution')) return KubusGlyph.institution;
  if (kind.contains('invite')) return KubusGlyph.invite;
  return switch (a.category) {
    ActivityCategory.like => KubusGlyph.like,
    ActivityCategory.comment || ActivityCategory.mention => KubusGlyph.comment,
    ActivityCategory.discovery || ActivityCategory.ar => KubusGlyph.check,
    ActivityCategory.follow => KubusGlyph.profile,
    ActivityCategory.save => KubusGlyph.save,
    ActivityCategory.share => KubusGlyph.repost,
    ActivityCategory.achievement || ActivityCategory.reward => KubusGlyph.award,
    _ => KubusGlyph.bell
  };
}

String homeTime(AppLocalizations l, DateTime stamp, DateTime now) {
  final local = stamp.toLocal();
  final diff = now.difference(local);
  if (diff.inMinutes < 1) return l.commonJustNow;
  if (diff.inHours < 1) return l.commonTimeAgoMinutes(diff.inMinutes);
  if (DateUtils.isSameDay(now, local)) return l.homeBoardHours(diff.inHours);
  if (DateUtils.isSameDay(DateTime(now.year, now.month, now.day - 1), local)) {
    return l.homeBoardYesterday;
  }
  return (diff.inDays < 7
          ? DateFormat.E(l.localeName)
          : KubusDateFormat.dMMMy(l.localeName))
      .format(local);
}

class HomeActivity extends StatefulWidget {
  const HomeActivity({super.key, this.more, this.quiet = false});
  final VoidCallback? more;

  /// Home already says that nothing loaded; the rows that did stay.
  final bool quiet;
  @override
  State<HomeActivity> createState() => _HomeActivityState();
}

class _HomeActivityState extends State<HomeActivity> {
  late final HomeDayClock _dayClock;

  @override
  void initState() {
    super.initState();
    _dayClock = HomeDayClock()..addListener(_onDayChanged);
  }

  void _onDayChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _dayClock.removeListener(_onDayChanged);
    _dayClock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RecentActivityProvider>();
    final l = AppLocalizations.of(context)!;
    final rows = provider.activities;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.more != null) ...[
        HomeHeading(l.homeBoardLately, press: widget.more),
        const SizedBox(height: KubusSpace.s8)
      ],
      if (rows.isEmpty)
        HomeMessage(
            provider.isLoading
                ? l.commonLoading
                : provider.error != null
                    ? l.commonDidNotLoad
                    : l.homeNoRecentActivityDescription,
            retry: provider.error == null
                ? null
                : () => unawaited(provider.retryFailedReads())),
      if (rows.isNotEmpty)
        HomeReadResults(
          failed: provider.error != null && !widget.quiet,
          retry: () => unawaited(provider.retryFailedReads()),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final a in rows.take(widget.more == null ? rows.length : 3))
                Padding(
                    key: ValueKey<String>('activity:${a.id}'),
                    padding: EdgeInsets.only(
                        right: widget.more == null ||
                                KubusGrid.of(context).isDesktop
                            ? homeNoSpacing
                            : KubusSpace.s34),
                    child: HomeRow(
                        HomeEntry(
                            [
                              a.title,
                              if (widget.more == null &&
                                  a.description.isNotEmpty)
                                a.description
                            ].join('\n'),
                            () => ActivityNavigation.open(context, a),
                            id: a.id,
                            detail: homeTime(l, a.timestamp, DateTime.now()),
                            glyph: activityGlyph(a)),
                        height: KubusGrid.of(context).isDesktop ? 52 : 56))
            ],
          ),
        )
    ]);
  }
}

class ActivityScreen extends StatefulWidget implements KubusIslandAware {
  const ActivityScreen({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  bool _openRefreshScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_openRefreshScheduled) return;
    _openRefreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<RecentActivityProvider>().refresh(force: true));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Future<void> refresh() =>
        context.read<RecentActivityProvider>().refresh(force: true);
    if (widget.embedded) {
      return RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [HomeActivity()]));
    }
    return KubusPage(
        title: AppLocalizations.of(context)!.homeBoardLately,
        place: KubusPlace.home,
        onRefresh: refresh,
        slivers: const [SliverToBoxAdapter(child: HomeActivity())]);
  }
}
