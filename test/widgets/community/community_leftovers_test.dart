// The community's leftovers in the family look: the subject picker (what is
// linked stands on top, a failed list says so once), the comments under a post
// and the video parts. With KUBUS_RUN_VISUAL_QA=1 it also writes frames to
// output/qa/community-leftovers/.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_subject.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_comment_row.dart';
import 'package:art_kubus/widgets/community/community_inline_comments.dart';
import 'package:art_kubus/widgets/community/community_subject_picker.dart';
import 'package:art_kubus/widgets/community/community_video_controls.dart';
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

final _frames = Platform.environment['KUBUS_RUN_VISUAL_QA'] == '1';
const _out = 'output/qa/community-leftovers';
final _boundary = GlobalKey();

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _shoot(WidgetTester tester, String name) async {
  if (!_frames) return;
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  Directory(_out).createSync(recursive: true);
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void _serve(bool Function() failing) {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  SharedPreferences.setMockInitialValues(<String, Object>{});
  BackendApiService().resetCredentialStoreForTesting();
  BackendApiService().setHttpClient(MockClient((request) async {
    if (failing()) return http.Response('{"success":false}', 500);
    final data = switch (request.url.path) {
      '/api/exhibitions' => {
          'exhibitions': [
            for (final title in ['Open rooms', 'Water lines', 'Night walk'])
              {
                'id': title,
                'title': title,
                'status': 'published',
                'locationName': 'Cukrarna',
              },
          ],
        },
      _ => <Object?>[
          for (final (id, name, words) in [
            ('a', 'Luka Zupan', 'The last light changes the whole room.'),
            ('b', 'Tina Hribar', 'It is worth waiting for that light.'),
          ])
            {
              'id': id,
              'postId': 'post',
              'authorId': id,
              'authorName': name,
              'content': words,
              'createdAt': '2026-12-12T12:05:00.000Z',
            },
        ],
    };
    return http.Response(jsonEncode({'success': true, 'data': data}), 200);
  }));
}

/// Pumps [child] and returns the render errors, restoring the error handler so
/// a failing expectation reports instead of hanging.
Future<List<String>> _pump(
  WidgetTester tester,
  Widget child, {
  required Size size,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) async {
  if (_frames) await tester.runAsync(QaFontLoader.ensureLoaded);
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    size: size,
    locale: locale,
    brightness: brightness,
    textScale: textScale,
    builder: (context, app) => RepaintBoundary(
      key: _boundary,
      child: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: app!,
      ),
    ),
  );
  FlutterError.onError = handler;
  return errors;
}

