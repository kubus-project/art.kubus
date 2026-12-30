// The venue page's opening: the picture or drawing, the record's name, the
// actions and the linked account (0.8.10 venue packet, S1; R48, R51, R60).

import 'dart:convert';

import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_claim_sheet.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/core/app_route_observer.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/institution/institution_follow_button.dart';
import 'package:art_kubus/widgets/common/kubus_offset_block.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/product_surface_harness.dart';
import '../../support/profile_image_http_fixture.dart';
import '../../support/qa_font_loader.dart';

const _token = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const _id = '75af266c-2605-41e9-a508-49529c419116';
const _otherId = '11111111-2222-4333-8444-555555555555';
const _userId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _wallet = 'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar';

const _accountProfile = ValueKey('institution-verified-handle');
const _accountFollow = ValueKey('institution-account-follow');
const _accountMessage = ValueKey('institution-account-message');
const _claimButton = ValueKey('institution-claim-button');
const _save = ValueKey('institution_save_action_button');
const _photo = ValueKey('record-opening-picture');
const _drawing = ValueKey('venue-cover-drawing');
const _name = ValueKey('venue-name');

Map<String, Object?> _venue({
  String id = _id,
  String name = 'City Museum',
  String website = 'https://example.test',
  String? coverImageUrl,
  Map<String, Object?>? account,
  String? listingOrigin,
  String? claimState,
}) =>
    {
      'id': id,
      'name': name,
      'description': 'A synthetic venue.',
      'type': 'museum',
      'kind': 'museum',
      'address': 'Main Street 1, 1000 Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': website,
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': false,
      'createdAt': '2026-07-01T10:00:00.000Z',
      if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
      if (account != null) 'verifiedAccountProfile': account,
      if (listingOrigin != null) 'listingOrigin': listingOrigin,
      if (claimState != null) 'claimState': claimState,
    };

Map<String, Object?> _account({
  String? userId = _userId,
  bool allowMessages = true,
  String? walletAddress = _wallet,
}) =>
    {
      'profileId': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      if (userId != null) 'userId': userId,
      'username': 'citymuseum',
      'displayName': 'City Museum',
      if (walletAddress != null) 'walletAddress': walletAddress,
      'allowMessages': allowMessages,
    };

class _Backend {
  _Backend(this.venues, {this.claimsStatus, this.claimOpen = false});

  final List<Map<String, Object?>> venues;
  final int? claimsStatus;
  bool claimOpen;
  int signedInClaimReads = 0;

  void install() {
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      Object data = {
        'success': true,
        'data': {'events': <Object>[]},
      };
      var status = 200;
      if (path == '/api/institutions') {
        data = {'success': true, 'institutions': venues};
      } else if (path == '/api/institutions/claims/mine') {
        final signedIn = request.headers.containsKey('Authorization');
        if (claimsStatus != null) {
          status = claimsStatus!;
          data = {'success': false};
        } else if (!signedIn) {
          status = 401;
          data = {'success': false};
        } else {
          signedInClaimReads++;
          data = {
            'success': true,
            'data': {
              'claims': [
                if (claimOpen)
                  {
                    'id': '22222222-2222-4222-8222-222222222222',
                    'institutionId': _id,
                    'kind': 'claim',
                    'status': 'submitted',
                    'requestedRole': 'owner',
                  },
              ],
            },
          };
        }
      } else if (path.startsWith('/api/community/follow/account/')) {
        data = {'success': true, 'isFollowing': false};
      }
      return http.Response(jsonEncode(data), status,
          headers: const {'content-type': 'application/json'});
    }));
  }
}

Future<List<String>> _pump(
  WidgetTester tester,
  _Backend backend, {
  String id = _id,
  // Tall: what follows the opening on a phone (R77) starts under the fold.
  Size size = const Size(390, 2400),
  Widget? child,
  PendingActionProvider? pendingActions,
  ProfileProvider? profileProvider,
  UserProfile? signedInProfile,
  List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
}) async {
  backend.install();
  if (pendingActions != null && profileProvider != null) {
    pendingActions.bindIdentityOwner(profileProvider);
  }
  await tester.pumpWidget(const SizedBox.shrink());
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    child: child ?? InstitutionDetailScreen(institutionId: id),
    profileProvider: profileProvider,
    signedInProfile: signedInProfile,
    navigatorObservers: navigatorObservers,
    extraProviders: pendingActions == null
        ? const []
        : <ChangeNotifierProvider<PendingActionProvider>>[
            ChangeNotifierProvider<PendingActionProvider>.value(
              value: pendingActions,
            ),
          ],
  );
  FlutterError.onError = prior;
  await tester.pump();
  return errors;
}

