import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, {double width = 900}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: SizedBox(width: width, child: child))),
    );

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
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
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
        header: const SizedBox(height: 48),
        sections: sections,
        shortcuts: const [],
        owner: 'guest',
        slot: 'quick',
        shortcutsTitle: 'Shortcuts',
      ),
      width: 1440,
    ));
    await tester.pumpAndSettle();
    final gallery = find.byType(HomeGallery);
    expect(tester.getTopLeft(gallery.at(1)).dx,
        greaterThan(tester.getTopLeft(gallery.at(0)).dx));
    expect(
        tester.getTopLeft(gallery.at(1)).dy -
            tester.getTopLeft(gallery.at(0)).dy,
        55);
    await tester.tap(find.text('Arrange home'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(3));
  });
}
