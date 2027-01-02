import 'dart:ui' show Tristate;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_subject.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/common/kubus_focus_ring.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/community/community_video_autoplay.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:flutter/gestures.dart';
import 'package:art_kubus/widgets/common/kubus_flat_tap.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/drawn_text.dart';
import '../../support/semantics_tree.dart';

const _longText =
    'The light finally reached the far wall at six. Worth the wait. '
    'We walked the whole riverside twice, once with the camera and once '
    'without it, and the second walk showed more. A long caption keeps its '
    'first lines and offers the rest, so the picture above it stays in view '
    'while the words stay one tap away, in both languages and at every text '
    'size the phone allows, without a box around any of it.';

CommunityPost _post({
  String id = 'post-1',
  String content = 'A mural on the riverside wall.',
  List<String> media = const [],
  String? type,
  CommunityPost? original,
  CommunityLocation? location,
  List<String> tags = const [],
  List<CommunitySubjectRef> subjects = const [],
  int likes = 12,
  int comments = 3,
  int reposts = 2,
  String category = 'post',
  String username = 'ana',
}) =>
    CommunityPost(
      id: id,
      category: category,
      authorName: 'Ana Kos',
      authorUsername: username,
      content: content,
      mediaUrls: media,
      timestamp: DateTime.now().subtract(const Duration(hours: 2)),
      likeCount: likes,
      commentCount: comments,
      shareCount: reposts,
      postType: type,
      originalPost: original,
      originalPostId: original?.id,
      location: location,
      tags: tags,
      subjects: subjects,
    );

Finder _networkImageEndingIn(Finder within, String urlSuffix) =>
    find.descendant(
      of: within,
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Image) return false;
        final provider = widget.image;
        return provider is NetworkImage && provider.url.endsWith(urlSuffix);
      }, description: 'Image backed by NetworkImage ending in $urlSuffix'),
    );

Finder _glyphIn(Finder within, KubusGlyph glyph) => find.descendant(
      of: within,
      matching: find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == glyph,
        description: 'KubusGlyph.$glyph',
      ),
    );

/// The desktop shell around a surface, as the desktop app hosts every screen.
Widget _desktopShell(Widget child) => DesktopShellScope(
      pushScreen: (_) {},
      popScreen: () {},
      navigateToRoute: (_) {},
      openNotifications: () {},
      openFunctionsPanel: (_, {Widget? content}) {},
      setFunctionsPanelContent: (_) {},
      closeFunctionsPanel: () {},
      canPop: false,
      child: child,
    );

class _Calls {
  final List<String> log = <String>[];
}

