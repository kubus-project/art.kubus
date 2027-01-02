import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/providers/auth_deep_link_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth/auth_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/services/user_action_logger.dart';
import 'package:art_kubus/services/user_action_service.dart';
import 'package:art_kubus/utils/media_failure_registry.dart';
import 'package:art_kubus/utils/programme_schedule.dart';
import 'package:art_kubus/widgets/common/kubus_hover_response.dart';
import 'package:art_kubus/widgets/common/kubus_cached_image.dart';
import 'package:art_kubus/widgets/detail/record_date_square.dart';
import 'package:art_kubus/widgets/disk_cached_artwork_image_io.dart';
import 'package:art_kubus/widgets/profile/profile_section_heading.dart';
import 'package:art_kubus/widgets/promotion/price_summary_card.dart';
import 'package:art_kubus/widgets/promotion/slot_availability_grid.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';

Widget _localizedApp(Locale locale, Widget child) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

ProgrammeScheduleProjection _eventSchedule(String locale) =>
    ProgrammeScheduleProjection.forEvent(
      KubusEvent(
        id: 'shared-owner-date',
        title: 'Shared owner date',
        startsAt: DateTime(2027, 1, 3, 18),
        endsAt: DateTime(2027, 1, 4, 20),
      ),
      locale: locale,
      now: DateTime(2026, 12, 26),
      use24HourFormat: true,
      formatTime: (_, {required use24HourFormat}) => '18:00',
      words: ProgrammeRangeWords(
        fromDay: (day) => locale == 'sl' ? 'Od $day' : 'From $day',
        untilDay: (day) => locale == 'sl' ? 'Do $day' : 'Until $day',
        untilTime: (time) => locale == 'sl' ? 'Do $time' : 'Until $time',
      ),
    );

ProgrammeScheduleProjection _exhibitionSchedule({
  required String locale,
  required DateTime start,
  required DateTime end,
}) =>
    ProgrammeScheduleProjection.forExhibition(
      Exhibition(
        id: 'shared-owner-exhibition-date',
        title: 'Shared owner exhibition date',
        startsAt: start,
        endsAt: end,
      ),
      locale: locale,
      now: DateTime(2026, 12, 26),
      use24HourFormat: true,
      formatTime: (_, {required use24HourFormat}) => '18:00',
      words: ProgrammeRangeWords(
        fromDay: (day) => locale == 'sl' ? 'Od $day' : 'From $day',
        untilDay: (day) => locale == 'sl' ? 'Do $day' : 'Until $day',
        untilTime: (time) => locale == 'sl' ? 'Do $time' : 'Until $time',
      ),
    );

