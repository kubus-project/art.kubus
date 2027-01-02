import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:art_kubus/core/mobile_shell_registry.dart';
import 'package:art_kubus/core/place_navigation.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/main_tab_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/street_art_claims_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/providers/walking_navigation_provider.dart';
import 'package:art_kubus/screens/activity/saved_items_screen.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop_profile;
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/notification_handler.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/utils/activity_navigation.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/profile/family_page_measure.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/navigation/kubus_page.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/profile/profile_gone_body.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/desktop_rail_harness.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import 'package:art_kubus/widgets/profile/profile_edit_view.dart';

/// The eight findings of the second independent review of the profile edit.
class _Provider extends ProfileProvider {
  Completer<bool>? pending;

  @override
  Future<bool> saveProfile({
    required String walletAddress,
    String? username,
    String? displayName,
    String? bio,
    String? avatar,
    String? coverImage,
    Map<String, String>? social,
    List<String>? fieldOfWork,
    int? yearsActive,
    bool? isArtist,
    bool? isInstitution,
    ProfilePreferences? preferences,
    bool reloadStats = true,
  }) async =>
      pending?.future ?? Future<bool>.value(true);

  @override
  Future<bool> updatePreferences({
    bool? privateProfile,
    bool? notificationsEnabled,
    NotificationPreferenceSettings? notificationPreferences,
    bool? showActivityStatus,
    bool? showAchievements,
    bool? shareLastVisitedLocation,
    bool? showCollection,
    bool? allowMessages,
    bool rollbackOnFailure = false,
  }) async =>
      true;
}

UserProfile _profile() => UserProfile(
      isArtist: true,
      id: 'profile-1',
      userId: 'profile-1',
      walletAddress: 'ReviewWallet111111111111111111111111111111',
      username: 'studio08',
      displayName: 'Studio 08',
      bio: 'Existing bio',
      avatar: '',
      createdAt: DateTime.utc(2026, 3, 31),
      updatedAt: DateTime.utc(2026, 3, 31),
    );

Future<void> _surface(
  WidgetTester tester, {
  required Widget child,
  ProfileProvider? provider,
  List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  await tester.runAsync(QaFontLoader.ensureLoaded);
  final handler = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: child,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    profileProvider: provider ?? _Provider(),
    signedInProfile: _profile(),
    extraProviders: extraProviders,
  );
  FlutterError.onError = handler;
}

class _Opener extends StatelessWidget {
  const _Opener(this.page);

  final Widget page;

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => page)),
          child: const Text('open edit'),
        ),
      );
}

/// Stands for the phone's tab shell.
class _Shell extends StatefulWidget {
  const _Shell(this.page);

  final Widget page;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  @override
  void initState() {
    super.initState();
    MobileShellRegistry.instance.register(context);
  }

  @override
  void dispose() {
    MobileShellRegistry.instance.unregister(context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Opener(widget.page);
}

class _PhoneMapShell extends StatelessWidget {
  const _PhoneMapShell({required this.coveringPage});

  final Widget coveringPage;

  @override
  Widget build(BuildContext context) => Stack(
        children: <Widget>[
          const MainApp(),
          Positioned(
            left: 16,
            top: 16,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => coveringPage),
              ),
              child: const Text('Open covering page'),
            ),
          ),
        ],
      );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _tapNearbyAlert(
  NotificationHandler handler,
  BuildContext context,
  String markerId,
) {
  final completed = Completer<void>();
  handler.onNavigate = (destination) {
    ActivityNavigation.openDestination(context, destination).then<void>(
      (_) => completed.complete(),
      onError: completed.completeError,
    );
  };
  handler.handleNotificationPayloadForTesting(
    jsonEncode(<String, Object>{
      'type': 'ar_proximity',
      'markerId': markerId,
    }),
  );
  return completed.future;
}

