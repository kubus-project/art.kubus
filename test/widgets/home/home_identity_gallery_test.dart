import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, {double width = 900, NavigatorObserver? observer}) =>
    MaterialApp(
      navigatorObservers: [if (observer != null) observer],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: SizedBox(width: width, child: child))),
    );

class _CountingNavigatorObserver extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
    super.didPush(route, previousRoute);
  }
}

void main() {
  testWidgets(
      'a portrait without a cover fills its field, with no blank backplate',
      (tester) async {
    await tester.pumpWidget(_app(const SizedBox.square(
        dimension: 132,
        child: HomeIdentityGalleryPhoto(
            portrait: HomeIdentityPortrait(
                subjectId: 'venue-1',
                displayName: 'Venue',
                isInstitution: true)))));
    expect(find.byType(HomePhoto), findsNothing);
    expect(
        tester
            .widget<KubusIdentityAvatar>(find.byType(KubusIdentityAvatar))
            .radius,
        66);
  });

  testWidgets('identity gallery centers a larger portrait in its image field',
      (tester) async {
    await tester.pumpWidget(_app(HomeGallery('Artists', [
      HomeEntry('Maya', () {},
          photo: const HomeIdentityPortrait(
            subjectId: 'artist-1',
            displayName: 'Maya',
            isArtist: true,
          ),
          coverImageUrl: '/uploads/profile-cover.jpg'),
    ])));
    final avatar =
        tester.widget<KubusIdentityAvatar>(find.byType(KubusIdentityAvatar));
    expect(avatar.radius, greaterThan(27.5));
    final composition = tester.widget<HomeIdentityGalleryPhoto>(
      find.byType(HomeIdentityGalleryPhoto),
    );
    expect(composition.coverImageUrl, '/uploads/profile-cover.jpg');
    final field =
        tester.getRect(find.byKey(const ValueKey<String>('gallery:Maya')));
    final portrait = tester.getRect(find.byType(KubusIdentityAvatar));
    expect(portrait.center.dx, closeTo(field.center.dx, 1));
  });

  testWidgets('nearby desktop artworks climb the editorial staircase',
      (tester) async {
    final entries = [
      for (var i = 0; i < 4; i++) HomeEntry('Work $i', () {}, id: '$i'),
    ];
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(size: Size(1440, 900)),
      child: _app(HomeNear(entries)),
    ));
    final first = tester.widget<Padding>(
      find.byKey(const ValueKey<String>('near-stair:0')),
    );
    final last = tester.widget<Padding>(
      find.byKey(const ValueKey<String>('near-stair:3')),
    );
    expect(
      first.padding.resolve(TextDirection.ltr).top,
      greaterThan(last.padding.resolve(TextDirection.ltr).top),
    );
    expect(find.byType(HomePhoto), findsNothing,
        reason:
            'records without a cover should not reserve a blank image slab');
  });

  testWidgets(
      'compact directory rows wrap long identity names in a 340px column',
      (tester) async {
    await tester.pumpWidget(_app(
      HomeGallery(
          'Institutions',
          [
            HomeEntry(
              'A very long institution name that needs to wrap without colliding',
              () {},
              id: 'institution-1',
              detail: 'A long artist or venue subtitle that must stay readable',
              photo: const HomeIdentityPortrait(
                subjectId: 'institution-1',
                displayName: 'Long institution',
                isInstitution: true,
              ),
            ),
          ],
          compact: true),
      width: 340,
    ));
    expect(tester.takeException(), isNull);
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('entry:institution-1')))
          .width,
      lessThanOrEqualTo(340),
    );
  });

  testWidgets(
      'identity lists and wrapped portrait galleries use responsive canvas gaps',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final identities = [
      HomeEntry(
        'Artist',
        () {},
        id: 'artist-gap',
        photo: const HomeIdentityPortrait(
          subjectId: 'artist-gap',
          displayName: 'Artist',
          isArtist: true,
        ),
      ),
      HomeEntry(
        'Institution',
        () {},
        id: 'institution-gap',
        photo: const HomeIdentityPortrait(
          subjectId: 'institution-gap',
          displayName: 'Institution',
          isInstitution: true,
        ),
      ),
    ];
    await tester.pumpWidget(_app(
      HomeGallery('Artists', identities, compact: true),
      width: 390,
    ));
    final phoneArtist =
        tester.getRect(find.byKey(const ValueKey<String>('entry:artist-gap')));
    final phoneInstitution = tester
        .getRect(find.byKey(const ValueKey<String>('entry:institution-gap')));
    expect(phoneInstitution.top - phoneArtist.bottom, closeTo(13, .1));

    await tester.pumpWidget(_app(
      HomeGallery(
        'Top artists',
        [
          for (var i = 0; i < 6; i++)
            HomeEntry(
              'Artist $i',
              () {},
              id: 'artist-$i',
              photo: HomeIdentityPortrait(
                subjectId: 'artist-$i',
                displayName: 'Artist $i',
                isArtist: true,
              ),
            ),
        ],
      ),
      width: 390,
    ));
    await tester.tap(find.text('All'));
    await tester.pump();
    final phoneFirstCard =
        tester.getRect(find.byKey(const ValueKey<String>('gallery:artist-0')));
    final phoneSecondRow =
        tester.getRect(find.byKey(const ValueKey<String>('gallery:artist-3')));
    expect(phoneSecondRow.top - phoneFirstCard.bottom, closeTo(13, .1));

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpWidget(_app(
      HomeGallery('Artists', identities, compact: true),
      width: 1200,
    ));
    final desktopArtist =
        tester.getRect(find.byKey(const ValueKey<String>('entry:artist-gap')));
    final desktopInstitution = tester
        .getRect(find.byKey(const ValueKey<String>('entry:institution-gap')));
    expect(desktopInstitution.top - desktopArtist.bottom, closeTo(21, .1));
  });

  testWidgets(
      'compact desktop identity rows keep authored covers beside portraits',
      (tester) async {
    await tester.pumpWidget(_app(
      HomeGallery(
        'Artists',
        [
          HomeEntry(
            'Maya',
            () {},
            id: 'artist-2',
            photo: const HomeIdentityPortrait(
              subjectId: 'artist-2',
              displayName: 'Maya',
              isArtist: true,
            ),
            coverImageUrl: '/uploads/artist-cover.jpg',
          ),
        ],
        compact: true,
      ),
    ));
    final composition = tester.widget<HomeIdentityGalleryPhoto>(
      find.byType(HomeIdentityGalleryPhoto),
    );
    expect(composition.coverImageUrl, '/uploads/artist-cover.jpg');
    expect(composition.portraitRadius, 20);
  });

  testWidgets('paired desktop rails remain separate Arrange Home entries',
      (tester) async {
    tester.view.physicalSize = const Size(2880, 2000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final observer = _CountingNavigatorObserver();
    final sections = <HomeSection>[
      for (final (id, label) in <(String, String)>[
        ('profile', 'Artists'),
        ('institution', 'Institutions'),
        ('exhibition', 'Exhibitions'),
      ])
        (
          id: id,
          label: label,
          child: HomeGallery(label, [HomeEntry(label, () {})], compact: true),
        ),
    ];
    await tester.pumpWidget(_app(
      HomeFlow(
        desktopRailInset: 120,
        header: const SizedBox(height: 48),
        sections: sections,
        shortcuts: const [],
        owner: 'guest',
        slot: 'quick',
        shortcutsTitle: 'Shortcuts',
      ),
      width: 1440,
      observer: observer,
    ));
    await tester.pumpAndSettle();
    final routePushes = observer.pushes;
    final gallery = find.byType(HomeGallery);
    expect(tester.getTopLeft(gallery.at(1)).dx,
        greaterThan(tester.getTopLeft(gallery.at(0)).dx));
    // V1 point 17: lists side by side share one top line.
    expect(
        tester.getTopLeft(gallery.at(1)).dy -
            tester.getTopLeft(gallery.at(0)).dy,
        0);
    await tester
        .ensureVisible(find.byKey(const ValueKey<String>('home-arrange')));
    final homeScrollable = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    final homeScroll = tester.state<ScrollableState>(homeScrollable);
    final scrollOffset = homeScroll.position.pixels;
    await tester.tap(find.byKey(const ValueKey<String>('home-arrange')));
    await tester.pumpAndSettle();
    expect(
        tester.getTopLeft(find.byType(ReorderableDragStartListener).first).dx,
        greaterThanOrEqualTo(120));
    expect(observer.pushes, routePushes,
        reason: 'desktop arrangement must stay in the current shell route');
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(3));
    final sectionsList = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView).first,
    );
    sectionsList.onReorderItem!(0, 2);
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(homeScroll.position.pixels, scrollOffset,
        reason: 'leaving arrangement should retain Home scroll position');

    final prefs = await SharedPreferences.getInstance();
    final savedOrder = prefs.getStringList('home.guest.sections');
    expect(savedOrder, ['institution', 'exhibition', 'profile']);

    await tester.tap(find.byKey(const ValueKey<String>('home-arrange')));
    await tester.pumpAndSettle();
    final cancelList = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView).first,
    );
    cancelList.onReorderItem!(0, 1);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(observer.pushes, routePushes);
    expect(prefs.getStringList('home.guest.sections'), savedOrder,
        reason: 'Escape cancels the draft without changing saved order');
    expect(find.byType(ReorderableDragStartListener), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('home-arrange')));
    await tester.pumpAndSettle();
    final backList = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView).first,
    );
    backList.onReorderItem!(0, 1);
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(prefs.getStringList('home.guest.sections'), savedOrder,
        reason: 'Back cancels the draft without changing saved order');
    expect(find.byType(ReorderableDragStartListener), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
