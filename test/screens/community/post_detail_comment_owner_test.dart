import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/community/community_comment_row.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/profile_fixtures.dart';

/// Two signed-in accounts with no wallet. Each account id is its own identity.
const _accountA = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _accountB = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';

UserProfile _walletlessProfile(String accountId) => UserProfile(
      id: 'profile-row-$accountId',
      userId: accountId,
      walletAddress: '',
      username: 'walletless_account',
      displayName: 'Walletless account',
      bio: '',
      avatar: '',
      isArtist: false,
      isInstitution: false,
      createdAt: ProfileFixtures.fetchedAt,
      updatedAt: ProfileFixtures.fetchedAt,
    );

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const {'content-type': 'application/json'},
    );

/// Comment c1 is by account A and c2 by account B.
Future<http.Response> _handle(http.Request request) async {
  final path = request.url.path;
  if (request.method == 'GET' &&
      path == '/api/community/posts/post-1/comments') {
    return _json(<String, dynamic>{
      'success': true,
      'data': <dynamic>[
        <String, dynamic>{
          'id': 'c1',
          'postId': 'post-1',
          'content': 'Comment by account A',
          'authorId': _accountA,
          'authorName': 'Account A',
          'createdAt': '2026-10-01T12:05:00.000Z',
        },
        <String, dynamic>{
          'id': 'c2',
          'postId': 'post-1',
          'content': 'Comment by account B',
          'authorId': _accountB,
          'authorName': 'Account B',
          'createdAt': '2026-10-01T12:06:00.000Z',
        },
      ],
    });
  }
  if (request.method == 'GET' && path == '/api/community/interactions/state') {
    return _json(<String, dynamic>{
      'success': true,
      'data': <String, dynamic>{'posts': <String, dynamic>{}},
    });
  }
  if (request.method == 'POST' && path == '/api/analytics/app') {
    return _json(<String, dynamic>{'success': true});
  }
  return http.Response('{}', 404);
}

