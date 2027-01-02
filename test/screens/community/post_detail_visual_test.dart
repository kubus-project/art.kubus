import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

const _postId = 'post-visual-1';
final _created = DateTime.utc(2026, 12, 12, 12);

CommunityPost _post({bool withPicture = false, bool compact = false}) =>
    CommunityPost(
      id: _postId,
      authorName: 'Ana Kos',
      authorUsername: 'ana.kos',
      content: compact
          ? 'A short note.'
          : 'The room changed when the afternoon light reached the last wall. '
              'I stayed long enough to see it happen twice.',
      timestamp: _created,
      commentCount: 3,
      likeCount: 24,
      shareCount: 2,
      mediaUrls: withPicture
          ? const ['https://example.test/community-post-picture.jpg']
          : const [],
      subjectType: 'artwork',
      subjectId: 'art-sample',
    );

UserProfile _replyingProfile() => UserProfile(
      id: 'replying-account',
      userId: 'replying-account',
      walletAddress: '',
      username: 'replying_account',
      displayName: 'Replying account',
      bio: '',
      avatar: '',
      createdAt: _created,
      updatedAt: _created,
    );

DesktopShellScope _shell(Widget child) => DesktopShellScope(
      pushScreen: (_) {},
      popScreen: () {},
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {Widget? content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: true,
      child: DesktopSubScreen(title: 'Post', child: child),
    );

void _mockComments({
  bool failPostRead = false,
  bool failCommentRefresh = false,
  bool singleCommentThread = false,
  List<String>? sentReplies,
}) {
  var commentReads = 0;
  BackendApiService().setHttpClient(
    MockClient((request) async {
      if (failPostRead && request.url.path == '/api/community/posts/$_postId') {
        return http.Response('{"success":false}', 503,
            headers: const {'content-type': 'application/json'});
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/community/posts/$_postId/comments') {
        final content = (jsonDecode(request.body)
            as Map<String, dynamic>)['content'] as String;
        sentReplies?.add(content);
        return http.Response(
          jsonEncode({
            'success': true,
            'comment': {
              'id': 'reply-sent',
              'authorName': 'You',
              'content': content,
              'createdAt': DateTime.now().toUtc().toIso8601String(),
            },
          }),
          201,
          headers: const {'content-type': 'application/json'},
        );
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/community/posts/$_postId/comments') {
        commentReads++;
        if (failCommentRefresh && commentReads > 1) {
          return http.Response('{"success":false}', 503,
              headers: const {'content-type': 'application/json'});
        }
        return http.Response(
          singleCommentThread
              ? '{"success":true,"comments":['
                  '{"id":"root-old","authorName":"Luka",'
                  '"content":"Old root",'
                  '"createdAt":"${DateTime.now().subtract(const Duration(days: 14)).toUtc().toIso8601String()}"}]}'
              : '{"success":true,"comments":['
                  '{"id":"root-old","authorName":"Luka",'
                  '"content":"Old root",'
                  '"createdAt":"${DateTime.now().subtract(const Duration(days: 14)).toUtc().toIso8601String()}"},'
                  '{"id":"reply-old","parentCommentId":"root-old",'
                  '"authorName":"Maja","content":"Nested under old",'
                  '"createdAt":"${DateTime.now().subtract(const Duration(days: 8)).toUtc().toIso8601String()}"},'
                  '{"id":"root-new","authorName":"Nika",'
                  '"content":"Latest root",'
                  '"createdAt":"${DateTime.now().subtract(const Duration(hours: 3)).toUtc().toIso8601String()}"}]}',
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/community/interactions/state') {
        // Signed-in comment reads resolve the viewer's likes separately.
        return http.Response(
          jsonEncode({
            'data': {
              'posts': <Object>[],
              'comments': [
                for (final id
                    in (request.url.queryParameters['commentIds'] ?? '')
                        .split(','))
                  if (id.isNotEmpty)
                    {'id': id, 'isLiked': false, 'likeCount': 0},
              ],
            },
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('{"success":false}', 404);
    }),
  );
}

Future<void> _pumpDetail(
  WidgetTester tester, {
  required Key captureKey,
  required Size size,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  double? panelWidth,
  PostDetailInitialAction? initialAction,
  bool fetchPostById = false,
  bool singleCommentThread = false,
  bool withPicture = false,
  bool compactPost = false,
  bool failCommentRefresh = false,
  List<String>? sentReplies,
  UserProfile? signedInProfile,
}) async {
  _mockComments(
    failPostRead: fetchPostById,
    failCommentRefresh: failCommentRefresh,
    singleCommentThread: singleCommentThread,
    sentReplies: sentReplies,
  );
  final detail = PostDetailScreen(
    post: fetchPostById
        ? null
        : _post(withPicture: withPicture, compact: compactPost),
    postId: fetchPostById ? _postId : null,
    initialAction: initialAction,
  );
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    signedInProfile: signedInProfile,
    child: Builder(
      builder: (context) => RepaintBoundary(
        key: captureKey,
        child: ColoredBox(
          color: brightness == Brightness.dark
              ? KubusProductPalette.groundDark
              : KubusProductPalette.groundLight,
          child: panelWidth != null
              ? Center(
                  child: SizedBox(
                    width: panelWidth,
                    child: _shell(detail),
                  ),
                )
              : size.width >= 900
                  ? _shell(detail)
                  : detail,
        ),
      ),
    ),
  );
  try {
    await tester.pumpAndSettle();
  } finally {
    FlutterError.onError = previous;
  }
  expect(errors, isEmpty);
}

Future<void> _capture(WidgetTester tester, String filename) async {
  final folder = Platform.environment['KUBUS_POST_DETAIL_VISUAL_OUTPUT'];
  if (folder == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey<String>('post-detail-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final directory = Directory(folder)..createSync(recursive: true);
    File(
      '${directory.path}/$filename.png',
    ).writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
  });

  testWidgets('optional repost remark does not end in an ellipsis', (
    tester,
  ) async {
    BackendApiService().setAuthTokenForTesting('signed-in');
    addTearDown(() => BackendApiService().setAuthTokenForTesting(null));
    for (final locale in const [Locale('en'), Locale('sl')]) {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: const Size(390, 844),
        locale: locale,
        initialAction: PostDetailInitialAction.repost,
      );
      await tester.tap(find.text(
          lookupAppLocalizations(locale).communityRepostWithCommentAction));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
          find.text(
              lookupAppLocalizations(locale).postDetailRepostThoughtsHint),
          findsOneWidget);
      final hint = tester
              .widget<TextField>(find.byType(TextField).last)
              .decoration
              ?.hintText ??
          '';
      expect(hint.endsWith(String.fromCharCode(0x2026)), isFalse);
      expect(hint.endsWith('...'), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'edit sheet offers to delete in one red row and keeps delete confirm',
    (tester) async {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: const Size(390, 844),
        initialAction: PostDetailInitialAction.edit,
      );

      expect(find.text('Danger zone'), findsNothing);
      final save = find.widgetWithText(KubusButton, 'Save');
      expect(save, findsOneWidget);
      final ink = KubusFamilyColors.of(tester.element(save)).ink;
      expect(
        tester
            .widgetList<DecoratedBox>(
                find.descendant(of: save, matching: find.byType(DecoratedBox)))
            .map((box) => (box.decoration as BoxDecoration).color),
        contains(ink),
        reason: 'the one filled button of a window is ink',
      );
      final field = tester.widget<TextField>(find.byType(TextField).last);
      expect(field.decoration?.filled, isNot(true));
      final fieldEdge = field.decoration?.enabledBorder;
      expect(fieldEdge, isA<OutlineInputBorder>());
      final outline = fieldEdge! as OutlineInputBorder;
      expect(outline.borderRadius, BorderRadius.zero);
      expect(outline.borderSide.width, 2);
      final fieldRect = tester.getRect(find.byType(TextField).last);
      final subjectLink = tester.getRect(
        find.text('Artwork').last,
      );
      expect(subjectLink.top - fieldRect.bottom, closeTo(21, 1));
      // Both crosses and the field share the content's two edges.
      expect(fieldRect.left, 21);
      expect(fieldRect.right, 390 - 21);
      final crosses = find.byWidgetPredicate(
          (w) => w is KubusIcon && w.glyph == KubusGlyph.close);
      expect(crosses, findsNWidgets(2), reason: 'the sheet, the linked work');
      for (var i = 0; i < 2; i++) {
        expect(tester.getRect(crosses.at(i)).right, fieldRect.right);
      }
      final delete = tester.widget<KubusOptionRow>(
        find.byKey(const ValueKey<String>('post-edit-delete')),
      );
      expect(delete.destructive, isTrue);

      await tester.tap(find.text('Delete post'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Are you sure you want to delete this post? This action cannot be undone.',
        ),
        findsOneWidget,
      );
      expect(find.text('Delete'), findsOneWidget);
    },
  );

  for (final desktop in [false, true]) {
    final size = desktop ? const Size(1440, 1212) : const Size(390, 1060);
    final device = desktop ? 'desktop' : 'phone';
    for (final dark in [false, true]) {
      final language = dark ? 'sl' : 'en';
      final theme = dark ? 'dark' : 'light';
      testWidgets('$device post and replies in $language $theme', (
        tester,
      ) async {
        await _pumpDetail(
          tester,
          captureKey: const ValueKey<String>('post-detail-capture'),
          size: size,
          locale: Locale(language),
          brightness: dark ? Brightness.dark : Brightness.light,
        );
        expect(tester.takeException(), isNull);
        final replies = dark ? 'Odgovori' : 'Replies';
        expect(
          find.byWidgetPredicate(
            (w) => w is KubusSquareTitle && w.title == replies,
          ),
          findsOneWidget,
        );
        expect(find.text('Latest root'), findsOneWidget);
        final post = tester.getRect(find.byType(CommunityPostCard));
        final comments = tester.getRect(find.text('Old root'));
        if (desktop) {
          final postTitle = tester.getRect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is KubusSquareTitle &&
                  widget.title ==
                      AppLocalizations.of(
                        tester.element(find.byType(PostDetailScreen)),
                      )!
                          .commonPost,
            ),
          );
          expect(postTitle.left, closeTo(144, .01));
          expect(postTitle.width, closeTo(254, .01));
          expect(post.left, closeTo(419, .01));
          expect(post.width, closeTo(600, .01));
          expect(comments.left, greaterThan(post.left));
          expect(comments.right, lessThan(post.right));
        }
        expect(post.top, lessThan(200));
        expect(comments.top, greaterThan(post.top));
        expect(comments.top, lessThan(size.height - 65));
        await _capture(tester, 'post-replies-$device-$language-$theme');
      });
    }
  }

  testWidgets('a desktop post with a picture stands as drawn at 1440x900', (
    tester,
  ) async {
    await _pumpDetail(
      tester,
      captureKey: const ValueKey<String>('post-detail-capture'),
      size: const Size(1440, 900),
      withPicture: true,
    );
    expect(tester.takeException(), isNull);
    final picture = tester.getRect(find.byType(CommunityPostMediaCarousel));
    final post = tester.getRect(find.byType(CommunityPostCard));
    debugPrint('P23 post picture $picture card $post');
    // post-d: the picture from the top left corner to the side column.
    expect(picture.topLeft, Offset.zero);
    expect(picture.width, closeTo(899, 1));
    expect(picture.height, closeTo(674, 1));
    expect(
      tester
          .widget<CommunityPostMediaCarousel>(
              find.byType(CommunityPostMediaCarousel))
          .pictureAlignment,
      AlignmentDirectional.centerEnd,
      reason: 'a picture shown whole stands beside its words',
    );
    expect(tester.getRect(find.text('Old root')).left, closeTo(920, 1));
    await _capture(tester, 'post-picture-1440x900');
  });

  testWidgets('reply count and comment dock use family typography and glyphs', (
    tester,
  ) async {
    await _pumpDetail(
      tester,
      captureKey: const ValueKey<String>('post-detail-capture'),
      size: const Size(390, 1060),
    );

    final count = tester.widget<Text>(find.text('3 comments'));
    expect(count.style?.fontSize, greaterThanOrEqualTo(15));

    final field = tester.widget<TextField>(find.byType(TextField).last);
    expect(field.minLines, 1);
    expect(field.maxLines, 5);
    expect(field.decoration?.filled, isNot(true));
    final edge = field.decoration?.enabledBorder;
    expect(edge, isA<OutlineInputBorder>());
    expect((edge! as OutlineInputBorder).borderRadius, BorderRadius.zero);
    expect((edge as OutlineInputBorder).borderSide.width, 2);
    final fieldRect = tester.getRect(
      find.byKey(const ValueKey<String>('post-comment-composer-field')),
    );
    expect(fieldRect.left, closeTo(21, .01));
    expect(fieldRect.right, closeTo(369, .01));

    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.send,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('three-line replies stay whole and send with their line breaks', (
    tester,
  ) async {
    final sentReplies = <String>[];
    await _pumpDetail(
      tester,
      captureKey: const ValueKey<String>('post-detail-capture'),
      size: const Size(390, 1060),
      sentReplies: sentReplies,
      signedInProfile: _replyingProfile(),
    );

    const reply = 'First line\nSecond line\nThird line';
    final field = find.byKey(
      const ValueKey<String>('post-comment-composer-field'),
    );
    await tester.enterText(field, reply);
    await tester.pump();
    final input = tester.widget<TextField>(field);
    expect(input.minLines, 1);
    expect(input.maxLines, 5);
    expect(input.controller!.text, reply);
    expect(tester.getRect(field).height, greaterThan(60));

    final composerTop = tester.getRect(field).top;
    await tester.ensureVisible(find.text('Latest root'));
    expect(tester.getRect(find.text('Latest root')).bottom,
        lessThanOrEqualTo(composerTop));
    final l10n = AppLocalizations.of(
      tester.element(find.byType(PostDetailScreen)),
    )!;
    await tester.tap(find.byTooltip(l10n.commonSend));
    await tester.pumpAndSettle();
    expect(sentReplies, [reply]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a failed comments refresh stays above cached replies on both layouts',
      (tester) async {
    for (final size in [const Size(390, 1060), const Size(1440, 900)]) {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: size,
        failCommentRefresh: true,
      );
      final context = tester.element(find.byType(PostDetailScreen));
      final l10n = AppLocalizations.of(context)!;
      // The client repeats a failed read after a pause on the test's clock.
      final refresh = context.read<CommunityCommentsProvider>().loadComments(
            _postId,
            force: true,
          );
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      await refresh;

      final message = tester.getRect(find.text(l10n.commonDidNotLoad));
      final retry = tester.getRect(find.text(l10n.commonRetry));
      final replies = tester.getRect(find.text('Latest root'));
      expect(find.text('Latest root'), findsOneWidget);
      expect(retry.top, greaterThanOrEqualTo(message.bottom));
      expect(retry.bottom, lessThanOrEqualTo(replies.top));
      expect(tester.takeException(), isNull);
    }
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
      'Replies and the comment action share the server count in '
      '${locale.languageCode}',
      (tester) async {
        await _pumpDetail(
          tester,
          captureKey: const ValueKey<String>('post-detail-capture'),
          size: const Size(390, 1060),
          locale: locale,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PostDetailScreen)),
        )!;
        expect(find.text('3'), findsOneWidget,
            reason: 'the comment icon uses the server count');
        expect(find.text(l10n.commonCommentsCount(3)), findsOneWidget,
            reason: 'Replies uses that count with the locale plural form');
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
      'a complete Replies list drives the same action count in '
      '${locale.languageCode}',
      (tester) async {
        await _pumpDetail(
          tester,
          captureKey: const ValueKey<String>('post-detail-capture'),
          size: const Size(390, 1060),
          locale: locale,
          singleCommentThread: true,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PostDetailScreen)),
        )!;
        expect(find.text('1'), findsOneWidget,
            reason: 'the post action uses the loaded thread count');
        expect(find.text(l10n.commonCommentsCount(1)), findsOneWidget,
            reason: 'Replies uses the same loaded thread count');
      },
    );
  }

  testWidgets('a failed post read offers Retry as the family button', (
    tester,
  ) async {
    for (final size in [const Size(390, 844), const Size(1440, 900)]) {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: size,
        fetchPostById: true,
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(PostDetailScreen)),
      )!;
      final message = find.text(l10n.commonDidNotLoad);
      expect(message, findsOneWidget);
      final retry = find.widgetWithText(KubusStateAction, l10n.commonRetry);
      expect(retry, findsOneWidget);
      expect(tester.widget<KubusStateAction>(retry).primary, isTrue);
      expect(
        tester.getRect(message).left,
        closeTo(tester.getRect(retry).left, .01),
      );
      if (size.width < 900) {
        expect(tester.getRect(message).left, closeTo(21, .01));
      }
    }
  });

  testWidgets(
    'post media opening keeps its photo, toolbar, actions and reply dock in place',
    (tester) async {
      for (final size in [const Size(390, 1060), const Size(1440, 900)]) {
        for (final brightness in Brightness.values) {
          await _pumpDetail(
            tester,
            captureKey: const ValueKey<String>('post-detail-capture'),
            size: size,
            brightness: brightness,
            withPicture: true,
            compactPost: true,
            singleCommentThread: true,
          );
          final card = find.byType(CommunityPostCard);
          final media = find.byType(CommunityPostMediaCarousel);
          final composer = find.byKey(
            const ValueKey<String>('post-comment-composer-field'),
          );
          expect(tester.widget<TextField>(composer).minLines, 1);
          expect(tester.widget<TextField>(composer).maxLines, 5);
          Finder glyph(KubusGlyph value) => find.descendant(
                of: card,
                matching: find.byWidgetPredicate(
                  (widget) => widget is KubusIcon && widget.glyph == value,
                ),
              );
          Finder count(String value) =>
              find.descendant(of: card, matching: find.text(value));

          for (final (number, icon, next) in [
            ('24', KubusGlyph.like, KubusGlyph.comment),
            ('1', KubusGlyph.comment, KubusGlyph.repost),
            ('2', KubusGlyph.repost, KubusGlyph.share),
          ]) {
            final countRect = tester.getRect(count(number));
            final iconRect = tester.getRect(glyph(icon));
            final nextRect = tester.getRect(glyph(next));
            expect(countRect.left - iconRect.right, closeTo(8, .01));
            final sharesLine = nextRect.top < countRect.bottom &&
                nextRect.bottom > countRect.top;
            if (sharesLine) {
              expect(
                nextRect.left - countRect.right,
                greaterThanOrEqualTo(21),
              );
            } else {
              expect(nextRect.top, greaterThanOrEqualTo(countRect.bottom));
            }
          }

          final field = tester.getRect(composer);
          if (size.width < 900) {
            expect(field.left, closeTo(21, .01));
            expect(field.right, closeTo(size.width - 21, .01));
            final mediaRect = tester.getRect(media);
            final author = tester.getRect(
              find.byKey(const ValueKey<String>(
                'community-post-author-$_postId',
              )),
            );
            expect(mediaRect.left, closeTo(field.left, .01));
            expect(mediaRect.right, closeTo(field.right, .01));
            // A phone picture stands 4:5 on the reading column.
            expect(mediaRect.height, closeTo(mediaRect.width * 5 / 4, .01));
            expect(mediaRect.top, greaterThanOrEqualTo(author.bottom));
            final scroll = tester.getRect(
              find.byKey(const ValueKey<String>('post-detail-scroll-area')),
            );
            expect(scroll.bottom, lessThanOrEqualTo(field.top));
          } else {
            final mediaRect = tester.getRect(media);
            final author = tester.getRect(
              find.byKey(const ValueKey<String>(
                'community-post-author-$_postId',
              )),
            );
            final portrait = tester.getRect(find.descendant(
              of: find.byKey(const ValueKey<String>(
                'community-post-author-$_postId',
              )),
              matching: find.byType(KubusIdentityAvatar),
            ));
            expect(mediaRect.left, closeTo(0, .01));
            expect(mediaRect.top, closeTo(0, .01));
            expect(mediaRect.width, closeTo(899, .01));
            expect(mediaRect.height, closeTo(674, 1));
            expect(author.left, closeTo(920, .01));
            expect(author.top, closeTo(91, .01));
            expect(portrait.width, closeTo(55, .01));
            expect(portrait.height, closeTo(55, .01));
            expect(field.left, closeTo(920, .01));
            expect(field.bottom, closeTo(674, 1));
            // Words first, then what can be done with them, then the reply.
            expect(
              tester.getRect(find.text('A short note.')).bottom,
              lessThanOrEqualTo(tester.getRect(glyph(KubusGlyph.like)).top),
            );
            expect(find.byType(KubusSquareTitle), findsNothing);
            expect(
              tester.getTopLeft(find.byTooltip('Save')).dy,
              closeTo(34, .01),
            );
            expect(
              tester.getTopLeft(find.byTooltip('More')).dy,
              closeTo(34, .01),
            );
          }

          for (final action in [
            KubusGlyph.like,
            KubusGlyph.comment,
            KubusGlyph.repost,
            KubusGlyph.share,
            if (size.width < 900) KubusGlyph.save,
          ]) {
            expect(
              tester.getRect(glyph(action)).bottom,
              lessThanOrEqualTo(field.top),
              reason: '$action stays above the reply field',
            );
          }

          expect(tester.takeException(), isNull);
        }
      }
      final media = find.byType(CommunityPostMediaCarousel);
      final image = tester.widget<Image>(
        find.descendant(of: media, matching: find.byType(Image)).first,
      );
      // On the desktop the words stand to the right of the picture.
      expect(image.alignment, AlignmentDirectional.centerEnd);
      expect(image.fit, BoxFit.contain);
      expect(
        tester
            .widget<ColoredBox>(
              find
                  .descendant(
                    of: media,
                    matching: find.byType(ColoredBox),
                  )
                  .first,
            )
            .color,
        KubusColorRoles.of(tester.element(media)).ground,
      );
    },
  );

  testWidgets('a desktop post scales its opening at 1024 with large text', (
    tester,
  ) async {
    await _pumpDetail(
      tester,
      captureKey: const ValueKey<String>('post-detail-capture'),
      size: const Size(1024, 1200),
      textScale: 2,
      withPicture: true,
    );

    final media = tester.getRect(find.byType(CommunityPostMediaCarousel));
    expect(media.left, closeTo(0, .01));
    expect(media.top, closeTo(0, .01));
    expect(media.width, lessThan(899));
    expect(tester.getRect(find.byType(TextField).last).left,
        greaterThan(media.right));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'post actions and controls use family glyphs on the reading edges',
    (tester) async {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: const Size(390, 1060),
      );

      Finder glyph(KubusGlyph value) => find.byWidgetPredicate(
            (widget) => widget is KubusIcon && widget.glyph == value,
          );
      final card = find.byType(CommunityPostCard);
      Finder inCard(KubusGlyph value) =>
          find.descendant(of: card, matching: glyph(value));
      for (final value in [
        KubusGlyph.like,
        KubusGlyph.comment,
        KubusGlyph.repost,
        KubusGlyph.share,
        KubusGlyph.save,
        KubusGlyph.more,
      ]) {
        expect(inCard(value), findsOneWidget, reason: '$value');
      }
      expect(glyph(KubusGlyph.chevron), findsOneWidget);

      final column = tester.getRect(card);
      expect(column.left, closeTo(21, .01));
      expect(column.right, closeTo(369, .01));
      expect(
        tester.getRect(inCard(KubusGlyph.like)).left,
        closeTo(column.left, .01),
      );
      expect(
        tester.getRect(inCard(KubusGlyph.save)).right,
        closeTo(column.right, .01),
      );
      expect(
        tester.getRect(glyph(KubusGlyph.chevron)).size,
        const Size(16, 16),
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [320.0, 900.0, 1080.0]) {
    testWidgets('Slovene post fits at width $width with enlarged text', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: Size(width, 844),
        locale: const Locale('sl'),
        textScale: width == 320 ? 2 : 1.6,
      );
      expect(find.byType(CommunityPostCard), findsOneWidget);
      if (width == 320) {
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PostDetailScreen)),
        )!;
        final heading = find.byWidgetPredicate(
          (widget) =>
              widget is KubusSquareTitle &&
              widget.title == l10n.postDetailRepliesTitle,
        );
        final count = find.text(l10n.commonCommentsCount(3));
        expect(heading, findsOneWidget);
        expect(tester.getRect(count).top,
            greaterThanOrEqualTo(tester.getRect(heading).bottom));
        // In Slovene the title and every reply button say the same word.
        expect(
            find.descendant(
              of: heading,
              matching: find.bySemanticsLabel(l10n.postDetailRepliesTitle),
            ),
            findsOneWidget);
        final card = find.byType(CommunityPostCard);
        Finder glyph(KubusGlyph value) => find.descendant(
              of: card,
              matching: find.byWidgetPredicate(
                (widget) => widget is KubusIcon && widget.glyph == value,
              ),
            );
        final countRects = <Rect>[];
        for (final (number, own, other) in [
          (
            '24',
            KubusGlyph.like,
            [KubusGlyph.comment, KubusGlyph.repost, KubusGlyph.share],
          ),
          (
            '3',
            KubusGlyph.comment,
            [KubusGlyph.like, KubusGlyph.repost, KubusGlyph.share],
          ),
          (
            '2',
            KubusGlyph.repost,
            [KubusGlyph.like, KubusGlyph.comment, KubusGlyph.share],
          ),
        ]) {
          final countRect = tester.getRect(
            find.descendant(of: card, matching: find.text(number)),
          );
          countRects.add(countRect);
          expect(
            countRect.overlaps(tester.getRect(glyph(own))),
            isFalse,
            reason: '$number stays clear of its own icon',
          );
          for (final icon in other) {
            expect(
              countRect.overlaps(tester.getRect(glyph(icon))),
              isFalse,
              reason: '$number does not overlap $icon',
            );
          }
        }
        for (var index = 0; index < countRects.length; index++) {
          for (var other = index + 1; other < countRects.length; other++) {
            expect(countRects[index].overlaps(countRects[other]), isFalse);
          }
        }
      }
      if (width >= 900) {
        final card = tester.getRect(find.byType(CommunityPostCard));
        final field = tester.getRect(find.byType(TextField).last);
        // From the desktop grid on, the card itself is the reading column.
        expect(field.left, closeTo(card.left + (width < 1024 ? 345 : 0), 1));
        expect(field.right, lessThanOrEqualTo(card.right));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'an open desktop panel leaves the post one narrow reading column',
    (tester) async {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: const Size(900, 844),
        panelWidth: 486,
      );
      expect(
        tester
            .widget<CommunityPostCard>(find.byType(CommunityPostCard))
            .desktopPostDetail,
        isFalse,
      );
      expect(find.text('Post'), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(
        tester.getRect(find.byType(TextField).last).width,
        greaterThan(300),
      );
    },
  );

  testWidgets('comment sort orders roots while nested replies stay attached', (
    tester,
  ) async {
    await _pumpDetail(
      tester,
      captureKey: const ValueKey<String>('post-detail-capture'),
      size: const Size(390, 1060),
    );
    expect(find.text('Latest root'), findsOneWidget);
    expect(find.text('Nested under old'), findsOneWidget);

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Latest root'), lessThan(top('Old root')));
    expect(top('Nested under old'), greaterThan(top('Old root')));
    final newest = tester.getRect(find.text('Newest').first);
    final arrow = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.chevron,
      ),
    );
    expect(arrow.left - newest.right, closeTo(8, .01));

    final replyName = tester.getRect(find.text('Maja'));
    final replyTime = tester.getRect(find.text('1w ago'));
    final replyContent = tester.getRect(find.text('Nested under old'));
    final replyTimeStyle = tester.widget<Text>(find.text('1w ago')).style;
    expect(replyTimeStyle?.fontSize, 15);
    expect(
        replyTimeStyle?.color,
        KubusColorRoles.of(tester.element(find.text('1w ago')))
            .foregroundMuted);
    expect(replyTime.left, greaterThan(replyName.left));
    expect((replyTime.center.dy - replyName.center.dy).abs(), lessThan(2));
    expect(replyContent.left, closeTo(replyName.left, .01));

    await tester.tap(find.text('Newest').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oldest').last);
    await tester.pumpAndSettle();
    expect(top('Old root'), lessThan(top('Latest root')));
    expect(top('Nested under old'), greaterThan(top('Old root')));
    expect(top('Nested under old'), lessThan(top('Latest root')));
  });
}