Future<_Calls> _pump(
  WidgetTester tester,
  CommunityPost post, {
  Size size = const Size(390, 844),
  double textScale = 1,
  Locale locale = const Locale('en'),
  KubusColorRoles roles = KubusColorRoles.light,
  Brightness brightness = Brightness.light,
  bool reducedMotion = false,
  bool flatPostDetail = false,
  bool profileRow = false,
}) async {
  final calls = _Calls();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  CommunityVideoAutoplay.enabledOverride = false;
  addTearDown(() => CommunityVideoAutoplay.enabledOverride = null);
  await tester.pumpWidget(
    ChangeNotifierProvider<CommunitySubjectProvider>(
      create: (_) => CommunitySubjectProvider(),
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData(brightness: brightness, extensions: [roles]),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            // The Feed's 21 px gutter, less the room the action row reaches
            // into.
            padding: const EdgeInsets.only(
              left: 21 - CommunityPostCard.flatActionReach,
              right: 21,
            ),
            child: CommunityPostCard(
              post: post,
              accentColor: roles.active,
              flatFeed: true,
              flatPostDetail: flatPostDetail,
              profileRow: profileRow,
              onOpenPostDetail: (p) => calls.log.add('detail:${p.id}'),
              onOpenProfileIdentity: (i) => calls.log.add('profile:${i.label}'),
              onToggleLike: () => calls.log.add('like'),
              onOpenComments: () => calls.log.add('comments'),
              onRepost: () => calls.log.add('repost'),
              onShare: () => calls.log.add('share'),
              onToggleBookmark: () => calls.log.add('save'),
              onMoreOptions: () => calls.log.add('menu'),
              onShowLikes: () => calls.log.add('likes'),
              onShowReposts: () => calls.log.add('reposts'),
              onTagTap: (t) => calls.log.add('tag:$t'),
              onMentionTap: (m) => calls.log.add('mention:$m'),
              onOpenLocation: (l) => calls.log.add('place:${l.name}'),
              onOpenSubject: (s) => calls.log.add('subject:${s.ref.id}'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return calls;
}

Finder get _card => find.byType(CommunityPostCard);

/// The card draws no box: no decorated surface with both a border and
/// rounded corners (the old bordered card), outside tag tokens.
void _expectNoBorderedCard(WidgetTester tester) {
  final boxes = tester.widgetList<DecoratedBox>(
    find.descendant(of: _card, matching: find.byType(DecoratedBox)),
  );
  for (final box in boxes) {
    final decoration = box.decoration;
    if (decoration is! BoxDecoration) continue;
    expect(
      decoration.border != null && decoration.borderRadius != null,
      isFalse,
      reason: 'no rounded bordered card in the flat Feed',
    );
    expect(decoration.gradient, isNull);
  }
}

void _expectFiveActions(WidgetTester tester) {
  for (final glyph in <KubusGlyph>[
    KubusGlyph.like,
    KubusGlyph.comment,
    KubusGlyph.repost,
    KubusGlyph.share,
    KubusGlyph.save,
  ]) {
    expect(
      _glyphIn(_card, glyph),
      findsOneWidget,
      reason: '$glyph',
    );
  }
}

/// Contract 4.2: no text below 15 px. Every paragraph under [scope], icons and
/// avatar initials aside, has a size of 15 or more as it is drawn.
void _expectTextAtLeast15(WidgetTester tester, Finder scope) {
  var checked = 0;
  for (final element in find
      .descendant(of: scope, matching: find.byType(RichText))
      .evaluate()) {
    if (element.findAncestorWidgetOfExactType<Icon>() != null ||
        element.findAncestorWidgetOfExactType<AvatarWidget>() != null) {
      continue;
    }
    final text = (element.renderObject! as RenderParagraph).text;
    expect(
      text.style?.fontSize,
      greaterThanOrEqualTo(15),
      reason: '"${text.toPlainText()}"',
    );
    checked++;
  }
  expect(checked, greaterThan(0));
}

/// Contract 12: nothing under [scope] has a rounded corner, a circle or (for
/// 3.5) a border.
void _expectNoRadiusOrBorder(WidgetTester tester, Finder scope) {
  Finder within(Type type) =>
      find.descendant(of: scope, matching: find.byType(type));
  for (final clip in tester.widgetList<ClipRRect>(within(ClipRRect))) {
    expect(clip.borderRadius, BorderRadius.zero);
  }
  expect(within(ClipOval), findsNothing);
  for (final box in tester.widgetList<DecoratedBox>(within(DecoratedBox))) {
    final decoration = box.decoration;
    if (decoration is! BoxDecoration) continue;
    expect(decoration.shape, BoxShape.rectangle);
    expect(
      decoration.borderRadius ?? BorderRadius.zero,
      BorderRadius.zero,
      reason: '$decoration',
    );
    expect(decoration.border, isNull, reason: '$decoration');
  }
  for (final ink in tester.widgetList<InkWell>(within(InkWell))) {
    expect(ink.borderRadius ?? BorderRadius.zero, BorderRadius.zero);
  }
  for (final material in tester.widgetList<Material>(within(Material))) {
    final shape = material.shape;
    expect(shape, isNot(isA<CircleBorder>()));
    if (shape is RoundedRectangleBorder) {
      expect(shape.borderRadius, BorderRadius.zero, reason: '$material');
    }
  }
}

/// Contract 12: squares have no radius, avatars included. The avatar draws
/// its corner from [AvatarWidget.cornerRadiusFactor]; nothing inside it may
/// round a corner either.
void expectSquareAvatar(WidgetTester tester, Finder avatar) {
  final shape = find.descendant(
    of: avatar,
    matching: find.byType(AvatarWidget),
  );
  expect(shape, findsOneWidget);
  expect(tester.widget<AvatarWidget>(shape).cornerRadiusFactor, 0);
  for (final clip in tester.widgetList<ClipRRect>(
    find.descendant(of: avatar, matching: find.byType(ClipRRect)),
  )) {
    expect(clip.borderRadius, BorderRadius.zero);
  }
  for (final box in tester.widgetList<DecoratedBox>(
    find.descendant(of: avatar, matching: find.byType(DecoratedBox)),
  )) {
    final decoration = box.decoration;
    if (decoration is BoxDecoration) {
      expect(decoration.shape, BoxShape.rectangle);
      expect(decoration.borderRadius ?? BorderRadius.zero, BorderRadius.zero);
    }
  }
}

void main() {
  for (final profileRow in <bool>[false, true]) {
    testWidgets('a short caption has 44 px of press room (profile=$profileRow)',
        (tester) async {
      final calls = await _pump(
        tester,
        _post(content: 'A short caption.'),
        profileRow: profileRow,
      );
      final caption = find.text('A short caption.');
      final tap = find.ancestor(of: caption, matching: find.byType(InkWell));
      expect(tap, findsOneWidget);
      final rect = tester.getRect(tap);
      expect(rect.height, greaterThanOrEqualTo(44), reason: 'short caption');
      expect(tester.getRect(caption).center.dy, closeTo(rect.center.dy, 1),
          reason: 'short caption sits in the middle of its press area');

      await tester.tapAt(Offset(rect.center.dx, rect.top + 1));
      await tester.pump();
      await tester.tapAt(Offset(rect.center.dx, rect.bottom - 1));
      await tester.pump();
      await tester.tap(_glyphIn(_card, KubusGlyph.like));
      await tester.pump();
      expect(calls.log, <String>['detail:post-1', 'detail:post-1', 'like']);
    });
  }

  testWidgets('detail caption and photograph do not open the same post',
      (tester) async {
    final calls = await _pump(
      tester,
      _post(
        content: 'A caption in the post detail.',
        media: const ['https://example.test/uploads/detail.jpg'],
      ),
      flatPostDetail: true,
    );

    await tester.tap(find.text('A caption in the post detail.'));
    await tester.pump();
    expect(calls.log, isEmpty);

    await tester.tap(find.byType(PageView));
    await tester.pump();
    expect(calls.log, isEmpty);
  });

  group('the flat Feed post', () {
    testWidgets('the author avatar is a square, not a rounded square', (
      tester,
    ) async {
      await _pump(tester, _post());
      expectSquareAvatar(
        tester,
        find.descendant(of: _card, matching: find.byType(KubusIdentityAvatar)),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('text post: words lead, then the flat action row', (
      tester,
    ) async {
      await _pump(tester, _post());
      expect(find.text('Ana Kos'), findsOneWidget);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget);
      _expectFiveActions(tester);
      _expectNoBorderedCard(tester);
      // Words first, the action row under them.
      expect(
        tester.getTopLeft(find.text('A mural on the riverside wall.')).dy,
        lessThan(
          tester
              .getTopLeft(
                find.descendant(
                  of: _card,
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is KubusIcon && widget.glyph == KubusGlyph.like,
                  ),
                ),
              )
              .dy,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('long text collapses to a preview and expands', (tester) async {
      await _pump(tester, _post(content: _longText));
      final l10n = AppLocalizations.of(tester.element(_card))!;
      expect(find.text(l10n.communityPostShowMore), findsOneWidget);
      // "Show more" is a control of its own: a square link in the active
      // colour at 15 px with a 48 px target.
      final more = find.widgetWithText(TextButton, l10n.communityPostShowMore);
      expect(tester.getSize(more).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(more).width, greaterThanOrEqualTo(48));
      final moreStyle = tester.widget<TextButton>(more).style!;
      expect(
        moreStyle.foregroundColor!.resolve(<WidgetState>{}),
        KubusColorRoles.light.active,
      );
      expect(
        moreStyle.shape!.resolve(<WidgetState>{}),
        const RoundedRectangleBorder(),
      );
      final moreText = tester.widget<Text>(
        find.text(l10n.communityPostShowMore),
      );
      expect(moreText.style!.fontSize, 15);
      expect(moreText.style!.color, KubusColorRoles.light.active);
      await tester.tap(find.text(l10n.communityPostShowMore));
      await tester.pump();
      expect(find.text(l10n.communityPostShowLess), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('photo post: full-width square media, then actions, caption', (
      tester,
    ) async {
      await _pump(
        tester,
        _post(media: const ['https://example.test/uploads/a.jpg']),
      );
      final media = find.byType(CommunityPostMediaCarousel);
      expect(media, findsOneWidget);
      // The column is the screen minus the 21 px gutter on each side.
      expect(tester.getSize(media).width, 390 - 42);
      final clips = tester.widgetList<ClipRRect>(
        find.descendant(of: media, matching: find.byType(ClipRRect)),
      );
      expect(clips.first.borderRadius, BorderRadius.zero);
      final mediaBottom = tester.getBottomLeft(media).dy;
      final likeTop = tester
          .getTopLeft(
            find.descendant(
              of: _card,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is KubusIcon && widget.glyph == KubusGlyph.like,
              ),
            ),
          )
          .dy;
      final captionTop =
          tester.getTopLeft(find.text('A mural on the riverside wall.')).dy;
      expect(mediaBottom, lessThanOrEqualTo(likeTop));
      expect(likeTop, lessThan(captionTop));
      _expectFiveActions(tester);
      _expectNoBorderedCard(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at 390 px like, comment, repost, share and save are one row', (
      tester,
    ) async {
      await _pump(
        tester,
        _post(
          media: const ['https://example.test/uploads/a.jpg'],
          likes: 24,
          comments: 3,
          reposts: 2,
        ),
      );
      double rowOf(KubusGlyph glyph) =>
          tester.getCenter(_glyphIn(_card, glyph)).dy;
      final row = rowOf(KubusGlyph.like);
      for (final glyph in <KubusGlyph>[
        KubusGlyph.comment,
        KubusGlyph.repost,
        KubusGlyph.share,
        KubusGlyph.save,
      ]) {
        expect(rowOf(glyph), closeTo(row, 0.5), reason: '$glyph');
      }
      // Share follows repost; save keeps the right edge.
      Offset centreOf(KubusGlyph glyph) =>
          tester.getCenter(_glyphIn(_card, glyph));
      expect(
        centreOf(KubusGlyph.share).dx,
        greaterThan(centreOf(KubusGlyph.repost).dx),
      );
      expect(
        centreOf(KubusGlyph.save).dx,
        greaterThan(centreOf(KubusGlyph.share).dx),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('every control of the row and the post menu are square', (
      tester,
    ) async {
      await _pump(tester, _post());
      for (final glyph in <KubusGlyph>[
        KubusGlyph.like,
        KubusGlyph.comment,
        KubusGlyph.repost,
        KubusGlyph.share,
        KubusGlyph.save,
      ]) {
        final icon = _glyphIn(_card, glyph);
        expect(
          tester
              .widget<InkWell>(
                find.ancestor(of: icon, matching: find.byType(InkWell)).first,
              )
              .borderRadius,
          BorderRadius.zero,
          reason: '$glyph',
        );
        expect(
          tester
              .widget<KubusFocusRing>(
                find
                    .ancestor(of: icon, matching: find.byType(KubusFocusRing))
                    .first,
              )
              .borderRadius,
          BorderRadius.zero,
          reason: '$glyph',
        );
      }
      final menu = tester.widget<IconButton>(
        find
            .ancestor(
              of: _glyphIn(_card, KubusGlyph.more),
              matching: find.byType(IconButton),
            )
            .first,
      );
      expect(
        menu.style?.shape?.resolve(<WidgetState>{}),
        const RoundedRectangleBorder(),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'at 320 px a share that does not fit starts the next line at the '
      'left, not alone in the middle',
      (tester) async {
        await _pump(
          tester,
          _post(
            media: const ['https://example.test/uploads/a.jpg'],
            likes: 24,
            comments: 3,
            reposts: 2,
          ),
          size: const Size(320, 844),
        );
        final like = tester.getRect(
          find.descendant(
            of: _card,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is KubusIcon && widget.glyph == KubusGlyph.like,
            ),
          ),
        );
        final share = tester.getRect(
          find.descendant(
            of: _card,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is KubusIcon && widget.glyph == KubusGlyph.share,
            ),
          ),
        );
        final repost = tester.getRect(
          _glyphIn(_card, KubusGlyph.repost),
        );
        if ((share.center.dy - repost.center.dy).abs() < 0.5) {
          // On the repost's line, right after it.
          expect(share.left, greaterThan(repost.right));
        } else {
          // Wrapped alone: it starts the line, where the like starts its own.
          expect(share.left, closeTo(like.left, 0.5));
        }
        // Save stays on the first line, level with the like.
        final save = tester.getRect(
          find.descendant(
            of: _card,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is KubusIcon && widget.glyph == KubusGlyph.save,
            ),
          ),
        );
        expect(save.center.dy, closeTo(like.center.dy, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('several photos follow the rollout flag', (tester) async {
      final multiMediaEnabled = AppConfig.enableCommunityMultiMedia;
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _post(
          media: const [
            'https://example.test/uploads/a.jpg',
            'https://example.test/uploads/b.jpg',
            'https://example.test/uploads/c.jpg',
          ],
        ),
      );
      final carousel = find.byType(CommunityPostMediaCarousel);
      final l10n = AppLocalizations.of(tester.element(_card))!;
      final position = l10n.communityMediaCarouselPosition(
        1,
        multiMediaEnabled ? 3 : 1,
      );
      expect(spokenNode(tester, position).flagsCollection.isButton, isTrue);
      if (multiMediaEnabled) {
        expect(find.text('1 / 3'), findsOneWidget);
        // The position tag, the marks and the hidden arrows are square, and
        // the tag reads at the Feed's smallest size.
        _expectTextAtLeast15(tester, carousel);
      } else {
        // With the rollout off, only the first stored image remains. A
        // one-item stage has no position tag to size or display.
        expect(find.text('1 / 3'), findsNothing);
        expect(find.text('+2'), findsNothing);
        expect(find.byTooltip(l10n.communityMediaNext), findsNothing);
        expect(find.byTooltip(l10n.communityMediaPrevious), findsNothing);
      }
      _expectNoRadiusOrBorder(tester, carousel);
      // A picture that is still loading shows square tiles in the active role.
      final image = tester.widget<Image>(
        find.descendant(of: carousel, matching: find.byType(Image)).first,
      );
      expect((image.image as NetworkImage).url, endsWith('/a.jpg'));
      final waiting = image.loadingBuilder!(
        tester.element(carousel),
        const SizedBox(),
        const ImageChunkEvent(cumulativeBytesLoaded: 1, expectedTotalBytes: 4),
      );
      final tiles = (waiting as Center).child! as InlineLoading;
      expect(tiles.borderRadius, BorderRadius.zero);
      expect(tiles.shape, isNot(BoxShape.circle));
      expect(tiles.color, KubusColorRoles.light.active);
      expect(tiles.progress, 0.25);
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      if (multiMediaEnabled) {
        expect(find.text('2 / 3'), findsOneWidget);
        expect(_networkImageEndingIn(carousel, '/b.jpg'), findsOneWidget);
      } else {
        expect(find.text('2 / 3'), findsNothing);
        expect(
          tester.widget<PageView>(find.byType(PageView)).controller!.page,
          0,
          reason: 'the single visible image has no next page',
        );
      }
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('video post shows its play control', (tester) async {
      await _pump(
        tester,
        _post(media: const ['https://example.test/uploads/clip.mp4']),
      );
      final l10n = AppLocalizations.of(tester.element(_card))!;
      expect(find.byTooltip(l10n.communityMediaVideoPlay), findsOneWidget);
      _expectFiveActions(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a post whose media cannot load still reads sanely', (
      tester,
    ) async {
      // flutter test answers every image request with status 400.
      await _pump(
        tester,
        _post(media: const ['https://example.test/uploads/missing.jpg']),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ana Kos'), findsOneWidget);
      expect(find.text('A mural on the riverside wall.'), findsOneWidget);
      _expectFiveActions(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a post with no words and no media keeps header and actions', (
      tester,
    ) async {
      await _pump(tester, _post(content: ''));
      expect(find.text('Ana Kos'), findsOneWidget);
      _expectFiveActions(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('repost: the note, the quoted post, then the actions', (
      tester,
    ) async {
      final multiMediaEnabled = AppConfig.enableCommunityMultiMedia;
      final semantics = tester.ensureSemantics();
      final original = _post(
        id: 'orig-1',
        content: 'The first mural of the season.',
        media: const [
          'https://example.test/uploads/a.jpg',
          'https://example.test/uploads/b.jpg',
          'https://example.test/uploads/c.jpg',
        ],
      );
      final calls = await _pump(
        tester,
        _post(
          id: 'repost-1',
          content: 'Look at this one',
          type: 'repost',
          original: original,
        ),
      );
      expect(find.text('Look at this one'), findsOneWidget);
      expect(find.text('The first mural of the season.'), findsOneWidget);
      _expectFiveActions(tester);
      // The quote is flat too: no rule, box or radius, a square avatar, every
      // line at 15 px or more, set apart by its indent.
      final quote = find.byKey(const ValueKey<String>('flat_quote_orig-1'));
      expect(quote, findsOneWidget);
      if (!multiMediaEnabled) {
        expect(_networkImageEndingIn(quote, '/a.jpg'), findsOneWidget);
      }
      _expectNoRadiusOrBorder(tester, quote);
      _expectTextAtLeast15(tester, quote);
      expectSquareAvatar(
        tester,
        find.descendant(of: quote, matching: find.byType(KubusIdentityAvatar)),
      );
      expect(
        tester.getTopLeft(find.text('The first mural of the season.')).dx -
            tester.getTopLeft(find.text('Look at this one')).dx,
        21,
      );
      expect(
        find.descendant(of: quote, matching: find.text('+2')),
        multiMediaEnabled ? findsOneWidget : findsNothing,
        reason: multiMediaEnabled
            ? 'the quoted preview says how many more pictures there are'
            : 'the off configuration shows only the first picture',
      );
      final quotePosition = AppLocalizations.of(
        tester.element(_card),
      )!
          .communityMediaCarouselPosition(1, multiMediaEnabled ? 3 : 1);
      expect(
        spokenNode(tester, quotePosition).flagsCollection.isButton,
        isTrue,
      );
      // Its author is a 48 px target and opens the profile, with the time
      // under the name as in the post's own head, not beside it.
      final name = find.descendant(of: quote, matching: find.text('Ana Kos'));
      final author =
          find.ancestor(of: name, matching: find.byType(InkWell)).first;
      final when = find.descendant(
        of: author,
        matching: find.byKey(const ValueKey<String>('flat_post_context')),
      );
      expect(
        tester.getTopLeft(when).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(name).dy),
      );
      expect(tester.getSize(author).height, greaterThanOrEqualTo(48));
      await tester.tap(
        find.descendant(of: author, matching: find.text('Ana Kos')),
      );
      await tester.pump();
      expect(calls.log, contains('profile:Ana Kos'));
      await tester.tap(find.text('The first mural of the season.'));
      await tester.pump();
      expect(calls.log, contains('detail:orig-1'));
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets(
      'a screen reader gets the author, the words and the pictures as named '
      'buttons, and "more" says whether it is open',
      (tester) async {
        final multiMediaEnabled = AppConfig.enableCommunityMultiMedia;
        final semantics = tester.ensureSemantics();
        await _pump(
          tester,
          _post(
            id: 'repost-1',
            content: 'Look at this one',
            type: 'repost',
            original: CommunityPost(
              id: 'orig-1',
              authorName: 'Maja Novak',
              content: _longText,
              mediaUrls: const [
                'https://example.test/uploads/a.jpg',
                'https://example.test/uploads/b.jpg',
              ],
              timestamp: DateTime.now().subtract(const Duration(hours: 3)),
            ),
          ),
          size: const Size(390, 1600),
        );
        final l10n = AppLocalizations.of(tester.element(_card))!;
        expectSpokenButton(tester, RegExp(r'^Ana Kos\n@ana'));
        expectSpokenButton(tester, RegExp(r'^Maja Novak\n'));
        expectSpokenButton(tester, 'Look at this one');
        final preview = spokenNode(
          tester,
          l10n.communityMediaCarouselPosition(1, multiMediaEnabled ? 2 : 1),
        );
        expect(preview.flagsCollection.isButton, isTrue);
        // The quote opens its post and expands nothing; "more" does.
        expect(
          expectSpokenButton(tester, _longText).flagsCollection.isExpanded,
          Tristate.none,
        );
        expect(
          expectSpokenButton(
            tester,
            l10n.communityPostShowMore,
          ).flagsCollection.isExpanded,
          Tristate.isFalse,
        );
        await tester.tap(find.text(l10n.communityPostShowMore));
        await tester.pump();
        expect(
          expectSpokenButton(
            tester,
            l10n.communityPostShowLess,
          ).flagsCollection.isExpanded,
          Tristate.isTrue,
        );
        expect(
          expectSpokenButton(tester, _longText).flagsCollection.isExpanded,
          Tristate.none,
        );
        expectNoUnnamedControl(tester);
        semantics.dispose();
      },
    );

    testWidgets('the keyboard opens a post from its words and its picture', (
      tester,
    ) async {
      final multiMediaEnabled = AppConfig.enableCommunityMultiMedia;
      final calls = await _pump(
        tester,
        _post(
          media: const [
            'https://example.test/uploads/a.jpg',
            'https://example.test/uploads/b.jpg',
          ],
        ),
        size: const Size(390, 1200),
      );
      Focus.of(
        tester.element(find.text('A mural on the riverside wall.')),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls.log, ['detail:post-1']);
      Focus.of(tester.element(find.byType(PageView))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls.log, ['detail:post-1', 'detail:post-1']);
      // The arrows still turn the pictures from there.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (multiMediaEnabled) {
        expect(find.text('2 / 2'), findsOneWidget);
        expect(
          _networkImageEndingIn(
            find.byType(CommunityPostMediaCarousel),
            '/b.jpg',
          ),
          findsOneWidget,
        );
      } else {
        expect(find.text('2 / 2'), findsNothing);
        expect(
          tester.widget<PageView>(find.byType(PageView)).controller!.page,
          0,
          reason: 'the picture remains keyboard-openable without a next page',
        );
      }
    });

    testWidgets(
      'a position without a name is its coordinates; half is nothing',
      (tester) async {
        await _pump(
          tester,
          _post(location: const CommunityLocation(lat: 46.05, lng: 14.51)),
        );
        final coordinates = find.text('46.0500, 14.5100');
        expect(coordinates, findsOneWidget);
        expect(drawnFamilies(tester, coordinates), {
          '46.0500, 14.5100': KubusTypography.structuralFamily,
        });
        for (final nowhere in const <CommunityLocation>[
          CommunityLocation(lat: 46.05),
          CommunityLocation(name: '', lat: 46.05),
        ]) {
          await _pump(tester, _post(location: nowhere));
          expect(tester.takeException(), isNull);
          expect(find.byIcon(Icons.location_on_outlined), findsNothing);
        }
      },
    );

    testWidgets('place, tag and linked work are plain lines you can open', (
      tester,
    ) async {
      final calls = await _pump(
        tester,
        _post(
          location: const CommunityLocation(
            name: 'Cukrarna',
            lat: 46.05,
            lng: 14.5,
          ),
          tags: const ['mural'],
          subjects: const [
            CommunitySubjectRef(
              type: 'artwork',
              id: 'art-9',
              title: 'Field of Light',
              subtitle: 'Maja Novak',
            ),
          ],
        ),
      );
      // The place leads the context line (the board's "at Cukrarna") and
      // keeps its own line, the one that opens the map.
      expect(find.text('Cukrarna'), findsOneWidget);
      await tester.tap(find.textContaining('Field of Light'));
      await tester.pump();
      await tester.tap(find.text('#mural'));
      await tester.pump();
      await tester.tap(find.text('Cukrarna'));
      await tester.pump();
      expect(
        calls.log,
        containsAll(<String>['subject:art-9', 'tag:mural', 'place:Cukrarna']),
      );
      // Tags are plain link words now: no border, fill or radius anywhere.
      _expectNoBorderedCard(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tags and mentions are plain 48 px link words, not pills', (
      tester,
    ) async {
      final calls = await _pump(
        tester,
        CommunityPost(
          id: 'p-tags',
          authorName: 'Ana Kos',
          authorUsername: 'ana',
          content: 'Words only.',
          timestamp: DateTime.now().subtract(const Duration(hours: 1)),
          tags: const ['mural', 'trieste'],
          mentions: const ['maja'],
        ),
      );
      final roles = KubusColorRoles.of(tester.element(_card));
      for (final label in <String>['#mural', '#trieste', '@maja']) {
        final text = find.text(label);
        expect(text, findsOneWidget);
        final style = tester.widget<Text>(text).style!;
        expect(style.color, roles.active, reason: label);
        // The tap target is at least 48 px tall.
        final target = find.ancestor(of: text, matching: find.byType(InkWell));
        expect(
          tester.getSize(target.first).height,
          greaterThanOrEqualTo(48),
          reason: label,
        );
      }
      // No box of any kind under the tokens.
      for (final label in <String>['#mural', '@maja']) {
        expect(
          find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate(
              (w) =>
                  (w is DecoratedBox || w is Ink) &&
                  (w is! DecoratedBox ||
                      (w.decoration is BoxDecoration &&
                          ((w.decoration as BoxDecoration).border != null ||
                              (w.decoration as BoxDecoration).borderRadius !=
                                  null))),
            ),
          ),
          findsNothing,
          reason: label,
        );
      }
      await tester.tap(find.text('#trieste'));
      await tester.tap(find.text('@maja'));
      await tester.pump();
      expect(calls.log, <String>['tag:trieste', 'mention:maja']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the repost count is spoken, with or without a list', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _post(reposts: 4));
      final l10n = AppLocalizations.of(tester.element(_card))!;
      expect(
        find.bySemanticsLabel(
          RegExp(
            '${RegExp.escape(l10n.communityRepostButtonLabel)}.*${RegExp.escape(l10n.communityPostRepostsCount(4))}',
          ),
        ),
        findsWidgets,
      );
      semantics.dispose();
    });

    for (final width in <double>[600, 768, 899]) {
      testWidgets(
          'at ${width.toInt()} px the post is a centred column of '
          'at most 560 px with a stage no taller than it is wide', (
        tester,
      ) async {
        await _pump(
          tester,
          _post(media: const ['https://example.test/uploads/a.jpg']),
          size: Size(width, 1200),
        );
        final media = find.byType(CommunityPostMediaCarousel);
        final size = tester.getSize(media);
        expect(size.width, lessThanOrEqualTo(560));
        expect(size.height, lessThanOrEqualTo(size.width));
        // 21 px gutters: the column is the screen minus both, centred.
        expect(tester.getCenter(media).dx, closeTo(width / 2, 1));
        // The header and the action row share the media's column.
        expect(
          tester.getSize(find.text('Ana Kos')).width,
          lessThanOrEqualTo(size.width),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'every action, count and the author open what they did before',
      (tester) async {
        final calls = await _pump(
          tester,
          _post(media: const ['https://example.test/uploads/a.jpg']),
        );
        final l10n = AppLocalizations.of(tester.element(_card))!;
        Future<void> tapIcon(KubusGlyph glyph) async {
          await tester.tap(_glyphIn(_card, glyph));
          await tester.pump();
        }

        await tapIcon(KubusGlyph.like);
        await tapIcon(KubusGlyph.comment);
        await tapIcon(KubusGlyph.repost);
        await tapIcon(KubusGlyph.share);
        await tapIcon(KubusGlyph.save);
        await tester.tap(
          find.byTooltip(
            MaterialLocalizations.of(tester.element(_card)).showMenuTooltip,
          ),
        );
        await tester.pump();
        // The counts that open lists: who liked, who reposted. Each is a target
        // of its own (contract 4.3), beside its toggle and not over it.
        for (final (count, glyph) in <(String, KubusGlyph)>[
          ('12', KubusGlyph.like),
          ('2', KubusGlyph.repost),
        ]) {
          final target = find.ancestor(
            of: find.text(count),
            matching: find.byType(InkWell),
          );
          expect(target, findsOneWidget);
          final rect = tester.getRect(target);
          expect(rect.width, greaterThanOrEqualTo(44), reason: count);
          expect(rect.height, greaterThanOrEqualTo(48), reason: count);
          final toggle = tester.getRect(
            find
                .ancestor(
                  of: _glyphIn(_card, glyph),
                  matching: find.byType(InkWell),
                )
                .first,
          );
          expect(rect.left, greaterThanOrEqualTo(toggle.right - 0.01));
          // The digits stay beside their icon, at the start of the target.
          expect(
            tester.getTopLeft(find.text(count)).dx,
            closeTo(rect.left, 0.5),
          );
        }
        await tester.tap(find.text('12'));
        await tester.pump();
        await tester.tap(find.text('2'));
        await tester.pump();
        await tester.tap(find.text('Ana Kos'));
        await tester.pump();
        expect(calls.log, <String>[
          'like',
          'comments',
          'repost',
          'share',
          'save',
          'menu',
          'likes',
          'reposts',
          'profile:Ana Kos',
        ]);
        expect(
          find.bySemanticsLabel(l10n.communityPostLikesCount(12)),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('320 px, Slovene, 1.8x text: nothing overflows', (
      tester,
    ) async {
      await _pump(
        tester,
        _post(
          content: _longText,
          media: const ['https://example.test/uploads/a.jpg'],
          location: const CommunityLocation(
            name: 'Kulturni center Tobačna',
            lat: 46,
            lng: 14,
          ),
          subjects: const [
            CommunitySubjectRef(
              type: 'artwork',
              id: 'art-9',
              title: 'Polje svetlobe, Maja Novak',
            ),
          ],
          likes: 1280,
          comments: 214,
          reposts: 96,
        ),
        size: const Size(320, 844),
        textScale: 1.8,
        locale: const Locale('sl'),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      _expectFiveActions(tester);
    });

    testWidgets('dark theme builds the same parts', (tester) async {
      await _pump(
        tester,
        _post(media: const ['https://example.test/uploads/a.jpg']),
        roles: KubusColorRoles.dark,
        brightness: Brightness.dark,
      );
      _expectFiveActions(tester);
      _expectNoBorderedCard(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ownerName alone is not shown as a subject credit', (
      tester,
    ) async {
      await _pump(
        tester,
        _post(
          subjects: const [
            CommunitySubjectRef(
              type: 'artwork',
              id: 'work-credit-1',
              title: 'Window at dusk',
              ownerName: 'Uploading account',
            ),
          ],
        ),
      );

      expect(find.text('Window at dusk'), findsOneWidget);
      expect(find.text('Uploading account'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pinned and promoted notes are localized', (tester) async {
      final post = CommunityPost(
        id: 'p-pin',
        authorName: 'Ana Kos',
        authorUsername: 'ana',
        content: 'Words only.',
        timestamp: DateTime.now().subtract(const Duration(hours: 1)),
        feedPin: const CommunityFeedPinMetadata(
          isPinned: true,
          surface: 'discover',
        ),
        promotion: const PromotionMetadata(isPromoted: true),
      );
      await _pump(tester, post, locale: const Locale('sl'));
      // The feed's id is never shown: the reader sees the section's name.
      expect(find.text('Pripeto: Zate'), findsOneWidget);
      expect(find.textContaining('discover'), findsNothing);
      expect(find.text('Izpostavljeno'), findsOneWidget);
      expect(find.text('Promoted'), findsNothing);
      await _pump(tester, post);
      expect(find.text('Pinned: For you'), findsOneWidget);
      expect(find.text('Promoted'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final pin in <({String? surface, String en, String sl})>[
      (surface: 'following', en: 'Pinned: Following', sl: 'Pripeto: Sledim'),
      (surface: 'art', en: 'Pinned: Art', sl: 'Pripeto: Umetnost'),
      // An id the app does not know, or none: the plain note.
      (surface: 'home', en: 'Pinned', sl: 'Pripeto'),
      (surface: null, en: 'Pinned', sl: 'Pripeto'),
    ]) {
      testWidgets('a post pinned to ${pin.surface} reads "${pin.en}"', (
        tester,
      ) async {
        final post = CommunityPost(
          id: 'p-pin-${pin.surface}',
          authorName: 'Ana Kos',
          authorUsername: 'ana',
          content: 'Words only.',
          timestamp: DateTime.now().subtract(const Duration(hours: 1)),
          feedPin: CommunityFeedPinMetadata(
            isPinned: true,
            surface: pin.surface,
          ),
        );
        await _pump(tester, post);
        expect(find.text(pin.en), findsOneWidget);
        if (pin.surface != null) {
          expect(find.textContaining(pin.surface!), findsNothing);
        }
        await _pump(tester, post, locale: const Locale('sl'));
        expect(find.text(pin.sl), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('double text keeps a handle whole and a name on two lines',
        (tester) async {
      await _pump(tester, _post(username: 'ana.umetnica'), textScale: 2);
      final line = find.byKey(const ValueKey<String>('flat_post_context'));
      final text = tester.widget<Text>(line);
      final painter = TextPainter(
        text: TextSpan(
            text: text.data!.split('\n').first,
            style: DefaultTextStyle.of(tester.element(line))
                .style
                .merge(text.style)),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(2),
      )..layout();
      expect(painter.width, lessThanOrEqualTo(tester.getSize(line).width + 1));
      painter.dispose();
      expect(text.style!.fontSize! * 2, greaterThanOrEqualTo(15));
      expect(tester.widget<Text>(find.text('Ana Kos')).maxLines, 2);
    });

    group('the context line under the author', () {
      String contextOf(WidgetTester tester) => tester
          .widget<Text>(find.byKey(const ValueKey<String>('flat_post_context')))
          .data!;

      testWidgets('a post with a place says where: "at Cukrarna", then when', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final post = _post(
          location: const CommunityLocation(
            name: 'Cukrarna',
            lat: 46.05,
            lng: 14.5,
          ),
        );
        // The wide test font needs a second line at phone width.
        await _pump(tester, post);
        expect(contextOf(tester), 'at Cukrarna\n2h ago');
        await _pump(tester, post, size: const Size(600, 844));
        expect(contextOf(tester), 'at Cukrarna \u00b7 2h ago');
        // The place replaces the handle there; the author still opens the
        // profile (the header test covers the tap).
        expect(contextOf(tester), isNot(contains('@ana')));
        expect(
          find.bySemanticsLabel(RegExp(r'Place: Cukrarna, ')),
          findsOneWidget,
        );
        // Slovene shows the name alone: a preposition would need the name's
        // case ("v Cukrarni", "na Metelkovi"), which the app cannot know.
        await _pump(
          tester,
          post,
          size: const Size(600, 844),
          locale: const Locale('sl'),
        );
        expect(contextOf(tester), 'Cukrarna \u00b7 pred 2 h');
        expect(
          find.bySemanticsLabel(RegExp(r'Kraj: Cukrarna, ')),
          findsOneWidget,
        );
        semantics.dispose();
      });

      testWidgets('a post without a named place keeps the handle', (
        tester,
      ) async {
        await _pump(tester, _post());
        expect(contextOf(tester), startsWith('@ana \u00b7 '));
        // Coordinates alone are not a place name.
        await _pump(
          tester,
          _post(location: const CommunityLocation(lat: 46.05, lng: 14.5)),
        );
        expect(contextOf(tester), startsWith('@ana \u00b7 '));
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('the linked work is spoken with what kind of thing it opens', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _post(
          subjects: const [
            CommunitySubjectRef(
              type: 'artwork',
              id: 'art-9',
              title: 'Field of Light',
            ),
          ],
        ),
      );
      final l10n = AppLocalizations.of(tester.element(_card))!;
      expect(
        find.bySemanticsLabel('${l10n.commonArtwork}: Field of Light'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets(
        'a linked work is spoken with its artist and a place with its '
        'distance, as they are shown', (tester) async {
      final semantics = tester.ensureSemantics();
      CommunityPost post(CommunityLocation location) => CommunityPost(
            id: 'post-1',
            authorName: 'Ana Kos',
            authorUsername: 'ana',
            content: 'Words.',
            timestamp: DateTime.now().subtract(const Duration(hours: 2)),
            location: location,
            distanceKm: 1.2,
            subjects: const [
              CommunitySubjectRef(
                type: 'artwork',
                id: 'art-9',
                title: 'Field of Light',
                subtitle: 'Maja Novak',
              ),
            ],
          );
      await _pump(
        tester,
        post(const CommunityLocation(name: 'Cukrarna', lat: 46.05, lng: 14.51)),
      );
      expect(find.text('Field of Light \u00b7 Maja Novak'), findsOneWidget);
      expect(find.text('Cukrarna \u00b7 1.2 km'), findsOneWidget);
      expectSpokenButton(tester, 'Artwork: Field of Light, Maja Novak');
      expectSpokenButton(tester, 'Cukrarna, 1.2 km');
      // A place with no position opens no map; it says the same.
      await _pump(tester, post(const CommunityLocation(name: 'Cukrarna')));
      spokenNode(tester, 'Cukrarna, 1.2 km');
      // Only the coordinates are a machine value (contract 4.2).
      await _pump(
        tester,
        post(const CommunityLocation(lat: 46.05, lng: 14.51)),
      );
      expectSpokenButton(tester, '46.0500, 14.5100, 1.2 km');
      expect(
        drawnFamilies(tester, find.text('46.0500, 14.5100 \u00b7 1.2 km')),
        {
          '46.0500, 14.5100': KubusTypography.structuralFamily,
          ' \u00b7 1.2 km': KubusTypography.contentFamily,
        },
      );
      semantics.dispose();
    });

    testWidgets('a tag narrower than its target starts on the column', (
      tester,
    ) async {
      await _pump(tester, _post(tags: const ['a']));
      final tag = find.text('#a');
      // V3 point 6: the press room no longer widens the tag.
      final ink = tester.getRect(
        find.ancestor(of: tag, matching: find.byType(InkWell)).first,
      );
      expect(ink.width, lessThan(44));
      expect(tester.getTopLeft(tag).dx, 21);
      final room = tester.renderObject(
        find.ancestor(of: tag, matching: find.byType(KubusPressRoom)).first,
      );
      expect(
        tester
            .hitTestOnBinding(Offset(ink.left + 43, ink.center.dy))
            .path
            .map((entry) => entry.target),
        contains(room),
      );
    });

    testWidgets('Tab goes from the picture to Like, not to mouse arrows', (
      tester,
    ) async {
      final multiMediaEnabled = AppConfig.enableCommunityMultiMedia;
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _post(
          media: const [
            'https://example.test/uploads/a.jpg',
            'https://example.test/uploads/b.jpg',
            'https://example.test/uploads/c.jpg',
          ],
        ),
        size: const Size(390, 1200),
      );
      final l10n = AppLocalizations.of(tester.element(_card))!;
      final stops = await tabOrder(tester, 4);
      expect(
        stops[2],
        l10n.communityMediaCarouselPosition(1, multiMediaEnabled ? 3 : 1),
      );
      expect(stops[3], startsWith(l10n.communityPostActionLike));
      if (multiMediaEnabled) {
        // With the mouse over the picture the arrow is there, for Tab too.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(
          location: tester.getCenter(find.byType(PageView)),
        );
        addTearDown(mouse.removePointer);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        Focus.of(tester.element(find.byType(PageView))).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          Focus.of(
            tester.element(find.byIcon(Icons.chevron_right)),
          ).hasPrimaryFocus,
          isTrue,
        );
      } else {
        expect(find.byIcon(Icons.chevron_right), findsNothing);
      }
      semantics.dispose();
    });

    final multiMediaEnabled = AppConfig.enableCommunityMultiMedia;
    for (final reduced in <bool>[true, false]) {
      testWidgets(
        !multiMediaEnabled
            ? reduced
                ? 'with reduced motion only the first picture is shown'
                : 'with motion only the first picture is shown'
            : reduced
                ? 'with reduced motion the next picture is there at once'
                : 'with motion the next picture slides in',
        (tester) async {
          await _pump(
            tester,
            _post(
              media: const [
                'https://example.test/uploads/a.jpg',
                'https://example.test/uploads/b.jpg',
              ],
            ),
            size: const Size(390, 1200),
            reducedMotion: reduced,
          );
          Focus.of(tester.element(find.byType(PageView))).requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          final page =
              tester.widget<PageView>(find.byType(PageView)).controller!.page;
          if (multiMediaEnabled) {
            expect(page, reduced ? 1 : lessThan(1));
          } else {
            expect(
              page,
              0,
              reason: 'the first image is the only visible item when disabled',
            );
            expect(find.text('1 / 2'), findsNothing);
          }
          await tester.pump(const Duration(milliseconds: 400));
          if (multiMediaEnabled) {
            expect(
              _networkImageEndingIn(
                find.byType(CommunityPostMediaCarousel),
                '/b.jpg',
              ),
              findsOneWidget,
            );
          }
        },
      );
    }

    group('an event post', () {
      const event = CommunitySubjectRef(
        type: 'event',
        id: 'ev-1',
        title: 'Bodies of Water: opening night',
        subtitle: 'MSUM',
      );
      final start = DateTime(2026, 12, 12, 19);

      CommunityPost eventPost({
        required DateTime? startsAt,
        String? image = 'https://example.test/uploads/ev.jpg',
      }) =>
          CommunityPost(
            id: 'p-event',
            authorName: 'MSUM',
            authorUsername: 'msum',
            content: '',
            timestamp: DateTime.now().subtract(const Duration(hours: 3)),
            category: 'event',
            subjects: [
              CommunitySubjectRef(
                type: event.type,
                id: event.id,
                title: event.title,
                subtitle: event.subtitle,
                imageUrl: image,
                startsAt: startsAt,
                venue: 'Maistrova 3',
              ),
            ],
          );

      testWidgets(
        'draws the day as a big numeral, the title, time and venue, the '
        'cover and an Open event link',
        (tester) async {
          final calls = await _pump(tester, eventPost(startsAt: start));
          final l10n = AppLocalizations.of(tester.element(_card))!;
          expect(
            find.byKey(const ValueKey<String>('flat_event_block')),
            findsOneWidget,
          );
          final numeral = find.text('12');
          expect(numeral, findsOneWidget);
          expect(tester.widget<Text>(numeral).style!.fontSize, 89);
          expect(find.text('Saturday, December'), findsOneWidget);
          expect(find.text('Bodies of Water: opening night'), findsOneWidget);
          expect(find.text('7:00 PM \u00b7 Maistrova 3'), findsOneWidget);
          // The cover runs the full column, 16:9, with square corners.
          final media = find.byType(CommunityPostMediaCarousel);
          expect(tester.getSize(media).width, 390 - 42);
          expect(tester.getSize(media).height, closeTo((390 - 42) * 9 / 16, 1));
          // The link replaces the plain linked line and opens the event.
          expect(find.text(l10n.communityOpenEventAction), findsOneWidget);
          expect(find.textContaining('Bodies of Water'), findsOneWidget);
          await tester.tap(find.text(l10n.communityOpenEventAction));
          await tester.pump();
          expect(calls.log, contains('subject:ev-1'));
          // Every action of a post is still there.
          _expectFiveActions(tester);
          _expectNoBorderedCard(tester);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('speaks as one block and in Slovene', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pump(
          tester,
          eventPost(startsAt: start),
          locale: const Locale('sl'),
        );
        final l10n = AppLocalizations.of(tester.element(_card))!;
        expect(find.text(l10n.communityOpenEventAction), findsOneWidget);
        expect(find.text('Odpri dogodek'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            RegExp(
                r'^sobota, 12\. december, Bodies of Water: opening night, 19:00'),
          ),
          findsOneWidget,
        );
        semantics.dispose();
      });

      testWidgets('keeps a sane layout at 320 px with 1.8x text', (
        tester,
      ) async {
        await _pump(
          tester,
          eventPost(startsAt: start),
          size: const Size(320, 900),
          textScale: 1.8,
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.text('12'), findsOneWidget);
        _expectFiveActions(tester);
      });

      testWidgets('a date-only start shows the day and no time of day', (
        tester,
      ) async {
        await _pump(
          tester,
          CommunityPost(
            id: 'p-event-day',
            authorName: 'MSUM',
            authorUsername: 'msum',
            content: '',
            timestamp: DateTime.now().subtract(const Duration(hours: 3)),
            category: 'event',
            subjects: [
              CommunitySubjectRef.fromJson(<String, dynamic>{
                'type': 'event',
                'id': 'ev-2',
                'title': 'Open studios',
                'startsAt': '2026-12-12',
                'venue': 'Maistrova 3',
              }),
            ],
          ),
        );
        expect(find.text('12'), findsOneWidget);
        expect(find.text('Saturday, December'), findsOneWidget);
        // The venue alone: no 00:00.
        expect(find.text('Maistrova 3'), findsOneWidget);
        expect(find.textContaining('00:00'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an event link without a start is an ordinary post', (
        tester,
      ) async {
        await _pump(tester, eventPost(startsAt: null));
        expect(
          find.byKey(const ValueKey<String>('flat_event_block')),
          findsNothing,
        );
        // The ordinary linked line, in the active colour.
        expect(find.textContaining('Bodies of Water'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    group('post kind, share width and pinned names', () {
      String? categoryLine(WidgetTester tester) {
        final texts = tester
            .widgetList<Text>(
              find.descendant(of: _card, matching: find.byType(Text)),
            )
            .map((t) => t.data)
            .whereType<String>()
            .toList();
        for (final known in <String>[
          'Art',
          'Umetnost',
          'AR artwork',
          'AR umetnina',
          'Artwork',
          'Umetnina',
          'New work',
          'Novo delo',
          'In AR',
          'V AR',
          'Art review',
          'Ocena umetnine',
          'Review',
          'Ocena',
          'Art drop',
          'Nova umetnina',
          'AR drop',
          'AR Drop',
          'Art Review',
          'Mystery Kind',
          'mystery_kind',
        ]) {
          if (texts.contains(known)) return known;
        }
        return null;
      }

      testWidgets(
        'the post kind is a localised noun in sentence case; an unknown '
        'kind shows nothing',
        (tester) async {
          // Plain words, the same meaning in both languages: no "drop" jargon.
          // Named like the Art section where these posts show, since the kind
          // covers an artwork, an exhibition and a collection.
          await _pump(tester, _post(category: 'art_drop'));
          expect(categoryLine(tester), 'Art');
          await _pump(
            tester,
            _post(category: 'art_drop'),
            locale: const Locale('sl'),
          );
          expect(categoryLine(tester), 'Umetnost');
          await _pump(tester, _post(category: 'ar_drop'));
          expect(categoryLine(tester), 'AR artwork');
          await _pump(
            tester,
            _post(category: 'ar_drop'),
            locale: const Locale('sl'),
          );
          expect(categoryLine(tester), 'AR umetnina');
          await _pump(
            tester,
            _post(category: 'art_review'),
            locale: const Locale('sl'),
          );
          expect(categoryLine(tester), 'Ocena umetnine');
          // The Art section's review button sets `review`: the same noun as
          // the composer's art review, not a second one beside it.
          await _pump(tester, _post(category: 'review'));
          expect(categoryLine(tester), 'Art review');
          await _pump(
            tester,
            _post(category: 'review'),
            locale: const Locale('sl'),
          );
          expect(categoryLine(tester), 'Ocena umetnine');
          await _pump(tester, _post(category: 'mystery_kind'));
          expect(
            categoryLine(tester),
            isNull,
            reason: 'an id the app does not know is not shown',
          );
          expect(tester.takeException(), isNull);
        },
      );

      test('the composer names everything the Art kind covers', () {
        final en = lookupAppLocalizations(const Locale('en'));
        final sl = lookupAppLocalizations(const Locale('sl'));
        expect(
          en.communityComposerCategoryArtDropDescription,
          'Share an artwork, exhibition or collection',
        );
        expect(
          sl.communityComposerCategoryArtDropDescription,
          'Deli umetnino, razstavo ali zbirko',
        );
        // The kind and the section are one word.
        expect(en.communityPostCategoryArtDrop, en.communityArtTab);
        expect(sl.communityPostCategoryArtDrop, sl.communityArtTab);
      });

      testWidgets('share is a 48 px button of its own, with no count', (
        tester,
      ) async {
        await _pump(tester, _post(reposts: 0));
        final share = _glyphIn(_card, KubusGlyph.share);
        final button =
            find.ancestor(of: share, matching: find.byType(InkWell)).first;
        expect(tester.getSize(button), const Size(48, 48));
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'the classic card (desktop) names the pinned section with the '
        'words its screen passes',
        (tester) async {
          final post = CommunityPost(
            id: 'p-pin-desktop',
            authorName: 'Ana Kos',
            authorUsername: 'ana',
            content: 'Words only.',
            timestamp: DateTime.now().subtract(const Duration(hours: 1)),
            feedPin: const CommunityFeedPinMetadata(
              isPinned: true,
              surface: 'discover',
            ),
          );
          Future<void> pumpClassic(
            Locale locale, {
            String? Function(String)? names,
            bool inDesktopShell = false,
            bool passNames = true,
          }) async {
            tester.view.physicalSize = const Size(1200, 900);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            await tester.pumpWidget(
              ChangeNotifierProvider<CommunitySubjectProvider>(
                create: (_) => CommunitySubjectProvider(),
                child: MaterialApp(
                  locale: locale,
                  supportedLocales: AppLocalizations.supportedLocales,
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  theme: ThemeData(extensions: const [KubusColorRoles.light]),
                  home: Builder(
                    builder: (context) {
                      final l10n = AppLocalizations.of(context)!;
                      final scaffold = Scaffold(
                        body: SingleChildScrollView(
                          child: CommunityPostCard(
                            post: post,
                            accentColor: KubusColorRoles.light.active,
                            onOpenPostDetail: (_) {},
                            mediaBeforeCaption: true,
                            pinnedSurfaceName: !passNames
                                ? null
                                : names ??
                                    (id) => desktopCommunityPinnedSurfaceName(
                                          l10n,
                                          id,
                                        ),
                          ),
                        ),
                      );
                      return inDesktopShell
                          ? _desktopShell(scaffold)
                          : scaffold;
                    },
                  ),
                ),
              ),
            );
            await tester.pump();
          }

          await pumpClassic(const Locale('en'));
          expect(find.text('Pinned: Discover'), findsOneWidget);
          expect(find.textContaining('For you'), findsNothing);
          await pumpClassic(const Locale('sl'));
          expect(find.text('Pripeto: Odkrij'), findsOneWidget);
          expect(find.textContaining('Zate'), findsNothing);
          // A section the screen does not have reads as the plain note.
          await pumpClassic(const Locale('en'), names: (_) => null);
          expect(find.text('Pinned'), findsOneWidget);

          // A desktop surface that passes no words (profile, post detail)
          // still names the desktop section, because it is in the desktop
          // shell; the same card outside the shell (the phone) keeps the
          // phone's words.
          await pumpClassic(
            const Locale('en'),
            passNames: false,
            inDesktopShell: true,
          );
          expect(find.text('Pinned: Discover'), findsOneWidget);
          await pumpClassic(
            const Locale('sl'),
            passNames: false,
            inDesktopShell: true,
          );
          expect(find.text('Pripeto: Odkrij'), findsOneWidget);
          await pumpClassic(const Locale('en'), passNames: false);
          expect(find.text('Pinned: For you'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    });
  });
}
