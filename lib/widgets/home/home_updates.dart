import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';

import '../../models/user_profile.dart';
import '../../config/config.dart';
import '../../providers/promotion_provider.dart';
import '../navigation/kubus_family_header.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_rail_ground.dart';
import '../common/kubus_square_title.dart';
import 'home_parts.dart';
import '../common/kubus_ground.dart';
import '../common/settings_check.dart';

const _homeTitleColumnSpan = 3;

class UpdateEntry {
  const UpdateEntry(this.title, this.when, this.glyph, this.read, this.open,
      {this.id = '', this.description = ''});
  final String id;
  final String title, description;
  final DateTime when;
  final KubusGlyph glyph;
  final bool read;
  final VoidCallback open;
}

/// The kinds of notification in the one order Settings and Updates show.
class NotificationPreferenceOption {
  const NotificationPreferenceOption({
    required this.id,
    required this.title,
    required this.help,
    required this.value,
    required this.update,
    this.master = false,
  });

  final String id;
  final String title;
  final String help;
  final bool value;
  final bool master;
  final NotificationPreferenceSettings Function(bool) update;
}

List<NotificationPreferenceOption> notificationPreferenceOptions(
  AppLocalizations l10n,
  NotificationPreferenceSettings value, {
  required bool includeDao,
  required bool includePromotion,
}) =>
    [
      NotificationPreferenceOption(
        id: 'enabled',
        title: l10n.settingsInAppNotificationsMasterTitle,
        help: l10n.settingsInAppNotificationsMasterSubtitle,
        value: value.enabled,
        update: (enabled) => value.copyWith(enabled: enabled),
        master: true,
      ),
      NotificationPreferenceOption(
        id: 'art',
        title: l10n.settingsInAppNotificationsArtTitle,
        help: l10n.settingsInAppNotificationsArtSubtitle,
        value: value.art,
        update: (enabled) => value.copyWith(art: enabled),
      ),
      NotificationPreferenceOption(
        id: 'community',
        title: l10n.settingsInAppNotificationsCommunityTitle,
        help: l10n.settingsInAppNotificationsCommunitySubtitle,
        value: value.community,
        update: (enabled) => value.copyWith(community: enabled),
      ),
      if (includeDao)
        NotificationPreferenceOption(
          id: 'dao',
          title: l10n.settingsInAppNotificationsDaoTitle,
          help: l10n.settingsInAppNotificationsDaoSubtitle,
          value: value.dao,
          update: (enabled) => value.copyWith(dao: enabled),
        ),
      NotificationPreferenceOption(
        id: 'artistHub',
        title: l10n.settingsInAppNotificationsArtistHubTitle,
        help: l10n.settingsInAppNotificationsArtistHubSubtitle,
        value: value.artistHub,
        update: (enabled) => value.copyWith(artistHub: enabled),
      ),
      NotificationPreferenceOption(
        id: 'institutionHub',
        title: l10n.settingsInAppNotificationsInstitutionHubTitle,
        help: l10n.settingsInAppNotificationsInstitutionHubSubtitle,
        value: value.institutionHub,
        update: (enabled) => value.copyWith(institutionHub: enabled),
      ),
      NotificationPreferenceOption(
        id: 'account',
        title: l10n.settingsInAppNotificationsAccountTitle,
        help: l10n.settingsInAppNotificationsAccountSubtitle,
        value: value.account,
        update: (enabled) => value.copyWith(account: enabled),
      ),
      if (includePromotion)
        NotificationPreferenceOption(
          id: 'promotion',
          title: l10n.settingsInAppNotificationsPromotionTitle,
          help: l10n.settingsInAppNotificationsPromotionSubtitle,
          value: value.promotion,
          update: (enabled) => value.copyWith(promotion: enabled),
        ),
    ];

class UpdateList extends StatelessWidget {
  const UpdateList(this.items, this.now, this.time, {super.key});
  final List<UpdateEntry> items;
  final DateTime now;
  final String Function(DateTime) time;
  @override
  Widget build(BuildContext context) {
    final t = KubusFamilyType.of(context);
    final c = KubusFamilyColors.of(context);
    final l = AppLocalizations.of(context)!;
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final groups = <String, List<UpdateEntry>>{
      l.homeBoardToday: [],
      l.homeBoardWeek: [],
      l.homeBoardEarlier: []
    };
    for (final item in items) {
      final date = item.when.toLocal();
      groups[DateUtils.isSameDay(now, date)
              ? l.homeBoardToday
              : date.isBefore(monday)
                  ? l.homeBoardEarlier
                  : l.homeBoardWeek]!
          .add(item);
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: KubusSpace.s34,
        children: [
          for (final group in groups.entries)
            if (group.value.isNotEmpty)
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Semantics(
                    header: true, child: Text(group.key, style: t.subheading)),
                const SizedBox(height: KubusSpace.s13),
                for (final (i, item) in group.value.indexed) ...[
                  if (i > 0) const SizedBox(height: KubusSpace.s21),
                  KubusPressable(
                      key: ValueKey<String>(item.id.isEmpty
                          ? 'update:${item.title}:${item.when.toIso8601String()}'
                          : 'update:${item.id}'),
                      label: [
                        item.title,
                        if (item.description.isNotEmpty) item.description,
                        time(item.when),
                        if (!item.read) l.homeBoardUnread(1)
                      ].join(', '),
                      onPressed: item.open,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 55),
                          child: Row(children: [
                            ColoredBox(
                                color: item.read ? c.panel : c.ink,
                                child: SizedBox.square(
                                    dimension: 48,
                                    child: Center(
                                        child: KubusIcon(item.glyph,
                                            color: item.read
                                                ? c.ink
                                                : c.ground)))),
                            const SizedBox(width: KubusSpace.s13),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  KubusFamilyBrandText(item.title,
                                      style: item.read
                                          ? t.body.copyWith(height: 21 / 17)
                                          : t.rowTitle),
                                  if (item.description.isNotEmpty &&
                                      item.description != item.title)
                                    KubusFamilyBrandText(item.description,
                                        style: t.body),
                                  Text(time(item.when), style: t.small),
                                ])),
                            const SizedBox(width: KubusSpace.s13),
                            SizedBox.square(
                                dimension: 13,
                                child: item.read
                                    ? null
                                    : ColoredBox(color: c.active))
                          ])))
                ]
              ])
        ]);
  }
}

