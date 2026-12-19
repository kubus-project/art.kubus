import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:art_kubus/widgets/home/home_following_section.dart';
import 'package:art_kubus/widgets/home/home_panels.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_stories.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/profile_image_http_fixture.dart';
import '../support/qa_font_loader.dart';

final _root = Platform.environment['KUBUS_FOLLOWING_OUTPUT'] ??
    'output/qa/home-following';
const _post =
    'Danes ob reki lovim odseve na papir. V petek ti v studiu pokažem, kako nastane prvi odtis.';
const _venue = 'Center za sodobno umetnost in kulturo ob severnem bregu reke';
const _title =
    'Večerni sprehod med odtisi mesta in pogovor o svetlobi v zapuščenih delavnicah 2';
const _image = 'https://fixture.invalid/tall.png';
const _cover = 'https://fixture.invalid/wide.png';

enum _Scene {
  both,
  posts,
  repost,
  events,
  eventsOnly,
  nobody,
  venues,
  guest,
  loading,
  error,
  long,
  list,
  listGuest;

  bool get isList => this == list || this == listGuest;
  bool get isGuest => this == guest || this == listGuest;
  bool get hasPosts => const {both, posts, repost, long, list}.contains(this);
  bool get hasEvents =>
      const {both, events, eventsOnly, venues, long, list}.contains(this);
  bool get sl => !const {posts, events, loading}.contains(this);
}

void _noop() {}

class _Stories extends HomeStories {
  _Stories(_Scene scene)
      : _rows = Future.value((
          rows: <Map<String, dynamic>>[
            if (scene != _Scene.nobody &&
                scene != _Scene.venues &&
                !scene.isGuest)
              for (final name in ['Neli Papir', 'Studio Krog'])
                {'id': name, 'userId': name, 'displayName': name}
          ],
          hasMore: false
        )),
        super(
            signedIn: !scene.isGuest,
            wallet: scene.isGuest ? '' : 'fixture-wallet');
  final Future<HomePage<Map<String, dynamic>>> _rows;
  @override
  Future<HomePage<Map<String, dynamic>>> get people => _rows;
  @override
  void retryEvents() {}
  @override
  void retryPeople() {}
  @override
  void retryPosts() {}
}

class _Fixture {
  _Fixture(this.scene) : following = _VisualFollowing(scene);
  final _Scene scene;
  final pending = Completer<http.Response>();
  final api = BackendApiService();
  final HomeFollowingProvider following;

