import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/public_action_outbox_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/institution/venue_opening.dart';
import 'package:art_kubus/widgets/detail/record_opening.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/held_session_credential_store.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';
import '../../support/venue_photo.dart';
import '../../helpers/secure_storage_absent.dart';

const _validAuthToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

const _institutionId = 'inst-linked';
const _profileId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _userId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _followPath = '/api/community/follow/account/$_userId';
const _statusPath = '/api/community/follow/account/$_userId/status';
const _accountButtonKey = ValueKey('institution-verified-handle');
const _longName = 'Moderna galerija in Muzej sodobne umetnosti Metelkova';
const _longHandle = 'moderna-galerija-muzej-sodobne-umetnosti-metelkova';

Map<String, Object?> _verifiedAccount({
  String? userId = _userId,
  Object? username = 'citymuseum',
  bool allowMessages = true,
  String? walletAddress,
}) =>
    {
      'profileId': _profileId,
      if (userId != null) 'userId': userId,
      if (username != null) 'username': username,
      'displayName': 'City Museum',
      if (walletAddress != null) 'walletAddress': walletAddress,
      'allowMessages': allowMessages,
    };

/// Lets the messaging flow run to its request. It awaits real platform I/O
/// and timeout timers that only fire when both the event loop and the fake
/// clock advance, so the two are driven together for a bounded time.
Future<void> _driveMessaging(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The linked public profile's own wallet, as the backend serves it: a
/// base58 Solana address, never a member's wallet.
const _accountWallet = 'G1mUnv6Yv3xq8mzbwb9c8rD2zYw3Lk5nVq4tJ7yHp2Ar';

Map<String, Object?> _institution({
  String name = 'City Museum',
  Map<String, Object?>? verifiedAccountProfile,
}) =>
    {
      'id': _institutionId,
      'name': name,
      'description': 'A synthetic venue for account-link checks.',
      'type': 'museum',
      'kind': 'museum',
      'address': 'Main Street 1, 1000 Ljubljana',
      'latitude': 46.0511,
      'longitude': 14.5051,
      'contactEmail': '',
      'website': '',
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'isVerified': true,
      'createdAt': '2026-07-01T10:00:00.000Z',
      if (verifiedAccountProfile != null)
        'verifiedAccountProfile': verifiedAccountProfile,
    };

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

/// A fake of the account-link backend: it serves the institution payload and
/// the follow-by-account endpoints, and records every call it receives.
class _AccountBackend {
  _AccountBackend({required this.institution, this.following = false});

  final Map<String, Object?> institution;
  bool following;
  final List<String> requests = <String>[];

  /// Bodies of every conversation the messaging flow tried to create.
  final List<Map<String, dynamic>> conversations = <Map<String, dynamic>>[];
  Completer<void>? conversationRequestArrived;
  Completer<http.Response>? deferredConversationResponse;

  List<String> get mutations => requests
      .where((r) => r.startsWith('POST ') || r.startsWith('DELETE '))
      .toList(growable: false);

  void install() {
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      requests.add('${request.method} $path');
      if (path == '/api/institutions') {
        return _json({
          'success': true,
          'institutions': [institution],
        });
      }
      if (path == _statusPath) {
        return _json({'success': true, 'isFollowing': following});
      }
      if (path == '/api/messages' && request.method == 'POST') {
        // Refused on purpose: the flow stops at the request, before any chat
        // screen opens, so the test asserts who was addressed and nothing else.
        conversations.add(jsonDecode(request.body) as Map<String, dynamic>);
        final arrived = conversationRequestArrived;
        if (arrived != null && !arrived.isCompleted) arrived.complete();
        final deferred = deferredConversationResponse;
        if (deferred != null) return deferred.future;
        return http.Response(
          jsonEncode({'success': false, 'error': 'refused in test'}),
          500,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      if (path == _followPath &&
          (request.method == 'POST' || request.method == 'DELETE')) {
        following = request.method == 'POST';
        return _json({
          'success': true,
          'isFollowing': following,
          'changed': true,
          'followCreated': following,
          'unfollowed': !following,
          'targetUserId': _userId,
        });
      }
      return _json({
        'success': true,
        'data': {'events': <Object>[]},
      });
    }));
  }
}

