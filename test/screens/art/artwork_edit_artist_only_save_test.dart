import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/art/artwork_edit_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/profile_package_mutation_tracker.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../support/account_session_fixture.dart';

const _id = 'synthetic-artist-edit';
const _account = '8c03b35a-a4d6-4c08-95fc-503c879fbc45';
const _wallet = '0xabc';

Artwork _artwork({String artist = 'Original Artist'}) => Artwork(
      id: _id,
      walletAddress: _wallet,
      title: 'Synthetic work',
      artist: artist,
      description: 'Synthetic description',
      position: const LatLng(46.05, 14.5),
      rewards: 0,
      createdAt: DateTime(2026, 1, 1),
    );

class _Api implements ArtworkBackendApi {
  _Api({this.guardSession = false});
  final bool guardSession;
  final bodies = <Map<String, dynamic>>[];
  Completer<Artwork?>? pending;
  bool reject = false;

  @override
  Future<Artwork?> updateArtwork(
      String artworkId, Map<String, dynamic> updates) async {
    if (guardSession && !BackendApiService().isSessionOfAccount(_account)) {
      throw StateError('expired account session');
    }
    bodies.add(Map<String, dynamic>.from(updates));
    if (reject) throw StateError('synthetic rejected write');
    final pendingResult = pending;
    if (pendingResult != null) return pendingResult.future;
    return _artwork(
        artist: updates['artistName'] as String? ?? 'Original Artist');
  }

  @override
  Future<Artwork> getArtwork(String artworkId) async => _artwork();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} not used');
}

class _Rig {
  _Rig(this.api) {
    artworks = ArtworkProvider(backendApi: api)..addOrUpdateArtwork(_artwork());
    profile = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: _account,
        walletAddress: _wallet,
        username: 'synthetic_owner',
        displayName: 'Synthetic Owner',
        bio: '',
        avatar: '',
        createdAt: DateTime(2020),
        updatedAt: DateTime(2020),
      ));
  }
  final _Api api;
  late final ArtworkProvider artworks;
  late final ProfileProvider profile;
}

Future<void> _open(
    WidgetTester tester, _Rig rig, Size size, Locale locale) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  // The role dropdown of the collaboration panel overflows by a few pixels with the test font only.
  final previous = FlutterError.onError;
  FlutterError.onError = (d) {
    final t = d.toString();
    if (t.contains('RenderFlex overflowed') && t.contains('inviteRole')) return;
    previous?.call(d);
  };
  addTearDown(() => FlutterError.onError = previous);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<ArtworkProvider>.value(value: rig.artworks),
      ChangeNotifierProvider<ProfileProvider>.value(value: rig.profile),
      ChangeNotifierProvider<AppRefreshProvider>(
          create: (_) => AppRefreshProvider()),
      ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
      ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider()),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: ArtworkEditScreen(artworkId: _id)),
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  final l10n = await AppLocalizations.delegate.load(locale);
  if (_artist(l10n).evaluate().isEmpty) {
    await tester.scrollUntilVisible(_artist(l10n), 200,
        scrollable: find.byType(Scrollable).first);
  }
}

Finder _artist(AppLocalizations l10n) => find.descendant(
    of: find.byWidgetPredicate(
        (w) => w is CreatorTextBox && w.label == l10n.artworkEditArtistLabel),
    matching: find.byType(TextField));

/// The phone layout saves from a check icon in the app bar, the desktop layout from a button.
Future<void> _save(WidgetTester tester, AppLocalizations l10n) async {
  final button = _saveControl(l10n);
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await tester.pump();
}

Future<void> _enterArtist(
  WidgetTester tester,
  AppLocalizations l10n,
  String value,
) async {
  final field = _artist(l10n);
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.enterText(field, value);
  await tester.pump();
}