class UpdatePreferences extends StatelessWidget {
  const UpdatePreferences(this.value, this.save,
      {super.key,
      this.busy = false,
      this.error = false,
      this.retry,
      this.heading = true});
  final VoidCallback? retry;
  final NotificationPreferenceSettings value;
  final ValueChanged<NotificationPreferenceSettings> save;
  final bool busy, error;

  /// Off where the page's own title already says the same words.
  final bool heading;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final promotionsOpen = AppConfig.web3Enabled &&
        (context.watch<PromotionProvider?>()?.isOpen ?? false);
    final options = notificationPreferenceOptions(
      l,
      value,
      includeDao: AppConfig.allowsDestination(AppDestination.governance),
      includePromotion: promotionsOpen,
    );
    Widget choice(String title, String detail, bool selected,
        NotificationPreferenceSettings next,
        {bool master = false}) {
      final enabled = !busy && (master || value.enabled);
      return SettingsCheck(
        title: title,
        help: detail,
        value: selected,
        onChanged: enabled ? (_) => save(next) : null,
      );
    }

    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: KubusSpace.s8,
        children: [
          if (heading)
            Semantics(
                header: true,
                child: Text(l.homeBoardNotify, style: t.subheading)),
          if (error)
            HomeMessage(l.updatesChoiceNotSaved, retry: busy ? null : retry),
          for (final option in options)
            choice(
              option.title,
              option.help,
              option.value,
              option.update(!option.value),
              master: option.master,
            ),
        ]);
  }
}

class UpdatesLayout extends StatelessWidget {
  const UpdatesLayout(
      {super.key,
      required this.body,
      required this.preferences,
      this.showPreferences = false,
      required this.back,
      required this.openPreferences,
      required this.mark,
      required this.refresh});
  final Widget body;
  final Widget? preferences;
  final bool showPreferences;
  final VoidCallback back, openPreferences;
  final VoidCallback? mark;
  final Future<void> Function()? refresh;
  @override
  Widget build(BuildContext context) {
    final grid = KubusGrid.of(context);
    final wide = grid.isDesktop;
    // The drawing, not its 48 px target, stands on the word's edge, as on
    // every [KubusPage].
    const hang = KubusGrid.toolInset;
    final l = AppLocalizations.of(context)!;
    // Beside the rail there is no Back to draw, at any width.
    final noBack = wide || KubusIslandScope.railHasBackOf(context);
    final underHighInset = wide
        ? grid.x(1) - grid.gutter
        : grid.isPhone
            ? grid.x(2) - grid.gutter
            : null;
    final settings = preferences == null
        ? null
        : HomeSquare(KubusGlyph.settings, l.homeBoardNotify, openPreferences);
    final title = KubusSquareTitle(
        title: l.homeBoardUpdates,
        gutter: wide ? hang : grid.gutter,
        overLowEnd:
            noBack ? settings : HomeSquare(KubusGlyph.back, l.commonBack, back),
        besideHighEnd: noBack ? null : settings,
        underHighInset: underHighInset,
        underHighEnd: mark == null
            ? null
            : Align(
                alignment: wide ? Alignment.centerLeft : Alignment.centerRight,
                child: HomeLink(l.homeMarkAllReadButton, mark!)),
        contentGap: KubusSpace.s34);
    final contents = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [body]);
    Widget list = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
            top: MediaQuery.paddingOf(context).top +
                (wide ? KubusFamilySquare.top : KubusSpace.s8),
            bottom: wide
                ? KubusSpace.s55
                : KubusIslandMetrics.contentClearance(context)),
        children: [
          if (wide)
            Padding(
                padding: EdgeInsets.only(
                    left: grid.titleX - hang, right: grid.gutter),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                          width: grid.span(_homeTitleColumnSpan) + 2 * hang,
                          child: title),
                      SizedBox(width: grid.gap - hang),
                      Expanded(child: contents),
                      if (preferences != null && showPreferences) ...[
                        SizedBox(width: grid.gap),
                        Expanded(child: preferences!)
                      ]
                    ]))
          else ...[
            title,
            Padding(
                padding:
                    EdgeInsets.only(left: grid.readingX, right: grid.gutter),
                child: contents)
          ]
        ]);
    if (refresh != null) {
      list = RefreshIndicator(onRefresh: refresh!, child: list);
    }
    return KubusStatusGround(child: KubusGround(child: list));
  }
}