Future<List<String>> _pump(
  WidgetTester tester, {
  required _AccountBackend backend,
  // Tall: what follows the record opening on a phone (R77) starts under the fold.
  Size size = const Size(390, 2400),
  Brightness brightness = Brightness.light,
  UserProfile? signedInProfile,
  PendingActionProvider? pendingActions,
}) async {
  backend.install();
  await tester.pumpWidget(const SizedBox.shrink());
  final prior = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    brightness: brightness,
    signedInProfile: signedInProfile,
    extraProviders: [
      if (pendingActions != null)
        ChangeNotifierProvider<PendingActionProvider>.value(
          value: pendingActions,
        ),
    ],
    child: const InstitutionDetailScreen(institutionId: _institutionId),
  );
  FlutterError.onError = prior;
  await tester.pump();
  return errors;
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(_validAuthToken);
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets(
      'an unlinked institution shows no handle, follow, message or account button',
      (tester) async {
    final backend = _AccountBackend(institution: _institution());
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);

    expect(find.textContaining('@'), findsNothing);
    expect(find.text('Follow account'), findsNothing);
    expect(find.text('Unfollow account'), findsNothing);
    expect(find.text('Message'), findsNothing);
    expect(find.byKey(_accountButtonKey), findsNothing);
    expect(
      backend.requests.where((r) => r.contains('/follow/account')),
      isEmpty,
      reason: 'an unlinked venue never asks about a follow relation',
    );
    expect(find.byType(RecordOpening), findsOneWidget);
    expect(find.byType(VenueAccountBand), findsNothing);
  });

  testWidgets('a verified account shows its @handle under the name with Follow',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(verifiedAccountProfile: _verifiedAccount()),
    );
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);

    expect(find.text('@citymuseum'), findsOneWidget);
    expect(find.text('Follow account'), findsOneWidget);
    expect(find.text('Message'), findsNothing);
    expect(find.byKey(_accountButtonKey), findsOneWidget);
    final band = tester.widget<VenueAccountBand>(find.byType(VenueAccountBand));
    expect(band.handle, isNull,
        reason: 'the handle is part of the opening identity line');
    expect(find.text('@citymuseum'), findsOneWidget);
    expect(band.onFollow, isNotNull);
    // Packet 3.1: the venue keeps its own opening; the account is a band in it.
    // R77: the venue's square is its picture or its stacked cubes.
    expect(find.byKey(const ValueKey<String>('venue-cover-drawing')),
        findsOneWidget);
    expect(
      backend.requests,
      contains('GET $_statusPath'),
      reason: 'the follow state is read from the account-id status endpoint',
    );
  });

  testWidgets('a linked account that is already followed starts as Following',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(verifiedAccountProfile: _verifiedAccount()),
      following: true,
    );
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);
    expect(find.text('Unfollow account'), findsOneWidget);
    expect(find.text('Follow account'), findsNothing);
  });

  testWidgets('a viewer identity change clears the linked account follow state',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(verifiedAccountProfile: _verifiedAccount()),
      following: true,
    );
    await _pump(tester, backend: backend);
    expect(find.text('Unfollow account'), findsOneWidget);

    AccountIdentity.notifyListenersChanged();
    await tester.pump();

    expect(find.text('Follow account'), findsOneWidget,
        reason:
            'the previous viewer follow state is cleared on identity change');
  });

  testWidgets('a superseded account switch restores the original follow state',
      (tester) async {
    final api = BackendApiService();
    final other = AccountSessionFixture.jwt(accountId: 'account-b');
    final store = HeldSessionCredentialStore(other);
    api.resetCredentialStoreForTesting(store: store);
    addTearDown(api.resetCredentialStoreForTesting);
    api.setAuthTokenForTesting(
      AccountSessionFixture.jwt(accountId: 'account-a'),
    );

    final backend = _AccountBackend(
      institution: _institution(verifiedAccountProfile: _verifiedAccount()),
      following: true,
    );
    expect(await _pump(tester, backend: backend), isEmpty);
    expect(find.text('Unfollow account'), findsOneWidget);
    int reads() =>
        backend.requests.where((r) => r == 'GET $_statusPath').length;
    final initialReads = reads();

    final superseded = expectLater(api.setAuthToken(other), throwsStateError);
    await store.entered.future;
    await tester.pump();
    expect(api.hasPendingAccountSwitch, isTrue);
    expect(find.text('Unfollow account'), findsNothing);
    expect(reads(), initialReads);

    final restored = api.setAuthToken(
      AccountSessionFixture.jwt(accountId: 'account-a'),
    );
    store.release.complete();
    await superseded;
    await restored;
    await tester.pumpAndSettle();
    expect(api.authAccountKey, 'account-a');
    expect(api.hasPendingAccountSwitch, isFalse);
    expect(reads(), initialReads + 1);
    expect(find.text('Unfollow account'), findsOneWidget);
    expect(find.text('Follow account'), findsNothing);
    expect(backend.mutations, isEmpty);
  });

  group('stored action', () {
    late SharedPreferences prefs;
    late UserProfile viewer;
    late String key;
    late PublicActionOutboxService outbox;

    setUp(() async {
      viewer = qaOwner();
      final wallet = viewer.walletAddress;
      key = 'public_action_outbox_v1_$wallet';
      outbox = PublicActionOutboxService();
      await outbox.resetForTesting();
      addTearDown(outbox.resetForTesting);
      prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, [
        jsonEncode({
          'clientActionId': 'reopened-venue',
          'walletAddress': wallet,
          'actionType': 'follow',
          'entityType': 'profile',
          'entityId': _userId,
          'createdAt': '2026-12-20T10:00:00.000Z',
          'payload': <String, Object?>{},
          'signature': 'synthetic',
          'publicKey': wallet,
        }),
      ]);
    });

    testWidgets('a reopened venue waits for a saved follow with no signer',
        (tester) async {
      final backend = _AccountBackend(
        institution: _institution(
          verifiedAccountProfile:
              _verifiedAccount(walletAddress: _accountWallet),
        ),
      );
      final errors = await _pump(
        tester,
        backend: backend,
        signedInProfile: viewer,
      );
      expect(errors, isEmpty);
      expect(outbox.canQueueSignedActions, isFalse);
      KubusSquareButton button(String text) => tester.widget<KubusSquareButton>(
          find.widgetWithText(KubusSquareButton, text));
      expect(button('Follow account').onPressed, isNull);
      expect(button('Message').onPressed, isNotNull);
      expect(backend.mutations, isEmpty);

      backend.following = true;
      await tester.runAsync(() => prefs.remove(key));
      outbox.notifyListeners();
      await tester.pumpAndSettle();
      expect(button('Unfollow account').onPressed, isNotNull);
      expect(button('Message').onPressed, isNotNull);
      expect(
          backend.requests.where((r) => r == 'GET $_statusPath'), hasLength(2));
      expect(backend.mutations, isEmpty);
    });
  });

  testWidgets('Follow and Unfollow toggle through the account-id endpoints',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(verifiedAccountProfile: _verifiedAccount()),
    );
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);

    await tester.ensureVisible(find.text('Follow account'));
    await tester.pump();
    await tester.tap(find.text('Follow account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(backend.mutations, ['POST $_followPath']);
    expect(find.text('Unfollow account'), findsOneWidget);
    // The confirmation toast lies over the foot of the page for two seconds.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Unfollow account'));
    await tester.pump();
    await tester.tap(find.text('Unfollow account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(backend.mutations, ['POST $_followPath', 'DELETE $_followPath']);
    expect(find.text('Follow account'), findsOneWidget);
  });

  testWidgets(
      'Message stays hidden for a linked account without a wallet, with or without allowMessages',
      (tester) async {
    for (final allowMessages in [false, true]) {
      final backend = _AccountBackend(
        institution: _institution(
          verifiedAccountProfile:
              _verifiedAccount(allowMessages: allowMessages),
        ),
      );
      final errors = await _pump(tester, backend: backend);
      expect(errors, isEmpty, reason: 'allowMessages=$allowMessages');
      expect(find.text('Message'), findsNothing,
          reason:
              'the conversation API is wallet-keyed; this account carries no wallet');
      expect(find.text('Follow account'), findsOneWidget,
          reason: 'allowMessages=$allowMessages');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
      'a linked account with a wallet and allowed messages offers Message, which addresses that wallet',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(
        verifiedAccountProfile: _verifiedAccount(walletAddress: _accountWallet),
      ),
    );
    final errors =
        await _pump(tester, backend: backend, signedInProfile: qaOwner());
    expect(errors, isEmpty);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Follow account'), findsOneWidget);

    // The signed-in wallet binds asynchronously, through real platform I/O that
    // fake time does not advance; a conversation started before it settles is
    // correctly discarded. Let it settle, as the app does.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Message'));
    await tester.pump();
    await tester.tap(find.text('Message'));
    await _driveMessaging(tester);

    expect(backend.conversations, hasLength(1),
        reason: 'requests: ${backend.requests.join(' | ')}');
    expect(backend.conversations.single['members'], [_accountWallet],
        reason: 'the conversation is addressed to the account wallet only');
    expect(backend.mutations.where((m) => m.contains('/follow')), isEmpty,
        reason: 'opening a conversation never follows the account');
  });

  testWidgets(
      'a duplicate Message tap stays quiet while the real conversation failure is shown',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(
        verifiedAccountProfile: _verifiedAccount(walletAddress: _accountWallet),
      ),
    )
      ..conversationRequestArrived = Completer<void>()
      ..deferredConversationResponse = Completer<http.Response>();
    final errors =
        await _pump(tester, backend: backend, signedInProfile: qaOwner());
    expect(errors, isEmpty);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    final message = find.text('Message');
    await tester.tap(message);
    await tester.pump();
    await tester.runAsync(
      () => backend.conversationRequestArrived!.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => fail('the first conversation request did not arrive'),
      ),
    );
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(
      find.byType(InstitutionDetailScreen),
    ))!;
    final failureMessage = l10n.userProfileConversationOpenFailedToast;
    await tester.tap(message);
    await tester.pump();
    expect(backend.conversations, hasLength(1),
        reason: 'the second in-flight tap does not start another request');
    expect(find.text(failureMessage), findsNothing,
        reason:
            'an ignored duplicate is not reported as a failed conversation');

    backend.deferredConversationResponse!.complete(
      http.Response(
        jsonEncode({'success': false, 'error': 'refused in test'}),
        500,
        headers: const <String, String>{'content-type': 'application/json'},
      ),
    );
    await _driveMessaging(tester);
    expect(backend.conversations, hasLength(1));
    expect(find.text(failureMessage), findsOneWidget,
        reason: 'the actual failed request still gives its normal feedback');
  });

  testWidgets(
      'a linked account with a wallet but messages disallowed hides Message',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(
        verifiedAccountProfile: _verifiedAccount(
          walletAddress: _accountWallet,
          allowMessages: false,
        ),
      ),
    );
    final errors =
        await _pump(tester, backend: backend, signedInProfile: qaOwner());
    expect(errors, isEmpty);
    expect(find.text('Message'), findsNothing);
    expect(find.text('Follow account'), findsOneWidget);
  });

  testWidgets(
      'a wallet with no account id offers Message alone, with no Follow',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(
        verifiedAccountProfile: _verifiedAccount(
          userId: null,
          walletAddress: _accountWallet,
        ),
      ),
    );
    final errors =
        await _pump(tester, backend: backend, signedInProfile: qaOwner());
    expect(errors, isEmpty);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Follow account'), findsNothing,
        reason: 'there is no users.id to follow by');

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Message'));
    await tester.pump();
    await tester.tap(find.text('Message'));
    await _driveMessaging(tester);
    expect(backend.conversations.single['members'], [_accountWallet]);
  });

  testWidgets('a signed-out Message tap sends no conversation request',
      (tester) async {
    BackendApiService().setAuthTokenForTesting(null);
    final backend = _AccountBackend(
      institution: _institution(
        verifiedAccountProfile: _verifiedAccount(walletAddress: _accountWallet),
      ),
    );
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);
    expect(find.text('Message'), findsOneWidget);

    await tester.ensureVisible(find.text('Message'));
    await tester.pump();
    await tester.tap(find.text('Message'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(backend.conversations, isEmpty);
  });

  testWidgets(
      'a signed-out Follow captures a follow intent keyed by the account id',
      (tester) async {
    BackendApiService().setAuthTokenForTesting(null);
    final pending = PendingActionProvider();
    final backend = _AccountBackend(
      institution: _institution(verifiedAccountProfile: _verifiedAccount()),
    );
    final errors =
        await _pump(tester, backend: backend, pendingActions: pending);
    expect(errors, isEmpty);

    await tester.ensureVisible(find.text('Follow account'));
    await tester.pump();
    await tester.tap(find.text('Follow account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final intent = pending.pending;
    expect(intent, isNotNull, reason: 'the gate kept the visitor\'s follow');
    expect(intent!.actionType, PendingActionType.follow);
    expect(intent.targetType, PendingActionTargetType.user);
    expect(intent.targetId, _userId,
        reason: 'replayed through the account-id route, never a wallet');
    expect(backend.mutations, isEmpty);
  });

  testWidgets('without a linked account the credit stands under the cover',
      (tester) async {
    final payload = _institution()
      ..['coverImageUrl'] = 'https://example.test/cover.jpg'
      ..['coverAttribution'] = {
        'credit': 'Synthetic photographer',
        'licenseUrl': 'https://creativecommons.org/licenses/by-sa/4.0/',
      };
    final backend = _AccountBackend(institution: payload);
    await serveVenuePhoto(tester);
    final errors = await _pump(tester, backend: backend);
    await settleVenuePhoto(tester);
    expect(errors, isEmpty);

    final cover = tester.getRect(
      find.byKey(const ValueKey<String>('record-opening-picture')),
    );
    expect(find.byKey(const ValueKey('institution-cover-credit-button')),
        findsNothing);
    final credit =
        tester.getRect(find.byKey(const ValueKey('institution-image-credits')));
    expect(credit.top, greaterThanOrEqualTo(cover.bottom));
  });

  testWidgets('a blank username never becomes a fake handle', (tester) async {
    for (final username in ['', '   ', '@', null]) {
      final backend = _AccountBackend(
        institution: _institution(
          verifiedAccountProfile: _verifiedAccount(username: username),
        ),
      );
      final errors = await _pump(tester, backend: backend);
      expect(errors, isEmpty, reason: 'username=$username');
      expect(find.textContaining('@'), findsNothing,
          reason: 'username=$username');
      expect(find.text('City Museum'), findsWidgets,
          reason: 'the display name is not promoted to a handle');
      // Without a handle the account keeps its link in the band.
      expect(find.byKey(_accountButtonKey), findsNothing);
      expect(find.byKey(const ValueKey('institution-linked-account-profile')),
          findsOneWidget,
          reason: 'username=$username');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a wallet-shaped username is not presented as a handle',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(
        verifiedAccountProfile: _verifiedAccount(
          username: '0x1234567890abcdef1234567890abcdef12345678',
        ),
      ),
    );
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);
    expect(find.textContaining('0x1234'), findsNothing);
    expect(find.textContaining('@'), findsNothing);
  });

  testWidgets(
      'a linked account without a user id keeps the profile button but offers no follow',
      (tester) async {
    final backend = _AccountBackend(
      institution: _institution(
        verifiedAccountProfile: _verifiedAccount(userId: null),
      ),
    );
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);
    expect(find.text('@citymuseum'), findsOneWidget);
    expect(find.byKey(_accountButtonKey), findsOneWidget);
    expect(find.text('Follow account'), findsNothing);
    expect(find.text('Message'), findsNothing);
    expect(
      backend.requests.where((r) => r.contains('/follow/account')),
      isEmpty,
    );
  });

  testWidgets(
      'the cover credit never overlaps the Follow action at phone, tablet or desktop width',
      (tester) async {
    final payload = _institution(verifiedAccountProfile: _verifiedAccount())
      ..['coverImageUrl'] = 'https://example.test/cover.jpg'
      ..['coverAttribution'] = {
        'credit': 'Synthetic photographer',
        'licenseUrl': 'https://creativecommons.org/licenses/by-sa/4.0/',
      };
    final backend = _AccountBackend(institution: payload);
    for (final size in const [
      // Tall on the phone: the account stands under the opening (R77).
      Size(390, 2400),
      Size(820, 1800),
      Size(1440, 1400),
    ]) {
      await serveVenuePhoto(tester);
      final errors = await _pump(tester, backend: backend, size: size);
      await settleVenuePhoto(tester);
      expect(errors, isEmpty, reason: '$size');
      final creditRect = tester
          .getRect(find.byKey(const ValueKey('institution-image-credits')));
      final followRect = tester
          .getRect(find.byKey(const ValueKey('institution-account-follow')));
      expect(creditRect.overlaps(followRect), isFalse, reason: '$size');
      expect(find.byKey(const ValueKey('institution-cover-credit-button')),
          findsNothing,
          reason: '$size');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a signed-out visitor who taps Follow sends no follow request',
      (tester) async {
    BackendApiService().setAuthTokenForTesting(null);
    final backend = _AccountBackend(
      institution: _institution(verifiedAccountProfile: _verifiedAccount()),
    );
    final errors = await _pump(tester, backend: backend);
    expect(errors, isEmpty);
    expect(find.text('Follow account'), findsOneWidget);

    await tester.ensureVisible(find.text('Follow account'));
    await tester.pump();
    await tester.tap(find.text('Follow account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(backend.mutations, isEmpty);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
        'a long name and a long handle fit at 320 px, ${brightness.name} theme',
        (tester) async {
      final backend = _AccountBackend(
        institution: _institution(
          name: _longName,
          verifiedAccountProfile: _verifiedAccount(username: _longHandle),
        ),
      );
      final errors = await _pump(
        tester,
        backend: backend,
        size: const Size(320, 2400),
        brightness: brightness,
      );
      expect(errors, isEmpty);
      expect(find.text('@$_longHandle'), findsOneWidget);
      expect(find.textContaining('Metelkova'), findsWidgets);
      expect(find.text('Follow account'), findsOneWidget);
    });
  }

  testWidgets(
      'following the venue and following its account write different records',
      (tester) async {
    const venueId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const venuePath = '/api/institutions/$venueId/follow';
    final owner = qaOwner();
    final viewer = owner.copyWith(userId: owner.userId ?? owner.id);
    AccountSessionFixture.start(
      accountId: viewer.userId!,
      wallet: viewer.walletAddress,
    );
    addTearDown(AccountSessionFixture.end);
    final writes = <String>[];
    var venueFollowed = false;
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (request.method != 'GET') writes.add('${request.method} $path');
      if (path == '/api/institutions') {
        return _json({
          'success': true,
          'institutions': [
            {
              ..._institution(verifiedAccountProfile: _verifiedAccount()),
              'id': venueId,
            },
          ],
        });
      }
      if (path == venuePath) {
        if (request.method != 'GET') venueFollowed = request.method != 'DELETE';
        return _json({
          'success': true,
          'data': {'following': venueFollowed},
        });
      }
      if (path == _statusPath) {
        return _json({'success': true, 'isFollowing': false});
      }
      if (path == _followPath) {
        return _json({
          'success': true,
          'isFollowing': request.method == 'POST',
          'changed': true,
          'targetUserId': _userId,
        });
      }
      return _json({
        'success': true,
        'data': {'events': <Object>[]},
      });
    }));

    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(390, 2400),
      signedInProfile: viewer,
      child: const InstitutionDetailScreen(institutionId: venueId),
    );
    FlutterError.onError = prior;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    List<String> follows() =>
        writes.where((w) => w.contains('/follow')).toList(growable: false);

    await tester.ensureVisible(find.text('Follow venue'));
    await tester.tap(find.text('Follow venue'));
    await settle();
    expect(follows(), hasLength(1));
    expect(follows().single, endsWith(venuePath));

    writes.clear();
    // Mid-screen, clear of the app bar that covers the top edge.
    await Scrollable.ensureVisible(
      tester.element(find.text('Follow account')),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(find.text('Follow account'));
    await settle();
    expect(follows(), ['POST $_followPath']);
    expect(find.text('Unfollow venue'), findsOneWidget,
        reason: 'the venue subscription is unchanged by the account follow');
  });
}