Future<void> _drain(WidgetTester tester, {int steps = 80}) async {
  for (var i = 0; i < steps; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// The edit and delete sheet opener of the comment row for [commentId].
Finder _menuOf(String commentId) => find.descendant(
      of: find.byWidgetPredicate(
        (w) => w is CommunityCommentRow && w.comment.id == commentId,
      ),
      matching: find.byType(IconButton),
    );

/// Pumps the post as [accountId], a walletless session, and waits for comments.
CommunityPost _post() => CommunityPost(
      id: 'post-1',
      authorName: 'Account B',
      content: 'A mural on the riverside wall.',
      timestamp: DateTime.utc(2026, 10, 1, 12),
    );

Future<void> _pumpAs(
  WidgetTester tester,
  String accountId, {
  CommunityPost? post,
  PostDetailInitialAction? initialAction,
}) async {
  AccountIdentity.setAccountKey(accountId);
  final prior = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: PostDetailScreen(
      post: post ?? _post(),
      initialAction: initialAction,
    ),
    size: const Size(390, 844),
    signedInProfile: _walletlessProfile(accountId),
    settle: const Duration(milliseconds: 500),
  );
  FlutterError.onError = prior;
  await _drain(tester);
}

class _BindingWallet extends WalletProvider {
  _BindingWallet() : super(deferInit: true);
  String? _address;
  @override
  String? get currentWalletAddress => _address;
  void link() {
    _address = 'linked-wallet';
    notifyListeners();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setHttpClient(MockClient(_handle))
      ..setAuthTokenForTesting('test-token');
  });

  tearDown(() {
    AccountIdentity.setAccountKey('');
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(http.Client());
  });

  testWidgets('r18 4 a held first detail read cannot strand the next account',
      (tester) async {
    final first = Completer<http.Response>();
    var reads = 0;
    http.Response row(String text) => _json({
          'data': {'id': 'post-1', 'content': text, 'authorName': 'Ana'}
        });
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/community/posts/post-1') {
        if (++reads == 1) return first.future;
        return row('Fresh for B');
      }
      return _handle(request);
    }));
    AccountIdentity.setAccountKey(_accountA);
    final prior = FlutterError.onError;
    try {
      await pumpProductSurface(tester,
          child: const PostDetailScreen(postId: 'post-1'),
          size: const Size(390, 844),
          signedInProfile: _walletlessProfile(_accountA),
          settle: const Duration(milliseconds: 500));
    } finally {
      FlutterError.onError = prior;
    }
    await _drain(tester, steps: 5);
    expect(reads, 1);
    AccountIdentity.setAccountKey(_accountB);
    AccountIdentity.notifyListenersChanged();
    await _drain(tester, steps: 5);
    final whileHeld = reads;
    first.complete(row('Stale from A'));
    await _drain(tester);
    expect(whileHeld, 2);
    expect(reads, 2);
    expect(find.text('Stale from A'), findsNothing);
    expect(find.text('Fresh for B'), findsOneWidget);
  });

  for (final edit in [false, true]) {
    test('unreadable successful comment answer uses one live check edit=$edit',
        () async {
      final methods = <String>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        methods.add(request.method);
        final id = edit ? 'c1' : 'new';
        if (request.method == 'GET') {
          return _json({
            'data': [
              {'id': id, 'content': 'Saved'}
            ]
          });
        }
        return http.Response(
            jsonEncode({
              'data': {'id': id, if (edit) 'content': 42}
            }),
            edit ? 200 : 201);
      }));
      final comments = CommunityCommentsProvider();
      addTearDown(comments.dispose);
      Object? failure;
      try {
        if (edit) {
          await comments.editComment(
              postId: 'post-1', commentId: 'c1', content: 'Saved');
        } else {
          await comments.addComment(postId: 'post-1', content: 'Saved');
        }
      } catch (e) {
        failure = e;
      }
      expect(methods, [edit ? 'PATCH' : 'POST', 'GET']);
      expect(comments.commentsForPost('post-1').single.content, 'Saved');
      if (edit) {
        expect(failure, isNull);
      } else {
        expect(failure, isA<CommentSendUnconfirmed>());
      }
    });
  }

  for (final editing in [false, true]) {
    testWidgets(
        'r20 1 bound wallet clears the thread until its replacement loads editing=$editing',
        (tester) async {
      final gate = Completer<http.Response>();
      final replacement = Completer<http.Response>();
      var patches = 0;
      var commentReads = 0;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.method == 'PATCH') {
          patches++;
          return gate.future;
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/comments') &&
            commentReads++ > 0) {
          return replacement.future;
        }
        return _handle(request);
      }));
      await _pumpAs(tester, _accountA);
      final context = tester.element(find.byType(PostDetailScreen));
      final comments = context.read<CommunityCommentsProvider>();
      final hub = context.read<CommunityHubProvider>();
      final wallet = _BindingWallet();
      addTearDown(wallet.dispose);
      hub.bindWalletProvider(wallet);
      comments.bindWalletProvider(wallet);
      final l10n = AppLocalizations.of(context)!;
      if (editing) {
        await tester.tap(_menuOf('c1'));
        await _drain(tester, steps: 3);
        expect(find.text(l10n.commonEdit), findsOneWidget);
        final deleteRow = find.ancestor(
          of: find.text(l10n.commonDelete),
          matching: find.byType(KubusOptionRow),
        );
        expect(tester.widget<KubusOptionRow>(deleteRow).destructive, isTrue);
        await tester.tap(find.text(l10n.commonEdit));
        await _drain(tester, steps: 3);
        await tester.enterText(find.byType(TextField).last, 'New text');
        await tester.tap(find.text(l10n.commonSave));
        await _drain(tester, steps: 3);
        expect(patches, 1);
      }
      wallet.link();
      await tester.pump();
      expect(find.byType(CommunityCommentRow), findsNothing);
      expect(comments.commentsForPost('post-1'), isEmpty);
      gate.complete(_json({
        'data': {'id': 'c1', 'content': 'New text'}
      }));
      replacement.complete(_json({
        'data': [
          {'id': 'c1', 'content': 'First'},
          {'id': 'c2', 'content': 'Second'}
        ]
      }));
      await _drain(tester, steps: 5);
      expect(find.text(l10n.commentEditTitle), findsNothing);
      expect(find.byType(CommunityCommentRow), findsNWidgets(2));
      expect(commentReads, 2);
      expect(comments.isLoading('post-1'), isFalse);
    });
  }

  for (final full in [false, true]) {
    test(
        'offline refusal permits the first explicit Send after reconnect full=$full',
        () async {
      final fallback = PublicFallbackService();
      await fallback.resetForTesting();
      addTearDown(fallback.resetForTesting);
      final methods = <String>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (!request.url.path.endsWith('/comments')) return _handle(request);
        methods.add(request.method);
        if (request.method == 'POST') {
          return http.Response(
              jsonEncode({
                'data': {'id': 'new', 'content': 'Again'}
              }),
              201);
        }
        return _json({
          'data': List.generate(
              full ? 200 : 1, (i) => {'id': 'old-$i', 'content': 'Other'})
        });
      }));
      final provider = CommunityCommentsProvider();
      addTearDown(provider.dispose);
      await provider.loadComments('post-1');
      for (var i = 0; i < 3; i++) {
        fallback.recordBackendFailure();
      }
      Future<void> send() =>
          provider.addComment(postId: 'post-1', content: 'Again');
      await expectLater(
          send(), throwsA(anyOf(isA<Exception>(), isA<StateError>())));
      expect(methods, ['GET']);
      expect(provider.errorForPost('post-1'), isNull);
      fallback
        ..recordBackendSuccess()
        ..recordBackendSuccess();
      await send();
      expect(methods.where((m) => m == 'POST'), hasLength(1));
    });
  }

  for (final prior in ['snapshot', 'empty', 'live']) {
    test('offline detail reopen after $prior keeps the right source', () async {
      final fallback = PublicFallbackService();
      await fallback.resetForTesting();
      addTearDown(fallback.resetForTesting);
      const cid = 'bafybeigdyrzt5bq2dp2i5m2h3x2p6g7c6f3s4n5m6p7q8r9s0t1u2v3w4';
      final client = MockClient((request) async {
        if (request.url.path.contains('/ipns/')) {
          return _json({
            'version': '2026-03-28',
            'generatedAt': '2026-03-28T12:00:00Z',
            'datasets': {
              for (final key in {
                ...PublicFallbackService.requiredDatasetKeys,
                'comments'
              })
                key: {'cid': cid, 'generatedAt': '2026-03-28T12:00:00Z'}
            }
          });
        }
        if (request.url.path.contains('/ipfs/')) {
          return _json([
            {'id': 'snap', 'postId': 'post-1', 'content': 'Snapshot'}
          ]);
        }
        if (prior == 'empty') return _json({'data': []});
        return _handle(request);
      });
      BackendApiService().setHttpClient(client);
      fallback.bindHttpClient(client);
      final provider = CommunityCommentsProvider();
      addTearDown(provider.dispose);
      void offline() {
        for (var i = 0; i < 3; i++) {
          fallback.recordBackendFailure();
        }
      }

      if (prior == 'snapshot') offline();
      await provider.loadComments('post-1');
      if (prior == 'snapshot') {
        expect(provider.commentsForPost('post-1').single.id, 'snap');
      }
      offline();
      await provider.loadComments('post-1', force: true);
      expect(provider.commentsForPost('post-1').first.id,
          prior == 'live' ? 'c1' : 'snap');
      if (prior != 'live') expect(provider.errorForPost('post-1'), isNull);
    });
  }

  testWidgets(
      'r20 1 mounted detail clears and reloads comments on account changes',
      (tester) async {
    final gate = Completer<http.Response>();
    var reads = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/comments') && ++reads > 1) {
        return gate.future;
      }
      return _handle(request);
    }));
    AccountIdentity.setAccountKey('');
    final prior = FlutterError.onError;
    await pumpProductSurface(tester,
        child: PostDetailScreen(post: _post()),
        size: const Size(390, 1500),
        settle: const Duration(milliseconds: 500));
    FlutterError.onError = prior;
    await _drain(tester);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;
    final comments = tester
        .element(find.byType(PostDetailScreen))
        .read<CommunityCommentsProvider>();
    expect(find.byType(CommunityCommentRow), findsNWidgets(2));
    final field = find.byType(TextField).last;
    await tester.enterText(field, 'Guest draft');
    AccountIdentity.setAccountKey(_accountA);
    await tester.pump();
    // Rule A (29 December): a guest's own sign-in keeps what they wrote; only
    // another person or a sign-out on purpose takes it.
    expect(tester.widget<TextField>(field).controller!.text, 'Guest draft');
    expect(find.byType(CommunityCommentRow), findsNothing);
    expect(comments.commentsForPost('post-1'), isEmpty);
    expect(comments.isLoading('post-1'), isTrue);
    expect(reads, 2);
    AccountIdentity.setAccountKey(_accountB);
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    expect(
        tester
            .element(find.byType(PostDetailScreen))
            .read<CommunityCommentsProvider>()
            .isLoading('post-1'),
        isTrue);
    expect(find.byType(CommunityCommentRow), findsNothing);
    expect(reads, 3);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    gate.complete(_json({'data': []}));
    await _drain(tester);
    expect(find.text(l10n.postDetailNoCommentsDescription), findsOneWidget);
    expect(reads, 3);
  });

  for (final switchAccount in [false, true]) {
    testWidgets(
        'detail reply preserves the right draft across a lost or late answer switch=$switchAccount',
        (tester) async {
      final gate = Completer<http.Response>();
      int posts = 0;
      String? parent;
      BackendApiService().setHttpClient(MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/comments')) {
          posts++;
          parent = jsonDecode(request.body)['parentCommentId'] as String?;
          return gate.future;
        }
        return _handle(request);
      }));
      await _pumpAs(tester, _accountA);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;
      final field = find.byType(TextField).last;
      // The newest root appears first. This account-switch case replies to c1.
      final parentRow = find.byWidgetPredicate(
        (w) => w is CommunityCommentRow && w.comment.id == 'c1',
      );
      final reply =
          find.descendant(of: parentRow, matching: find.text(l10n.commonReply));
      await tester.ensureVisible(reply);
      await tester.tap(reply);
      await tester.pump();
      await tester.enterText(field, 'A reply');
      await tester.tap(find.byTooltip(l10n.commonSend));
      await _drain(tester, steps: 4);
      expect(posts, 1);
      expect(parent, 'c1');
      if (switchAccount) {
        AccountIdentity.setAccountKey(_accountB);
        AccountIdentity.notifyListenersChanged();
        await tester.pump();
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        await tester.enterText(field, 'From B');
        gate.complete(http.Response(
            jsonEncode({
              'data': {'id': 'c3', 'content': 'A reply'}
            }),
            201));
      } else {
        gate.completeError(http.ClientException('dropped'));
      }
      await _drain(tester, steps: 4);
      expect(tester.widget<TextField>(field).controller!.text,
          switchAccount ? 'From B' : 'A reply');
      expect(find.text(l10n.postDetailReplyingToLabel('Account A')),
          switchAccount ? findsNothing : findsOneWidget);
      expect(
          find.text(
              'We could not confirm that your comment was sent. Check the comments before you send it again.'),
          switchAccount ? findsNothing : findsOneWidget);
      expect(find.text(l10n.postDetailAddCommentFailedToast), findsNothing);
      expect(find.text(l10n.postDetailCommentAddedToast), findsNothing);
      expect(posts, 1);
    });
  }

  testWidgets('post detail deletion confirmed with a failed next read',
      (tester) async {
    var writes = 0;
    var refreshes = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'DELETE') {
        writes++;
        return http.Response('', 204);
      }
      if (writes > 0 && request.url.path.endsWith('/comments')) {
        refreshes++;
        return http.Response('{"error":"private detail"}', 500);
      }
      return _handle(request);
    }));
    await _pumpAs(tester, _accountA);
    final provider = tester
        .element(find.byType(PostDetailScreen))
        .read<CommunityCommentsProvider>();
    final deletion = provider.deleteComment(postId: 'post-1', commentId: 'c1');
    await _drain(tester);
    expect(writes, 1);
    expect(refreshes, 1);
    await deletion;
    expect(_menuOf('c1'), findsNothing);
    expect(find.byType(CommunityCommentRow), findsOneWidget);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.textContaining('private detail'), findsNothing);
  });

  for (final refused in [false, true]) {
    test(
        'lost POST or explicit rejection on the comments route, refused=$refused',
        () async {
      final methods = <String>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        if (!request.url.path.endsWith('/comments')) return _handle(request);
        methods.add(request.method);
        if (request.method == 'POST') {
          if (refused) return http.Response('{}', 422);
          throw http.ClientException('response dropped');
        }
        if (methods.length == 1) return _json({'data': []});
        return _handle(request);
      }));
      final provider = CommunityCommentsProvider();
      addTearDown(provider.dispose);
      await provider.loadComments('post-1');
      final write = provider.addComment(
          postId: 'post-1', content: 'Comment by account A');
      if (refused) {
        await expectLater(write, throwsA(isA<BackendApiRequestException>()));
        expect(provider.commentsForPost('post-1'), isEmpty);
      } else {
        await expectLater(write, throwsA(isA<CommentSendUnconfirmed>()));
        expect(provider.commentsForPost('post-1').first.id, 'c1');
      }
      await provider.loadComments('post-1');
      expect(methods, ['GET', 'POST', if (!refused) 'GET']);
    });
  }

  test('post detail deletion rejected by the server keeps both comments',
      () async {
    final requests = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request.method);
      if (request.method == 'DELETE') return http.Response('{}', 500);
      return _handle(request);
    }));
    final provider = CommunityCommentsProvider();
    addTearDown(provider.dispose);
    await provider.loadComments('post-1');
    await expectLater(provider.deleteComment(postId: 'post-1', commentId: 'c1'),
        throwsA(isA<BackendApiRequestException>()));
    expect(provider.commentsForPost('post-1'), hasLength(2));
    expect(requests, ['GET', 'DELETE']);
  });

  testWidgets(
      'a walletless author edits and deletes own comment, not another account\'s',
      (tester) async {
    await _pumpAs(tester, _accountA);

    expect(find.byType(CommunityCommentRow), findsNWidgets(2));
    expect(_menuOf('c1'), findsOneWidget);
    expect(_menuOf('c2'), findsNothing);
  });

  testWidgets('changing reply targets replaces only the untouched mention',
      (tester) async {
    await _pumpAs(tester, _accountA);
    final field = find.byKey(
      const ValueKey<String>('post-comment-composer-field'),
    );

    Future<void> replyTo(String commentId) async {
      final row = find.byWidgetPredicate(
        (widget) =>
            widget is CommunityCommentRow && widget.comment.id == commentId,
      );
      final action = find.descendant(
        of: row,
        matching: find.text(
          AppLocalizations.of(tester.element(row))!.commonReply,
        ),
      );
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
    }

    await replyTo('c1');
    expect(tester.widget<TextField>(field).controller!.text, '@Account A ');
    await replyTo('c2');
    expect(tester.widget<TextField>(field).controller!.text, '@Account B ');

    await tester.enterText(field, 'My own reply words.');
    await tester.pump(const Duration(milliseconds: 300));
    await replyTo('c1');
    expect(
      tester.widget<TextField>(field).controller!.text,
      'My own reply words.',
    );

    await tester.enterText(field, '');
    await tester.pump(const Duration(milliseconds: 300));
    await replyTo('c2');
    expect(tester.widget<TextField>(field).controller!.text, '@Account B ');
  });

  testWidgets('a failed comment save reopens its unchanged field',
      (tester) async {
    final update = Completer<http.Response>();
    var patches = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'PATCH') {
        patches++;
        return update.future;
      }
      return _handle(request);
    }));
    await _pumpAs(tester, _accountA);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;
    await tester.tap(_menuOf('c1'));
    await _drain(tester);
    await tester.tap(find.text(l10n.commonEdit));
    await _drain(tester);
    final field = find.descendant(
      of: find.byType(KubusAlertDialog),
      matching: find.byType(TextField),
    );
    const draft = 'A comment edit that stays.';
    await tester.enterText(field, draft);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();
    for (var frame = 0; frame < 20 && patches == 0; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(patches, 1);

    await tester.enterText(field, 'A late comment edit.');
    await tester.pump(const Duration(milliseconds: 300));
    final editable = find.descendant(
      of: field,
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editable).controller.text, draft);

    update.complete(http.Response('{}', 500,
        headers: const {'content-type': 'application/json'}));
    await _drain(tester, steps: 12);
    expect(find.text(l10n.commentEditFailedToast), findsOneWidget);
    expect(tester.widget<EditableText>(editable).controller.text, draft);
    await tester.tap(field);
    await tester.pump();
    await tester.enterText(field, 'Editable after failure.');
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<EditableText>(editable).controller.text,
      'Editable after failure.',
    );
  });

  testWidgets('a linked-post edit keeps its words and subject while saving',
      (tester) async {
    final update = Completer<http.Response>();
    var puts = 0;
    Map<String, dynamic>? sentBody;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'PUT' &&
          request.url.path == '/api/community/posts/post-1') {
        puts++;
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return update.future;
      }
      return _handle(request);
    }));
    final post = CommunityPost(
      id: 'post-1',
      authorId: _accountA,
      authorName: 'Account A',
      content: 'Original post words.',
      subjectType: 'artwork',
      subjectId: 'linked-artwork',
      timestamp: DateTime.utc(2026, 10, 1, 12),
    );
    await _pumpAs(
      tester,
      _accountA,
      post: post,
      initialAction: PostDetailInitialAction.edit,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;
    final editor = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.controller?.text == 'Original post words.',
    );
    expect(editor, findsOneWidget);
    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();
    for (var frame = 0; frame < 20 && puts == 0; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(puts, 1);
    expect(sentBody?['subjectId'], 'linked-artwork');

    await tester.enterText(editor, 'A late post edit.');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel(l10n.communitySubjectRemoveTooltip),
        warnIfMissed: false);
    await tester.pump();
    expect(tester.widget<TextField>(editor).controller!.text,
        'Original post words.');

    update.complete(http.Response('{}', 500,
        headers: const {'content-type': 'application/json'}));
    await _drain(tester, steps: 12);
    expect(tester.widget<TextField>(editor).controller!.text,
        'Original post words.');
    expect(find.bySemanticsLabel(l10n.communitySubjectRemoveTooltip),
        findsOneWidget);
  });

  testWidgets(
      'the other walletless account gets the menu only on its own comment',
      (tester) async {
    await _pumpAs(tester, _accountB);

    expect(find.byType(CommunityCommentRow), findsNWidgets(2));
    expect(_menuOf('c1'), findsNothing);
    expect(_menuOf('c2'), findsOneWidget);
  });
}