void main() {
  tearDown(() => BackendApiService().setHttpClient(createPlatformHttpClient()));

  const linked = CommunitySubjectPreview(
    ref: CommunitySubjectRef(type: 'exhibition', id: 'x'),
    title: 'Rooms for listening',
    subtitle: 'Cukrarna',
  );

  Widget opener(
    CommunitySubjectPreview? current,
    void Function(CommunitySubjectSelection?) done,
  ) =>
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => done(await CommunitySubjectPicker.pick(
              context,
              initialType: 'exhibition',
              current: current,
            )),
            child: const Text('pick'),
          ),
        ),
      );

  for (final (size, locale, scale) in const [
    (Size(390, 844), 'en', 1.0),
    (Size(390, 844), 'sl', 1.3),
    (Size(1440, 900), 'en', 1.0),
    (Size(1440, 900), 'sl', 1.3),
  ]) {
    testWidgets(
        'picker ${size.width.toInt()} $locale $scale: the linked subject stands '
        'on top and Remove takes it off', (tester) async {
      _serve(() => false);
      CommunitySubjectSelection? result;
      final errors = await _pump(
        tester,
        opener(linked, (value) => result = value),
        size: size,
        locale: Locale(locale),
        textScale: scale,
      );
      final l10n = lookupAppLocalizations(Locale(locale));
      await tester.tap(find.text('pick'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(errors, isEmpty);
      expect(find.text(l10n.communitySubjectSelectTitle), findsOneWidget);
      expect(find.text('Rooms for listening'), findsOneWidget);
      expect(find.text('Open rooms'), findsOneWidget);
      await _shoot(tester, 'picker-${size.width.toInt()}-$locale');
      await tester.tap(find.text(l10n.commonRemove));
      await _settle(tester);
      expect(result?.cleared, isTrue);
    });
  }

  testWidgets('a list that failed says so once and is read again on Retry',
      (tester) async {
    var failing = true;
    _serve(() => failing);
    final errors =
        await _pump(tester, opener(null, (_) {}), size: const Size(390, 844));
    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.text('pick'));
    await _settle(tester);
    expect(errors, isEmpty);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.communitySubjectPickerEmptyExhibition), findsNothing);
    await _shoot(tester, 'picker-390-failed');
    failing = false;
    await tester.tap(find.text(l10n.commonRetry));
    await _settle(tester);
    expect(find.text('Open rooms'), findsOneWidget);
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
  });

  for (final (size, brightness) in const [
    (Size(390, 844), Brightness.light),
    (Size(1440, 900), Brightness.dark),
  ]) {
    testWidgets('comments under a post ${size.width.toInt()}', (tester) async {
      _serve(() => false);
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final post = CommunityPost(
        id: 'post',
        authorId: 'author',
        authorName: 'Maja',
        content: 'Words',
        timestamp: DateTime(2026, 12, 12),
      );
      String? replied;
      final errors = await _pump(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(21),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 560,
                child: CommunityInlineComments(
                  post: post,
                  controller: controller,
                  replyTargetId: 'a',
                  onSubmit: () {},
                  onReply: (comment) => replied = comment.id,
                  onCancelReply: () {},
                  onLikeChanged: () {},
                ),
              ),
            ),
          ),
        ),
        size: size,
        brightness: brightness,
      );
      final context =
          tester.element(find.byType(CommunityInlineComments).first);
      await context.read<CommunityCommentsProvider>().loadComments('post');
      await _settle(tester);
      expect(errors, isEmpty);
      final l10n = lookupAppLocalizations(const Locale('en'));
      // As on the post's own page: when it was said, and a count only once
      // somebody likes it.
      expect(
          find.text(KubusDateFormat.relative(
              l10n, DateTime.parse('2026-12-12T12:05:00.000Z'))),
          findsNWidgets(2));
      expect(find.text('0'), findsNothing);
      await tester.tap(find.text(l10n.commonReply).last);
      expect(replied, 'b');
      await _shoot(tester, 'comments-${size.width.toInt()}');
    });
  }

  testWidgets('a guest who likes a comment is asked for an account',
      (tester) async {
    _serve(() => false);
    BackendApiService().setAuthTokenForTesting(null);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final post = CommunityPost(
      id: 'post',
      authorId: 'author',
      authorName: 'Maja',
      content: 'Words',
      timestamp: DateTime(2026, 12, 12),
    );
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final (child, like) in <(Widget, Finder)>[
      (
        Scaffold(
          body: SingleChildScrollView(
            child: CommunityInlineComments(
              post: post,
              controller: controller,
              replyTargetId: null,
              onSubmit: () {},
              onReply: (_) {},
              onCancelReply: () {},
              onLikeChanged: () {},
            ),
          ),
        ),
        find.byKey(const ValueKey<String>('inline_comment_like_a')),
      ),
      (
        PostDetailScreen(key: UniqueKey(), post: post),
        find.descendant(
          of: find.byType(CommunityCommentRow).first,
          matching: find.byWidgetPredicate((w) =>
              w is KubusIcon &&
              (w.glyph == KubusGlyph.heart(true) ||
                  w.glyph == KubusGlyph.heart(false))),
        ),
      ),
    ]) {
      final errors = await _pump(tester, child, size: const Size(1440, 1400));
      final context = tester.element(find.byType(Scaffold).first);
      final comments = context.read<CommunityCommentsProvider>();
      await comments.loadComments('post');
      await _settle(tester);
      final comment = comments.commentById('post', 'a')!;
      final before = (comment.isLiked, comment.likeCount);
      await tester.tap(like);
      await _settle(tester);
      expect(find.text(l10n.workSignInForLike), findsOneWidget);
      expect((comment.isLiked, comment.likeCount), before);
      await tester.tap(find.text('Not now'));
      await _settle(tester);
      expect(
          find.text(l10n.postDetailUpdateCommentLikeFailedToast), findsNothing);
      expect(errors, isEmpty);
    }
  });

  testWidgets('the video parts are square', (tester) async {
    _serve(() => false);
    var retried = 0;
    final errors = await _pump(
      tester,
      Scaffold(
        body: Column(
          children: [
            CommunityVideoErrorBlock(onRetry: () => retried++),
            const CommunityVideoBusyIndicator(),
            const SizedBox(height: 21),
            CommunityVideoLargeButton(
              icon: Icons.play_arrow_rounded,
              tooltip: 'Play',
              onPressed: () {},
            ),
            const SizedBox(height: 21),
            SizedBox(
              width: 300,
              child: CommunityMediaSlider(
                value: 0.4,
                buffered: 0.7,
                enabled: true,
                semanticLabel: 'Time',
                semanticValue: '40%',
                semanticIncreased: '45%',
                semanticDecreased: '35%',
                onSeek: (_) {},
                onNudge: (_, __) {},
              ),
            ),
          ],
        ),
      ),
      size: const Size(390, 520),
    );
    expect(errors, isEmpty);
    await _shoot(tester, 'video-parts-390');
    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.text(l10n.communityMediaVideoRetry));
    expect(retried, 1);
  });
}