  Future<http.Response> reply(http.Request request) async {
    final events = request.url.path == '/api/institutions/following/events';
    final posts = request.url.path == '/api/community/posts/following';
    if (!posts && !events) {
      return http.Response('{"success":true,"data":[]}', 200);
    }
    if (scene == _Scene.loading) return pending.future;
    if (scene == _Scene.error) return http.Response('{"success":false}', 500);
    final long = scene == _Scene.long;
    final rows = [
      if (posts && scene.hasPosts)
        for (var i = 0;
            i < (long || scene.isList || scene == _Scene.both ? 2 : 1);
            i++)
          {
            'id': 'print-$i',
            'author': {
              'userId': 'author-$i',
              'displayName': i == 0 ? 'Neli Papir' : 'Studio Krog'
            },
            'content': i == 0
                ? (long
                    ? _post
                    : scene == _Scene.repost
                        ? ''
                        : 'First print from the river series. Come by on Friday to see the rest.')
                : 'Svetloba v ateljeju.',
            'createdAt': '2026-10-12T12:00:00Z',
            if (scene == _Scene.repost) 'postType': 'repost',
            if (scene == _Scene.repost)
              'originalPost': {
                'id': 'quoted-print',
                'author': {
                  'userId': 'original-author',
                  'displayName': 'Lila List'
                },
                'content': 'The original print catches the river light.',
                'imageUrl': _image,
                'createdAt': '2026-10-11T12:00:00Z',
              },
            'stats': {'likes': 8, 'comments': 2},
            if (i == 1) 'mediaUrls': [_image],
          },
      if (events && scene.hasEvents)
        for (var i = 0;
            i <
                (scene.isList || scene == _Scene.both
                    ? 4
                    : long
                        ? 1
                        : 2);
            i++)
          {
            'id': 'programme-$i',
            'title': long
                ? _title
                : [
                    'Paper after dark',
                    'Open studio',
                    'Listening room',
                    'Stone and water'
                  ][i],
            'startsAt': i == 1 ? '2026-12-18' : '2026-12-${17 + i}T17:00:00Z',
            'timeZone': 'Europe/Ljubljana',
            'venue': {'id': 'studio', 'name': long ? _venue : 'Studio Krog'},
            'city': 'Ljubljana',
            'status': 'published',
            'scheduleStatus': 'scheduled',
            if (i.isOdd) 'coverUrl': _cover,
            'organizers': [],
            'followedInstitutionIds': ['studio'],
          },
    ];
    return http.Response(
        jsonEncode({
          'success': true,
          events ? 'events' : 'data': rows,
          'pagination': {'nextCursor': scene.isList ? 'next' : null},
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }

  void start() {
    AccountSessionFixture.end();
    api.setHttpClient(MockClient(reply));
    if (!scene.isGuest) AccountSessionFixture.start(wallet: 'fixture-wallet');
    following.initialize();
  }

  void dispose() {
    following.dispose();
    if (!pending.isCompleted) pending.complete(http.Response('{}', 500));
    AccountSessionFixture.end();
    api.setHttpClient(http.Client());
  }
}

class _VisualFollowing extends HomeFollowingProvider {
  _VisualFollowing(this.scene) : super(followingEnabled: true);

  final _Scene scene;

  @override
  HomeFollowingState<CommunityPost> get posts => scene == _Scene.eventsOnly
      ? const HomeFollowingState(HomeFollowingStatus.hidden)
      : super.posts;
}

// The same adjacent section widgets, order, spacing and desktop reading rail
// as HomeScreen. No device location, profile, or unrelated live rail requests.
Widget _home(BuildContext context, _Scene scene, _Stories stories) {
  final l = AppLocalizations.of(context)!;
  final wide = KubusGrid.of(context).isDesktop;
  final items = [
    for (final name in ['Tisk', 'Odsev', 'Val'])
      HomeEntry(name, _noop, id: name, photo: const HomePhoto(_cover)),
  ];
  final activity = HomeHeading(l.homeBoardLately, press: _noop);
  const numbers = HomeNumbers([HomeNumber('12', 'Studio')]);
  return Scaffold(
      body: HomeFlow(
          header: const SizedBox.shrink(),
          owner: 'fixture',
          shortcuts: const [],
          shortcutsTitle: '',
          slot: 'quick',
          desktopRailInset: wide ? 0 : null,
          sections: [
            (
              id: 'near',
              label: l.homeBoardNear,
              child: HomeChapter(
                  l.homeBoardNear, HomeNear(items.take(2).toList()),
                  link: HomeLink(l.mapFilterAll, _noop))
            ),
            (
              id: 'follow',
              label: l.homeBoardFollow,
              child: HomeFollow(stories, _noop, _noop)
            ),
            if (wide)
              (
                id: 'panels',
                label: l.homeBoardTrending,
                child: HomeReading(HomePanels(
                    art: HomeGallery(l.homeBoardTrending, items, more: _noop),
                    artists: HomeGallery(
                        l.homeBoardTop,
                        [
                          for (final name in [
                            'Lila List',
                            'Oran Kvadrat',
                            'Sivi Val'
                          ])
                            HomeEntry(name, _noop,
                                id: name,
                                photo: HomeIdentityPortrait(
                                    subjectId: name, displayName: name))
                        ],
                        more: _noop),
                    platform: numbers,
                    activity: activity))
              ),
            (
              id: 'you',
              label: l.commonYou,
              child: HomeChapter(
                  l.commonYou,
                  HomeTabs(
                      stats: PhoneHomeSummary(
                          wallet: null, activity: activity, metrics: numbers),
                      feed: HomeFeed(stories, _noop, _noop),
                      community: _noop),
                  falls: true,
                  centered: true)
            ),
          ]));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.environment['KUBUS_RUN_VISUAL_QA'] != '1') {
    test('Following visual matrix', () {},
        skip: 'Set KUBUS_RUN_VISUAL_QA=1 to render.');
    return;
  }
  installEmptySecureStorage();
  final before = Platform.environment['KUBUS_FOLLOWING_PASS'] == 'before';
  final dir = Directory('$_root/${before ? 'before' : 'after'}');
  final media = ProfileImageHttpFixture();
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    await media.prepare();
    expect([_post.length, _venue.length, _title.length], [90, 60, 80]);
    dir.createSync(recursive: true);
  });
  for (final wide in [false, true]) {
    final size = wide ? const Size(1440, 900) : const Size(390, 844);
    for (final dark in [false, true]) {
      final prefix = '${wide ? 'desktop' : 'phone'}-${dark ? 'dark' : 'light'}';
      final frames = <String>[];
      for (final lang in ['en', 'sl']) {
        for (final scene in _Scene.values) {
          if (lang == 'sl' && !scene.sl) continue;
          final name = '$prefix-$lang-${scene.name}';
          testWidgets(name, (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = size;
            addTearDown(tester.view.reset);
            final previous = debugNetworkImageHttpClientProvider;
            debugNetworkImageHttpClientProvider =
                () => media.createHttpClient(null);
            try {
              SharedPreferences.setMockInitialValues({
                'app_theme_mode':
                    (dark ? ThemeMode.dark : ThemeMode.light).index
              });
              final fixture = _Fixture(scene);
              addTearDown(fixture.dispose);
              await tester.runAsync(() async {
                fixture.start();
                if (scene != _Scene.loading && !scene.isGuest) {
                  final done = Completer<void>();
                  void check() {
                    if (!done.isCompleted &&
                        fixture.following.posts.status !=
                            HomeFollowingStatus.loading &&
                        fixture.following.events.status !=
                            HomeFollowingStatus.loading) {
                      done.complete();
                    }
                  }

                  fixture.following.addListener(check);
                  check();
                  await done.future.timeout(const Duration(seconds: 5));
                  fixture.following.removeListener(check);
                }
              });
              final stories = _Stories(scene);
              final theme = ThemeProvider();
              addTearDown(theme.dispose);
              await tester.pumpWidget(MultiProvider(
                  providers: [
                    ChangeNotifierProvider.value(value: fixture.following),
                    ChangeNotifierProvider.value(value: theme),
                    ChangeNotifierProvider(
                        create: (_) => CommunitySubjectProvider()),
                  ],
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    locale: Locale(lang),
                    localizationsDelegates:
                        AppLocalizations.localizationsDelegates,
                    supportedLocales: AppLocalizations.supportedLocales,
                    theme: dark ? theme.darkTheme : theme.lightTheme,
                    builder: (context, child) => MediaQuery(
                        data: MediaQuery.of(context)
                            .copyWith(disableAnimations: true),
                        child: child!),
                    home: Builder(builder: (context) {
                      if (!scene.isList) return _home(context, scene, stories);
                      if (scene.isGuest) {
                        const page =
                            HomeFollowingListScreen(onOpenCommunity: _noop);
                        return wide
                            ? Scaffold(
                                body: DesktopSubScreen(
                                    title: AppLocalizations.of(context)!
                                        .userProfileFollowingStatLabel,
                                    child: page))
                            : page;
                      }
                      return const Scaffold();
                    }),
                  )));
              await tester.pump();
              if (scene.isList && !scene.isGuest) {
                final nav =
                    tester.state<NavigatorState>(find.byType(Navigator));
                unawaited(nav.push(MaterialPageRoute<void>(builder: (context) {
                  const page = HomeFollowingListScreen(onOpenCommunity: _noop);
                  return wide && !scene.isGuest
                      ? Scaffold(
                          body: DesktopSubScreen(
                              title: AppLocalizations.of(context)!
                                  .userProfileFollowingStatLabel,
                              child: page))
                      : page;
                })));
                await tester.pump();
                await tester.pump(const Duration(seconds: 1));
              }
              await _settle(tester);
              final status = scene.isGuest
                  ? HomeFollowingStatus.guest
                  : scene == _Scene.loading
                      ? HomeFollowingStatus.loading
                      : scene == _Scene.error
                          ? HomeFollowingStatus.failure
                          : HomeFollowingStatus.empty;
              expect(
                  fixture.following.posts.status,
                  scene == _Scene.eventsOnly
                      ? HomeFollowingStatus.hidden
                      : scene.hasPosts
                          ? HomeFollowingStatus.ready
                          : status);
              expect(fixture.following.events.status,
                  scene.hasEvents ? HomeFollowingStatus.ready : status);
              if (scene.hasEvents) {
                final asset =
                    'assets/programme_covers/event-small-${dark ? 'dark' : 'light'}.svg';
                expect(find.byKey(ValueKey(asset)), findsWidgets);
              }
              if (scene == _Scene.long) {
                expect(fixture.following.posts.items.first.content, _post);
                expect(
                    fixture.following.events.items.single.event.title, _title);
                expect(fixture.following.events.items.single.venue?['name'],
                    _venue);
                expect(find.byType(RawImage), findsWidgets);
              }
              if (scene.isList) {
                final title = lang == 'sl' ? 'Sledim' : 'Following';
                expect(find.text(title, findRichText: true),
                    scene.isGuest ? findsNothing : findsOneWidget);
                expect(find.text('Slediš', findRichText: true), findsNothing);
              }
              final scroll = tester
                  .state<ScrollableState>(find.byType(Scrollable).first)
                  .position;
              final focus = scene.isList
                  ? find.byType(HomeFollowingListScreen)
                  : find.byKey(const ValueKey('follow'));
              expect(focus, findsOneWidget);
              final rect = tester.getRect(focus);
              final start = scene.isList
                  ? 0.0
                  : math.max(0.0, rect.top - (wide ? 144 : 89)).floorToDouble();
              // Leave the Posts heading in the continuation with all six entries.
              final tail = wide
                  ? 233
                  : scene == _Scene.both
                      ? 89
                      : 144;
              final end = scene.isList
                  ? scroll.maxScrollExtent
                  : rect.bottom + tail - size.height;
              for (var i = 0;; i++) {
                final top = math
                    .min(start + i * (size.height - 89), math.max(start, end))
                    .clamp(0.0, scroll.maxScrollExtent);
                scroll.jumpTo(top);
                await _settle(tester);
                final frame = i == 0 ? name : '$name-${i + 1}';
                final path = '${dir.path}/$frame';
                _measure(tester, size, path, scroll.pixels);
                await tester.runAsync(() async {
                  final root = tester.binding.rootElement!.renderObject!;
                  final img = await (root.debugLayer! as OffsetLayer)
                      .toImage(root.paintBounds);
                  await _save(img, '$path.png');
                });
                frames.add(frame);
                if (top >= end || top >= scroll.maxScrollExtent) break;
                expect(i, lessThan(6));
              }
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pump();
            } finally {
              debugNetworkImageHttpClientProvider = previous;
            }
          });
        }
      }
      if (!before) {
        test('contact $prefix', () async => _sheet(dir, prefix, frames, size));
      }
    }
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 35)));
    await tester.pump(const Duration(milliseconds: 220));
  }
}

