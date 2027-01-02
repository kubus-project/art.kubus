import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/home/desktop_home_opening.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';

HomeOpeningRecord _record(
  HomeOpeningEntityType type, {
  String id = 'opening-record',
  String title = 'Fi de funció',
  int imageWidth = 4,
  int imageHeight = 3,
  String imageUrl = '',
  String? subtitle,
  String? category,
  String? artistName,
  String? authorName,
  String? username,
  String? town,
  String? country,
  String? venue,
  String? streetAddress,
  String? collectorName,
  DateTime? startsAt,
  bool startsAtHasTime = false,
  DateTime? endsAt,
  DateTime? createdAt,
  String? year,
  String? imageAuthor,
  String? imageLicense,
}) =>
    HomeOpeningRecord(
      entityType: type,
      id: id,
      title: title,
      imageUrl: imageUrl,
      subtitle: subtitle,
      category: category,
      artistName: artistName,
      authorName: authorName,
      username: username,
      town: town,
      country: country,
      venue: venue,
      streetAddress: streetAddress,
      collectorName: collectorName,
      startsAt: startsAt,
      startsAtHasTime: startsAtHasTime,
      endsAt: endsAt,
      createdAt: createdAt,
      year: year,
      imageAuthor: imageAuthor,
      imageLicense: imageLicense,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
    );