List<SingleChildWidget> _phoneMapProviders(MapDeepLinkProvider mapIntents) =>
    <SingleChildWidget>[
      ChangeNotifierProvider<MapDeepLinkProvider>.value(value: mapIntents),
      ChangeNotifierProvider<DeepLinkProvider>(
        create: (_) => DeepLinkProvider(),
      ),
      ChangeNotifierProvider<WalkingNavigationProvider>(
        create: (_) => WalkingNavigationProvider(),
      ),
      ChangeNotifierProvider<StreetArtClaimsProvider>(
        create: (_) => StreetArtClaimsProvider(),
      ),
      ChangeNotifierProvider<ActivationPromptProvider>(
        create: (_) => ActivationPromptProvider(),
      ),
      ChangeNotifierProvider<MarkerManagementProvider>(
        create: (_) => MarkerManagementProvider(),
      ),
      ChangeNotifierProvider<PresenceProvider>(
        create: (_) => PresenceProvider(),
      ),
      ChangeNotifierProvider<PublicEntityTakeoverProvider>(
        create: (_) => PublicEntityTakeoverProvider(),
      ),
      Provider<TileProviders>(
        create: (context) => TileProviders(context.read<ThemeProvider>()),
        dispose: (_, value) => value.dispose(),
      ),
    ];

const _bio = Key('profile_edit_field_bio');
const _topSave = Key('profile_edit_save_top');
const _bottomSave = Key('profile_edit_save');
const _question = 'Leave without saving?';
const _busy = 'Still saving. Wait a moment.';

final _phoneEdit = find.byType(mobile.ProfileEditScreen);
final _wideEdit = find.byType(desktop.ProfileEditScreen);