Future<void> _save(ui.Image image, String path) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}

Future<void> _sheet(
    Directory dir, String prefix, List<String> frames, Size size) async {
  final wide = size.width > 800;
  final columns = wide ? 3 : 5;
  final width = wide ? 720 : 312;
  final height = (width * size.height / size.width).round();
  final w = columns * (width + 24) + 24;
  final h = (frames.length / columns).ceil() * (height + 60) + 24;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(Colors.blueGrey.shade100, BlendMode.src);
  for (final (i, frame) in frames.indexed) {
    final x = 24.0 + (i % columns) * (width + 24);
    final y = 24.0 + (i ~/ columns) * (height + 60);
    final codec = await ui.instantiateImageCodec(
        File('${dir.path}/$frame.png').readAsBytesSync(),
        targetWidth: width);
    final image = (await codec.getNextFrame()).image;
    canvas.drawImage(image, Offset(x, y), Paint());
    image.dispose();
    codec.dispose();
    final text = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
            text: frame.substring(prefix.length + 1).replaceAll('-', '  ·  '),
            style: const TextStyle(
                fontFamily: 'Sofia Sans',
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: Colors.black)))
      ..layout();
    text.paint(canvas, Offset(x, y + height + 8));
    text.dispose();
  }
  final picture = recorder.endRecording();
  await _save(await picture.toImage(w, h), '$_root/contact-$prefix.png');
  picture.dispose();
}

