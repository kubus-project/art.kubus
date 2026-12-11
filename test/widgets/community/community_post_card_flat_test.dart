import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_subject.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/community/community_video_autoplay.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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
}) =>
    CommunityPost(
      id: id,
      authorName: 'Ana Kos',
      authorUsername: 'ana',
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
        theme: ThemeData(
          brightness: brightness,
          extensions: [roles],
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 21),
            child: CommunityPostCard(
              post: post,
              accentColor: roles.active,
              flatFeed: true,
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
  for (final icon in <IconData>[
    Icons.favorite_border,
    Icons.comment_outlined,
    Icons.repeat,
    Icons.share_outlined,
    Icons.bookmark_border,
  ]) {
    expect(
        find.descendant(of: _card, matching: find.byIcon(icon)), findsOneWidget,
        reason: '$icon');
  }
}

/// Contract 7.6: squares have no radius, avatars included. The avatar draws
/// its corner from [AvatarWidget.cornerRadiusFactor]; nothing inside it may
/// round a corner either.
void expectSquareAvatar(WidgetTester tester, Finder avatar) {
  final shape =
      find.descendant(of: avatar, matching: find.byType(AvatarWidget));
  expect(shape, findsOneWidget);
  expect(tester.widget<AvatarWidget>(shape).cornerRadiusFactor, 0);
  for (final clip in tester.widgetList<ClipRRect>(
      find.descendant(of: avatar, matching: find.byType(ClipRRect)))) {
    expect(clip.borderRadius, BorderRadius.zero);
  }
  for (final box in tester.widgetList<DecoratedBox>(
      find.descendant(of: avatar, matching: find.byType(DecoratedBox)))) {
    final decoration = box.decoration;
    if (decoration is BoxDecoration) {
      expect(decoration.shape, BoxShape.rectangle);
      expect(decoration.borderRadius ?? BorderRadius.zero, BorderRadius.zero);
    }
  }
}

void main() {
  group('the flat Feed post', () {
    testWidgets('the author avatar is a square, not a rounded square',
        (tester) async {
      await _pump(tester, _post());
      expectSquareAvatar(
        tester,
        find.descendant(of: _card, matching: find.byType(KubusIdentityAvatar)),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('text post: words lead, then the flat action row',
        (tester) async {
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
              .getTopLeft(find.descendant(
                  of: _card, matching: find.byIcon(Icons.favorite_border)))
              .dy,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('long text collapses to a preview and expands', (tester) async {
      await _pump(tester, _post(content: _longText));
      final l10n = AppLocalizations.of(tester.element(_card))!;
      expect(find.text(l10n.communityPostShowMore), findsOneWidget);
      await tester.tap(find.text(l10n.communityPostShowMore));
      await tester.pump();
      expect(find.text(l10n.communityPostShowLess), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('photo post: full-width square media, then actions, caption',
        (tester) async {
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
          .getTopLeft(find.descendant(
              of: _card, matching: find.byIcon(Icons.favorite_border)))
          .dy;
      final captionTop =
          tester.getTopLeft(find.text('A mural on the riverside wall.')).dy;
      expect(mediaBottom, lessThanOrEqualTo(likeTop));
      expect(likeTop, lessThan(captionTop));
      _expectFiveActions(tester);
      _expectNoBorderedCard(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('several photos keep their counter and swipe', (tester) async {
      await _pump(
        tester,
        _post(media: const [
          'https://example.test/uploads/a.jpg',
          'https://example.test/uploads/b.jpg',
          'https://example.test/uploads/c.jpg',
        ]),
      );
      expect(find.text('1 / 3'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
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

    testWidgets('a post whose media cannot load still reads sanely',
        (tester) async {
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

    testWidgets('a post with no words and no media keeps header and actions',
        (tester) async {
      await _pump(tester, _post(content: ''));
      expect(find.text('Ana Kos'), findsOneWidget);
      _expectFiveActions(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('repost: the note, the quoted post, then the actions',
        (tester) async {
      final original = _post(
        id: 'orig-1',
        content: 'The first mural of the season.',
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
      await tester.tap(find.text('The first mural of the season.'));
      await tester.pump();
      expect(calls.log, contains('detail:orig-1'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('place, tag and linked work are plain lines you can open',
        (tester) async {
      final calls = await _pump(
        tester,
        _post(
          location:
              const CommunityLocation(name: 'Cukrarna', lat: 46.05, lng: 14.5),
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
      // The place reads once, as its own line (it opens the map); the
      // context line carries who and when.
      expect(find.textContaining('Cukrarna'), findsOneWidget);
      expect(find.textContaining('@ana'), findsOneWidget);
      await tester.tap(find.textContaining('Field of Light'));
      await tester.pump();
      await tester.tap(find.text('#mural'));
      await tester.pump();
      await tester.tap(find.textContaining('Cukrarna'));
      await tester.pump();
      expect(
          calls.log,
          containsAll(
              <String>['subject:art-9', 'tag:mural', 'place:Cukrarna']));
      // Tags are plain link words now: no border, fill or radius anywhere.
      _expectNoBorderedCard(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tags and mentions are plain 48 px link words, not pills',
        (tester) async {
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
        expect(tester.getSize(target.first).height, greaterThanOrEqualTo(48),
            reason: label);
      }
      // No box of any kind under the tokens.
      for (final label in <String>['#mural', '@maja']) {
        expect(
          find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) =>
                (w is DecoratedBox || w is Ink) &&
                (w is! DecoratedBox ||
                    (w.decoration is BoxDecoration &&
                        ((w.decoration as BoxDecoration).border != null ||
                            (w.decoration as BoxDecoration).borderRadius !=
                                null)))),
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

    testWidgets('the repost count is spoken, with or without a list',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _post(reposts: 4));
      final l10n = AppLocalizations.of(tester.element(_card))!;
      expect(
        find.bySemanticsLabel(RegExp(
            '${RegExp.escape(l10n.communityRepostButtonLabel)}.*${RegExp.escape(l10n.communityPostRepostsCount(4))}')),
        findsWidgets,
      );
      semantics.dispose();
    });

    for (final width in <double>[600, 768, 899]) {
      testWidgets(
          'at ${width.toInt()} px the post is a centred column of '
          'at most 560 px with a stage no taller than it is wide',
          (tester) async {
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
        expect(tester.getSize(find.text('Ana Kos')).width,
            lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('every action, count and the author open what they did before',
        (tester) async {
      final calls = await _pump(
        tester,
        _post(media: const ['https://example.test/uploads/a.jpg']),
      );
      final l10n = AppLocalizations.of(tester.element(_card))!;
      Future<void> tapIcon(IconData icon) async {
        await tester
            .tap(find.descendant(of: _card, matching: find.byIcon(icon)));
        await tester.pump();
      }

      await tapIcon(Icons.favorite_border);
      await tapIcon(Icons.comment_outlined);
      await tapIcon(Icons.repeat);
      await tapIcon(Icons.share_outlined);
      await tapIcon(Icons.bookmark_border);
      await tester.tap(find.byTooltip(
          MaterialLocalizations.of(tester.element(_card)).showMenuTooltip));
      await tester.pump();
      // The counts that open lists: who liked, who reposted.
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
      expect(find.bySemanticsLabel(l10n.communityPostLikesCount(12)),
          findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 px, Slovene, 1.8x text: nothing overflows',
        (tester) async {
      await _pump(
        tester,
        _post(
          content: _longText,
          media: const ['https://example.test/uploads/a.jpg'],
          location: const CommunityLocation(
              name: 'Kulturni center Tobačna', lat: 46, lng: 14),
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

    testWidgets('pinned and promoted notes are localized', (tester) async {
      final post = CommunityPost(
        id: 'p-pin',
        authorName: 'Ana Kos',
        authorUsername: 'ana',
        content: 'Words only.',
        timestamp: DateTime.now().subtract(const Duration(hours: 1)),
        feedPin:
            const CommunityFeedPinMetadata(isPinned: true, surface: 'discover'),
        promotion: const PromotionMetadata(isPromoted: true),
      );
      await _pump(tester, post, locale: const Locale('sl'));
      expect(find.text('Pripeto: discover'), findsOneWidget);
      expect(find.text('Izpostavljeno'), findsOneWidget);
      expect(find.text('Promoted'), findsNothing);
      await _pump(tester, post);
      expect(find.text('Pinned discover'), findsOneWidget);
      expect(find.text('Promoted'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the linked work is spoken with what kind of thing it opens',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        _post(subjects: const [
          CommunitySubjectRef(
            type: 'artwork',
            id: 'art-9',
            title: 'Field of Light',
          ),
        ]),
      );
      final l10n = AppLocalizations.of(tester.element(_card))!;
      expect(
        find.bySemanticsLabel('${l10n.commonArtwork}: Field of Light'),
        findsOneWidget,
      );
      semantics.dispose();
    });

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
          'cover and an Open the event link', (tester) async {
        final calls = await _pump(tester, eventPost(startsAt: start));
        final l10n = AppLocalizations.of(tester.element(_card))!;
        expect(find.byKey(const ValueKey<String>('flat_event_block')),
            findsOneWidget);
        final numeral = find.text('12');
        expect(numeral, findsOneWidget);
        expect(tester.widget<Text>(numeral).style!.fontSize, 89);
        expect(find.text('Saturday, December'), findsOneWidget);
        expect(find.text('Bodies of Water: opening night'), findsOneWidget);
        expect(find.text('19:00 \u00b7 Maistrova 3'), findsOneWidget);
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
      });

      testWidgets('speaks as one block and in Slovene', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pump(tester, eventPost(startsAt: start),
            locale: const Locale('sl'));
        final l10n = AppLocalizations.of(tester.element(_card))!;
        expect(find.text(l10n.communityOpenEventAction), findsOneWidget);
        expect(find.text('Odpri dogodek'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
              RegExp(r'^.*, Bodies of Water: opening night, 19:00')),
          findsOneWidget,
        );
        semantics.dispose();
      });

      testWidgets('keeps a sane layout at 320 px with 1.8x text',
          (tester) async {
        await _pump(tester, eventPost(startsAt: start),
            size: const Size(320, 900), textScale: 1.8);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.text('12'), findsOneWidget);
        _expectFiveActions(tester);
      });

      testWidgets('a date-only start shows the day and no time of day',
          (tester) async {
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

      testWidgets('an event link without a start is an ordinary post',
          (tester) async {
        await _pump(tester, eventPost(startsAt: null));
        expect(find.byKey(const ValueKey<String>('flat_event_block')),
            findsNothing);
        // The ordinary linked line, in the active colour.
        expect(find.textContaining('Bodies of Water'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  });
}
