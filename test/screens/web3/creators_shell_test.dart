import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/institution_provider.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_creator_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator.dart';
import 'package:art_kubus/screens/web3/institution/event_creator.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/creator_fixtures.dart';
import '../../support/product_surface_harness.dart';
import '../../support/verification_fixtures.dart';

/// The event creator keeps what was typed when something is opened from it, and
/// no desktop way out drops it without a question.
UserProfile _profile(String id) => UserProfile(
      id: id,
      userId: id,
      walletAddress: 'Wallet${id}111111111111111111111111111111111',
      username: id,
      displayName: 'Maja Novak',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    installCreatorServer();
    // What the test before still had to say asks for the preferences too.
    await pumpEventQueue();
    // The hub's first-visit introduction would stand over it.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'Institution Hub_onboarding_completed': true,
    });
  });

  Finder key(String name) => find.byKey(Key(name));
  Finder within(String name) =>
      find.descendant(of: key(name), matching: find.byType(EditableText));

  Future<ProfileProvider> shell(
    WidgetTester tester, {
    Size size = const Size(1440, 2400),
    bool overAnotherRoute = false,
    Widget? home,
    ArtworkDraftsProvider? drafts,
  }) async {
    final institutions = InstitutionProvider();
    await institutions.initialize();
    final verification = await readyVerificationProvider(
      verificationState(institutionIds: ['inst-x']),
    );
    final links = DeepLinkProvider();
    addTearDown(links.dispose);
    final profiles = ProfileProvider();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      profileProvider: profiles,
      signedInProfile: _profile('u1'),
      extraProviders: [
        ChangeNotifierProvider<DeepLinkProvider>.value(value: links),
        ChangeNotifierProvider<InstitutionProvider>.value(value: institutions),
        ChangeNotifierProvider<AccountVerificationProvider>.value(
          value: verification,
        ),
        ProxyProvider<ThemeProvider, TileProviders>(
          update: (_, theme, __) => TileProviders(theme),
        ),
        ChangeNotifierProvider(create: (_) => PresenceProvider()),
        ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
        ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
        if (drafts != null)
          ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
      ],
      child:
          home ?? (overAnotherRoute ? const SizedBox() : const DesktopShell()),
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = prior;
    if (overAnotherRoute) {
      unawaited(
        tester.state<NavigatorState>(find.byType(Navigator).first).push(
              MaterialPageRoute<void>(builder: (_) => const DesktopShell()),
            ),
      );
    }
    await settleCreator(tester);
    return profiles;
  }

  DesktopShellScope scope(WidgetTester tester) =>
      tester.widget<DesktopShellScope>(find.byType(DesktopShellScope));

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> pushEventCreator(WidgetTester tester, {bool edit = true}) async {
    scope(tester).pushScreen(
      EventCreator(
        embedded: true,
        initialEvent:
            edit ? KubusEvent.fromJson({...creatorStoredEvent}) : null,
      ),
    );
    await settleCreator(tester);
  }

  testWidgets('a narrowed window keeps the desktop layout only while unsaved', (
    tester,
  ) async {
    // Not the map tab: the phone layout would open the map behind the test.
    final tabs = MainTabProvider()..setIndex(3);
    addTearDown(tabs.dispose);
    await shell(
      tester,
      home: ChangeNotifierProvider<MainTabProvider>.value(
        value: tabs,
        child: Builder(
          builder: (context) => MediaQuery.fromView(
            view: View.of(context),
            child: const MainApp(),
          ),
        ),
      ),
    );
    tester.view.physicalSize =
        const Size(1440, 900) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    await settleCreator(tester);
    await pushEventCreator(tester, edit: false);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();

    tester.view.physicalSize =
        const Size(600, 900) * tester.view.devicePixelRatio;
    await settleCreator(tester);
    expect(find.byType(DesktopShell), findsOneWidget);
    expect(find.text('Night walk'), findsOneWidget);
    // The shell's menu and Back stay; the page adds no second set.
    expect(find.byType(KubusPhoneIsland), findsNothing);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    // The next step is still reachable at this width.
    await tester.enterText(find.byType(TextFormField).at(1), 'Outside.');
    await pressInCreator(tester, key('creator_next'));
    expect(find.byType(CreatorPickBox<DateTime>), findsWidgets);

    scope(tester).popScreen();
    await settleCreator(tester);
    await pressInCreator(tester, find.text('Leave'));
    expect(find.byType(DesktopShell), findsNothing);
    await end(tester);
  });

  testWidgets('creating an exhibition while editing keeps the edits', (
    tester,
  ) async {
    await shell(tester);
    await pushEventCreator(tester);
    await pressInCreator(tester, key('creator_next'));
    await pressInCreator(tester, key('creator_next'));
    await tester.enterText(within('event_capacity'), '77');
    await pressInCreator(tester, key('event_badge'));
    await pressInCreator(tester, find.text('Create exhibition'));
    expect(find.byType(ExhibitionCreatorScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ExhibitionCreatorScreen))).pop();
    await settleCreator(tester);
    expect(find.text('77'), findsOneWidget);
    expect(find.text('Badge title'), findsOneWidget);
    await end(tester);
  });

  testWidgets('opening a new event keeps the made page', (tester) async {
    await shell(tester);
    await pushEventCreator(tester);
    for (var i = 0; i < 3; i++) {
      await pressInCreator(tester, key('creator_next'));
    }
    await pressInCreator(tester, key('creator_publish'));
    expect(find.text('Event updated'), findsOneWidget);
    await pressInCreator(tester, find.text('Open event'));
    expect(find.byType(EventDetailScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(EventDetailScreen))).pop();
    await settleCreator(tester);
    expect(find.text('Event updated'), findsOneWidget);
    await end(tester);
  });

  testWidgets('Updates asks like every other place, and Leave goes there', (
    tester,
  ) async {
    await shell(tester);
    await pushEventCreator(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();
    scope(tester).openPlace!(KubusPlace.notifications);
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await pressInCreator(tester, find.text('Keep editing'));
    expect(find.text('Night walk'), findsOneWidget);
    scope(tester).openPlace!(KubusPlace.notifications);
    await settleCreator(tester);
    await pressInCreator(tester, find.text('Leave'));
    expect(find.byType(EventCreator), findsNothing);
    expect(find.byType(HomeUpdatesScreen), findsOneWidget);
    await end(tester);
  });

  Future<void> typeInHubNewEventPage(WidgetTester tester) async {
    scope(tester).openPlace!(KubusPlace.institution);
    await settleCreator(tester);
    expect(find.byType(InstitutionHub), findsOneWidget);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(InstitutionHub)),
    )!;
    await pressInCreator(tester, find.text(l10n.hubNewEvent).first);
    await settleCreator(tester);
    expect(find.byType(EventCreator), findsOneWidget);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(EventCreator),
            matching: find.byType(TextFormField),
          )
          .first,
      'Night walk',
    );
    await tester.pump();
  }

  testWidgets('leaving the hub-launched creator keeps the typed event', (
    tester,
  ) async {
    await shell(tester);
    await typeInHubNewEventPage(tester);
    scope(tester).openPlace!(KubusPlace.home);
    await settleCreator(tester);
    await pressInCreator(tester, find.text('Keep editing'));
    expect(find.text('Night walk'), findsOneWidget);
    await end(tester);
  });

  testWidgets('another account does not get the typed event', (tester) async {
    AccountIdentity.setAccountKey('u1');
    addTearDown(() => AccountIdentity.setAccountKey(''));
    final profiles = await shell(tester);
    await typeInHubNewEventPage(tester);
    AccountIdentity.setAccountKey('u2');
    unawaited(AccountIdentity.notifyChanged());
    profiles.setCurrentUser(_profile('u2'));
    await settleCreator(tester);
    expect(find.text('Night walk'), findsNothing);
    await end(tester);
  });

  testWidgets('a rail press with an empty stack asks, and Leave goes there', (
    tester,
  ) async {
    await shell(tester);
    await typeInHubNewEventPage(tester);
    scope(tester).openPlace!(KubusPlace.home);
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await pressInCreator(tester, find.text('Keep editing'));
    expect(find.text('Night walk'), findsOneWidget);
    scope(tester).openPlace!(KubusPlace.home);
    await settleCreator(tester);
    await pressInCreator(tester, find.text('Leave'));
    expect(find.byType(InstitutionHub), findsNothing);
    await end(tester);
  });

  testWidgets('choosing the place under the creator asks, and staying keeps', (
    tester,
  ) async {
    await shell(tester);
    scope(tester).openPlace!(KubusPlace.institution);
    await settleCreator(tester);
    await typeInHubNewEventPage(tester);
    scope(tester).openPlace!(KubusPlace.institution);
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await pressInCreator(tester, find.text('Keep editing'));
    expect(find.text('Night walk'), findsOneWidget);
    await end(tester);
  });

  Future<void> pushExhibitionWizard(WidgetTester tester) async {
    scope(tester).pushScreen(const ExhibitionCreatorScreen(embedded: true));
    await settleCreator(tester);
  }

  testWidgets('the bell asks in the exhibition wizard, on a later step too', (
    tester,
  ) async {
    await shell(tester);
    await pushExhibitionWizard(tester);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('show-field-title')),
        matching: find.byType(TextField),
      ),
      'Night show',
    );
    await tester.pump();
    await pressInCreator(tester, key('show-creator-next'));
    scope(tester).openPlace!(KubusPlace.notifications);
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await pressInCreator(tester, find.text('Keep editing'));
    expect(find.text('2 of 4 \u00b7 When'), findsOneWidget);
    scope(tester).openPlace!(KubusPlace.notifications);
    await settleCreator(tester);
    await pressInCreator(tester, find.text('Leave'));
    expect(find.byType(ExhibitionCreatorScreen), findsNothing);
    expect(find.byType(HomeUpdatesScreen), findsOneWidget);
    await end(tester);
  });

  testWidgets('an untouched exhibition wizard lets the bell through', (
    tester,
  ) async {
    await shell(tester);
    await pushExhibitionWizard(tester);
    scope(tester).openPlace!(KubusPlace.notifications);
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsNothing);
    expect(find.byType(HomeUpdatesScreen), findsOneWidget);
    await end(tester);
  });

  /// Type in the hub's New event page, then open a page: the shell asks first.
  Future<void> asksThenOpens(
    WidgetTester tester, {
    required Future<void> Function() open,
    required Finder opened,
  }) async {
    await open();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await pressInCreator(tester, find.text('Keep editing'));
    expect(opened, findsNothing);
    expect(find.text('Night walk'), findsOneWidget);
    await open();
    await pressInCreator(tester, find.text('Leave'));
    expect(find.text('Leave without saving?'), findsNothing);
    expect(opened, findsOneWidget);
    expect(find.text('Night walk'), findsNothing);
  }

  testWidgets('New event from the institution page asks before another place', (
    tester,
  ) async {
    await shell(tester);
    await typeInHubNewEventPage(tester);
    await asksThenOpens(
      tester,
      open: () async {
        scope(tester).openPlace!(KubusPlace.home);
        await settleCreator(tester);
      },
      opened: find.byType(DesktopHomeScreen),
    );
    await end(tester);
  });

  testWidgets('a push that returns the entry asks once, then opens the page', (
    tester,
  ) async {
    await shell(tester);
    await typeInHubNewEventPage(tester);
    await asksThenOpens(
      tester,
      open: () async {
        // The two calls of the artwork editor when no entry comes back.
        const page = Text('pushed page');
        final identity = scope(tester).pushScreenReturningIdentity!(page);
        if (identity == null) scope(tester).pushScreen(page);
        await settleCreator(tester);
      },
      opened: find.text('pushed page'),
    );
    await end(tester);
  });

  testWidgets('a push over a pushed creator with typed input asks', (
    tester,
  ) async {
    await shell(tester);
    await pushEventCreator(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();
    scope(tester).pushScreen(const Text('pushed page'));
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await pressInCreator(tester, find.text('Leave'));
    expect(find.text('pushed page'), findsOneWidget);
    expect(find.byType(EventCreator), findsNothing);
    await end(tester);
  });

  testWidgets('a push over an untouched creator asks nothing', (tester) async {
    await shell(tester);
    await pushEventCreator(tester);
    scope(tester).pushScreen(const Text('pushed page'));
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsNothing);
    expect(find.text('pushed page'), findsOneWidget);
    await end(tester);
  });

  testWidgets('Leave keeps a shell that stands over another route', (
    tester,
  ) async {
    await shell(tester, overAnotherRoute: true);
    await typeInHubNewEventPage(tester);
    scope(tester).openPlace!(KubusPlace.home);
    await settleCreator(tester);
    await pressInCreator(tester, find.text('Leave'));
    expect(find.byType(DesktopShell), findsOneWidget);
    expect(find.byType(InstitutionHub), findsNothing);
    await end(tester);
  });

  testWidgets('an event made for an exhibition keeps the wizard', (
    tester,
  ) async {
    await shell(tester);
    await pushExhibitionWizard(tester);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('show-field-title')),
        matching: find.byType(TextField),
      ),
      'Night show',
    );
    await tester.pump();
    await pressInCreator(tester, key('show-creator-next'));
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionCreatorScreen)),
    )!;
    final create = find.text(l10n.exhibitionCreatorCreateEventForExhibition);
    if (create.evaluate().isEmpty) {
      await pressInCreator(tester, find.byTooltip(l10n.commonMore).last);
    }
    await pressInCreator(tester, create);
    expect(find.text('Leave without saving?'), findsNothing);
    expect(find.byType(EventCreator), findsOneWidget);
    Navigator.of(tester.element(find.byType(EventCreator))).pop();
    await settleCreator(tester);
    expect(find.byType(ExhibitionCreatorScreen), findsOneWidget);
    expect(
      create.evaluate().isNotEmpty ||
          find.byTooltip(l10n.commonMore).evaluate().isNotEmpty,
      isTrue,
    );
    await end(tester);
  });

  Future<void> resize(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900) * tester.view.devicePixelRatio;
    await settleCreator(tester);
  }

  /// The app itself, wide, so that narrowing swaps the layouts.
  Future<void> app(
    WidgetTester tester, {
    ArtworkDraftsProvider? drafts,
    double width = 1440,
  }) async {
    final tabs = MainTabProvider()..setIndex(3);
    addTearDown(tabs.dispose);
    await shell(
      tester,
      size: Size(width, 900),
      drafts: drafts,
      home: ChangeNotifierProvider<MainTabProvider>.value(
        value: tabs,
        child: Builder(
          builder: (context) => MediaQuery.fromView(
            view: View.of(context),
            child: const MainApp(),
          ),
        ),
      ),
    );
    addTearDown(tester.view.resetPhysicalSize);
    await resize(tester, width);
  }

  testWidgets('a phone form holds its layout through widening until it leaves',
      (tester) async {
    await app(tester, width: 800);
    expect(find.byType(MainApp), findsOneWidget);
    expect(find.byType(DesktopShell), findsNothing);

    Navigator.of(tester.element(find.byType(MainApp))).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const EventCreator(embedded: false),
      ),
    );
    await settleCreator(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await settleCreator(tester);

    await resize(tester, 1280);
    expect(find.byType(MainApp, skipOffstage: false), findsOneWidget);
    expect(find.byType(DesktopShell, skipOffstage: false), findsNothing);
    expect(find.byType(EventCreator, skipOffstage: false), findsOneWidget);
    expect(find.text('Night walk', skipOffstage: false), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settleCreator(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await settleCreator(tester);

    expect(find.byType(EventCreator), findsNothing);
    expect(find.byType(DesktopShell), findsOneWidget,
        reason: 'the wide window takes effect after the hold ends');
    await end(tester);
  });

  /// Narrow, wide and narrow again: [shown] stays in the desktop shell.
  Future<void> turnsWith(WidgetTester tester, Finder shown) async {
    for (final width in <double>[600, 1440, 600]) {
      await resize(tester, width);
      expect(find.byType(DesktopShell), findsOneWidget, reason: '$width');
      expect(shown, findsWidgets, reason: '$width');
    }
  }

  testWidgets('a saved event stays when the window narrows, until Done', (
    tester,
  ) async {
    await app(tester);
    await pushEventCreator(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();
    await resize(tester, 600);
    for (var i = 0; i < 3; i++) {
      await pressInCreator(tester, key('creator_next'));
    }
    await pressInCreator(tester, key('creator_publish'));
    expect(find.text('Event updated'), findsOneWidget);
    expect(find.byType(DesktopShell), findsOneWidget);
    await turnsWith(tester, find.text('Event updated'));
    for (final part in ['Open event', 'Done', 'Edit']) {
      expect(find.textContaining(part), findsWidgets, reason: part);
    }
    await pressInCreator(tester, find.text('Done'));
    expect(find.byType(DesktopShell), findsNothing);
    await end(tester);
  });

  testWidgets('text cleared back to the start keeps the narrow shell', (
    tester,
  ) async {
    await app(tester);
    await pushEventCreator(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Night walk');
    await tester.pump();
    await resize(tester, 600);
    await tester.enterText(find.byType(TextFormField).first, 'Sound walk');
    await settleCreator(tester);
    expect(find.byType(DesktopShell), findsOneWidget);
    expect(find.byType(EventCreator), findsOneWidget);
    scope(tester).popScreen();
    await settleCreator(tester);
    expect(find.byType(DesktopShell), findsNothing);
    await end(tester);
  });

  testWidgets('the same for a new event begun on the institution page', (
    tester,
  ) async {
    await app(tester);
    await typeInHubNewEventPage(tester);
    await resize(tester, 600);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(EventCreator),
            matching: find.byType(TextFormField),
          )
          .first,
      '',
    );
    await settleCreator(tester);
    expect(find.byType(DesktopShell), findsOneWidget);
    expect(find.byType(EventCreator), findsOneWidget);
    await end(tester);
  });

  testWidgets('a published artwork stays when the window narrows', (
    tester,
  ) async {
    final drafts = ArtworkDraftsProvider();
    await app(tester, drafts: drafts);
    final id = drafts.createDraft();
    drafts.setCover(
      draftId: id,
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII=',
      ),
      fileName: 'cover.png',
    );
    scope(tester).pushScreen(ArtworkCreator(draftId: id));
    await settleCreator(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Field');
    await tester.enterText(find.byType(TextFormField).at(2), 'Small lights.');
    await tester.pump();
    await resize(tester, 600);
    await pressInCreator(tester, key('creator_next'));
    await pressInCreator(tester, key('creator_next'));
    await pressInCreator(tester, key('creator_publish'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(drafts.getDraft(id)?.createdArtwork, isNotNull);
    expect(find.byType(DesktopShell), findsOneWidget);
    await turnsWith(tester, find.byType(ArtworkCreator));
    scope(tester).popScreen();
    await settleCreator(tester);
    expect(find.byType(DesktopShell), findsNothing);
    await end(tester);
  });

  testWidgets(
    'a new exhibition shows its page in the narrow shell until left',
    (tester) async {
      await app(tester);
      await pushExhibitionWizard(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>('show-field-title')),
          matching: find.byType(TextField),
        ),
        'Night show',
      );
      await tester.pump();
      await resize(tester, 600);
      for (var i = 0; i < 4; i++) {
        await pressInCreator(tester, key('show-creator-next'));
      }
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byType(ExhibitionCreatorScreen), findsNothing);
      expect(find.byType(ExhibitionDetailScreen), findsOneWidget);
      await turnsWith(tester, find.byType(ExhibitionDetailScreen));
      scope(tester).popScreen();
      await settleCreator(tester);
      expect(find.byType(DesktopShell), findsNothing);
      await end(tester);
    },
  );
}