/// The surface, with the test's own error handler back in its place.
Future<List<String>> _pump(
  WidgetTester tester, {
  required Widget child,
  required Size size,
  double textScale = 1,
}) async {
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    textScale: textScale,
    child: child,
  );
  FlutterError.onError = previous;
  return errors;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the seven kinds use their existing words and public facts',
      (tester) async {
    late Map<HomeOpeningEntityType, HomeOpeningCopy> english;
    late Map<HomeOpeningEntityType, HomeOpeningCopy> slovenian;
    final records = <HomeOpeningEntityType, HomeOpeningRecord>{
      HomeOpeningEntityType.artwork: _record(
        HomeOpeningEntityType.artwork,
        category: 'mural',
        artistName: 'Elisa Capdevila',
        year: '2024',
        town: 'Barcelona',
        imageAuthor: 'Enric',
        imageLicense: 'CC BY 4.0',
      ),
      HomeOpeningEntityType.profile: _record(
        HomeOpeningEntityType.profile,
        title: 'Maja K.',
        username: 'maja',
        town: 'Maribor',
      ),
      HomeOpeningEntityType.institution: _record(
        HomeOpeningEntityType.institution,
        title: 'Maribor Gallery',
        category: 'gallery',
        streetAddress: 'Ulica 1',
        town: 'Maribor',
      ),
      HomeOpeningEntityType.event: _record(
        HomeOpeningEntityType.event,
        title: 'Open Studio',
        venue: 'Atelje',
        town: 'Ljubljana',
        startsAt: DateTime(2026, 5, 2, 15),
        startsAtHasTime: true,
      ),
      HomeOpeningEntityType.exhibition: _record(
        HomeOpeningEntityType.exhibition,
        title: 'Waterline',
        venue: 'City Gallery',
        town: 'Ljubljana',
        startsAt: DateTime.utc(2026, 5, 2),
        endsAt: DateTime.utc(2026, 5, 17),
      ),
      HomeOpeningEntityType.collection: _record(
        HomeOpeningEntityType.collection,
        title: 'Small Worlds',
        collectorName: 'Nika Novak',
      ),
      HomeOpeningEntityType.post: _record(
        HomeOpeningEntityType.post,
        title: 'A first sentence. A second sentence.',
        authorName: 'Tina',
        createdAt: DateTime.utc(2026, 5, 2),
      ),
    };

    Future<void> read(Locale locale) async {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (context) {
          final l10n = AppLocalizations.of(context)!;
          final copies = <HomeOpeningEntityType, HomeOpeningCopy>{
            for (final entry in records.entries)
              entry.key: HomeOpeningCopy.fromRecord(context, entry.value),
          };
          if (locale.languageCode == 'sl') {
            slovenian = copies;
          } else {
            english = copies;
          }
          expect(copies[HomeOpeningEntityType.artwork]?.action,
              l10n.homeBoardTakeALook);
          return const SizedBox.shrink();
        }),
      ));
      await tester.pump();
    }

    await read(const Locale('en'));
    await read(const Locale('sl'));

    expect(english[HomeOpeningEntityType.artwork]?.kindLine,
        contains(AppLocalizationsEn().markerWorkMural));
    expect(english[HomeOpeningEntityType.artwork]?.facts,
        contains('Elisa Capdevila · 2024'));
    expect(english[HomeOpeningEntityType.artwork]?.credit,
        'Photo · Enric · CC BY 4.0');
    expect(english[HomeOpeningEntityType.profile]?.facts, contains('@maja'));
    expect(
        english[HomeOpeningEntityType.institution]?.facts, contains('Ulica 1'));
    expect(english[HomeOpeningEntityType.institution]?.kindLine,
        contains(AppLocalizationsEn().institutionDetailKindGallery));
    expect(english[HomeOpeningEntityType.event]?.kindLine, contains('Atelje'));
    expect(english[HomeOpeningEntityType.event]?.facts.single, isNotEmpty);
    expect(english[HomeOpeningEntityType.event]?.facts.single,
        isNot(contains('00:00')));
    expect(english[HomeOpeningEntityType.exhibition]?.facts, isNotEmpty);
    expect(english[HomeOpeningEntityType.collection]?.facts,
        contains('Nika Novak'));
    expect(english[HomeOpeningEntityType.post]?.title, 'A first sentence.');
    expect(english[HomeOpeningEntityType.post]?.facts, contains('Tina'));
    expect(slovenian[HomeOpeningEntityType.artwork]?.kindLine,
        contains(AppLocalizationsSl().markerWorkMural));
    expect(slovenian[HomeOpeningEntityType.artwork]?.action,
        AppLocalizationsSl().homeBoardTakeALook);
    expect(slovenian[HomeOpeningEntityType.profile]?.action,
        AppLocalizationsSl().commonViewProfile);
    expect(slovenian[HomeOpeningEntityType.institution]?.action,
        AppLocalizationsSl().commonViewDetails);
    expect(slovenian[HomeOpeningEntityType.event]?.action,
        AppLocalizationsSl().communityOpenEventAction);
    expect(slovenian[HomeOpeningEntityType.exhibition]?.action,
        AppLocalizationsSl().eventDetailOpenExhibitionCta);
    expect(slovenian[HomeOpeningEntityType.collection]?.action,
        AppLocalizationsSl().collectionCreatorQuickActionOpen);
    expect(slovenian[HomeOpeningEntityType.post]?.action,
        AppLocalizationsSl().communityViewPostButton);
  });

  testWidgets('phone and tablet opening geometry follows the source aspect',
      (tester) async {
    const sizes = <Size>[
      Size(390, 844),
      Size(360, 640),
      Size(768, 1024),
      Size(1000, 700),
    ];
    for (final size in sizes) {
      final errors = await _pump(
        tester,
        size: size,
        child: HomePhoneOpening(
          record: _record(HomeOpeningEntityType.artwork),
          onOpen: () {},
        ),
      );
      expect(errors, isEmpty, reason: '${size.width}: ${errors.join(' | ')}');
      final image = tester.widget<KubusCachedImage>(
        find.byKey(const Key('home-opening-photo:opening-record')),
      );
      expect(image.width, greaterThan(0), reason: '$size');
      expect(image.height, greaterThan(0), reason: '$size');
      if (size == const Size(390, 844)) {
        expect(image.width, closeTo(369, 1));
        expect(image.height, closeTo(276.75, 1));
      }
      if (size == const Size(360, 640)) {
        expect(image.width, closeTo(173.5, 1));
        expect(image.height, closeTo(image.width! * .75, .1));
      }
      if (size == const Size(768, 1024)) {
        expect(image.width, closeTo(610, 1));
        expect(image.height, closeTo(image.width! * .75, .1));
      }
      if (size == const Size(1000, 700)) {
        expect(image.width, closeTo(332.67, 1));
        expect(image.height, closeTo(image.width! * .75, .1));
      }
    }
  });

  testWidgets('portrait only people stay split and never magnify past 144',
      (tester) async {
    final errors = await _pump(
      tester,
      size: const Size(390, 844),
      child: HomePhoneOpening(
        record: _record(
          HomeOpeningEntityType.profile,
          title: 'Maja K.',
          imageWidth: 4,
          imageHeight: 5,
        ),
        onOpen: () {},
      ),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    final image = tester.widget<KubusCachedImage>(
      find.byKey(const Key('home-opening-photo:opening-record')),
    );
    expect(image.height, lessThanOrEqualTo(144));
    expect(image.width, lessThanOrEqualTo(144));
    expect(image.width! / image.height!, closeTo(.8, .01));
  });

  testWidgets('200 percent text stacks a contained picture and keeps words',
      (tester) async {
    final errors = await _pump(
      tester,
      size: const Size(360, 640),
      textScale: 2,
      // As on Home: the page scrolls, so the whole name may stand.
      child: SingleChildScrollView(
        child: HomePhoneOpening(
          record: _record(
            HomeOpeningEntityType.artwork,
            title: 'InternationallyUnsplitPublicMuralTitle',
            artistName: 'Elisa Capdevila',
          ),
          onOpen: () {},
        ),
      ),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    final image = tester.widget<KubusCachedImage>(
      find.byKey(const Key('home-opening-photo:opening-record')),
    );
    expect(image.height, lessThanOrEqualTo(144));
    expect(find.text('InternationallyUnsplitPublicMuralTitle'), findsOneWidget);
    expect(
      tester
          .renderObject<RenderParagraph>(find.descendant(
              of: find.text('InternationallyUnsplitPublicMuralTitle'),
              matching: find.byType(RichText)))
          .didExceedMaxLines,
      isFalse,
    );
    expect(find.text('Elisa Capdevila'), findsOneWidget);
    expect(
      tester.getRect(find.text('InternationallyUnsplitPublicMuralTitle')).left,
      closeTo(21, 1),
    );
  });

  for (final recorded in const <String?>[
    null,
    'Unknown',
    '4Nd1mYvQqvPzqU8N6nXQm6vV1wJ9yN5vJm8kq3uN7a2C',
  ]) {
    testWidgets('a maker that is not recorded ($recorded) is said in words',
        (tester) async {
      late HomeOpeningCopy english;
      late HomeOpeningCopy slovenian;
      final record =
          _record(HomeOpeningEntityType.artwork, artistName: recorded);
      for (final (locale, keep) in <(String, void Function(HomeOpeningCopy))>[
        ('en', (copy) => english = copy),
        ('sl', (copy) => slovenian = copy),
      ]) {
        await tester.pumpWidget(MaterialApp(
          key: ValueKey<String>(locale),
          locale: Locale(locale),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(builder: (context) {
            keep(HomeOpeningCopy.fromRecord(context, record));
            return const SizedBox.shrink();
          }),
        ));
        await tester.pump();
      }
      expect(english.facts.first, startsWith('Unknown artist'));
      expect(slovenian.facts.first, startsWith('Neznan umetnik'));
      expect(slovenian.spokenLabel, isNot(contains('Unknown')));
    });
  }

  for (final (scale, whole) in const <(double, bool)>[(2, true), (1, false)]) {
    testWidgets('a very long name at $scale times the text size',
        (tester) async {
      final title = List<String>.filled(14, 'Remembering the river').join(' ');
      final errors = await _pump(
        tester,
        size: const Size(360, 640),
        textScale: scale,
        child: SingleChildScrollView(
          child: HomePhoneOpening(
            record: _record(HomeOpeningEntityType.artwork, title: title),
            onOpen: () {},
          ),
        ),
      );

      expect(errors, isEmpty, reason: errors.join(' | '));
      final words = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text(title), matching: find.byType(RichText)));
      expect(words.didExceedMaxLines, isNot(whole));
      expect(words.maxLines, whole ? isNull : 2);
      if (whole) expect(words.size.height, greaterThan(9 * 2 * 29));
    });
  }

  testWidgets('phone opening has one spoken action and one tap target',
      (tester) async {
    var opened = false;
    final record = _record(
      HomeOpeningEntityType.artwork,
      title: 'Fi de funció',
      town: 'Barcelona',
      artistName: 'Elisa Capdevila',
      imageAuthor: 'Enric',
      imageLicense: 'CC BY 4.0',
    );
    final errors = await _pump(
      tester,
      size: const Size(390, 844),
      child: HomePhoneOpening(
        record: record,
        onOpen: () => opened = true,
      ),
    );
    final semantics = tester.ensureSemantics();
    await tester.pump();

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(find.semantics.byAction(SemanticsAction.tap), findsOne);
    final spoken = tester.getSemantics(
      find.byKey(const Key('home-phone-opening')),
    );
    expect(spoken.label, contains('Artwork'));
    expect(spoken.label, contains('Fi de funció'));
    expect(spoken.label, contains('Elisa Capdevila'));
    expect(spoken.label, contains('Photo · Enric · CC BY 4.0'));
    expect(spoken.label, contains(AppLocalizationsEn().homeBoardTakeALook));

    await tester.tap(find.byKey(const Key('home-phone-opening')));
    expect(opened, isTrue);
    semantics.dispose();
  });

  testWidgets('wallet shaped text is removed from spoken and visible copy',
      (tester) async {
    const wallet = '11111111111111111111111111111111';
    late HomeOpeningCopy copy;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        copy = HomeOpeningCopy.fromRecord(
          context,
          _record(
            HomeOpeningEntityType.post,
            title: 'A story from $wallet.',
            authorName: wallet,
          ),
        );
        return Text(copy.spokenLabel);
      }),
    ));

    expect(copy.spokenLabel, isNot(contains(wallet)));
    expect(copy.title, startsWith('A story from'));
    expect(copy.facts, isEmpty);
  });

  testWidgets('missing and null opening fields leave the Home tree in place',
      (tester) async {
    Future<List<Rect>> homeFor(Map<String, Object?> payload) async {
      final response = HomeRailsResponse.fromJson(payload);
      await _pump(
        tester,
        size: const Size(390, 844),
        child: HomeFlow(
          owner: 'opening-absence',
          slot: 'quick',
          shortcutsTitle: 'Quick actions',
          header: const SizedBox(height: 100, child: Text('Home header')),
          phoneOpeningBuilder: response.opening == null
              ? null
              : (_, __) => const SizedBox(height: 80),
          sections: const <HomeSection>[
            (
              id: 'near',
              label: 'Near',
              child: SizedBox(
                height: 120,
                child: Text('Near chapter'),
              ),
            ),
          ],
          shortcuts: const <HomeSection>[],
        ),
      );
      expect(find.byType(HomePhoneOpening), findsNothing);
      expect(find.text('Home header'), findsOneWidget);
      return <Rect>[
        tester.getRect(find.text('Home header')),
        tester.getRect(find.text('Near chapter')),
        tester.getRect(find.byType(HomeFlow)),
      ];
    }

    final missing = await homeFor(<String, Object?>{
      'data': <String, Object?>{'locale': 'en', 'rails': <Object?>[]},
    });
    final nullOpening = await homeFor(<String, Object?>{
      'data': <String, Object?>{
        'locale': 'en',
        'rails': <Object?>[],
        'opening': null,
      },
    });

    expect(missing, nullOpening);
  });

  testWidgets('wide chosen work keeps its credit and opens from both places',
      (tester) async {
    final record = _record(
      HomeOpeningEntityType.artwork,
      title: 'Fi de funció',
      town: 'Barcelona',
      imageAuthor: 'Enric',
      imageLicense: 'CC BY 4.0',
    );
    var opened = 0;
    late HomeOpeningCopy copy;
    final errors = await _pump(
      tester,
      size: const Size(1440, 900),
      child: Builder(builder: (context) {
        copy = HomeOpeningCopy.fromRecord(context, record);
        return DesktopHomeOpening(
          lead: HomeDesktopLead.fromOpening(
            record,
            copy,
            onOpen: () => opened += 1,
          ),
          greeting: 'Hello',
          name: null,
          unread: 0,
          actions: const <KubusCubeItem>[],
          guest: true,
          onSearch: () {},
        );
      }),
    );

    expect(errors, isEmpty, reason: errors.join(' | '));
    expect(find.text('Fi de funció'), findsOneWidget);
    expect(find.text('Photo · Enric · CC BY 4.0'), findsOneWidget);
    expect(find.text(AppLocalizationsEn().homeBoardTakeALook), findsOneWidget);
    await tester.tap(find.byKey(const Key('desktop-home-lead-photo')));
    await tester.tap(find.byKey(const Key('desktop-home-take-a-look')));
    expect(opened, 2);
  });
}