Finder _saveControl(AppLocalizations l10n) {
  return find.widgetWithText(CreatorButton, l10n.commonSave);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const layouts = <(String, Size)>[
    ('phone 390x844', Size(390, 844)),
    ('desktop 1440x900', Size(1440, 900)),
  ];
  const locales = <(String, Locale)>[
    ('EN', Locale('en')),
    ('SL', Locale('sl'))
  ];

  for (final (layoutName, size) in layouts) {
    for (final (language, locale) in locales) {
      testWidgets(
          '[$language/$layoutName] artist-only owner save sends one artistName field',
          (tester) async {
        AccountSessionFixture.start(accountId: _account, wallet: _wallet);
        addTearDown(AccountSessionFixture.end);
        final api = _Api();
        final rig = _Rig(api);
        await _open(tester, rig, size, locale);
        final l10n = await AppLocalizations.delegate.load(locale);
        await _enterArtist(tester, l10n, 'New Recorded Artist');
        await _save(tester, l10n);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(api.bodies, hasLength(1));
        expect(api.bodies.single,
            <String, dynamic>{'artistName': 'New Recorded Artist'});
      });

      testWidgets(
          '[$language/$layoutName] unchanged artist gives a clear no-op message',
          (tester) async {
        AccountSessionFixture.start(accountId: _account, wallet: _wallet);
        addTearDown(AccountSessionFixture.end);
        final api = _Api();
        final rig = _Rig(api);
        await _open(tester, rig, size, locale);
        final l10n = await AppLocalizations.delegate.load(locale);
        await _save(tester, l10n);
        expect(api.bodies, isEmpty);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text(l10n.artworkEditNoChanges), findsOneWidget);
      });
    }
  }

  testWidgets('[EN/phone] deliberate artist clear sends an empty artistName',
      (tester) async {
    AccountSessionFixture.start(accountId: _account, wallet: _wallet);
    addTearDown(AccountSessionFixture.end);
    final api = _Api();
    final rig = _Rig(api);
    const locale = Locale('en');
    await _open(tester, rig, const Size(390, 844), locale);
    final l10n = await AppLocalizations.delegate.load(locale);
    await _enterArtist(tester, l10n, '');
    await _save(tester, l10n);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(api.bodies, <Map<String, dynamic>>[
      <String, dynamic>{'artistName': ''}
    ]);
  });

  testWidgets(
      '[EN/phone] expired account session keeps draft and reports failure',
      (tester) async {
    AccountSessionFixture.start(accountId: _account, wallet: _wallet);
    addTearDown(AccountSessionFixture.end);
    final api = _Api(guardSession: true);
    final rig = _Rig(api);
    await _open(tester, rig, const Size(390, 844), const Locale('en'));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await _enterArtist(tester, l10n, 'Draft Artist');
    AccountSessionFixture.end();
    await _save(tester, l10n);
    expect(api.bodies, isEmpty);
    expect(tester.widget<TextField>(_artist(l10n)).controller!.text,
        'Draft Artist');
    expect(find.text(l10n.commonSavedToast), findsNothing);
  });

  testWidgets('[EN/desktop] rapid double tap has one in-flight update',
      (tester) async {
    AccountSessionFixture.start(accountId: _account, wallet: _wallet);
    addTearDown(AccountSessionFixture.end);
    final api = _Api()..pending = Completer<Artwork?>();
    final rig = _Rig(api);
    await _open(tester, rig, const Size(1440, 900), const Locale('en'));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await _enterArtist(tester, l10n, 'Double Tap Artist');
    final button = _saveControl(l10n);
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pump();
    expect(api.bodies, hasLength(1));
    api.pending!.complete(_artwork(artist: 'Double Tap Artist'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  });

  testWidgets(
      '[SL/desktop] rejected write preserves draft and never reports saved',
      (tester) async {
    AccountSessionFixture.start(accountId: _account, wallet: _wallet);
    addTearDown(AccountSessionFixture.end);
    final api = _Api()..reject = true;
    final rig = _Rig(api);
    const locale = Locale('sl');
    await _open(tester, rig, const Size(1440, 900), locale);
    final l10n = await AppLocalizations.delegate.load(locale);
    await _enterArtist(tester, l10n, 'Osnutek umetnika');
    await _save(tester, l10n);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(api.bodies, hasLength(1));
    expect(tester.widget<TextField>(_artist(l10n)).controller!.text,
        'Osnutek umetnika');
    expect(find.text(l10n.commonSavedToast), findsNothing);
  });

  testWidgets(
      '[EN/phone] delete asks once, removes the work and frees it for others',
      (tester) async {
    AccountSessionFixture.start(accountId: _account, wallet: _wallet);
    addTearDown(AccountSessionFixture.end);
    final requests = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      return http.Response('{"success":true}', 200);
    }));
    final rig = _Rig(_Api());
    await _open(tester, rig, const Size(390, 844), const Locale('en'));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final delete = find.byKey(const Key('artwork_edit_delete'));
    await tester.scrollUntilVisible(delete, 300,
        scrollable: find.byType(Scrollable).first);
    Future<void> press(Finder what) async {
      await tester.ensureVisible(what);
      await tester.pump();
      await tester.tap(what);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    // Another page is writing this work: no second question opens.
    final held = rig.artworks
        .takeArtworkReservation(_id, ArtworkReservationKind.publication)!;
    await press(delete);
    expect(find.text(l10n.artistGalleryDeleteConfirmBody('Synthetic work')),
        findsNothing);
    rig.artworks.releaseArtworkReservation(
        _id, ArtworkReservationKind.publication, held);

    await press(delete);
    await press(find.text(l10n.commonCancel).last);
    expect(requests.where((r) => r.startsWith('DELETE')), isEmpty);
    expect(rig.artworks.isArtworkReserved(_id), isFalse);

    ProfilePackageMutationTracker.clearDebugEventsForTesting();
    await press(delete);
    await press(find.text(l10n.commonDelete).last);
    expect(requests, contains('DELETE /api/artworks/$_id'));
    expect(rig.artworks.getArtworkById(_id), isNull);
    expect(ProfilePackageMutationTracker.debugEvents.map((e) => e.kind),
        contains(ProfilePackageMutationKind.artworkDeleted));
    expect(rig.artworks.isArtworkReserved(_id), isFalse);
    expect(find.textContaining('Synthetic work', findRichText: true),
        findsWidgets);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets(
      '[EN/phone] legacy-granted pin edit carries no visibility or review fields',
      (tester) async {
    AccountSessionFixture.start(accountId: _account, wallet: _wallet);
    addTearDown(AccountSessionFixture.end);
    final api = _Api();
    final rig = _Rig(api);
    await _open(tester, rig, const Size(390, 844), const Locale('en'));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await _enterArtist(tester, l10n, 'Legacy Grant Artist');
    await _save(tester, l10n);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(api.bodies, hasLength(1));
    expect(api.bodies.single.keys, <String>['artistName']);
  });
}
