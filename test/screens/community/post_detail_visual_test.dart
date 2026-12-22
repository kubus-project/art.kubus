import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

const _postId = 'post-visual-1';
final _created = DateTime.utc(2026, 12, 12, 12);

CommunityPost _post() => CommunityPost(
      id: _postId,
      authorName: 'Ana Kos',
      authorUsername: 'ana.kos',
      content:
          'The room changed when the afternoon light reached the last wall. '
          'I stayed long enough to see it happen twice.',
      timestamp: _created,
      commentCount: 3,
      likeCount: 24,
      shareCount: 2,
      subjectType: 'artwork',
      subjectId: 'art-sample',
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

void _mockComments() {
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.url.path == '/api/community/posts/$_postId/comments') {
      return http.Response(
        '{"success":true,"comments":['
        '{"id":"root-old","authorName":"Luka","content":"Old root",'
        '"createdAt":"2026-12-11T09:00:00.000Z"},'
        '{"id":"reply-old","parentCommentId":"root-old",'
        '"authorName":"Maja","content":"Nested under old",'
        '"createdAt":"2026-12-11T09:30:00.000Z"},'
        '{"id":"root-new","authorName":"Nika","content":"Latest root",'
        '"createdAt":"2026-12-12T10:00:00.000Z"}]}',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.Response('{"success":false}', 404);
  }));
}

Future<void> _pumpDetail(
  WidgetTester tester, {
  required Key captureKey,
  required Size size,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  double? panelWidth,
}) async {
  _mockComments();
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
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
                      child: _shell(PostDetailScreen(post: _post()))))
              : size.width >= 900
                  ? _shell(PostDetailScreen(post: _post()))
                  : PostDetailScreen(post: _post()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  FlutterError.onError = previous;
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
    File('${directory.path}/$filename.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final desktop in [false, true]) {
    final size = desktop ? const Size(1440, 1212) : const Size(390, 1060);
    final device = desktop ? 'desktop' : 'phone';
    for (final dark in [false, true]) {
      final language = dark ? 'sl' : 'en';
      final theme = dark ? 'dark' : 'light';
      testWidgets('$device post and replies in $language $theme',
          (tester) async {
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
                (w) => w is KubusSquareTitle && w.title == replies),
            findsOneWidget);
        expect(find.text('Latest root'), findsOneWidget);
        final post = tester.getRect(find.byType(CommunityPostCard));
        final comments = tester.getRect(find.text('Old root'));
        if (desktop) {
          expect(post.width, greaterThan(1100));
          expect(comments.left, greaterThan(post.left + 300));
        }
        expect(post.top, lessThan(200));
        expect(comments.top, greaterThan(post.top));
        expect(comments.top, lessThan(size.height - 65));
        await _capture(tester, 'post-replies-$device-$language-$theme');
      });
    }
  }

  for (final width in [320.0, 900.0, 1080.0]) {
    testWidgets('Slovene post fits at width $width with enlarged text',
        (tester) async {
      await _pumpDetail(
        tester,
        captureKey: const ValueKey<String>('post-detail-capture'),
        size: Size(width, 844),
        locale: const Locale('sl'),
        textScale: 1.6,
      );
      expect(find.byType(CommunityPostCard), findsOneWidget);
      if (width >= 900) {
        final card = tester.getRect(find.byType(CommunityPostCard));
        final field = tester.getRect(find.byType(TextField).last);
        expect(field.left, closeTo(card.left + 345 + KubusSpacing.md, 1));
        expect(field.right, lessThanOrEqualTo(card.right));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an open desktop panel leaves the post one narrow reading column',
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
        isFalse);
    expect(find.text('Post'), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(tester.getRect(find.byType(TextField).last).width, greaterThan(300));
  });

  testWidgets('comment sort orders roots while nested replies stay attached',
      (tester) async {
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

    await tester.tap(find.text('Newest').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oldest').last);
    await tester.pumpAndSettle();
    expect(top('Old root'), lessThan(top('Latest root')));
    expect(top('Nested under old'), greaterThan(top('Old root')));
    expect(top('Nested under old'), lessThan(top('Latest root')));
  });
}
