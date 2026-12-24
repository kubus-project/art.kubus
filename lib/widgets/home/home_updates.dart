import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/design_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';

import '../../models/user_profile.dart';
import '../../config/config.dart';
import '../navigation/kubus_island.dart';
import '../common/kubus_square_title.dart';
import 'home_parts.dart';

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
                                  Text(item.title,
                                      style: item.read
                                          ? t.body.copyWith(height: 21 / 17)
                                          : t.rowTitle),
                                  if (item.description.isNotEmpty &&
                                      item.description != item.title)
                                    Text(item.description, style: t.small),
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
      {super.key, this.busy = false, this.error = false, this.retry});
  final VoidCallback? retry;
  final NotificationPreferenceSettings value;
  final ValueChanged<NotificationPreferenceSettings> save;
  final bool busy, error;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = KubusFamilyColors.of(context);
    final t = KubusFamilyType.of(context);
    Widget choice(String title, String detail, bool selected,
        NotificationPreferenceSettings next,
        {bool master = false}) {
      final enabled = !busy && (master || value.enabled);
      return Semantics(
          checked: selected,
          enabled: enabled,
          label: [title, detail].join(', '),
          onTap: enabled ? () => save(next) : null,
          child: ExcludeSemantics(
              child: KubusPressable(
                  label: title,
                  onPressed: enabled ? () => save(next) : null,
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 55),
                      child: Row(children: [
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              KubusFamilyBrandText(title,
                                  style: selected && enabled
                                      ? t.rowTitle
                                      : t.body.copyWith(
                                          height: 21 / 17,
                                          color:
                                              enabled ? c.ink : c.secondary)),
                              KubusFamilyBrandText(detail, style: t.small)
                            ])),
                        const SizedBox(width: KubusSpace.s13),
                        Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                                color: selected
                                    ? enabled
                                        ? c.ink
                                        : c.secondary
                                    : c.ground,
                                border: KubusBorders.outline(
                                    enabled && selected ? c.ink : c.secondary)),
                            child: selected
                                ? KubusIcon(KubusGlyph.check,
                                    color: c.ground, size: 20)
                                : null)
                      ])))));
    }

    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: KubusSpace.s8,
        children: [
          Semantics(
              header: true,
              child: Text(l.homeBoardNotify, style: t.subheading)),
          if (error)
            HomeMessage(l.commonSomethingWentWrong, retry: busy ? null : retry),
          choice(
              l.settingsInAppNotificationsMasterTitle,
              l.settingsInAppNotificationsMasterSubtitle,
              value.enabled,
              value.copyWith(enabled: !value.enabled),
              master: true),
          choice(
              l.settingsInAppNotificationsCommunityTitle,
              l.settingsInAppNotificationsCommunitySubtitle,
              value.community,
              value.copyWith(community: !value.community)),
          choice(
              l.settingsInAppNotificationsArtTitle,
              l.settingsInAppNotificationsArtSubtitle,
              value.art,
              value.copyWith(art: !value.art)),
          choice(
              l.settingsInAppNotificationsArtistHubTitle,
              l.settingsInAppNotificationsArtistHubSubtitle,
              value.artistHub,
              value.copyWith(artistHub: !value.artistHub)),
          choice(
              l.settingsInAppNotificationsInstitutionHubTitle,
              l.settingsInAppNotificationsInstitutionHubSubtitle,
              value.institutionHub,
              value.copyWith(institutionHub: !value.institutionHub)),
          choice(
              l.settingsInAppNotificationsAccountTitle,
              l.settingsInAppNotificationsAccountSubtitle,
              value.account,
              value.copyWith(account: !value.account)),
          choice(
              l.settingsInAppNotificationsPromotionTitle,
              l.settingsInAppNotificationsPromotionSubtitle,
              value.promotion,
              value.copyWith(promotion: !value.promotion)),
          if (AppConfig.allowsDestination(AppDestination.governance))
            choice(
                l.settingsInAppNotificationsDaoTitle,
                l.settingsInAppNotificationsDaoSubtitle,
                value.dao,
                value.copyWith(dao: !value.dao)),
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
        gutter: wide ? homeNoSpacing : grid.gutter,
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
    final contents =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      body,
      if (refresh != null)
        Align(
            alignment: Alignment.centerRight,
            child: HomeSquare(
                KubusGlyph.refresh, l.commonRefresh, () => refresh!()))
    ]);
    Widget list = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
            top: MediaQuery.paddingOf(context).top +
                (wide ? KubusSpace.s34 : KubusSpace.s8),
            bottom: wide
                ? KubusSpace.s55
                : KubusIslandMetrics.contentClearance(context)),
        children: [
          if (wide)
            Padding(
                padding: EdgeInsets.only(left: grid.titleX, right: grid.gutter),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: grid.gap,
                    children: [
                      SizedBox(
                          width: grid.span(_homeTitleColumnSpan), child: title),
                      Expanded(child: contents),
                      if (wide && preferences != null && showPreferences)
                        Expanded(child: preferences!)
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
    return ColoredBox(color: KubusFamilyColors.of(context).ground, child: list);
  }
}