// Viewport coordinates, including partly visible boxes. Use the actual inline
// selection bounds for aligned text and the real paragraph baseline.
void _measure(WidgetTester tester, Size size, String path, double offset) {
  final grid = KubusGrid.forWidth(size.width);
  final viewport = Offset.zero & size;
  final lines = StringBuffer(
      'scroll\ttype\tlabel\tx\ty\tw\th\tfrom21\tfromReading\tfromSecond\tpx\tbaseline\tgapAbove\tflags\n');
  final boxes = <({
    String type,
    String label,
    Rect rect,
    String px,
    double? baseline,
    String flags
  })>[];
  void add(String type, String label, Rect r,
      {String px = '', double? baseline, String flags = ''}) {
    if (!r.overlaps(viewport)) return;
    boxes.add((
      type: type,
      label: label.replaceAll(RegExp(r'\s+'), ' '),
      rect: r,
      px: px,
      baseline: baseline,
      flags: flags
    ));
  }

  Rect bounds(RenderBox box) => MatrixUtils.transformRect(
      box.getTransformTo(null), Offset.zero & box.size);
  void visit(Element e) {
    final w = e.widget;
    final b = e.renderObject;
    if (b is RenderBox && b.hasSize && b.attached) {
      final r = bounds(b);
      if (w is RichText && b is RenderParagraph) {
        final s = b.text.toPlainText(includeSemanticsLabels: false);
        final selections = b.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: s.length));
        final left = selections.isEmpty
            ? 0.0
            : selections.map((a) => a.left).reduce(math.min);
        final base = b.getDryBaseline(b.constraints, TextBaseline.alphabetic);
        final fonts = <String>{};
        b.text.visitChildren((span) {
          final style = span.style;
          if (style?.fontSize != null) {
            fonts.add('${style!.fontFamily} ${style.fontSize}');
          }
          return true;
        });
        if (fonts.isEmpty) {
          fonts.add('${b.text.style?.fontFamily} ${b.text.style?.fontSize}');
        }
        add('text', s, r,
            px: fonts.join('/'),
            baseline: base == null ? null : r.top + base,
            flags: [
              if (left.abs() > .001) 'inkOffset=${left.toStringAsFixed(2)}',
              if (b.didExceedMaxLines) 'exceeded ${b.overflow.name}'
            ].join(' '));
      } else if (e is RenderObjectElement && b is RenderKubusSquareTitle) {
        // A stair interposes a LayoutBuilder between the title and its drawing.
        final title = e.findAncestorWidgetOfExactType<KubusSquareTitle>()!;
        final ramp = b.ramp;
        final fallback = title.fallbackStyle ?? KubusFamilyType.of(e).heading;
        final painter = ramp == null
            ? (TextPainter(
                text: TextSpan(text: title.title, style: fallback),
                textDirection: TextDirection.ltr)
              ..layout(
                  maxWidth: math.min(title.maxWidth ?? double.infinity,
                      r.width - 2 * title.gutter)))
            : null;
        add(
            'title',
            title.title,
            Rect.fromLTWH(
                r.left + title.gutter,
                r.top + b.wordTop,
                ramp?.end ?? painter!.width,
                painter?.height ?? ramp!.lineHeight + ramp.drop),
            baseline: painter == null
                ? null
                : r.top +
                    b.wordTop +
                    painter.computeDistanceToActualBaseline(
                        TextBaseline.alphabetic),
            px: ramp == null
                ? 'Sofia Sans ${fallback.fontSize}'
                : 'squares ${ramp.fontSize}');
        painter?.dispose();
      } else if (w is RawImage ||
          w is HomePhoto ||
          w is KubusIdentityAvatar ||
          w is KubusIcon ||
          w is ColoredBox && r.size == const Size.square(13)) {
        add(
            'picture',
            w is HomePhoto
                ? w.url ?? 'cover fallback'
                : w.runtimeType.toString(),
            r);
      } else if (w is ButtonStyleButton ||
          w is IconButton ||
          w is GestureDetector &&
              (w.onTap != null || w.onTapUp != null || w.onTapDown != null) &&
              e.findAncestorWidgetOfExactType<TextButton>() == null &&
              e.findAncestorWidgetOfExactType<IconButton>() == null) {
        final owner = e.findAncestorWidgetOfExactType<Semantics>();
        // A fractional scroll offset can turn a 44-high box into
        // 43.99999999999997 when subtracting translated edges. Keep scale
        // and rotation but measure size at the origin.
        final extent = MatrixUtils.transformRect(
            b.getTransformTo(null)..setTranslationRaw(0, 0, 0),
            Offset.zero & b.size);
        add(
            'tap',
            owner?.properties.label ??
                e.findAncestorWidgetOfExactType<Tooltip>()?.message ??
                'tap',
            r,
            flags: extent.shortestSide < 44 ? 'under44' : '');
      } else if (w is Column &&
          b is RenderFlex &&
          b.direction == Axis.vertical) {
        RenderBox? prev;
        for (var c = b.firstChild; c != null; c = b.childAfter(c)) {
          if (c.size.isEmpty) continue;
          if (prev != null) {
            final a = bounds(prev);
            final next = bounds(c);
            if (next.top > a.bottom) {
              add('gap', '${prev.runtimeType} to ${c.runtimeType}',
                  Rect.fromLTRB(r.left, a.bottom, r.right, next.top));
            }
          }
          prev = c;
        }
      } else if (w is Padding && b is RenderPadding && b.child != null) {
        final child = bounds(b.child!);
        if (child.top > r.top) {
          add('gap', 'padding above',
              Rect.fromLTRB(r.left, r.top, r.right, child.top));
        }
        if (child.bottom < r.bottom) {
          add('gap', 'padding below',
              Rect.fromLTRB(r.left, child.bottom, r.right, r.bottom));
        }
      } else if (w is KeyedSubtree && w.key is ValueKey<String> ||
          w is HomeHeading ||
          w is HomeMessage ||
          w is HomeChapter ||
          w is HomeRow ||
          w is HomeFollowingSection ||
          w is AppBar) {
        add('group', w.key?.toString() ?? w.runtimeType.toString(), r);
      }
    }
    e.debugVisitOnstageChildren(visit);
  }

  visit(tester.binding.rootElement!);
  boxes.sort((a, b) => a.rect.top.compareTo(b.rect.top));
  String f(double? n) => n?.toStringAsFixed(2) ?? '';
  final previous = <Rect>[];
  for (final box in boxes) {
    final r = box.rect;
    double? gap;
    if (const ['text', 'title', 'picture'].contains(box.type)) {
      for (final p in previous) {
        if (p.bottom <= r.top && p.left < r.right && r.left < p.right) {
          gap = math.min(gap ?? double.infinity, r.top - p.bottom);
        }
      }
      previous.add(r);
    }
    lines.writeln([
      f(offset),
      box.type,
      box.label,
      f(r.left),
      f(r.top),
      f(r.width),
      f(r.height),
      f(r.left - 21),
      f(r.left - grid.readingX),
      grid.isDesktop ? f(r.left - grid.x(8)) : '',
      box.px,
      f(box.baseline),
      f(gap),
      [
        if (box.flags.isNotEmpty) box.flags,
        if (r.top < 0 || r.bottom > size.height) 'viewport',
        if (r.left < 0 || r.right > size.width) 'outsideX'
      ].join(' ')
    ].join('\t'));
  }
  File('$path.tsv').writeAsStringSync(lines.toString());
}
