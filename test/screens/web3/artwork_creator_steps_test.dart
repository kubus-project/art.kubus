import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator_screen.dart';
import 'package:art_kubus/screens/web3/artist/artwork_creator.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/creator_shell_navigation.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

/// The artwork creator in steps: nothing typed is lost without a question, a
/// failed publish keeps everything, and one draft makes at most one work.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII=');

final _profile = UserProfile(
  id: 'u1',
  userId: 'u1',
  walletAddress: 'WalletUploader1111111111111111111111111111111',
  username: 'uploader',
  displayName: 'Uploader Person',
  bio: '',
  avatar: '',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _RouteEvents extends NavigatorObserver {
  final pushed = <Route<dynamic>>[];
  final popped = <Route<dynamic>>[];
  final removed = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popped.add(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    removed.add(route);
  }
}

class _DesktopShellHarness extends StatefulWidget {
  const _DesktopShellHarness({super.key});

  @override
  State<_DesktopShellHarness> createState() => _DesktopShellHarnessState();
}

class _DesktopShellHarnessState extends State<_DesktopShellHarness> {
  Widget? _screen;
  Object? _identity;
  int _removals = 0;

  int get removals => _removals;

  String? get creatorDraftId =>
      _screen is ArtworkCreator ? (_screen! as ArtworkCreator).draftId : null;

  void _pushScreen(Widget screen) {
    setState(() {
      _identity = Object();
      _screen = screen;
    });
  }

  bool _removeScreen(Object identity) {
    if (!mounted || !identical(identity, _identity)) return false;
    setState(() {
      _removals += 1;
      _identity = null;
      _screen = null;
    });
    return true;
  }

  @override
  Widget build(BuildContext context) => DesktopShellScope(
        pushScreen: _pushScreen,
        removeScreen: _removeScreen,
        popScreen: () {},
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: _screen != null,
        child: _screen == null
            ? Scaffold(
                // Its own context, below the shell's scope.
                body: Builder(
                  builder: (context) => TextButton(
                    key: const Key('desktop-open-artwork'),
                    onPressed: () => unawaited(
                        CreatorShellNavigation.openArtworkCreatorWorkspace(
                            context)),
                    child: const Text('workspace'),
                  ),
                ),
              )
            : DesktopShellPage(
                identity: _identity,
                canPop: true,
                pagesAbove: 0,
                child: _screen!,
              ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
      () => BackendApiService.disableHttpFailureDiagnosticsForTesting = true);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService()
        .resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    BackendApiService().setAuthTokenForTesting('token');
  });
  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().resetCredentialStoreForTesting();
    AccountIdentity.resetForTesting();
  });

  var creates = 0;
  var inviteCreates = 0;
  final inviteBodies = <String>[];
  void server({
    bool fails = false,
    (int, String)? refusal,
    (int, String)? inviteAnswer,
    Completer<http.Response>? heldInvite,
    Completer<void>? inviteStarted,
  }) {
    creates = 0;
    inviteCreates = 0;
    inviteBodies.clear();
    BackendApiService().setHttpClient(MockClient((request) async {
      const json = {'content-type': 'application/json'};
      if (request.url.path == '/api/upload') {
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {'relativeUrl': '/uploads/artworks/cover.png'},
            }),
            200,
            headers: json);
      }
      if (request.url.path == '/api/artworks' && request.method == 'POST') {
        creates += 1;
        if (fails) throw http.ClientException('offline');
        if (refusal != null) {
          return http.Response(refusal.$2, refusal.$1, headers: json);
        }
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {'id': 'made-1', 'title': 'Field', 'isPublic': true},
            }),
            201,
            headers: json);
      }
      if (request.method == 'POST' && request.url.path.endsWith('/invites')) {
        inviteCreates += 1;
        inviteBodies.add(request.body);
        if (inviteStarted != null && !inviteStarted.isCompleted) {
          inviteStarted.complete();
        }
        if (heldInvite != null) return heldInvite.future;
      }
      if (inviteAnswer != null && request.url.path.endsWith('/invites')) {
        return http.Response(inviteAnswer.$2, inviteAnswer.$1, headers: json);
      }
      return http.Response('{}', 404, headers: json);
    }));
  }

  Future<void> settle(WidgetTester tester) async {
    // A loading drawing may stand, so the pumps are counted.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  /// The creator pushed over a page, so that leaving it is a real pop.
  Future<(ArtworkDraftsProvider, String)> open(
    WidgetTester tester, {
    bool signedIn = true,
    ProfileProvider? account,
    Size size = const Size(390, 844),
    List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
  }) async {
    final drafts = ArtworkDraftsProvider();
    final id = drafts.createDraft();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: size,
      signedInProfile: signedIn && account == null ? _profile : null,
      profileProvider: account,
      navigatorObservers: navigatorObservers,
      extraProviders: [
        ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
        ProxyProvider<ThemeProvider, TileProviders>(
            update: (_, theme, __) => TileProviders(theme)),
      ],
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ArtworkCreatorScreen(draftId: id))),
          child: const Text('before'),
        ),
      ),
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = prior;
    await tester.tap(find.text('before'));
    await settle(tester);
    return (drafts, id);
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    // A focused field may still be scrolling itself into view.
    await settle(tester);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Finder field(int index) => find.byType(TextFormField).at(index);
  String typed(WidgetTester tester, int index) =>
      tester.widget<TextFormField>(field(index)).controller!.text;

  testWidgets('leaving an empty creator asks nothing', (tester) async {
    final events = _RouteEvents();
    final (drafts, id) = await open(tester, navigatorObservers: [events]);
    final creatorRoute = events.pushed.last;
    // On the first step Back leaves the form, so there is no second way out.
    expect(find.byKey(const Key('creator_close')), findsNothing);
    await press(tester, find.byKey(const Key('page_back')));
    expect(find.text('Leave without saving?'), findsNothing);
    expect(find.text('before'), findsOneWidget);
    expect(drafts.getDraft(id), isNull);
    expect(events.popped.where((route) => identical(route, creatorRoute)),
        hasLength(1));
  });

  testWidgets('a missing draft removes its own route below the top page',
      (tester) async {
    final events = _RouteEvents();
    final (drafts, id) = await open(tester, navigatorObservers: [events]);
    final creatorRoute = events.pushed.last;
    final navigator =
        Navigator.of(tester.element(find.byType(ArtworkCreatorScreen)));
    final aboveRoute = MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('above creator')),
    );
    navigator.push(aboveRoute);
    await settle(tester);

    drafts.disposeDraft(id);
    await settle(tester);
    expect(find.text('above creator'), findsOneWidget);
    expect(events.removed.where((route) => identical(route, creatorRoute)),
        hasLength(1));
    expect(
        events.popped.where((route) => identical(route, aboveRoute)), isEmpty);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('before'), findsOneWidget);
    expect(events.popped.where((route) => identical(route, aboveRoute)),
        hasLength(1));
  });

  testWidgets('a missing desktop draft removes its shell entry, not its route',
      (tester) async {
    final drafts = ArtworkDraftsProvider();
    addTearDown(drafts.dispose);
    final shellKey = GlobalKey<_DesktopShellHarnessState>();
    final previousOnError = FlutterError.onError;
    final errors = await pumpProductSurface(
      tester,
      size: const Size(1440, 1000),
      signedInProfile: _profile,
      extraProviders: [
        ChangeNotifierProvider<ArtworkDraftsProvider>.value(value: drafts),
        ProxyProvider<ThemeProvider, TileProviders>(
          update: (_, theme, __) => TileProviders(theme),
        ),
      ],
      child: _DesktopShellHarness(key: shellKey),
    );
    FlutterError.onError = previousOnError;
    final workspaceRoute =
        ModalRoute.of(tester.element(find.text('workspace')));
    expect(workspaceRoute, isNotNull);
    await tester.tap(find.byKey(const Key('desktop-open-artwork')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);

    final draftId = shellKey.currentState!.creatorDraftId;
    expect(draftId, isNotNull);
    final shellRoute = ModalRoute.of(
      tester.element(find.byType(ArtworkCreatorScreen)),
    )!;
    expect(shellRoute, same(workspaceRoute));
    drafts.disposeDraft(draftId!);
    await settle(tester);

    expect(shellKey.currentState!.removals, 1);
    expect(shellRoute.isActive, isTrue);
    expect(find.byType(ArtworkCreatorScreen), findsNothing);
    expect(find.text('workspace'), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.text('workspace'))),
      same(workspaceRoute),
    );

    await tester.tap(find.byKey(const Key('desktop-open-artwork')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(find.byType(ArtworkCreatorScreen), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.byType(ArtworkCreatorScreen))),
      same(workspaceRoute),
    );
    expect(shellKey.currentState!.removals, 1);
    expect(errors, isEmpty);
  });

  testWidgets('leaving with input asks; keep editing keeps, leave drops',
      (tester) async {
    final (drafts, id) = await open(tester);
    await tester.enterText(field(0), 'Field of Light');
    await tester.pump();

    await press(tester, find.byKey(const Key('page_back')));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await press(tester, find.text('Keep editing'));
    expect(typed(tester, 0), 'Field of Light');

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await press(tester, find.text('Leave'));
    expect(find.text('before'), findsOneWidget);
    expect(drafts.getDraft(id), isNull);
  });

  testWidgets('input survives the background and a walk through the steps',
      (tester) async {
    await open(tester);
    await tester.enterText(field(0), 'Field of Light');
    await tester.enterText(field(1), 'Francesco Robba');
    await tester.enterText(field(2), 'Small lights.');
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    // Coming back scrolls to the focused field; let that finish first.
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await press(tester, find.byKey(const Key('creator_next')));
    expect(find.text('Add location now'), findsOneWidget);
    await press(tester, find.text('Back'));
    expect(typed(tester, 0), 'Field of Light');
    expect(typed(tester, 1), 'Francesco Robba');
    expect(typed(tester, 2), 'Small lights.');
  });

  testWidgets('Next says what the first step still needs', (tester) async {
    await open(tester);
    await press(tester, find.byKey(const Key('creator_next')));
    expect(find.text('Add a title.'), findsOneWidget);
    expect(find.text('Add a description.'), findsOneWidget);
  });

  testWidgets(
      'the cover drawing fills the portrait field with Add a photo below',
      (tester) async {
    await open(tester);
    final cover = tester.getRect(find.byKey(const Key('creator_cover')));
    expect(cover.width, greaterThan(300));
    expect(cover.width / cover.height, closeTo(4 / 5, 0.01));
    expect(find.text('Add a photo'), findsOneWidget);
  });

  Future<void> toPublish(
      WidgetTester tester, ArtworkDraftsProvider drafts, String id) async {
    await tester.enterText(field(0), 'Field');
    await tester.enterText(field(2), 'Small lights.');
    await press(tester, find.byKey(const Key('creator_next')));
    await press(tester, find.byKey(const Key('creator_next')));
  }

  testWidgets('publish without a cover goes back to it and says so',
      (tester) async {
    server();
    final (drafts, id) = await open(tester);
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    expect(find.text('Cover image is required.'), findsOneWidget);
    expect(find.byKey(const Key('creator_cover')), findsOneWidget);
    expect(creates, 0);
  });

  testWidgets('an invitation by address never says that it was sent',
      (tester) async {
    server(inviteAnswer: (
      404,
      jsonEncode({'success': false, 'error': 'USER_NOT_FOUND'}),
    ));
    final (drafts, id) = await open(tester);
    drafts
      ..setCover(draftId: id, bytes: _png, fileName: 'cover.png')
      ..addDraftCollaborationInvite(
        draftId: id,
        invite: const DraftCollaborationInvite(
          invitedIdentifier: 'someone@example.com',
          role: 'viewer',
        ),
      );
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));

    expect(creates, 1);
    expect(
      find.text(
          'If this address has an account, it will receive the invitation.'),
      findsOneWidget,
    );
    // Let WalletProvider's bounded secure-storage read finish before teardown.
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('account change closes creator and stops remaining invitations',
      (tester) async {
    final inviteStarted = Completer<void>();
    final heldInvite = Completer<http.Response>();
    server(heldInvite: heldInvite, inviteStarted: inviteStarted);
    final (drafts, id) = await open(tester);
    drafts
      ..setCover(draftId: id, bytes: _png, fileName: 'cover.png')
      ..addDraftCollaborationInvite(
        draftId: id,
        invite: const DraftCollaborationInvite(
          invitedIdentifier: 'first@example.com',
          role: 'viewer',
        ),
      )
      ..addDraftCollaborationInvite(
        draftId: id,
        invite: const DraftCollaborationInvite(
          invitedIdentifier: 'second@example.com',
          role: 'viewer',
        ),
      );
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    for (var i = 0; i < 30 && !inviteStarted.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(inviteStarted.isCompleted, isTrue);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(ArtworkCreatorScreen)))!;

    AccountIdentity.setAccountKey('creator-account-b');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    heldInvite.complete(http.Response(
      jsonEncode(
          <String, Object?>{'success': true, 'data': <String, Object?>{}}),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(inviteCreates, 1);
    expect(drafts.getDraft(id), isNull);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text(l10n.artworkCreatorInviteSentSingular), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets(
      'the invitation loop stops when A ends the session while its first answer is held',
      (tester) async {
    final inviteStarted = Completer<void>();
    final heldInvite = Completer<http.Response>();
    server(heldInvite: heldInvite, inviteStarted: inviteStarted);
    final (drafts, id) = await open(tester);
    drafts
      ..setCover(draftId: id, bytes: _png, fileName: 'cover.png')
      ..addDraftCollaborationInvite(
        draftId: id,
        invite: const DraftCollaborationInvite(
          invitedIdentifier: 'first@example.com',
          role: 'viewer',
        ),
      )
      ..addDraftCollaborationInvite(
        draftId: id,
        invite: const DraftCollaborationInvite(
          invitedIdentifier: 'second@example.com',
          role: 'viewer',
        ),
      );
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    for (var i = 0; i < 30 && !inviteStarted.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(inviteStarted.isCompleted, isTrue);

    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    heldInvite.complete(http.Response(
      jsonEncode(
          <String, Object?>{'success': true, 'data': <String, Object?>{}}),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(inviteCreates, 1);
    expect(drafts.getDraft(id), isNotNull,
        reason: 'the same account can retry after signing in again');
    expect(drafts.getDraft(id)!.isSubmitting, isFalse);
    expect(
        find.text(AppLocalizations.of(
          tester.element(find.byType(ArtworkCreatorScreen)),
        )!
            .artworkCreatorInviteSentSingular),
        findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final leaveWithDone in <bool>[true, false]) {
    testWidgets(
        'same-account ${leaveWithDone ? 'Done' : 'Back'} finishes both invitations',
        (tester) async {
      final inviteStarted = Completer<void>();
      final heldInvite = Completer<http.Response>();
      server(heldInvite: heldInvite, inviteStarted: inviteStarted);
      final (drafts, id) = await open(tester);
      drafts
        ..setCover(draftId: id, bytes: _png, fileName: 'cover.png')
        ..addDraftCollaborationInvite(
          draftId: id,
          invite: const DraftCollaborationInvite(
            invitedIdentifier: 'first@example.com',
            role: 'viewer',
          ),
        )
        ..addDraftCollaborationInvite(
          draftId: id,
          invite: const DraftCollaborationInvite(
            invitedIdentifier: 'second@example.com',
            role: 'viewer',
          ),
        );
      await toPublish(tester, drafts, id);
      await press(tester, find.byKey(const Key('creator_publish')));
      for (var i = 0; i < 30 && !inviteStarted.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(inviteStarted.isCompleted, isTrue);

      if (leaveWithDone) {
        final l10n = AppLocalizations.of(
            tester.element(find.byType(ArtworkCreatorScreen)))!;
        await press(tester, find.text(l10n.commonDone));
      } else {
        await tester.binding.handlePopRoute();
        await settle(tester);
      }
      expect(drafts.getDraft(id), isNull);

      heldInvite.complete(http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <String, Object?>{},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      ));
      await settle(tester);

      expect(inviteCreates, 2);
      expect(inviteBodies, hasLength(2));
      expect(inviteBodies[0], contains('first@example.com'));
      expect(inviteBodies[1], contains('second@example.com'));
    });
  }

  testWidgets('a lost connection keeps everything and says it failed',
      (tester) async {
    server(fails: true);
    final (drafts, id) = await open(tester);
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Failed to publish artwork. Please try again.'),
        findsOneWidget);
    final draft = drafts.getDraft(id)!;
    expect(draft.title, 'Field');
    expect(draft.coverBytes, isNotNull);
    expect(draft.createdArtwork, isNull);
  });

  testWidgets('a guest is stopped at publish and keeps the draft',
      (tester) async {
    server();
    final (drafts, id) = await open(tester, signedIn: false);
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    expect(find.text('Sign in to publish. What you entered stays here.'),
        findsOneWidget);
    expect(drafts.getDraft(id)!.title, 'Field');
    expect(creates, 0);
    // The wallet provider of the harness reads its cache after a moment.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an account that could not be read is not asked to sign in',
      (tester) async {
    server();
    final account = _UnreadAccount();
    addTearDown(account.dispose);
    final (drafts, id) = await open(tester, account: account);
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    drafts.updateBasics(draftId: id, authoredBySelf: true);
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    expect(find.text('Sign in to publish. What you entered stays here.'),
        findsNothing);
    expect(find.text('We cannot reach kubus right now.'), findsOneWidget);
    expect(account.readAgain, 1);
    expect(drafts.getDraft(id)!.title, 'Field');
    expect(drafts.getDraft(id)!.authoredBySelf, isTrue);
    expect(creates, 0);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an account on its way is neither a guest nor out of reach',
      (tester) async {
    server();
    final account = _UnreadAccount(arriving: true);
    addTearDown(account.dispose);
    final (drafts, id) = await open(tester, account: account);
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    await toPublish(tester, drafts, id);
    await press(tester, find.byKey(const Key('creator_publish')));
    expect(find.text('Sign in to publish. What you entered stays here.'),
        findsNothing);
    expect(find.text('We cannot reach kubus right now.'), findsNothing);
    expect(find.text('Loading'), findsOneWidget);
    expect(account.readAgain, 0);
    expect(drafts.getDraft(id)!.title, 'Field');
    expect(creates, 0);
    await tester.pump(const Duration(seconds: 1));
  });

  test('a second submit returns the first work and sends nothing', () async {
    server();
    final drafts = ArtworkDraftsProvider();
    final id = drafts.createDraft();
    drafts.updateBasics(draftId: id, title: 'Field', description: 'Lights');
    drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final first =
        await drafts.submitDraft(draftId: id, walletAddress: '', l10n: l10n);
    final second =
        await drafts.submitDraft(draftId: id, walletAddress: '', l10n: l10n);
    expect(first, isNotNull);
    expect(second?.id, first!.id);
    expect(creates, 1);
  });

  testWidgets(
      'the kinds keep their stored values, three open and the rest '
      'under More', (tester) async {
    final (drafts, id) = await open(tester);
    expect(find.text('Photography'), findsNothing);
    await press(tester, find.text('More'));
    await press(tester, find.text('Photography'));
    expect(drafts.getDraft(id)!.category, 'Photography');
  });

  for (final (name, status, body, words) in [
    (
      'no artist profile',
      403,
      '{"success":false,"error":"Artist capability is required",'
          '"errorCode":"CREATOR_CAPABILITY_REQUIRED"}',
      'This account cannot publish artworks. It needs an artist profile.',
    ),
    (
      'an expired sign-in',
      401,
      '{"success":false,"error":"Invalid token"}',
      'Your sign-in has expired. Sign in again, then publish.',
    ),
  ]) {
    test('publish refused for $name says so', () async {
      server(refusal: (status, body));
      final drafts = ArtworkDraftsProvider();
      final id = drafts.createDraft();
      drafts.updateBasics(draftId: id, title: 'Field', description: 'Lights');
      drafts.setCover(draftId: id, bytes: _png, fileName: 'cover.png');
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await drafts.submitDraft(draftId: id, walletAddress: '', l10n: l10n);
      expect(drafts.getDraft(id)!.submitError, words);
    });
  }

  testWidgets(
      'coordinates take a comma but no NaN, and the boxes hold what is stored',
      (tester) async {
    final (drafts, id) = await open(tester);
    CreatorTextBox box(String label) => tester.widget<CreatorTextBox>(
        find.byWidgetPredicate((w) => w is CreatorTextBox && w.label == label));
    Finder within(String label) => find.descendant(
        of: find
            .byWidgetPredicate((w) => w is CreatorTextBox && w.label == label),
        matching: find.byType(EditableText));
    expect(box('Title').maxLength, 255);
    await tester.enterText(field(0), 'Field');
    await tester.enterText(field(2), 'Small lights.');
    await press(tester, find.byKey(const Key('creator_next')));
    await press(tester, find.byKey(const Key('creator_add_location')));
    expect(box('Place name').maxLength, 255);
    await tester.enterText(within('Latitude'), 'NaN');
    await tester.enterText(within('Longitude'), '14,50');
    await press(tester, find.byKey(const Key('creator_next')));
    expect(find.byKey(const Key('creator_publish')), findsNothing);
    expect(drafts.getDraft(id)!.latitude, isNull);
    await tester.enterText(within('Latitude'), '46,05');
    await settle(tester);
    expect(drafts.getDraft(id)!.latitude, 46.05);
    expect(drafts.getDraft(id)!.longitude, 14.5);
    await press(tester, find.byKey(const Key('creator_next')));
    expect(find.byKey(const Key('creator_publish')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a decimal comma in the price and royalty is read',
      (tester) async {
    final (drafts, id) = await open(tester);
    drafts.updateOptionalFeatures(draftId: id, mintNftAfterPublish: true);
    await toPublish(tester, drafts, id);
    for (final (label, typed) in [
      ('Edition price (KUB8)', '12,5'),
      ('Creator royalty (%)', '7,5'),
    ]) {
      final finder = find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is CreatorTextBox && w.label == label),
          matching: find.byType(EditableText));
      await tester.ensureVisible(finder);
      await tester.enterText(finder, typed);
      await settle(tester);
    }
    expect(drafts.getDraft(id)!.nftMintPrice, 12.5);
    expect(drafts.getDraft(id)!.nftRoyaltyPercent, 7.5);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }, skip: !AppConfig.web3Enabled);

  testWidgets('the edition rows follow the web3 build flag', (tester) async {
    final (drafts, id) = await open(tester);
    final expected = AppConfig.web3Enabled ? findsOneWidget : findsNothing;
    expect(find.textContaining('digital edition'), expected);
    await toPublish(tester, drafts, id);
    expect(find.text('Create digital edition'), expected);
    expect(find.text('Enable AR'), findsOneWidget);
  });

  testWidgets('a rewarded badge is not offered in the store build',
      (tester) async {
    final (drafts, id) = await open(tester);
    drafts.updateOptionalFeatures(
        draftId: id, poapMode: ArtworkPoapMode.kubusPoap, poapRewardAmount: 24);
    await toPublish(tester, drafts, id);
    final choice = tester.widget<CreatorChoice<ArtworkPoapMode>>(
        find.byType(CreatorChoice<ArtworkPoapMode>));
    final modes = choice.options.map((option) => option.$1).toList();
    expect(modes, contains(ArtworkPoapMode.existingPoap));
    expect(modes.contains(ArtworkPoapMode.kubusPoap), AppConfig.web3Enabled);
    expect(
        choice.selected,
        AppConfig.web3Enabled
            ? ArtworkPoapMode.kubusPoap
            : ArtworkPoapMode.none);
    expect(
        find.text(lookupAppLocalizations(const Locale('en'))
            .artworkCreatorAttendanceRecognitionAmountLabel),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
  });
}

class _UnreadAccount extends ProfileProvider {
  _UnreadAccount({this.arriving = false});

  final bool arriving;
  int readAgain = 0;

  @override
  bool get isAccountArriving => arriving;

  @override
  bool get isAccountUnread => !arriving;

  @override
  bool get isSignedIn => false;

  @override
  void readAccountAgain() => readAgain++;
}
