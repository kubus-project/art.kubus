import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/widgets/home/home_updates.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/widgets/home/home_panels.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/home/home_programme.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_labs.dart';

void main() {
  final args = Uri.base.queryParameters;
  runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(args['lang'] ?? 'en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(
          brightness:
              args['theme'] == 'dark' ? Brightness.dark : Brightness.light),
      home: Builder(
          builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  disableAnimations: true,
                  textScaler: TextScaler.linear(
                      double.tryParse(args['scale'] ?? '') ?? 1)),
              child: Preview(args['id'] ?? '12')))));
}

void noop() {}

class Preview extends StatelessWidget {
  const Preview(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = KubusFamilyColors.of(context);
    final wide = KubusGrid.of(context).isDesktop;
    final updates = id == '20' || id == '139' || id.startsWith('updates');
    final selected = updates ? KubusPlace.community : KubusPlace.home;
    Widget island(List<KubusPlace> places) => KubusIsland(
            entries: [
              for (final p in places)
                KubusIslandEntry(
                    place: p,
                    label: p.label(l),
                    selected: p == selected,
                    unread: p == KubusPlace.community ? 2 : 0)
            ],
            onPressed: (_) {},
            onOpen: noop,
            semanticLabel: l.mobileNavSemanticLabel,
            axis: wide ? Axis.vertical : Axis.horizontal);
    Widget photo([int i = 0]) =>
        ColoredBox(color: i.isOdd ? c.photoAlt : c.photo);
    final header = HomeHeader(
        name: id == 'guest'
            ? l.homeGuestHeaderTitle
            : id == 'long'
                ? 'Ana Kovač, ustvarjalka stenskih poslikav'
                : 'Maja',
        greeting: l.commonGreetingMorning,
        photo: photo(),
        unread: id == "guest" ? 0 : 2,
        account: noop,
        search: noop,
        notifications: noop,
        settings: noop);
    final wallet = HomeWallet('7x1a…2A09', 'DEVNET', noop);
    final lately = Column(children: [
      HomeHeading(l.homeBoardLately, press: noop),
      const SizedBox(height: 3),
      for (final row in [
        ('Ana liked River notes', KubusGlyph.like, l.homeBoardHours(2)),
        (
          'You saved Group show opening',
          KubusGlyph.event,
          l.homeBoardYesterday
        ),
        ('You found Prometej', KubusGlyph.check, l.commonWeekdayMonShort)
      ])
        Padding(
            padding: EdgeInsets.only(right: wide ? 0 : 29),
            child: HomeRow(
                HomeEntry(row.$1, noop, glyph: row.$2, detail: row.$3),
                height: wide ? 52 : 56))
    ]);
    Widget gallery(String title, List<String> names) => HomeGallery(
        title,
        [
          for (final (i, n) in names.indexed)
            HomeEntry(n, noop, photo: photo(i))
        ],
        more: noop);
    final phone = ListView(
        padding: const EdgeInsets.only(top: 84, bottom: 111),
        children: [
          header,
          HomeReading(
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 13),
            PhoneHomeSummary(
                wallet: wallet,
                activity: lately,
                metrics: Column(children: [
                  HomeHeading(l.homeBoardNumbers,
                      action: l.analyticsTabTrends, press: noop),
                  const SizedBox(height: 3),
                  HomeNumbers([
                    HomeNumber('412', l.homeBoardViews),
                    HomeNumber('38', l.homeBoardLikes),
                    HomeNumber('14', l.homeBoardFound),
                    HomeNumber('6', l.homeBoardInAr)
                  ])
                ])),
            const SizedBox(height: 45),
            gallery(l.homeRailArtistsTitle,
                ['Luka Kos', 'Ana Vidmar', 'Jakov Brdar']),
            const SizedBox(height: 45),
            gallery(
                l.homeRailInstitutionsTitle, ['Cukrarna', 'MSUM', 'Moderna']),
            const SizedBox(height: 45),
            gallery(l.homeRailExhibitionsTitle,
                ['Rooms for listening', 'Night walks', 'Water studies']),
            const SizedBox(height: 34),
            const HomeLabs(
                connected: true,
                onDao: noop,
                onMarketplace: noop,
                onLocked: noop)
          ]))
        ]);
    final places = [
      KubusCubeItem.place(
          label: l.homeBoardStudio, glyph: KubusGlyph.studio, onPressed: noop),
      KubusCubeItem.place(
          label: l.commonInstitution,
          glyph: KubusGlyph.institution,
          onPressed: noop),
      KubusCubeItem.place(
          label: l.desktopShellNavNode, glyph: KubusGlyph.node, onPressed: noop)
    ];
    final events = [
      for (final (i, name) in [
        'Group show opening',
        'Artist talk on public sculpture',
        'Photography exhibition',
        'Night walk along the river',
        'Bodies of Water: opening night',
        'Open studios',
        'River',
        'Room',
        'Sound',
        'Light',
        'Walk'
      ].indexed)
        KubusEvent(
            id: '$i',
            status: 'published',
            scheduleStatus: 'scheduled',
            title: name,
            startsAt: DateTime.utc(
                2026,
                6,
                [9, 10, 14, 11, 12, 13, 14, 14, 14, 14, 14][i],
                [17, 16, 16, 19, 17, 10, 10, 10, 10, 10, 10][i]),
            timeZone: 'Europe/Ljubljana',
            locationName: [
              'Cukrarna',
              'Moderna galerija',
              'MSUM',
              'Tromostovje',
              'Maistrova 3',
              'Rog'
            ][i % 6])
    ];
    final programme = HomeChapter(
        l.homeRailEventsTitle,
        HomeProgramme(events, (_) {},
            save: (_) => HomeSquare(KubusGlyph.save, l.commonSave, noop),
            now: DateTime.utc(2026, 6, 8)),
        stair: places,
        falls: true,
        link: Text('Ljubljana', style: KubusFamilyType.of(context).rowTitle));
    final near = HomeChapter(
        l.homeBoardNear,
        HomeNear([
          for (final (i, n) in [
            'Emonian Man',
            'Adam in Eva',
            'Cyanometer',
            'Prometej'
          ].indexed)
            HomeEntry(n, noop,
                photo: photo(i),
                detail: [
                  '180 m',
                  '290 m · Jakov Brdar',
                  '330 m',
                  '290 m · Jakov Brdar'
                ][i])
        ]),
        link: HomeLink(l.homeBoardOnMap, noop, icon: KubusGlyph.map));
    final follow = HomeChapter(
        l.homeBoardFollow,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.homeBoardFollowing,
              style: KubusFamilyType.of(context).smallStrong),
          const SizedBox(height: 13),
          for (final (i, title) in [
            'Cukrarna added an exhibition: Rooms for listening',
            'Jakov Brdar placed a new work on the map: Prometej',
            'MSUM announced Bodies of Water, opening Fri 12'
          ].indexed)
            Padding(
                padding: const EdgeInsets.only(bottom: 21),
                child: HomeRow(HomeEntry(title, noop,
                    detail: ['Mon', 'Sun', 'Sat'][i], photo: photo(i))))
        ]),
        stair: [
          for (final (i, name) in ['Cukrarna', 'Jakov Brdar', 'MSUM'].indexed)
            if (i == 1)
              KubusCubeItem.person(
                  label: name, onPressed: noop, photo: photo(i))
            else
              KubusCubeItem.place(
                  label: name,
                  glyph: KubusGlyph.institution,
                  onPressed: noop,
                  isNew: i == 0)
        ],
        columns: 6,
        link: HomeLink(l.homeBoardFind, noop, icon: KubusGlyph.add));
    final upper =
        ListView(padding: const EdgeInsets.only(bottom: 111), children: [
      header,
      const SizedBox(height: 13),
      programme,
      const SizedBox(height: 45),
      near,
      const SizedBox(height: 45),
      follow,
      const SizedBox(height: 45),
      HomeChapter(
          l.commonYou, HomeTabs(stats: wallet, feed: lately, community: noop),
          falls: true)
    ]);
    final panels = HomePanels(
        art: gallery(l.homeBoardTrending,
            ['Field of Light', 'River notes', 'Cyanometer']),
        artists: HomeGallery(
            l.homeBoardTop,
            [
              for (final (i, n)
                  in ['Maja Novak', 'Jakov Brdar', 'Ana Kos'].indexed)
                HomeEntry(n, noop,
                    photo: photo(i + 1),
                    detail: l.homeBoardWorks([12, 9, 7][i]))
            ],
            more: noop),
        platform: Column(children: [
          HomeHeading(l.homeBoardPlatform),
          HomeNumbers([
            HomeNumber('6,557', l.homeBoardArtworks),
            HomeNumber('1,204', l.homeBoardReady),
            HomeNumber('3,410', l.homeBoardPosts),
            HomeNumber('58', l.homeBoardGroups)
          ], platform: true)
        ]),
        activity: lately);
    final you = HomeChapter(
        l.commonYou,
        HomeTabs(
            stats: Column(children: [
              Align(
                  alignment: Alignment.centerRight,
                  child: HomeLink(l.analyticsTabTrends, noop)),
              HomeNumbers([
                HomeNumber('14', l.homeBoardDiscovered),
                HomeNumber('3', l.homeBoardSaved),
                HomeNumber('128', l.homeBoardWorkViews),
                HomeNumber('6', l.homeBoardArFound)
              ])
            ]),
            feed: lately,
            community: noop),
        falls: true,
        centered: true);
    final desktop = HomeFlow(
        header: header,
        sections: [
          for (final (i, child) in [
            programme,
            near,
            follow,
            HomeReading(panels),
            you,
            HomeReading(Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  wallet,
                  const SizedBox(height: 21),
                  const HomeInfrastructure(
                      node: noop, editions: noop, governance: noop)
                ]))
          ].indexed)
            (id: '$i', label: '$i', child: child)
        ],
        shortcuts: const [],
        owner: 'fixture',
        slot: 'quick',
        shortcutsTitle: l.homeQuickActionsTitle);
    final now = DateTime(2026, 6, 13, 20);
    final notices = [
      ('Ana liked Field of Light', 2, KubusGlyph.like, false),
      ('Artist talk starts tomorrow at 18:00', 5, KubusGlyph.event, false),
      ('Luka replied to your post', 9, KubusGlyph.comment, true),
      if (wide)
        ('Cukrarna invited you to collaborate', 11, KubusGlyph.invite, false),
      ('Cukrarna added an exhibition', 96, KubusGlyph.institution, true),
      ('River notes is ready for AR', 72, KubusGlyph.check, true),
      if (wide) ('Maja Novak reposted your post', 48, KubusGlyph.repost, true)
    ];
    final page = UpdatesLayout(
        body: id == 'updates-empty'
            ? HomeMessage(l.homeNoNotificationsTitle)
            : id == 'updates-error'
                ? HomeMessage(l.homeUnableToLoadNotificationsTitle, retry: noop)
                : id == 'updates-loading'
                    ? HomeMessage(l.commonLoading)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 21,
                        children: [
                            if (id == 'updates-read')
                              HomeMessage(l.homeBoardAllRead),
                            UpdateList(
                                [
                                  for (final row in notices)
                                    UpdateEntry(
                                        row.$1,
                                        now.subtract(Duration(hours: row.$2)),
                                        row.$3,
                                        id == "updates-read" || row.$4,
                                        noop)
                                ],
                                now,
                                (stamp) => now.difference(stamp).inHours < 24
                                    ? l.homeBoardHours(
                                        now.difference(stamp).inHours)
                                    : stamp.weekday == 2
                                        ? l.commonWeekdayMonShort
                                        : l.commonWeekdaySunShort)
                          ]),
        preferences: UpdatePreferences(
            const NotificationPreferenceSettings(promotion: false), (_) {}),
        back: noop,
        openPreferences: noop,
        mark: id.startsWith('updates') ? null : noop,
        refresh: () async {});
    Widget content() {
      if (updates) return page;
      if (id == '7' || id == '120' || id.startsWith('search')) {
        return HomeSearchView(
            text: TextEditingController(text: 'Cuk'),
            close: noop,
            query: (_) {},
            clear: noop,
            select: (_) {},
            loading: id == 'search-loading',
            failed: id == 'search-error',
            results: id.startsWith('search')
                ? const []
                : const [
                    KubusSearchResult(
                        label: 'Cukrarna',
                        kind: KubusSearchResultKind.institution,
                        id: 'sample-a'),
                    KubusSearchResult(
                        label: 'Cukrarna light piece',
                        kind: KubusSearchResultKind.artwork,
                        id: 'sample-b'),
                    KubusSearchResult(
                        label: 'Rooms for listening',
                        kind: KubusSearchResultKind.artwork,
                        id: 'sample-c'),
                    KubusSearchResult(
                        label: 'Cukrarna team',
                        kind: KubusSearchResultKind.profile,
                        id: 'sample-d')
                  ]);
      }
      if (id == 'guest' || id == 'long') {
        return ListView(
            padding: EdgeInsets.only(
                bottom: KubusIslandMetrics.contentClearance(context)),
            children: [
              header,
              const SizedBox(height: 13),
              HomeChapter(
                  l.homeRailEventsTitle, HomeMessage(l.homeBoardNoEvents),
                  falls: true),
              const SizedBox(height: 45),
              HomeReading(
                  HomeMessage(l.homeRailsUnavailableDescription, retry: noop))
            ]);
      }
      if (id == '11') return upper;
      return wide ? desktop : phone;
    }

    return Scaffold(
        backgroundColor: c.ground,
        body: Stack(children: [
          Positioned.fill(child: content()),
          if (wide) ...[
            Positioned(
                left: 40,
                top: 40,
                child: updates
                    ? const KubusBackSquare(onPressed: noop)
                    : const KubusFamilySquare()),
            Positioned(
                left: 40,
                top: updates ? 144 : 165,
                child: Column(spacing: 21, children: [
                  island(KubusPlace.main.toList()),
                  island(KubusPlace.beside.toList())
                ]))
          ],
          if (!wide)
            Positioned(
                left: 8,
                right: 8,
                bottom: 21,
                child: Center(child: island(KubusPlace.main.toList()))),
        ]));
  }
}