UserProfile _signedInInstitutionProfile(String accountId) => UserProfile(
      id: 'profile-$accountId',
      userId: accountId,
      walletAddress: _wallet,
      username: 'claim_$accountId',
      displayName: 'Claim Account',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026, 12, 24),
      updatedAt: DateTime(2026, 12, 24),
    );

Future<PendingActionProvider> _completedInstitutionClaim(
  String owner, {
  PendingActionProvider? pendingActions,
}) async {
  final pending = pendingActions ?? PendingActionProvider();
  final intent = PendingActionIntent.create(
    actionType: PendingActionType.claimInstitution,
    targetType: PendingActionTargetType.institution,
    targetId: _id,
    targetLabel: 'City Museum',
    returnRoute: '/institutions/$_id',
    sourceScreen: 'institution_detail',
  )!
      .copyWith(
    capturedByUserId: owner,
    accountBoundAtUtc: DateTime.now().toUtc(),
  );
  const service = PendingActionService();
  await service.save(intent);
  await service.markCompleted(intent);
  return pending;
}

/// Lets a real (fixture) image decode, then lays the page out again.
Future<void> _settlePicture(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 500));
  }
  // Within the test: the binding checks the painting variables at its end.
  debugNetworkImageHttpClientProvider = null;
}

Future<void> _installPicture(WidgetTester tester) async {
  final pictures = ProfileImageHttpFixture();
  await tester.runAsync(() async {
    final bytes = await pictures.imageBytes(width: 960, height: 720);
    pictures.registerImage('cover.jpg', bytes);
    pictures.registerImage('proxy', bytes);
  });
  debugNetworkImageHttpClientProvider = () => pictures.createHttpClient(null);
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  var imageClientBeforeTest = debugNetworkImageHttpClientProvider;

  setUp(() {
    imageClientBeforeTest = debugNetworkImageHttpClientProvider;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(_token);
  });

  tearDown(() {
    debugNetworkImageHttpClientProvider = imageClientBeforeTest;
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  final cases = <String, (Map<String, Object?>?, bool, bool, bool)>{
    // name: (account, profile link, follow account, message)
    'no linked account': (null, false, false, false),
    'messaging allowed': (_account(), true, true, true),
    'messaging refused': (
      _account(allowMessages: false),
      true,
      true,
      false,
    ),
    'no wallet': (_account(walletAddress: null), true, true, false),
    'no account id': (_account(userId: null), true, false, true),
  };
  for (final entry in cases.entries) {
    testWidgets('account actions: ${entry.key}', (tester) async {
      final (account, link, follow, message) = entry.value;
      final errors = await _pump(tester, _Backend([_venue(account: account)]));
      expect(errors, isEmpty);
      expect(find.byKey(_accountProfile), link ? findsOneWidget : findsNothing);
      expect(
          find.byKey(_accountFollow), follow ? findsOneWidget : findsNothing);
      expect(
          find.byKey(_accountMessage), message ? findsOneWidget : findsNothing);
      expect(find.byKey(_save), findsNothing,
          reason: 'phone exposes Save through More');
    });
  }

  testWidgets('the two follow buttons say different things', (tester) async {
    final errors = await _pump(tester, _Backend([_venue(account: _account())]));
    expect(errors, isEmpty);
    expect(find.text('Follow venue'), findsOneWidget);
    expect(find.text('Follow account'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
    expect(find.byType(InstitutionFollowButton), findsOneWidget);
  });

  testWidgets('the verified handle links to its account under the name',
      (tester) async {
    final errors = await _pump(tester, _Backend([_venue(account: _account())]));
    expect(errors, isEmpty);
    expect(find.text('@citymuseum'), findsOneWidget);
    expect(find.byKey(_accountProfile), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(_accountProfile)).dy,
        greaterThan(tester.getBottomLeft(find.byKey(_name)).dy));
    // A link is underlined, and no text on the page is under 15 px.
    final handle = tester
        .widget<RichText>(find.descendant(
            of: find.text('@citymuseum'), matching: find.byType(RichText)))
        .text
        .style!;
    expect(handle.decoration, TextDecoration.underline);
    expect(handle.fontSize, greaterThanOrEqualTo(15));
  });

  final claims = <String, (int?, bool, String, bool)>{
    'claims available': (null, false, 'Not an official profile', true),
    'claims closed': (503, false, 'Claiming is not open yet', false),
    'claim pending': (null, true, 'Claim request under review', false),
  };
  for (final entry in claims.entries) {
    testWidgets('imported listing: ${entry.key}', (tester) async {
      final (status, open, words, button) = entry.value;
      final errors = await _pump(
          tester,
          _Backend(
            [_venue(listingOrigin: 'imported', claimState: 'unclaimed')],
            claimsStatus: status,
            claimOpen: open,
          ));
      expect(errors, isEmpty);
      expect(find.text('Not an official profile'), findsOneWidget);
      expect(find.textContaining(words), findsWidgets);
      expect(find.byKey(_claimButton), button ? findsOneWidget : findsNothing);
    });
  }

  testWidgets(
      'a fresh institution mount takes its claim entry once across a second mount',
      (tester) async {
    final pending = PendingActionProvider();
    addTearDown(pending.dispose);
    final profile = ProfileProvider();
    const accountId = _userId;
    final signedIn = _signedInInstitutionProfile(accountId);
    await _completedInstitutionClaim(accountId, pendingActions: pending);

    final backend = _Backend(
      [_venue(listingOrigin: 'imported', claimState: 'unclaimed')],
    );
    expect(
      await _pump(
        tester,
        backend,
        pendingActions: pending,
        profileProvider: profile,
        signedInProfile: signedIn,
        navigatorObservers: <NavigatorObserver>[appRouteObserver],
      ),
      isEmpty,
    );
    expect(find.byType(InstitutionClaimSheet), findsOneWidget);

    Navigator.of(tester.element(find.byType(InstitutionClaimSheet))).pop();
    await tester.pump(const Duration(milliseconds: 350));
    expect(pending.pending, isNull);

    expect(
      await _pump(
        tester,
        backend,
        pendingActions: pending,
        profileProvider: profile,
        signedInProfile: signedIn,
        navigatorObservers: <NavigatorObserver>[appRouteObserver],
      ),
      isEmpty,
    );
    expect(find.byType(InstitutionClaimSheet), findsNothing);
  });

  testWidgets('institution claim opens once after the page is uncovered',
      (tester) async {
    final pending = PendingActionProvider();
    addTearDown(pending.dispose);
    final profile = ProfileProvider();
    final signedIn = _signedInInstitutionProfile(_userId);
    final backend = _Backend(
      [_venue(listingOrigin: 'imported', claimState: 'unclaimed')],
    );
    expect(
      await _pump(
        tester,
        backend,
        pendingActions: pending,
        profileProvider: profile,
        signedInProfile: signedIn,
        navigatorObservers: <NavigatorObserver>[appRouteObserver],
      ),
      isEmpty,
    );
    Navigator.of(tester.element(find.byType(InstitutionDetailScreen))).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Claim cover')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await _completedInstitutionClaim(_userId, pendingActions: pending);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(InstitutionClaimSheet), findsNothing);

    Navigator.of(tester.element(find.text('Claim cover'))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(InstitutionClaimSheet), findsOneWidget);
    expect(pending.pending, isNull);
  });

  testWidgets('another account does not take an institution claim entry',
      (tester) async {
    final pending = PendingActionProvider();
    addTearDown(pending.dispose);
    final profile = ProfileProvider();
    await _completedInstitutionClaim(_userId, pendingActions: pending);
    final otherAccount = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
    final backend = _Backend(
      [_venue(listingOrigin: 'imported', claimState: 'unclaimed')],
    );

    expect(
      await _pump(
        tester,
        backend,
        pendingActions: pending,
        profileProvider: profile,
        signedInProfile: _signedInInstitutionProfile(otherAccount),
        navigatorObservers: <NavigatorObserver>[appRouteObserver],
      ),
      isEmpty,
    );
    expect(find.byType(InstitutionClaimSheet), findsNothing);
    expect(
        (await const PendingActionService().read())?.capturedByUserId, _userId);
  });

  testWidgets('an account switch clears what is known about the claim',
      (tester) async {
    final backend = _Backend(
      [_venue(listingOrigin: 'imported', claimState: 'unclaimed')],
      claimOpen: true,
    );
    expect(await _pump(tester, backend), isEmpty);
    expect(find.byKey(_claimButton), findsNothing);
    final reads = backend.signedInClaimReads;

    backend.claimOpen = false;
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byKey(_claimButton), findsOneWidget,
        reason: 'the earlier account\'s open request is not this visitor\'s');
    expect(backend.signedInClaimReads, reads,
        reason: 'a signed-out visitor has no requests to read');
  });

  testWidgets('a new id on the same page loads the new venue', (tester) async {
    final backend = _Backend([
      _venue(),
      _venue(id: _otherId, name: 'Second Gallery'),
    ]);
    final selected = ValueNotifier(_id);
    addTearDown(selected.dispose);
    final errors = await _pump(
      tester,
      backend,
      child: ValueListenableBuilder<String>(
        valueListenable: selected,
        builder: (_, id, __) => InstitutionDetailScreen(institutionId: id),
      ),
    );
    expect(errors, isEmpty);
    expect(find.byKey(_name), findsOneWidget);
    expect(find.text('City Museum'), findsOneWidget);

    selected.value = _otherId;
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Second Gallery'), findsOneWidget);
    expect(find.text('City Museum'), findsNothing);
  });

  testWidgets('on the phone Share is the first entry of More', (tester) async {
    final errors = await _pump(tester, _Backend([_venue()]));
    expect(errors, isEmpty);
    // R77: only Back and More stand on the opening.
    expect(find.byTooltip('Share'), findsNothing);
    expect(
        find.byKey(const ValueKey<String>('institution-more')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('institution-more')));
    await tester.pumpAndSettle();
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Report content'), findsOneWidget);
  });

  testWidgets('an address carrying credentials is never a link',
      (tester) async {
    final errors = await _pump(
        tester, _Backend([_venue(website: 'https://user:pass@example.test/')]));
    expect(errors, isEmpty);
    expect(
        find.byKey(const ValueKey('institution-website-action')), findsNothing);
  });

  testWidgets('without a photograph the drawing opens the phone page',
      (tester) async {
    final errors = await _pump(tester, _Backend([_venue()]));
    expect(errors, isEmpty);
    expect(find.byType(RecordOpening), findsOneWidget);
    final drawing = tester.getRect(find.byKey(_drawing));
    expect(drawing.left, 21);
    expect(drawing.top, 103);
    expect(drawing.width, 348);
    expect(drawing.height, 348);
    expect(find.byKey(_photo), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const Key('page_back')),
            matching: find.byType(KubusOffsetBlock)),
        findsNothing);
  });

  testWidgets('a photograph opens the phone page and no drawing is under it',
      (tester) async {
    await _installPicture(tester);
    // Opened over another page, so there is a way back.
    final errors = await _pump(tester,
        _Backend([_venue(coverImageUrl: 'https://example.test/cover.jpg')]),
        child: Navigator(
          onGenerateInitialRoutes: (_, __) => [
            MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
            MaterialPageRoute<void>(
                builder: (_) =>
                    const InstitutionDetailScreen(institutionId: _id)),
          ],
        ));
    await tester.pump(const Duration(seconds: 1));
    await _settlePicture(tester);
    expect(errors, isEmpty);
    final photo = tester.getRect(find.byKey(_photo));
    expect(photo.left, 0);
    expect(photo.top, 0);
    expect(photo.width, 390);
    expect(photo.height, closeTo(390 * 720 / 960, .1));
    expect(find.byType(RecordOpening), findsOneWidget);
    final name = tester.getRect(find.byKey(_name));
    expect(name.left, 21);
    expect(name.top, greaterThan(photo.bottom));
    final follow = tester.getRect(find.byType(InstitutionFollowButton));
    expect(follow.left, 21);
    expect(follow.top, greaterThan(name.bottom));
    expect(find.byKey(_save), findsNothing,
        reason: 'phone keeps Save inside More');
    expect(
        find.ancestor(
            of: find.byKey(const ValueKey<String>('institution-more')),
            matching: find.byType(KubusOffsetBlock)),
        findsOneWidget);
    expect(find.byTooltip('Share'), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('institution-more')));
    await tester.pumpAndSettle();
    expect(find.text('Save institution'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    // Back floats on its offset block, clear of the edges.
    final back = tester.getRect(find.byKey(const Key('page_back')));
    expect(back.left, 21);
    expect(back.top, 34);
    expect(
        find.descendant(
            of: find.byKey(const Key('page_back')),
            matching: find.byType(KubusOffsetBlock)),
        findsOneWidget);
  });

  testWidgets(
      'at 1440 the drawing stands left and the name on the reading edge',
      (tester) async {
    final errors = await _pump(
        tester,
        _Backend([
          _venue(name: 'Moderna galerija in Muzej sodobne umetnosti Metelkova')
        ]),
        size: const Size(1440, 900));
    expect(errors, isEmpty);
    final drawing = tester.getRect(find.byKey(_drawing));
    final name = tester.getRect(find.byKey(_name));
    expect(drawing.left, closeTo(419, 1));
    expect(drawing.right, lessThanOrEqualTo(856));
    expect(drawing.top, closeTo(35, 1));
    expect(name.left, closeTo(920, 1));
    expect(name.right, lessThanOrEqualTo(1400));
    // R77: following is one of the things under the opening, in the opening's
    // inner column.
    final follow = tester.getRect(find.byType(InstitutionFollowButton));
    expect(follow.left, closeTo(419, 1));
  });
}
