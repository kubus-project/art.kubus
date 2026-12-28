import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/community_session.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/community/community_comment_row.dart';
import 'package:art_kubus/widgets/community/community_likes_sheet.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

class _SessionChangedLikesProvider extends CommunityInteractionsProvider {
  final Completer<List<CommunityLikeUser>> postLikes =
      Completer<List<CommunityLikeUser>>();
  final Completer<List<CommunityLikeUser>> commentLikes =
      Completer<List<CommunityLikeUser>>();

  @override
  Future<List<CommunityLikeUser>> loadPostLikes(
    String postId, {
    bool force = false,
  }) =>
      postLikes.future;

  @override
  Future<List<CommunityLikeUser>> loadCommentLikes(
    String commentId, {
    bool force = false,
  }) =>
      commentLikes.future;

  void failPostLikesForSessionChange() =>
      postLikes.completeError(const CommunitySessionChanged());

  void failCommentLikesForSessionChange() =>
      commentLikes.completeError(const CommunitySessionChanged());
}

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const {'content-type': 'application/json'},
    );

Future<http.Response> _handle(http.Request request) async {
  if (request.method == 'GET' &&
      request.url.path == '/api/community/posts/post-1/comments') {
    return _json(<String, dynamic>{
      'success': true,
      'data': <dynamic>[
        <String, dynamic>{
          'id': 'comment-1',
          'postId': 'post-1',
          'content': 'A comment with one like.',
          'authorId': 'user-1',
          'authorName': 'Comment author',
          'createdAt': '2026-10-01T12:05:00.000Z',
          'likeCount': 1,
        },
      ],
    });
  }
  if (request.method == 'GET' &&
      request.url.path == '/api/community/interactions/state') {
    return _json(<String, dynamic>{
      'success': true,
      'data': <String, dynamic>{'posts': <String, dynamic>{}},
    });
  }
  return http.Response('{}', 404);
}

CommunityPost _post() => CommunityPost(
      id: 'post-1',
      authorName: 'Post author',
      content: 'A post with one like.',
      timestamp: DateTime.utc(2026, 10, 1, 12),
      likeCount: 1,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(MockClient(_handle));
  });

  tearDown(() {
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(http.Client());
  });

  testWidgets('post and comment likes stay quiet on session change',
      (tester) async {
    final interactions = _SessionChangedLikesProvider();
    addTearDown(interactions.dispose);
    final previousFlutterErrorHandler = FlutterError.onError;
    final renderErrors = await pumpProductSurface(
      tester,
      child: PostDetailScreen(post: _post()),
      size: const Size(390, 844),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<CommunityInteractionsProvider>.value(
          value: interactions,
        ),
      ],
      settle: const Duration(milliseconds: 500),
    );
    FlutterError.onError = previousFlutterErrorHandler;
    expect(renderErrors, isEmpty);
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(PostDetailScreen).first),
    )!;
    final errorMessage = l10n.postDetailLoadLikesFailedMessage;

    final postCard = tester.widget<CommunityPostCard>(
      find.byType(CommunityPostCard).first,
    );
    postCard.onShowLikes!();
    await tester.pump();
    interactions.failPostLikesForSessionChange();
    await tester.pumpAndSettle();
    expect(find.text(errorMessage), findsNothing);
    // The sheet closes itself: a blank sheet would look broken.
    expect(find.byType(CloseSheetOnSessionChange), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);

    final commentRow = tester.widget<CommunityCommentRow>(
      find.byType(CommunityCommentRow).first,
    );
    commentRow.onShowLikes!();
    await tester.pump();
    interactions.failCommentLikesForSessionChange();
    await tester.pumpAndSettle();
    expect(find.text(errorMessage), findsNothing);
    expect(find.byType(CloseSheetOnSessionChange), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('shared post likes sheet stays quiet on session change',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              showCommunityLikesSheet(
                context: context,
                title: 'Post likes',
                loader: () => Future<List<CommunityLikeUser>>.error(
                  const CommunitySessionChanged(),
                ),
                formatTimeAgo: (_) => '',
                unnamedUserLabel: 'Unnamed',
              );
            },
            child: const Text('Open likes'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open likes'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load likes.'), findsNothing);
    expect(find.byIcon(Icons.error_outline), findsNothing);
    expect(find.text('Post likes'), findsNothing);
    expect(find.text('Open likes'), findsOneWidget);
  });

  testWidgets('failed likes read offers retry and then shows its answer',
      (tester) async {
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                showCommunityLikesSheet(
                  context: context,
                  title: 'Post likes',
                  loader: () async {
                    loads++;
                    if (loads == 1) throw StateError('read failed');
                    return <CommunityLikeUser>[
                      CommunityLikeUser(
                        userId: 'retry-actor',
                        walletAddress:
                            '0xabcdefabcdefabcdefabcdefabcdefabcdefabcd',
                        displayName: 'Retry actor',
                        username: 'retry-actor',
                      ),
                    ];
                  },
                  formatTimeAgo: (_) => '',
                  unnamedUserLabel: 'Unnamed',
                );
              },
              child: const Text('Open likes'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open likes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.pump();
    final l10n = AppLocalizations.of(tester.element(find.text('Post likes')))!;

    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(l10n.postDetailLoadLikesFailedMessage), findsNothing);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(loads, 2);
    expect(find.text('Retry actor'), findsOneWidget);
    expect(find.text(l10n.stateReadFailedTitle), findsNothing);
  });
}
