import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/recent_activity.dart';
import '../../../providers/app_mode_provider.dart';
import '../../../providers/recent_activity_provider.dart';
import '../../../widgets/home/home_activity.dart';
import '../../../widgets/home/home_parts.dart';
import '../../../widgets/home/home_updates.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../home_updates_screen.dart';

class DesktopNotificationsPanel extends StatelessWidget {
  final VoidCallback onClose;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onMarkAllRead;
  final Future<void> Function(RecentActivity activity) onActivitySelected;
  final bool unreadOnly;
  final int? visibleLimit;

  const DesktopNotificationsPanel({
    super.key,
    required this.onClose,
    required this.onRefresh,
    required this.onMarkAllRead,
    required this.onActivitySelected,
    this.unreadOnly = false,
    this.visibleLimit,
  });

  static bool shouldShowUnavailableInFallback({
    required bool isIpfsFallbackMode,
    required int activityCount,
  }) {
    return isIpfsFallbackMode && activityCount == 0;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final p = context.watch<RecentActivityProvider>();
    final offline =
        context.watch<AppModeProvider?>()?.isIpfsFallbackMode ?? false;
    final all =
        p.activities.where((a) => !a.isUserAction && isActivityAvailable(a));
    final rows = all
        .where((a) => !unreadOnly || !a.isRead)
        .take(visibleLimit ?? (unreadOnly ? 10 : p.activities.length))
        .toList();
    final now = DateTime.now();
    return ListView(padding: const EdgeInsets.all(21), children: [
      Row(children: [
        Expanded(child: HomeHeading(l.homeBoardUpdates)),
        if (!offline)
          HomeSquare(KubusGlyph.refresh, l.commonRefresh, onRefresh),
        HomeSquare(KubusGlyph.close, l.commonClose, onClose)
      ]),
      if (!offline && all.any((a) => !a.isRead))
        Align(
            alignment: Alignment.centerRight,
            child: HomeLink(l.homeMarkAllReadButton, onMarkAllRead)),
      if (rows.isNotEmpty)
        UpdateList([
          for (final row in rows)
            updateEntry(row, () => onActivitySelected(row))
        ], now, (stamp) => homeTime(l, stamp, now))
      else if (shouldShowUnavailableInFallback(
              isIpfsFallbackMode: offline, activityCount: rows.length) ||
          p.error != null)
        HomeMessage(l.homeUnableToLoadNotificationsTitle,
            retry: offline ? null : onRefresh)
      else
        HomeMessage(p.isLoading
            ? l.commonLoading
            : all.isEmpty
                ? l.homeNoNotificationsTitle
                : l.homeBoardAllRead)
    ]);
  }
}
