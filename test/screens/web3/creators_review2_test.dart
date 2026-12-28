import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/creator_fixtures.dart';
import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';
import '../../support/verification_fixtures.dart';

/// Creators review 2: the year, the institution on an edit, the collaborator
/// row, the Clear control, the price separator and whole hints.
final _profile = UserProfile(
  id: 'u1',
  userId: 'u1',
  walletAddress: 'Walletu1111111111111111111111111111111111',
  username: 'u1',
  displayName: 'Maja Novak',
  bio: '',
  avatar: '',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

const _member = 'Alexandra Kovacic Horvat';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final writes = <Map<String, dynamic>>[];
  setUp(() {
    writes.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installCreatorServer(writes: writes);
  });

  Finder key(String name) => find.byKey(Key(name));
  Finder within(String name) =>
      find.descendant(of: key(name), matching: find.byType(EditableText));

  Future<void> surface(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 2400),
    Locale locale = const Locale('en'),
    double scale = 1,
    AccountVerificationProvider? verification,
  }) async {
    final institutions = InstitutionProvider();
    await institutions.initialize();
    final standing = verification ??
        await readyVerificationProvider(
            verificationState(institutionIds: ['inst-x']));
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      locale: locale,
      textScale: scale,
      signedInProfile: _profile,
      extraProviders: [
        ChangeNotifierProvider<InstitutionProvider>.value(value: institutions),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
            value: standing),
        ProxyProvider<ThemeProvider, TileProviders>(
            update: (_, theme, __) => TileProviders(theme)),
      ],
      child: child,
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = prior;
    await settleCreator(tester);
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }

  KubusEvent stored([Map<String, Object?> more = const {}]) =>
      KubusEvent.fromJson({...creatorStoredEvent, ...more});

  // ---- 2: the year --------------------------------------------------------

  for (final other in [true, false]) {
    for (final lang in ['en', 'sl']) {
      testWidgets(
          'the date box always has the year, the review only for another '
          'year ($lang, other: $other)', (tester) async {
        final year = DateTime.now().year + (other ? 1 : 0);
        await surface(
          tester,
          EventCreator(
              initialEvent: stored({
            'startsAt': '$year-05-01T10:00:00.000Z',
            'endsAt': '$year-05-01T12:00:00.000Z',
          })),
          locale: Locale(lang),
        );
        await pressInCreator(tester, key('creator_next'));
        expect(find.textContaining('$year'), findsNWidgets(2),
            reason: 'start and end date boxes');
        await pressInCreator(tester, key('creator_next'));
        await pressInCreator(tester, key('creator_next'));
        final when = find.textContaining(RegExp(r'\d{2}:00|:00 [AP]M'));
        expect(when, findsWidgets);
        expect(
          find.descendant(
              of: find.byType(EventCreator),
              matching: find.textContaining('$year')),
          other ? findsWidgets : findsNothing,
          reason: 'review and So far',
        );
        await end(tester);
      });
    }
  }

  // ---- 3: the institution on an edit --------------------------------------

  testWidgets('an edit offers no institution choice and promises no pin',
      (tester) async {
    await surface(tester, EventCreator(initialEvent: stored()));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l10n.eventCreatorInstitutionLabel), findsNothing);
    expect(
        find.text(l10n.eventCreatorReadyInstitutionComplete('Kubus Gallery')),
        findsNothing);
    await end(tester);
  });

  testWidgets('an edit shows no institution block either', (tester) async {
    await surface(tester, EventCreator(initialEvent: stored()),
        verification: await unavailableVerificationProvider());
    expect(find.text('Your institutions did not load.'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    await end(tester);
  });

  testWidgets('a new event still offers the institution', (tester) async {
    await surface(tester, const EventCreator());
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l10n.eventCreatorInstitutionLabel), findsOneWidget);
    await end(tester);
  });

  // ---- 4: the collaborator row --------------------------------------------

  void collaborators() {
    BackendApiService().setHttpClient(MockClient((request) async {
      final Object data = request.url.path.endsWith('/members')
          ? {
              'members': [
                {
                  'userId': 'member-1',
                  'role': 'publisher',
                  'user': {'id': 'member-1', 'displayName': _member},
                }
              ]
            }
          : <String, Object>{};
      return http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: const {'content-type': 'application/json'});
    }));
  }

  Future<void> panel(WidgetTester tester, double width,
      {double scale = 1, String lang = 'en'}) async {
    collaborators();
    await surface(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(21),
          child: CollaborationPanel(
              entityType: 'events', entityId: 'event-9', myRole: 'owner'),
        ),
      ),
      size: Size(width, 1600),
      scale: scale,
      locale: Locale(lang),
    );
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('at $width the role and remove stand under the name',
        (tester) async {
      await panel(tester, width);
      final name = find.text(_member);
      final role = find.byKey(const ValueKey<String>('memberRole:member-1'));
      expect(tester.getTopLeft(role).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(name).dy));
      expect(tester.getSize(name).width, greaterThanOrEqualTo(120));
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: name, matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isFalse,
          reason: 'the whole name is readable');
      expect(tester.getSize(find.byTooltip('Remove')).height,
          greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
      await end(tester);
    });
  }

  testWidgets('a wide collaborator row stays on one line', (tester) async {
    await panel(tester, 700);
    final name = find.text(_member);
    final role = find.byKey(const ValueKey<String>('memberRole:member-1'));
    expect(
        tester.getTopLeft(role).dx, greaterThan(tester.getTopRight(name).dx));
    expect((tester.getCenter(role).dy - tester.getCenter(name).dy).abs(),
        lessThan(24));
    await end(tester);
  });

  // ---- 5: Clear is its own control ----------------------------------------

  testWidgets('Clear is a spoken control of its own, 48 px', (tester) async {
    final semantics = tester.ensureSemantics();
    await panel(tester, 390);
    await tester.enterText(find.byType(EditableText).first, 'maja');
    await settleCreator(tester);
    final clear = tester.getSemantics(find.byTooltip('Clear'));
    final data = clear.getSemanticsData();
    expect(data.tooltip, 'Clear');
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.flagsCollection.isTextField, isFalse);
    expect(data.label, isNot(contains('Username')));
    expect(clear.rect.width, greaterThanOrEqualTo(48));
    expect(clear.rect.height, greaterThanOrEqualTo(48));
    // The box keeps its name, and the typed text stays with it.
    final field =
        tester.getSemantics(find.byType(EditableText).first).getSemanticsData();
    expect(field.label, contains('Username or email'));
    await tester.tap(find.byTooltip('Clear'));
    await settleCreator(tester);
    expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        isEmpty);
    semantics.dispose();
    await end(tester);
  });

  // ---- 6: the price -------------------------------------------------------

  for (final (lang, shown, typed, after) in [
    ('sl', '12,50', '7.25', '7,25'),
    ('en', '12.50', '7,25', '7.25'),
  ]) {
    testWidgets('the price is written with the $lang separator',
        (tester) async {
      await surface(
        tester,
        EventCreator(
            initialEvent: stored({
          'priceAmount': 12.5,
          'priceCurrency': 'EUR',
          'isFree': false
        })),
        locale: Locale(lang),
      );
      await pressInCreator(tester, key('creator_next'));
      await pressInCreator(tester, key('creator_next'));
      expect(find.text(shown), findsOneWidget);
      await pressInCreator(tester, key('creator_next'));
      expect(find.text('$shown EUR'), findsOneWidget);
      await pressInCreator(tester, find.text(lang == 'sl' ? 'Nazaj' : 'Back'));
      await tester.enterText(within('event_price'), typed);
      await settleCreator(tester);
      expect(find.text(after), findsOneWidget);
      await pressInCreator(tester, key('creator_next'));
      expect(find.text('$after EUR'), findsOneWidget);
      await pressInCreator(tester, key('creator_publish'));
      expect(writes.single['priceAmount'], 7.25);
      await end(tester);
    });
  }

  testWidgets('the written comma is not a change of the event', (tester) async {
    await surface(
      tester,
      EventCreator(
          initialEvent: stored(
              {'priceAmount': 12.5, 'priceCurrency': 'EUR', 'isFree': false})),
      locale: const Locale('sl'),
    );
    for (var i = 0; i < 3; i++) {
      await pressInCreator(tester, key('creator_next'));
    }
    await pressInCreator(tester, key('creator_publish'));
    expect(writes.single, isNot(contains('priceAmount')));
    await end(tester);
  });

  // ---- 7: whole hints -----------------------------------------------------

  for (final lang in ['en', 'sl']) {
    testWidgets('hints are whole at 320 with large text ($lang)',
        (tester) async {
      final l10n = await AppLocalizations.delegate.load(Locale(lang));
      for (final hint in [
        l10n.artworkCreatorTagsHint,
        l10n.artworkCreatorAttendanceRecordLinkHint,
      ]) {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        await surface(
          tester,
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(21),
              child: CreatorTextBox(
                  label: 'x', controller: controller, hint: hint),
            ),
          ),
          size: const Size(320, 1200),
          locale: Locale(lang),
          scale: 2,
        );
        final paragraph = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(hint), matching: find.byType(RichText)));
        expect(paragraph.didExceedMaxLines, isFalse, reason: hint);
        final box = tester.getRect(find.byType(TextFormField));
        final text = tester.getRect(find.text(hint));
        expect(text.bottom, lessThanOrEqualTo(box.bottom), reason: hint);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }

  // Real letters: the test font is far wider than the app's.
  for (final (lang, word) in [('en', 'Publisher'), ('sl', 'Objavljalec')]) {
    testWidgets(
        'at 320 with large text the role is read whole, in the middle ($lang)',
        (tester) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      await panel(tester, 320, scale: 2, lang: lang);
      final role = find.byKey(const ValueKey<String>('memberRole:member-1'));
      final text = find.descendant(of: role, matching: find.text(word));
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect((tester.getCenter(text).dy - tester.getCenter(role).dy).abs(),
          lessThan(2));
      expect(tester.takeException(), isNull);
      await end(tester);
    });
  }
}