Future<void> _type(WidgetTester tester) async {
  await tester.enterText(find.byKey(_bio), 'Typed and not saved');
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _answer(WidgetTester tester, String answer) async {
  expect(find.text(_question), findsOneWidget);
  await tester.tap(find.text(answer));
  await _settle(tester);
}

/// Runs [body] in the real desktop shell with the editor on its stack.
Future<void> _inShell(
  WidgetTester tester,
  Future<void> Function() body, {
  Widget? page,
}) async {
  await tester.runAsync(QaFontLoader.ensureLoaded);
  await withRail(
    tester,
    size: const Size(1440, 900),
    locale: const Locale('en'),
    brightness: Brightness.light,
    initialIndex: 0,
    run: () async {
      await _settle(tester);
      if (page != null) {
        railScope(tester).pushScreen(page);
        await _settle(tester);
      }
      await body();
    },
  );
  await tester.pump(const Duration(seconds: 10));
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('1 and 3: the desktop shell', () {
    for (final (name, press) in <(String, void Function(WidgetTester))>[
      ('the bell of a page', (t) => railScope(t).openNotifications()),
      (
        'the bell of the island',
        (t) => railScope(t).openPlace!(KubusPlace.notifications)
      ),
    ]) {
      testWidgets('$name asks; Keep stays, Leave arrives there',
          (tester) async {
        await _inShell(tester, page: const desktop.ProfileEditScreen(),
            () async {
          await _type(tester);
          press(tester);
          await _settle(tester);
          await _answer(tester, 'Keep editing');
          expect(_wideEdit, findsOneWidget);
          expect(find.text('Typed and not saved'), findsOneWidget);
          expect(find.byType(HomeUpdatesScreen), findsNothing);

          press(tester);
          await _settle(tester);
          await _answer(tester, 'Leave');
          expect(_wideEdit, findsNothing);
          expect(find.byType(HomeUpdatesScreen), findsOneWidget);
        });
      });
    }

    testWidgets('the rail: Leave arrives at the pressed place', (tester) async {
      await _inShell(tester, page: const desktop.ProfileEditScreen(), () async {
        await _type(tester);
        railScope(tester).openPlace!(KubusPlace.saved);
        await _settle(tester);
        await _answer(tester, 'Leave');
        expect(_wideEdit, findsNothing);
        expect(find.byType(SavedItemsScreen), findsOneWidget);
      });
    });

    testWidgets('a place refused with Keep is not opened by a later leave',
        (tester) async {
      await _inShell(tester, page: const desktop.ProfileEditScreen(), () async {
        await _type(tester);
        railScope(tester).openPlace!(KubusPlace.saved);
        await _settle(tester);
        await _answer(tester, 'Keep editing');
        railScope(tester).popScreen();
        await _settle(tester);
        await _answer(tester, 'Leave');
        expect(_wideEdit, findsNothing);
        expect(find.byType(SavedItemsScreen), findsNothing);
      });
    });
  });

  group('3: the phone island', () {
    for (final leave in [true, false]) {
      testWidgets(leave ? 'Leave opens the tab' : 'Keep forgets the tab',
          (tester) async {
        await _surface(tester, child: const _Shell(mobile.ProfileEditScreen()));
        await tester.tap(find.text('open edit'));
        await _settle(tester);
        await _type(tester);
        final tabs = tester.element(_phoneEdit).read<MainTabProvider>()
          ..setIndex(0);
        unawaited(openShellTab(tester.element(_phoneEdit), 2));
        await _settle(tester);
        if (leave) {
          await _answer(tester, 'Leave');
          expect(_phoneEdit, findsNothing);
          expect(tabs.index, 2);
          return;
        }
        await _answer(tester, 'Keep editing');
        expect(_phoneEdit, findsOneWidget);
        await tester.binding.handlePopRoute();
        await _settle(tester);
        await _answer(tester, 'Leave');
        expect(_phoneEdit, findsNothing);
        expect(tabs.index, 0);
      });
    }
  });

  group('a nearby marker alert returns through the phone shell', () {
    setUp(() {
      BackendApiService().setHttpClient(
        MockClient((_) async => http.Response('{}', 404)),
      );
    });
    tearDown(() => BackendApiService().setHttpClient(
          MockClient((_) async => http.Response('{}', 404)),
        ));

    testWidgets('Updates leaves before one marker intent is delivered',
        (tester) async {
      final mapIntents = MapDeepLinkProvider();
      final notificationHandler = NotificationHandler();
      addTearDown(() => notificationHandler.onNavigate = null);
      addTearDown(mapIntents.dispose);
      await _surface(
        tester,
        child: const _PhoneMapShell(coveringPage: HomeUpdatesScreen()),
        extraProviders: _phoneMapProviders(mapIntents),
      );
      await tester.tap(find.text('Open covering page'));
      await _settle(tester);
      expect(find.byType(HomeUpdatesScreen), findsOneWidget);
      final updatesRoute =
          ModalRoute.of(tester.element(find.byType(HomeUpdatesScreen)))!;
      final deliveries = <(String, bool)>[];
      void recordDelivery() {
        final markerId = mapIntents.pending?.markerId;
        if (markerId == 'nearby-marker') {
          deliveries.add((markerId!, updatesRoute.isCurrent));
        }
      }

      mapIntents.addListener(recordDelivery);
      addTearDown(() => mapIntents.removeListener(recordDelivery));

      await _tapNearbyAlert(
        notificationHandler,
        tester.element(find.byType(HomeUpdatesScreen)),
        'nearby-marker',
      );
      await _settle(tester);

      expect(find.byType(HomeUpdatesScreen), findsNothing);
      expect(deliveries, <(String, bool)>[('nearby-marker', false)],
          reason: 'the map receives this marker once after Updates leaves');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a dirty editor refuses, then delivers once after Leave',
        (tester) async {
      final mapIntents = MapDeepLinkProvider();
      final notificationHandler = NotificationHandler();
      addTearDown(() => notificationHandler.onNavigate = null);
      addTearDown(mapIntents.dispose);
      await _surface(
        tester,
        child: const _PhoneMapShell(coveringPage: mobile.ProfileEditScreen()),
        extraProviders: _phoneMapProviders(mapIntents),
      );
      await tester.tap(find.text('Open covering page'));
      await _settle(tester);
      await _type(tester);
      final editorRoute = ModalRoute.of(tester.element(_phoneEdit))!;
      final deliveries = <(String, bool)>[];
      void recordDelivery() {
        final markerId = mapIntents.pending?.markerId;
        if (markerId == 'nearby-marker') {
          deliveries.add((markerId!, editorRoute.isCurrent));
        }
      }

      mapIntents.addListener(recordDelivery);
      addTearDown(() => mapIntents.removeListener(recordDelivery));

      final opening = _tapNearbyAlert(
        notificationHandler,
        tester.element(_phoneEdit),
        'nearby-marker',
      );
      await _settle(tester);
      expect(_phoneEdit, findsOneWidget);
      expect(deliveries, isEmpty,
          reason: 'a refused departure cannot select behind the editor');
      await _answer(tester, 'Leave');
      await opening;
      await _settle(tester);

      expect(_phoneEdit, findsNothing);
      expect(deliveries, <(String, bool)>[('nearby-marker', false)],
          reason: 'the map receives this marker once after the editor leaves');
      expect(tester.takeException(), isNull);
    });
  });

  group('2: while an upload or a save runs the page stays', () {
    for (final (name, page, finder, size) in [
      (
        'phone',
        const mobile.ProfileEditScreen() as Widget,
        _phoneEdit,
        const Size(390, 844)
      ),
      (
        'desktop',
        const desktop.ProfileEditScreen() as Widget,
        _wideEdit,
        const Size(1440, 900)
      ),
    ]) {
      for (final typed in [false, true]) {
        testWidgets('$name upload, ${typed ? 'typed' : 'untouched'}',
            (tester) async {
          await _surface(tester, child: _Opener(page), size: size);
          await tester.tap(find.text('open edit'));
          await _settle(tester);
          if (typed) await _type(tester);
          final dynamic state = tester.state(find.byType(ProfileEditView));
          state.debugControllerForTesting.debugSetMediaSyncState(
            isUploadingAvatar: true,
          );
          await tester.pump();
          await tester.binding.handlePopRoute();
          await _settle(tester);
          expect(find.text(_busy), findsOneWidget);
          expect(find.text(_question), findsNothing);
          expect(finder, findsOneWidget);
          await tester.pump(const Duration(seconds: 10));
        });
      }

      testWidgets('$name save: stays, then closes by itself', (tester) async {
        final provider = _Provider()..pending = Completer<bool>();
        await _surface(tester,
            child: _Opener(page), provider: provider, size: size);
        await tester.tap(find.text('open edit'));
        await _settle(tester);
        await _type(tester);
        final dynamic state = tester.state(find.byType(ProfileEditView));
        state.debugControllerForTesting.saveProfile();
        await _settle(tester);
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(find.text(_busy), findsOneWidget);
        expect(find.text(_question), findsNothing);
        expect(finder, findsOneWidget);
        provider.pending!.complete(true);
        await _settle(tester);
        expect(find.text(_question), findsNothing);
        expect(finder, findsNothing);
        await tester.pump(const Duration(seconds: 10));
      });
    }

    testWidgets('the busy text in Slovene', (tester) async {
      await _surface(tester,
          child: const _Opener(mobile.ProfileEditScreen()),
          locale: const Locale('sl'));
      await tester.tap(find.text('open edit'));
      await _settle(tester);
      final dynamic state = tester.state(find.byType(ProfileEditView));
      state.debugControllerForTesting.debugSetMediaSyncState(
        isUploadingAvatar: true,
      );
      await tester.pump();
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text('Še shranjujem. Počakaj trenutek.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('4: large text on the phone', () {
    for (final locale in ['en', 'sl']) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('320 $locale $scale: no word breaks in the top Save',
            (tester) async {
          await _surface(tester,
              child: const mobile.ProfileEditScreen(),
              size: const Size(320, 700),
              locale: Locale(locale),
              textScale: scale);
          final dynamic state = tester.state(find.byType(ProfileEditView));
          state.debugControllerForTesting.debugSetMediaSyncState(
            isUploadingCover: true,
          );
          await tester.pump();
          final label = lookupAppLocalizations(Locale(locale))
              .communityComposerMediaStatusUploading;
          final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(
                  of: find.byKey(_topSave), matching: find.text(label)));
          expect(paragraph.getMinIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(paragraph.size.width + 0.5));
          if (scale < 1.3) return;
          // The first item of the body, as wide as the last Save.
          final top = find.byKey(_topSave);
          final bottom = find.byKey(_bottomSave, skipOffstage: false);
          expect(find.descendant(of: find.byType(ContentRise), matching: top),
              findsOneWidget);
          expect(tester.getSize(top).width, tester.getSize(bottom).width);
          expect(tester.getTopLeft(top).dx, tester.getTopLeft(bottom).dx);
          expect(tester.getTopLeft(top).dy,
              closeTo(tester.getTopLeft(find.byType(ContentRise)).dy, 0.5));
        });
      }
    }
  });

  for (final (locale, word) in [('en', 'name'), ('sl', 'ime')]) {
    testWidgets('5: 320 $locale at 2.0: the handle example is whole',
        (tester) async {
      await _surface(tester,
          child: const mobile.ProfileEditScreen(),
          size: const Size(320, 700),
          locale: Locale(locale),
          textScale: 2);
      final hint =
          lookupAppLocalizations(Locale(locale)).profileEditSocialHandleHint;
      expect(hint, word);
      final found = find.text(hint, skipOffstage: false);
      expect(found, findsNWidgets(2));
      for (final element in found.evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.size.width + 0.5));
      }
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('6: ${brightness.name}: a disabled square can be read',
        (tester) async {
      await _surface(tester,
          brightness: brightness,
          child: const Scaffold(
            body: Column(children: [
              KubusSquareButton(label: 'filled', onPressed: null),
              KubusSquareButton(
                  label: 'outlined', onPressed: null, outlined: true),
            ]),
          ));
      final context = tester.element(find.byType(Column));
      final colors = KubusFamilyColors.of(context);
      Color label(String text) =>
          tester.widget<Text>(find.text(text)).style!.color!;
      const disabled = <WidgetState>{WidgetState.disabled};
      final ground = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .style!
          .backgroundColor!
          .resolve(disabled)!;
      expect(ground, colors.offset);
      // Secondary on the dark offset is 4.45:1; ink takes its place there.
      expect(label('filled'),
          brightness == Brightness.dark ? colors.ink : colors.secondary);
      final side = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style!
          .side!
          .resolve(disabled)!;
      expect(side.color, colors.secondary);
      expect(label('outlined'), colors.secondary);
      final filled = _contrast(label('filled'), ground);
      final outlined = _contrast(label('outlined'), colors.ground);
      debugPrint('${brightness.name}: filled $filled outlined $outlined');
      expect(filled, greaterThanOrEqualTo(4.5));
      expect(outlined, greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('7: a resize across 1024 keeps scroll, text and the page',
      (tester) async {
    await _surface(tester,
        size: const Size(1000, 700),
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(size: MediaQueryData.fromView(View.of(context)).size),
            child: const mobile.ProfileEditScreen(),
          ),
        ));
    await tester.enterText(
        find.byKey(_bio, skipOffstage: false), 'Typed before the resize');
    await tester.pump(const Duration(seconds: 1));
    ScrollController controller() =>
        tester.widget<KubusPage>(find.byType(KubusPage)).controller!;
    controller().jumpTo(300);
    await _settle(tester);
    final rise = tester.element(find.byType(ContentRise, skipOffstage: false));
    for (final width in [1100.0, 1000.0]) {
      tester.view.physicalSize = Size(width, 700);
      await _settle(tester);
      expect(controller().offset, 300, reason: '$width');
      expect(find.text('Typed before the resize', skipOffstage: false),
          findsOneWidget,
          reason: '$width');
      expect(tester.element(find.byType(ContentRise, skipOffstage: false)),
          same(rise),
          reason: '$width');
    }
  });

  for (final stacked in [false, true]) {
    testWidgets(
        '8: Open the map in the pushed profile page, '
        '${stacked ? 'with' : 'without'} a page on the shell stack',
        (tester) async {
      await _inShell(tester, page: stacked ? const SavedItemsScreen() : null,
          () async {
        final shell = tester.element(find.byType(DesktopShell));
        DesktopShellScope.of(tester.element(railPlates.first))!
            .pushScreen(desktop_profile.UserProfileScreen(
          userId: 'GoneProfileWallet111111111111111111111111',
          initialCriticalPackageFuture:
              Future.value(const PublicEntityNotFound()),
        ));
        await _settle(tester);
        expect(find.byType(PublicEntityNotFoundWords), findsOneWidget);
        await tester.tap(find.text('Open the map'));
        await _settle(tester);
        expect(find.byType(PublicEntityNotFoundWords), findsNothing);
        expect(find.byType(SavedItemsScreen), findsNothing);
        expect(find.byType(DesktopMapScreen), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        // The shell stays; it is not replaced by a new one.
        expect(tester.element(find.byType(DesktopShell)), same(shell));
      });
    });
  }

  testWidgets(
      'third review: the map opens from a page that stands over the shell',
      (tester) async {
    await _inShell(tester, () async {
      final shell = tester.element(find.byType(DesktopShell));
      final navigator = Navigator.of(shell);
      unawaited(navigator.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('a post')))));
      await _settle(tester);
      unawaited(navigator.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
              body: SingleChildScrollView(child: ProfileGoneBody())))));
      await _settle(tester);
      await tester.tap(find.text('Open the map'));
      await _settle(tester);
      expect(find.byType(ProfileGoneBody), findsNothing);
      expect(find.text('a post'), findsNothing);
      expect(ModalRoute.of(shell)!.isCurrent, isTrue);
      expect(find.byType(DesktopMapScreen), findsOneWidget);
    });
  });
}