const _quote = PriceQuote(
  quoteId: 'owner-parity',
  entityType: PromotionEntityType.artwork,
  durationDays: 2,
  slotAvailable: true,
  pricing: PricingBreakdown(
    fiatPricePerDay: 1,
    kub8PricePerDay: 1,
    baseFiatPrice: 2,
    baseKub8Price: 2,
    discountPercent: 0,
    finalFiatPrice: 2,
    finalKub8Price: 2,
  ),
  schedule: ScheduleInfo(startDate: '2027-01-03', endDate: 'not-a-date'),
  isRefundable: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    await initializeDateFormatting();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    await AccountCacheStore.resetForTesting();
  });

  tearDown(() async {
    await AccountCacheStore.resetForTesting();
    AccountIdentity.resetForTesting();
  });

  testWidgets('auth and share pending targets consume once during build',
      (tester) async {
    final auth = AuthDeepLinkProvider();
    addTearDown(auth.dispose);
    const authTarget = AuthDeepLinkTarget.signIn();
    var authNotifications = 0;
    auth.addListener(() => authNotifications++);

    final share = DeepLinkProvider();
    addTearDown(share.dispose);
    const shareTarget = ShareDeepLinkTarget(
      type: ShareEntityType.artwork,
      id: 'parity-artwork',
      localeCode: 'en',
    );
    var shareNotifications = 0;
    share.addListener(() => shareNotifications++);
    AuthDeepLinkTarget? consumedAuth;
    AuthDeepLinkTarget? consumedAuthAgain;
    ShareDeepLinkTarget? consumedShare;
    ShareDeepLinkTarget? consumedShareAgain;

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (_) {
          auth.setPending(authTarget);
          auth.setPending(authTarget);
          consumedAuth = auth.consumePending();
          consumedAuthAgain = auth.consumePending();
          share.setPending(shareTarget);
          share.setPending(shareTarget);
          consumedShare = share.consumePending();
          consumedShareAgain = share.consumePending();
          return const SizedBox.shrink();
        },
      ),
    ));

    expect(consumedAuth, same(authTarget));
    expect(consumedAuthAgain, isNull);
    expect(consumedShare, same(shareTarget));
    expect(consumedShareAgain, isNull);
    expect(authNotifications, 1);
    expect(shareNotifications, 1);
  });

  test('public entity routes keep the EN and SL path segments', () {
    expect(
      ShareEntityType.artwork.publicPath(' art-7 ', 'en'),
      '/en/artworks/art-7',
    );
    expect(
      ShareEntityType.artwork.publicPath(' art-7 ', 'sl'),
      '/sl/umetnine/art-7',
    );
  });

  test('desktop entry matchers use the seeded localized public entry', () {
    for (final locale in const ['en', 'sl']) {
      const id = 'art 7';
      final path = ShareEntityType.artwork.publicPath(id, locale);
      final requested = ShareDeepLinkTarget(
        type: ShareEntityType.artwork,
        id: id,
        localeCode: locale,
      );
      final seeded = PublicEntityTakeoverTarget(
        type: 'artwork',
        id: id,
        path: path,
        browserRoute: '$path?source=share#record',
      );

      expect(
        matchesCanonicalPublicEntry(
          seededTarget: seeded,
          requestedTarget: requested,
        ),
        isTrue,
      );
      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: seeded,
          requestedTarget: requested,
          browserUri: Uri.parse('$path?source=share#record'),
        ),
        isTrue,
      );

      final otherLanguage = locale == 'en' ? 'sl' : 'en';
      final otherLanguagePath =
          ShareEntityType.artwork.publicPath(id, otherLanguage);
      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: seeded,
          requestedTarget: requested,
          browserUri: Uri.parse('$otherLanguagePath?source=share#record'),
        ),
        isTrue,
      );
      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: seeded,
          requestedTarget: requested,
          browserUri: Uri.parse('$otherLanguagePath?source=other#record'),
        ),
        isFalse,
      );
      expect(
        matchesLocalizedCanonicalPublicEntryAddress(
          seededTarget: seeded,
          requestedTarget: requested,
          browserUri: Uri.parse('$otherLanguagePath?source=share#other'),
        ),
        isFalse,
      );
    }

    const marker = ShareDeepLinkTarget(
      type: ShareEntityType.marker,
      id: 'map-pin-7',
      localeCode: 'en',
    );
    const seededMarker = PublicEntityTakeoverTarget(
      type: 'marker',
      id: 'map-pin-7',
      path: '/en/map/map-pin-7',
      browserRoute: '/en/map/map-pin-7?source=share#map',
    );
    expect(
      matchesCanonicalPublicEntry(
        seededTarget: seededMarker,
        requestedTarget: marker,
      ),
      isFalse,
    );
    expect(
      matchesLocalizedCanonicalPublicEntryAddress(
        seededTarget: seededMarker,
        requestedTarget: marker,
        browserUri: Uri.parse('/en/map/map-pin-7?source=share#map'),
      ),
      isFalse,
    );
  });

  testWidgets('queued auth and share notifications cancel on disposal',
      (tester) async {
    final auth = AuthDeepLinkProvider();
    final share = DeepLinkProvider();
    var authNotifications = 0;
    var shareNotifications = 0;
    auth.addListener(() => authNotifications++);
    share.addListener(() => shareNotifications++);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (_) {
          auth.setPending(const AuthDeepLinkTarget.signIn());
          share.setPending(const ShareDeepLinkTarget(
            type: ShareEntityType.artwork,
            id: 'disposed-share',
            localeCode: 'en',
          ));
          auth.dispose();
          share.dispose();
          return const SizedBox.shrink();
        },
      ),
    ));
    await tester.pump();

    expect(authNotifications, 0);
    expect(shareNotifications, 0);
    expect(tester.takeException(), isNull);
  });

  test('artwork likes and saves retain their distinct recorded payloads',
      () async {
    AccountIdentity.setAccountKey('artwork-action-parity');

    await UserActionLogger.logArtworkLike(
      artworkId: 'art-7',
      artworkTitle: 'Blue tile',
    );
    await UserActionLogger.logArtworkSave(
      artworkId: 'art-7',
      artworkTitle: 'Blue tile',
      artistName: ' Artist ',
    );

    final actions = await UserActionService().getRecentActions();
    final like = actions.singleWhere((entry) => entry['type'] == 'like');
    final save = actions.singleWhere((entry) => entry['type'] == 'save');
    expect(like['id'], startsWith('artwork_like_art-7_'));
    expect(like['title'], 'You liked "Blue tile"');
    expect(like['description'], '');
    expect(save['id'], startsWith('artwork_save_art-7_'));
    expect(save['title'], 'Saved "Blue tile"');
    expect(save['description'], 'Artist');
    expect((like['metadata'] as Map<String, dynamic>)['artistName'], isNull);
    expect(
        (save['metadata'] as Map<String, dynamic>)['artistName'], ' Artist ');
    expect((save['metadata'] as Map<String, dynamic>)['actionUrl'],
        'app://artworks/art-7');
  });

  testWidgets('network and disk image fallbacks keep the same semantics',
      (tester) async {
    final semantics = tester.ensureSemantics();
    const failedUrl = 'https://api.kubus.site/media/failed-artwork.png';
    KubusMediaFailureRegistry.shared.markFailed(failedUrl);
    addTearDown(KubusMediaFailureRegistry.shared.clear);
    await tester.pumpWidget(MaterialApp(
      home: Column(
        children: [
          const KubusCachedImage(
            imageUrl: null,
            semanticLabel: '  Missing art  ',
          ),
          const KubusCachedImage(
            key: ValueKey<String>('network-no-label'),
            imageUrl: null,
            placeholderBuilder: _unlabeledFallback,
          ),
          const KubusCachedImage(
            imageUrl: failedUrl,
            skipRecentlyFailed: true,
            semanticLabel: 'Failed network art',
          ),
          const DiskCachedArtworkImage(
            key: ValueKey<String>('disk-no-label'),
            url: 'javascript:alert(1)',
            fit: BoxFit.cover,
            showProgress: false,
          ),
          const DiskCachedArtworkImage(
            url: 'javascript:alert(1)',
            fit: BoxFit.cover,
            showProgress: false,
            semanticLabel: 'Missing record',
          ),
          const KubusCachedImage(
            imageUrl: null,
            excludeFromSemantics: true,
            placeholderBuilder: _excludedFallback,
          ),
          const DiskCachedArtworkImage(
            url: 'javascript:alert(1)',
            fit: BoxFit.cover,
            showProgress: false,
            excludeFromSemantics: true,
          ),
        ],
      ),
    ));

    expect(find.bySemanticsLabel('Missing art'), findsOneWidget);
    expect(find.bySemanticsLabel('Unlabeled fallback child'), findsOneWidget);
    expect(find.bySemanticsLabel('Failed network art'), findsOneWidget);
    expect(find.bySemanticsLabel('Missing record'), findsOneWidget);
    expect(find.bySemanticsLabel('Excluded fallback'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('network-no-label')),
        matching: find.byType(Semantics),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('disk-no-label')),
        matching: find.byType(Semantics),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('date widths preserve scaled headings and schedule labels',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: const Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox(
              width: 320,
              child: ProfileSectionHeading(
                'A very long profile heading',
                action: 'Explore',
                onAction: _ignoreTap,
              ),
            ),
          ),
        ),
      ),
    ));
    final title = tester.getRect(find.text('A very long profile heading'));
    final action = tester.getRect(find.text('Explore'));
    expect(action.top, greaterThan(title.top));

    for (final side in <double>[167.5, 254]) {
      await tester.pumpWidget(_localizedApp(
        const Locale('en'),
        SizedBox.square(
          dimension: side,
          child: RecordDateSquare(
            projection: _eventSchedule('en'),
            exhibition: false,
          ),
        ),
      ));
      expect(find.byKey(const ValueKey('public-event-day-number')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('exhibition range keeps both days and chooses months at fit edge',
      (tester) async {
    for (final (side, textScale, expectedMonths)
        in <(double, double, List<String>)>[
      (183, 1, <String>['Sep', 'Nov']),
      (191, 1, <String>['September', 'November']),
      // Nothing fits at twice the letters: the whole square is made smaller.
      (254, 2, <String>['September', 'November']),
    ]) {
      final start = DateTime(2027, 9, 20);
      final end = DateTime(2027, 11, 30);
      await tester.pumpWidget(_localizedApp(
        const Locale('en'),
        MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(textScale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox.square(
              dimension: side,
              child: RecordDateSquare(
                key: const ValueKey<String>('exhibition-date-square'),
                projection: _exhibitionSchedule(
                  locale: 'en',
                  start: start,
                  end: end,
                ),
                exhibition: true,
              ),
            ),
          ),
        ),
      ));

      expect(find.byKey(const ValueKey('programme-schedule-start-day-number')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('programme-schedule-end-day-number')),
          findsOneWidget);
      final square =
          tester.getRect(find.byKey(const ValueKey('exhibition-date-square')));
      for (final endpointKey in const <String>[
        'programme-schedule-start-day-number',
        'programme-schedule-end-day-number',
      ]) {
        final endpoint = tester.getRect(find.byKey(ValueKey(endpointKey)));
        expect(endpoint.left, greaterThanOrEqualTo(square.left - .01));
        expect(endpoint.right, lessThanOrEqualTo(square.right + .01));
      }
      expect(find.text('20'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text(expectedMonths[0]), findsOneWidget);
      expect(find.text(expectedMonths[1]), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
    testWidgets('promotion dates keep localized and invalid values for $locale',
        (tester) async {
      late String formattedDate;
      await tester.pumpWidget(_localizedApp(
        locale,
        Builder(
          builder: (context) {
            formattedDate = MaterialLocalizations.of(context)
                .formatMediumDate(DateTime(2027, 1, 3));
            return SingleChildScrollView(
              child: Column(
                children: [
                  PriceSummaryCard(
                    quote: _quote,
                    selectedPaymentMethod: PromotionPaymentMethod.fiatCard,
                    onPaymentMethodChanged: (_) {},
                  ),
                  const SlotAvailabilityGrid(
                    availability: SlotAvailability(
                      slotCount: 1,
                      isSlotBased: true,
                      slots: <SlotInfo>[
                        SlotInfo(
                          slotIndex: 1,
                          bookings: <SlotBooking>[],
                          isAvailable: false,
                        ),
                      ],
                    ),
                    selectedSlot: 1,
                    onSlotSelected: _ignoreSlot,
                    alternatives: AlternativeDatesResponse(
                      alternatives: <AlternativeDate>[
                        AlternativeDate(
                          startDate: '2027-01-03',
                          daysUntilStart: 2,
                        ),
                        AlternativeDate(
                          startDate: 'not-a-date',
                          daysUntilStart: 2,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ));

      expect(
        find.textContaining('$formattedDate → not-a-date'),
        findsOneWidget,
      );
      expect(find.text(formattedDate), findsOneWidget);
      expect(find.text('not-a-date'), findsOneWidget);
    });
  }

  testWidgets('hover response lifts and floats, then removes cleanly',
      (tester) async {
    await tester.pumpWidget(_hoverApp(false));
    final key = const ValueKey<String>('hover-owner-probe');
    final restingTop = tester.getRect(find.byKey(key)).top;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(key)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.text('hovered'), findsOneWidget);
    final liftedTop = tester.getRect(find.byKey(key)).top;
    expect(liftedTop, lessThan(restingTop));

    await tester.pump(const Duration(milliseconds: 500));
    final firstFloatTop = tester.getRect(find.byKey(key)).top;
    await tester.pump(const Duration(milliseconds: 800));
    final secondFloatTop = tester.getRect(find.byKey(key)).top;
    expect((firstFloatTop - secondFloatTop).abs(), greaterThan(1));

    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('hover response stays still with reduced motion and disposes',
      (tester) async {
    await tester.pumpWidget(_hoverApp(true));
    final key = const ValueKey<String>('hover-owner-probe');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(key)));
    await tester.pump();

    expect(find.text('hovered'), findsOneWidget);
    final firstTop = tester.getRect(find.byKey(key)).top;
    await tester.pump(const Duration(milliseconds: 1200));
    final secondTop = tester.getRect(find.byKey(key)).top;
    expect(secondTop, closeTo(firstTop, .01));

    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}

void _ignoreTap() {}

void _ignoreSlot(int _) {}

Widget _excludedFallback(BuildContext _) => Semantics(
      label: 'Excluded fallback',
      child: const SizedBox(width: 20, height: 20),
    );

Widget _unlabeledFallback(BuildContext _) => Semantics(
      label: 'Unlabeled fallback child',
      child: const SizedBox(width: 20, height: 20),
    );

Widget _hoverApp(bool disableAnimations) => MaterialApp(
      theme: ThemeData(
        brightness: disableAnimations ? Brightness.dark : Brightness.light,
      ),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Column(
          children: [
            const SizedBox(
              width: 120,
              height: 80,
              child: KubusGhostGlyph(
                icon: Icons.star,
                color: Colors.blue,
                placement: KubusGhostGlyphPlacement.row,
                hovered: true,
              ),
            ),
            KubusHoverResponse(
              builder: (_, hovered) => SizedBox(
                key: const ValueKey<String>('hover-owner-probe'),
                width: 80,
                height: 44,
                child: Text(hovered ? 'hovered' : 'resting'),
              ),
            ),
          ],
        ),
      ),
    );
