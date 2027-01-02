import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/art_discovery.dart';
import 'package:art_kubus/community/community_composer_media.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/shell_routes.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/community_art_discovery_provider.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/deferred_onboarding_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/community/community_screen.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/community/community_feed_header.dart';
import 'package:art_kubus/widgets/community/community_composer_media_tray.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/repeat_art_sources.dart';
import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

Finder _glyph(KubusGlyph glyph) => find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == glyph,
      description: 'KubusGlyph.$glyph',
    );

Finder _postGlyph(KubusGlyph glyph) => find.descendant(
      of: find.byType(CommunityPostCard).first,
      matching: _glyph(glyph),
    );

/// The routed phone Feed with the real fonts (kubus squares, Sofia Sans, the
/// icon faces). This file loads them for itself only: the other routed Feed
/// tests keep the test font, so their measures do not move.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    AccountIdentity.resetForTesting();
    AccountIdentity.notifyListenersChanged();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SocketService.debugDisableConnect = true;
  });

  tearDown(() => SocketService.debugDisableConnect = false);

  group(
      'contract 7.6: the routed Feed head ends above one third of 844 and '
      'content starts 34 px under it', () {
    // "A screen's title area stays under one third of a phone's height
    // (281 px of 844)." Measured from the top of the screen to the bottom of
    // the Feed head (title, composer line, sections, actions), as drawn on a
    // phone with the real fonts and 1x text.
    for (final width in <double>[390, 320]) {
      for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
        testWidgets(
            '${locale.languageCode} at ${width.toInt()}x844: the head ends '
            'above 281', (tester) async {
          final errors = await _pumpFeed(
            tester,
            size: Size(width, 844),
            locale: locale,
            posts: _posts().take(1).toList(),
          );
          final head = tester.getRect(find.byType(CommunityFeedHeader));
          final l10n = AppLocalizations.of(
              tester.element(find.byType(CommunityScreen)))!;
          final composer =
              tester.getRect(find.text(l10n.communityFeedComposerEntry));
          final lastSection = tester.getRect(find.text(l10n.communityArtTab));
          final lowest = [head.bottom, composer.bottom, lastSection.bottom]
              .reduce((a, b) => a > b ? a : b);
          debugPrint('feed head ${locale.languageCode} ${width.toInt()}: '
              'bottom ${lowest.toStringAsFixed(1)}');
          expect(lowest, lessThan(281),
              reason: 'head ${head.top}..${head.bottom}, composer '
                  '${composer.bottom}, sections ${lastSection.bottom}');
          // "Content starts 34 px under the lowest square or the lowest
          // corner element": the first read is a post; the contribution
          // entry follows the third post.
          final content =
              tester.getRect(find.byType(CommunityPostCard).first).top;
          debugPrint('feed content ${locale.languageCode} ${width.toInt()}: '
              'gap ${(content - lowest).toStringAsFixed(1)}');
          expect(content - lowest, greaterThanOrEqualTo(34 - 0.01));
          expect(content - lowest, lessThan(35));
          expect(errors, isEmpty);
          await _close(tester);
        });
      }
    }
  });

  // The empty Feed keeps its writing invitation once in the head and the
  // contextual contribution entry before one sentence.
  for (final (locale, width) in const <(Locale, double)>[
    (Locale('en'), 390),
    (Locale('sl'), 320),
  ]) {
    testWidgets(
        'the empty Feed says so right under the entry and above the '
        'navigation: ${locale.languageCode} at ${width.toInt()}x844',
        (tester) async {
      final errors = await _pumpFeed(
        tester,
        size: Size(width, 844),
        locale: locale,
      );
      await _land(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      final invitation = tester.getRect(
        find.byKey(const ValueKey<String>('contribution_flat_link')),
      );
      final title =
          tester.getRect(find.text(l10n.communityDiscoverEmptyTitle)).top;
      expect(find.byType(CommunityFeedComposerEntry), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('empty_feed_action')),
          findsNothing);
      debugPrint('empty feed ${locale.languageCode}: title '
          '${(title - invitation.bottom).toStringAsFixed(1)} under the entry');
      expect(title - invitation.bottom, closeTo(21, 0.01));
      expect(
          tester
              .widget<Text>(find.text(l10n.communityDiscoverEmptyTitle))
              .style!
              .fontSize,
          21);
      expect(title, lessThan(844 - KubusLayout.mainBottomNavBarHeight));
      expect(errors, isEmpty);
      await _close(tester);
    });
  }

  testWidgets(
      'two-digit counts with their own targets keep the five actions on one '
      'line at 390 px', (tester) async {
    final errors = await _pumpFeed(
      tester,
      size: const Size(390, 844),
      posts: <Map<String, dynamic>>[
        <String, dynamic>{
          ..._posts().first,
          'likeCount': 24,
          'commentCount': 18,
          'shareCount': 12,
        },
      ],
    );
    final card = find.byType(CommunityPostCard);
    expect(card, findsOneWidget);
    expect(
        find.descendant(of: card, matching: find.text('24')), findsOneWidget);
    expect(
        find.descendant(of: card, matching: find.text('18')), findsOneWidget);
    expect(
        find.descendant(of: card, matching: find.text('12')), findsOneWidget);
    double rowOf(KubusGlyph glyph) =>
        tester.getCenter(find.descendant(of: card, matching: _glyph(glyph))).dy;
    for (final glyph in <KubusGlyph>[
      KubusGlyph.comment,
      KubusGlyph.repost,
      KubusGlyph.share,
      KubusGlyph.save,
    ]) {
      expect(rowOf(glyph), closeTo(rowOf(KubusGlyph.like), 0.5),
          reason: '$glyph');
    }
    // Space groups meaning (contract 3.4): a count is at most half as far from
    // its own icon as from the next one.
    double left(Finder finder) =>
        tester.getRect(find.descendant(of: card, matching: finder)).left;
    double right(Finder finder) =>
        tester.getRect(find.descendant(of: card, matching: finder)).right;
    for (final (icon, count, next) in const <(KubusGlyph, String, KubusGlyph)>[
      (KubusGlyph.like, '24', KubusGlyph.comment),
      (KubusGlyph.comment, '18', KubusGlyph.repost),
      (KubusGlyph.repost, '12', KubusGlyph.share),
    ]) {
      final own = left(find.text(count)) - right(_glyph(icon));
      final other = left(_glyph(next)) - right(find.text(count));
      debugPrint('count $count: ${own.toStringAsFixed(1)} to its icon, '
          '${other.toStringAsFixed(1)} to the next');
      expect(own, lessThanOrEqualTo(other / 2), reason: count);
    }
    expect(errors, isEmpty);
    await _close(tester);
  });

  // Contract 3.3 and 4.3 and the approved board: everything stands on the
  // column's two edges, the icons and not their 48 px targets.
  for (final (locale, width) in const <(Locale, double)>[
    (Locale('en'), 390),
    (Locale('sl'), 320),
    (Locale('en'), 768),
  ]) {
    testWidgets(
        'the icons of a post, of its comments and of the head stand on the '
        "column's edges: ${locale.languageCode} at ${width.toInt()} px",
        (tester) async {
      final errors = await _pumpFeed(
        tester,
        size: Size(width, 1800),
        locale: locale,
        posts: <Map<String, dynamic>>[
          <String, dynamic>{
            ..._posts().first,
            'mediaUrls': <String>['https://example.test/uploads/a.jpg'],
          },
        ],
        comments: <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'c1',
            'authorId': 'user-9',
            'authorName': 'Bor Slikar',
            'content': 'Lovely.',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'likeCount': 2,
          },
        ],
      );
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      final card = find.byType(CommunityPostCard);
      Finder inCard(Finder finder) =>
          find.descendant(of: card, matching: finder);
      Rect at(Finder finder) => tester.getRect(inCard(finder));
      final column = at(find.byType(CommunityPostMediaCarousel));
      // The 21 px gutter; at 768 px the column is centred (83 px more).
      final gutter = width == 768 ? 104.0 : 21.0;
      expect(column.left, gutter);
      expect(column.right, width - gutter);
      final heart = at(_glyph(KubusGlyph.like));
      for (final (name, rect) in <(String, Rect)>[
        ('heart', heart),
        ('caption', at(find.text(_posts().first['content'] as String))),
        ('tag', at(find.text('#mural'))),
        ('pin', at(find.byIcon(Icons.location_on_outlined))),
      ]) {
        expect(rect.left, closeTo(column.left, 0.01), reason: name);
      }
      for (final (name, icon) in const <(String, KubusGlyph)>[
        ('save', KubusGlyph.save),
        ('menu', KubusGlyph.more),
      ]) {
        expect(at(_glyph(icon)).right, closeTo(column.right, 0.01),
            reason: name);
      }
      if (width == 320) {
        // Share wraps here: the second line starts where the first does.
        final share = at(_glyph(KubusGlyph.share));
        expect(share.top, greaterThan(heart.bottom));
        expect(share.left, closeTo(column.left, 0.01));
      }
      // The head: its last action ends on the same edge as its sections.
      final add = find.byTooltip(l10n.communityFabNewPost);
      expect(
          tester
              .getRect(
                  find.descendant(of: add, matching: find.byType(KubusIcon)))
              .right,
          closeTo(column.right, 0.01));

      // The first action keeps its 48 px and takes a tap in the gutter too: a
      // guest meets the account gate.
      final target = tester.getRect(find
          .ancestor(
              of: inCard(_glyph(KubusGlyph.like)),
              matching: find.byType(InkWell))
          .first);
      expect(target.size, const Size(48, 48));
      expect(target.left, closeTo(column.left - 20, 0.01));
      await tester.tapAt(target.centerLeft + const Offset(2, 0));
      await _land(tester);
      final screen = tester.element(find.byType(CommunityScreen));
      expect(ModalRoute.of(screen)!.isCurrent, isFalse,
          reason: 'the gate opened over the Feed');
      Navigator.of(screen).pop();
      await _land(tester);

      // The comments: the like, the send, and the way out of a reply.
      await tester.tap(inCard(_glyph(KubusGlyph.comment)));
      await _land(tester);
      final like = tester.getRect(find.descendant(
          of: find.byKey(const ValueKey<String>('inline_comment_like_c1')),
          matching: _glyph(KubusGlyph.like)));
      expect(like.left, closeTo(column.left, 0.01));
      expect(at(_glyph(KubusGlyph.send)).right, closeTo(column.right, 0.01));
      await tester.tap(find.text(l10n.commonReply));
      await _land(tester);
      expect(at(_glyph(KubusGlyph.close)).right, closeTo(column.right, 0.01));
      expect(errors, isEmpty);
      await _close(tester);
    });
  }

  for (final width in const <double>[320, 390]) {
    testWidgets(
        'the group search shows its whole hint at 1.8x text: en at '
        '${width.toInt()} px', (tester) async {
      final errors = await _pumpFeed(
        tester,
        size: Size(width, 2400),
        textScale: 1.8,
      );
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(l10n.communityGroupsTab));
      await _land(tester);
      final hint = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text(l10n.communityGroupsSearchHint),
          matching: find.byType(RichText)));
      expect(hint.didExceedMaxLines, isFalse);
      // The field grew with it: the words stay inside its edge.
      final field = tester.getRect(find.byType(TextField));
      final words = tester.getRect(find.text(l10n.communityGroupsSearchHint));
      expect(words.top, greaterThanOrEqualTo(field.top));
      expect(words.bottom, lessThanOrEqualTo(field.bottom));
      expect(errors, isEmpty);
      await _close(tester);
    });
  }

  for (final section in const <String>['groups', 'art']) {
    testWidgets('content starts 34 px under the head in $section too',
        (tester) async {
      final errors = await _pumpFeed(
        tester,
        size: const Size(390, 844),
        discovery: section == 'art' ? await _artDiscovery() : null,
      );
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(find.text(
          section == 'art' ? l10n.communityArtTab : l10n.communityGroupsTab));
      await _land(tester);
      final head = tester.getRect(find.byType(CommunityFeedHeader)).bottom;
      // Groups open with their search field. Art opens with the line that says
      // where it looks: the chosen section already carries the word "Art".
      final first = tester
          .getRect(section == 'art'
              ? find.widgetWithText(
                  HomeLink, l10n.communityArtDiscoveryUseMyLocation)
              : find.byKey(
                  const ValueKey<String>('community-group-search-field')))
          .top;
      expect(first - head, inInclusiveRange(34 - 0.01, 35));
      // What closes a line ends on the column's right edge here too.
      final closing = section == 'art'
          ? _glyph(KubusGlyph.share)
          : find.text(l10n.commonJoin);
      expect(closing, findsWidgets);
      for (var i = 0; i < closing.evaluate().length; i++) {
        expect(tester.getRect(closing.at(i)).right, closeTo(390 - 21, 0.01));
      }
      expect(errors, isEmpty);
      await _close(tester);
    });
  }

  testWidgets(
      'at 320 px, Slovene, 1.8x text, the author of a quote and of an Art post '
      'keeps the whole name', (tester) async {
    final old = DateTime.now()
        .subtract(const Duration(days: 7 * 28 + 1))
        .toUtc()
        .toIso8601String();
    final repost = _repost().single;
    var errors = await _pumpFeed(
      tester,
      size: const Size(320, 2400),
      locale: const Locale('sl'),
      textScale: 1.8,
      posts: <Map<String, dynamic>>[
        <String, dynamic>{
          ...repost,
          'originalPost': <String, dynamic>{
            ...repost['originalPost'] as Map<String, dynamic>,
            'location': null,
            'createdAt': old,
          },
        },
      ],
    );
    void wholeName() {
      final name = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text('Ana Umetnica'), matching: find.byType(RichText)));
      expect(name.didExceedMaxLines, isFalse);
      expect(name.size.width,
          greaterThanOrEqualTo(name.getMaxIntrinsicWidth(double.infinity)));
    }

    wholeName();
    expect(find.text('pred 6 mes.'), findsOneWidget,
        reason: 'the age stands whole under the name');
    expect(errors, isEmpty);
    await _close(tester);

    errors = await _pumpFeed(
      tester,
      size: const Size(320, 2400),
      locale: const Locale('sl'),
      textScale: 1.8,
      discovery: await _artDiscovery(),
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
    await tester.tap(find.text(l10n.communityArtTab));
    await _land(tester);
    wholeName();
    expect(errors, isEmpty);
    await _close(tester);
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets('whole post and quote times at 320 px 1.8x $locale',
        (tester) async {
      final errors = await _pumpFeed(tester,
          size: const Size(320, 2600),
          locale: locale,
          textScale: 1.8,
          posts: [_posts().first, ..._repost()]);
      final contexts = find.descendant(
          of: find.byKey(const ValueKey<String>('flat_post_context')),
          matching: find.byType(RichText));
      final places = tester
          .renderObjectList<RenderParagraph>(contexts)
          .where((p) => p.text.toPlainText().contains('Cukrarna'))
          .toList();
      expect(places, hasLength(2));
      expect(places.map((p) => p.didExceedMaxLines), [false, false]);
      for (final paragraph in places) {
        expect(paragraph.text.toPlainText(includeSemanticsLabels: false),
            endsWith(locale.languageCode == 'sl' ? '\npred 2 h' : '\n2h ago'));
      }
      expect(errors, isEmpty);
      await _close(tester);
    });

    testWidgets(
        'a failed comments request shows the localised error in $locale',
        (tester) async {
      final errors = await _pumpFeed(tester,
          size: const Size(320, 2000),
          locale: locale,
          textScale: 1.8,
          posts: [_posts().first],
          failComments: true);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
      await tester.tap(_postGlyph(KubusGlyph.comment));
      await _land(tester);
      expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
      expect(find.text(l10n.communityCommentsLoadFailed), findsNothing);
      expect(find.text(l10n.postDetailNoCommentsDescription), findsNothing);
      expect(errors, isEmpty);
      await _close(tester);
    });
  }

  testWidgets(
      'the offline note starts on the content edge above the first post',
      (tester) async {
    final errors = await _pumpFeed(
      tester,
      size: const Size(390, 1060),
      posts: [_posts().first],
    );
    final fallback = PublicFallbackService();
    for (var i = 0; i < AppConfig.backendOutageFailureThreshold; i++) {
      fallback.recordBackendFailure();
    }
    await tester.pump();

    try {
      final l10n = AppLocalizations.of(
        tester.element(find.byType(CommunityScreen)),
      )!;
      final offline = tester.getRect(find.text(l10n.commonOffline));
      final firstPost = tester.getRect(find.byType(CommunityPostCard).first);
      expect(offline.left, closeTo(21, 0.01));
      expect(firstPost.top - offline.bottom, closeTo(21, 0.01));
      expect(errors, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      await fallback.resetForTesting();
    }
    await _close(tester);
  });

  // Screenshots for review, written only when asked for:
  // KUBUS_FEED_VISUAL_OUTPUT=<folder> flutter test <this file>
  final output = Platform.environment['KUBUS_FEED_VISUAL_OUTPUT'];
  group('screenshots', () {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      for (final media in [false, if (locale.languageCode == 'sl') true]) {
        final guidance =
            'large-${media ? 'media-limit' : 'validation'}-${locale.languageCode}-320-1.8x';
        testWidgets(guidance, (tester) async {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
              tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          final controller = CommunityComposerMediaController();
          addTearDown(controller.dispose);
          await expectLater(
              controller.publish<void>(
                upload: (_, __) async => throw StateError('no media'),
                submit: (_) async => throw BackendApiRequestException(
                    statusCode: 400,
                    path: '/api/community/posts',
                    body: media
                        ? '{"error":"Media URLs must be an array of up to 10"}'
                        : '{"details":[{"message":"Content must be 1-1000 characters"}]}'),
              ),
              throwsA(isA<BackendApiRequestException>()));
          final prior = FlutterError.onError;
          final errors = await pumpProductSurface(tester,
              size: const Size(320, 480),
              locale: locale,
              textScale: 1.8,
              child: Scaffold(
                  body: Padding(
                      padding: const EdgeInsets.all(21),
                      child: CommunityComposerMediaTray(
                        controller: controller,
                      ))));
          FlutterError.onError = prior;
          expect(
              find.textContaining(media
                  ? 'videoposnetkov'
                  : locale.languageCode == 'sl'
                      ? '1000'
                      : '1,000'),
              findsOneWidget);
          await _write(output!, guidance, tester, errors);
          expect(errors, isEmpty);
          await _close(tester);
        });
      }
      for (final desktop in [false, true]) {
        final name = desktop
            ? 'desktop-art-${locale.languageCode}-1440-1x'
            : 'group-posts-${locale.languageCode}-320-1.8x';
        testWidgets(name, (tester) async {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
              tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          final gate = Completer<void>();
          final errors = await _pumpFeed(tester,
              size: desktop ? const Size(1440, 1460) : const Size(320, 1800),
              locale: locale,
              textScale: desktop ? 1 : 1.8,
              groupFeed: !desktop,
              holdReload: gate,
              discovery: desktop ? await _artDiscovery(reload: true) : null,
              posts: [
                _posts().first
              ],
              comments: [
                {
                  'id': 'one',
                  'content': 'Lovely.',
                  'authorName': 'Bor Slikar',
                  'createdAt': DateTime.now().toUtc().toIso8601String()
                }
              ]);
          try {
            await _land(tester);
            if (desktop) {
              final l10n = AppLocalizations.of(
                  tester.element(find.byType(DesktopCommunityScreen)))!;
              await tester.tap(find.text(l10n.desktopCommunityTabArt).first);
              await _land(tester);
              tester
                  .widget<CommunityPostCard>(
                      find.byType(CommunityPostCard).first)
                  .onOpenComments!();
              await _land(tester);
            }
            AccountIdentity.setAccountKey('signed-in');
            await _land(tester);
            if (desktop) {
              // No rows from the previous viewer while the new read is held.
              expect(find.text('Lovely.'), findsNothing);
              gate.complete();
              await _land(tester);
            }
            expect(find.byType(CommunityPostCard), findsWidgets);
            if (desktop) expect(find.text('Lovely.'), findsOneWidget);
            await _write(output!, name, tester, errors);
            expect(errors, isEmpty);
          } finally {
            if (!gate.isCompleted) gate.complete();
            await _land(tester);
            await _close(tester);
          }
        });
      }

      for (final state in [
        'unconfirmed-reply',
        'open-thread',
        'active-groups'
      ]) {
        final name = 'large-$state-${locale.languageCode}-320-1.8x';
        testWidgets(name, (tester) async {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
              tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          final lost = state == 'unconfirmed-reply';
          final groups = state == 'active-groups';
          final gate = Completer<void>();
          final chat = lost ? _SilentChat() : null;
          final collab = lost ? CollabProvider() : null;
          final errors = await _pumpFeed(tester,
              size: const Size(320, 2200),
              textScale: 1.8,
              locale: locale,
              posts: [_posts().first],
              chat: chat,
              collab: collab,
              holdReload: lost ? null : gate,
              comments: [
                {
                  'id': 'one',
                  'content': 'Lovely.',
                  'authorName': 'Bor Slikar',
                  'authorId': 'user-9',
                  'createdAt': DateTime.now().toUtc().toIso8601String()
                }
              ]);
          final context = tester.element(find.byType(CommunityScreen));
          final l10n = AppLocalizations.of(context)!;
          try {
            if (groups) {
              await tester.tap(find.text(l10n.communityGroupsTab));
              await _land(tester);
              expect(find.text('Wall readers'), findsOneWidget);
              AccountIdentity.setAccountKey('signed-in');
              await _land(tester);
              expect(
                  context.read<CommunityHubProvider>().groupsLoading, isTrue);
              expect(find.text('Wall readers'), findsNothing);
              gate.complete();
              await _land(tester);
              expect(
                  context.read<CommunityHubProvider>().groupsLoading, isFalse);
              expect(find.text('Wall readers'), findsOneWidget);
            } else {
              await tester.tap(_postGlyph(KubusGlyph.comment));
              await _land(tester);
              await tester.tap(find.text(l10n.commonReply).first);
              await _land(tester);
              final draft =
                  locale.languageCode == 'sl' ? 'Hvala!' : 'Thank you!';
              await tester.enterText(find.byType(TextField), draft);
              if (lost) {
                await tester.tap(find.byTooltip(l10n.commonSend));
                await _land(tester);
                expect(
                    find.text(locale.languageCode == 'sl'
                        ? 'Nismo mogli potrditi, da je komentar poslan. Preden ga pošlješ znova, preveri komentarje.'
                        : 'We could not confirm that your comment was sent. Check the comments before you send it again.'),
                    findsOneWidget);
              } else {
                AccountIdentity.setAccountKey('signed-in');
                await _land(tester);
                expect(
                    context
                        .read<CommunityCommentsProvider>()
                        .isLoading('shot-1'),
                    isTrue);
                expect(find.text('Lovely.'), findsNothing);
                expect(find.text(draft), findsNothing);
                gate.complete();
                await _land(tester);
                expect(
                    context
                        .read<CommunityCommentsProvider>()
                        .isLoading('shot-1'),
                    isFalse);
                expect(find.text('Lovely.'), findsOneWidget);
                // The new viewer starts a separate reply after the reload.
                expect(find.text(draft), findsNothing);
                await tester.tap(find.text(l10n.commonReply).first);
                await _land(tester);
                await tester.enterText(find.byType(TextField), draft);
                await _land(tester);
              }
              expect(find.text(draft), findsOneWidget);
              expect(find.text(l10n.communityReplyingToCommentLabel),
                  findsOneWidget);
            }
            await _write(output!, name, tester, errors);
            expect(errors, isEmpty);
          } finally {
            if (!gate.isCompleted) gate.complete();
            await _land(tester);
            collab?.stopInvitePolling();
            await _close(tester);
            SocketService().disconnect();
            await tester.pump(const Duration(seconds: 1));
            chat?.dispose();
            collab?.dispose();
          }
        });
      }

      for (final state in [
        'times',
        'comments',
        'comments-refresh',
        'comments-refresh-desktop',
        'comments-partial',
        'search',
        'groups-error',
        'groups-refresh',
        'groups-reset',
        'groups-desktop',
        'groups-query'
      ]) {
        final desktop =
            state == 'groups-desktop' || state == 'comments-refresh-desktop';
        final width = desktop ? 1440 : 320;
        final refresh = state == 'groups-refresh' || state == 'groups-desktop';
        final name =
            'large-$state-${locale.languageCode}-$width-${desktop ? 1.0 : 1.8}x';
        testWidgets(name, (tester) async {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
              tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          final pending = state == 'groups-query' ? Completer<void>() : null;
          final errors = await _pumpFeed(tester,
              size: Size(
                  width.toDouble(),
                  state == 'times' || (!desktop && state.startsWith('groups'))
                      ? 2400
                      : desktop
                          ? 1320
                          : 2000),
              locale: locale,
              textScale: desktop ? 1 : 1.8,
              failGroupRefresh: refresh,
              posts: [_posts().first, if (state == 'times') ..._repost()],
              holdGroupSearch: pending,
              failGroups: state == 'groups-error',
              failComments: state == 'comments' || state == 'comments-partial',
              failCommentRefresh: state == 'comments-refresh' ||
                  state == 'comments-refresh-desktop');
          final context = tester.element(
              find.byType(desktop ? DesktopCommunityScreen : CommunityScreen));
          final l10n = AppLocalizations.of(context)!;
          if (state.startsWith('groups')) {
            await tester.tap(find
                .text(desktop
                    ? l10n.desktopCommunityTabGroups
                    : l10n.communityGroupsTab)
                .first);
            await _land(tester);
            if (state == 'groups-reset') {
              AccountIdentity.setAccountKey('first');
              await _land(tester);
              await tester.enterText(find.byType(TextField), 'mural');
              await _land(tester);
              AccountIdentity.setAccountKey('signed-in');
              AccountIdentity.notifyListenersChanged();
              await _land(tester);
              expect(
                  tester
                      .widget<TextField>(find.byType(TextField))
                      .controller!
                      .text,
                  isEmpty);
              expect(find.text('Wall readers'), findsOneWidget);
            } else if (refresh) {
              unawaited(context
                  .read<CommunityHubProvider>()
                  .loadGroups(refresh: true, loadMore: false));
              await _land(tester);
              expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
              expect(find.text('Wall readers'), findsWidgets);
            } else if (pending != null) {
              await tester.enterText(find.byType(TextField), 'mura');
              await _land(tester);
              expect(find.text('mura'), findsOneWidget);
            } else {
              expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
              expect(find.text(l10n.communityGroupsEmptyDescription),
                  findsNothing);
            }
          } else if (state.startsWith('comments')) {
            await tester.tap(_postGlyph(KubusGlyph.comment));
            await _land(tester);
            if (state == 'comments-partial') {
              final provider = context.read<CommunityCommentsProvider>();
              unawaited(
                  provider.addComment(postId: 'shot-1', content: 'Lovely.'));
              await _land(tester);
              expect(find.text('Lovely.'), findsOneWidget);
              expect(provider.hasLoadedComments('shot-1'), isFalse);
            } else if (state == 'comments-refresh') {
              final provider = context.read<CommunityCommentsProvider>();
              unawaited(provider.loadComments('shot-1', force: true));
              await _land(tester);
              expect(find.text('Lovely.'), findsOneWidget);
              expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
              final message = tester.getRect(find.text(l10n.commonDidNotLoad));
              final retry = tester.getRect(find.text(l10n.commonRetry));
              final keptReply = tester.getRect(find.text('Lovely.'));
              expect(retry.bottom, lessThanOrEqualTo(keptReply.top));
              expect(message.top, lessThan(retry.top));
            } else if (state == 'comments-refresh-desktop') {
              final provider = context.read<CommunityCommentsProvider>();
              unawaited(provider.loadComments('shot-1', force: true));
              await _land(tester);
              expect(find.text('Lovely.'), findsOneWidget);
              expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
              final message = tester.getRect(find.text(l10n.commonDidNotLoad));
              final retry = tester.getRect(find.text(l10n.commonRetry));
              final keptReply = tester.getRect(find.text('Lovely.'));
              expect(retry.bottom, lessThanOrEqualTo(keptReply.top));
              expect(message.top, lessThan(retry.top));
            }
            expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
            expect(find.text(l10n.commonRetry), findsOneWidget);
          } else if (state == 'search') {
            await tester.tap(find.byTooltip(l10n.commonSearch));
            await _land(tester);
            await tester.enterText(find.byType(TextField), 'mu');
            await _land(tester);
            expect(find.text('Mura Kos'), findsOneWidget);
          }
          await _write(output!, name, tester, errors);
          pending?.complete();
          await _land(tester);
          expect(errors, isEmpty);
          await _close(tester);
        });
      }
    }
    for (final shot in <({
      String name,
      Size size,
      Locale locale,
      double textScale,
      Brightness brightness,
    })>[
      (
        name: 'feed-en-390x844-light',
        size: const Size(390, 844),
        locale: const Locale('en'),
        textScale: 1,
        brightness: Brightness.light,
      ),
      (
        name: 'feed-en-390x844-dark',
        size: const Size(390, 844),
        locale: const Locale('en'),
        textScale: 1,
        brightness: Brightness.dark,
      ),
      (
        name: 'feed-sl-320x844-light',
        size: const Size(320, 844),
        locale: const Locale('sl'),
        textScale: 1,
        brightness: Brightness.light,
      ),
      (
        name: 'feed-sl-390x844-light',
        size: const Size(390, 844),
        locale: const Locale('sl'),
        textScale: 1,
        brightness: Brightness.light,
      ),
      (
        name: 'feed-en-768x1024-light',
        size: const Size(768, 1024),
        locale: const Locale('en'),
        textScale: 1,
        brightness: Brightness.light,
      ),
    ]) {
      testWidgets(shot.name, (tester) async {
        final errors = await _pumpFeed(
          tester,
          size: shot.size,
          locale: shot.locale,
          textScale: shot.textScale,
          brightness: shot.brightness,
          posts: _posts(),
        );
        expect(find.byType(CommunityPostCard), findsWidgets);
        await _write(output!, shot.name, tester, errors);
        await _close(tester);
      });
    }

    // The open search panel with a profile and an artwork among the results.
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      final name = 'search-${locale.languageCode}-390x844-light';
      testWidgets(name, (tester) async {
        final errors = await _pumpFeed(
          tester,
          size: const Size(390, 844),
          locale: locale,
          posts: _posts(),
        );
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        await tester.tap(find.byTooltip(l10n.commonSearch));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.enterText(
            find.descendant(
                of: find.byType(CommunityFeedHeader),
                matching: find.byType(TextField)),
            'mu');
        await _land(tester);
        expect(find.text('Mura Kos'), findsOneWidget);
        await _write(output!, name, tester, errors);
        await _close(tester);
      });
    }

    // The empty Feed: the contribution entry and the flat empty state.
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      final width = locale.languageCode == 'sl' ? 320.0 : 390.0;
      final name = 'empty-${locale.languageCode}-${width.toInt()}x844-light';
      testWidgets(name, (tester) async {
        final errors = await _pumpFeed(
          tester,
          size: Size(width, 844),
          locale: locale,
        );
        await _land(tester);
        // One plain line, no card: this reader starts on For you (Discover).
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        expect(find.byType(EmptyStateCard), findsNothing);
        expect(find.text(l10n.communityDiscoverEmptyTitle), findsOneWidget);
        await _write(output!, name, tester, errors);
        await _close(tester);
      });
    }

    // A repost with its quoted pictures, and a post whose words are cut.
    for (final (locale, width) in const <(Locale, double)>[
      (Locale('en'), 390),
      (Locale('sl'), 320),
    ]) {
      final name = 'repost-${locale.languageCode}-${width.toInt()}x844-light';
      testWidgets(name, (tester) async {
        final errors = await _pumpFeed(
          tester,
          size: Size(width, 844),
          locale: locale,
          posts: _repost(),
        );
        await _write(output!, name, tester, errors);
        await _close(tester);
      });
    }

    // The Art section with nothing to show.
    for (final (locale, width) in const <(Locale, double)>[
      (Locale('en'), 390),
      (Locale('sl'), 320),
    ]) {
      final name =
          'art-empty-${locale.languageCode}-${width.toInt()}x844-light';
      testWidgets(name, (tester) async {
        final errors = await _pumpFeed(
          tester,
          size: Size(width, 844),
          locale: locale,
          discovery: await _artDiscovery(empty: true),
        );
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        await tester.tap(find.text(l10n.communityArtTab));
        await _land(tester);
        expect(find.text(l10n.communityArtDiscoveryEmptyTitle), findsOneWidget);
        await _write(output!, name, tester, errors);
        await _close(tester);
      });
    }

    // The first load of a section, and the Groups error in both themes.
    testWidgets('loading-en-390x844-light', (tester) async {
      final hold = Completer<void>();
      final errors = await _pumpFeed(
        tester,
        size: const Size(390, 844),
        posts: _posts(),
        hold: hold,
      );
      await _write(output!, 'loading-en-390x844-light', tester, errors);
      hold.complete();
      await _land(tester);
      await _close(tester);
    });
    for (final (locale, width, scale, brightness)
        in const <(Locale, double, double, Brightness)>[
      (Locale('en'), 390, 1, Brightness.light),
      (Locale('en'), 390, 1, Brightness.dark),
      (Locale('sl'), 320, 1.8, Brightness.light),
    ]) {
      // Tall enough at large text that the banner is in the picture.
      final height = scale == 1 ? 844 : 1800;
      final name = 'groups-error-${locale.languageCode}-${width.toInt()}'
          'x$height-${brightness.name}${scale == 1 ? '' : '-${scale}x'}';
      testWidgets(name, (tester) async {
        final errors = await _pumpFeed(
          tester,
          size: Size(width, height.toDouble()),
          locale: locale,
          textScale: scale,
          brightness: brightness,
          failGroups: true,
        );
        final l10n =
            AppLocalizations.of(tester.element(find.byType(CommunityScreen)))!;
        await tester.tap(find.text(l10n.communityGroupsTab));
        await _land(tester);
        await _write(output!, name, tester, errors);
        await _close(tester);
      });
    }

    // The Groups and Art sections.
    for (final section in const <String>['groups', 'art']) {
      for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
        final width = locale.languageCode == 'sl' ? 320.0 : 390.0;
        final name =
            '$section-${locale.languageCode}-${width.toInt()}x844-light';
        testWidgets(name, (tester) async {
          final errors = await _pumpFeed(
            tester,
            size: Size(width, 844),
            locale: locale,
            posts: _posts(),
            discovery: section == 'art' ? await _artDiscovery() : null,
          );
          final l10n = AppLocalizations.of(
              tester.element(find.byType(CommunityScreen)))!;
          await tester.tap(find.text(section == 'art'
              ? l10n.communityArtTab
              : l10n.communityGroupsTab));
          await _land(tester);
          await _write(output!, name, tester, errors);
          await _close(tester);
        });
      }
    }
  },
      skip: output == null || output.trim().isEmpty
          ? 'Set KUBUS_FEED_VISUAL_OUTPUT to write the Feed screenshots.'
          : false);
}

List<Map<String, dynamic>> _posts() {
  final now = DateTime.now().toUtc();
  return <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'shot-1',
      'authorId': 'user-1',
      'authorName': 'Ana Umetnica',
      'content': 'The light finally reached the far wall at six. '
          'Worth the wait.',
      'createdAt': now.subtract(const Duration(hours: 2)).toIso8601String(),
      'likeCount': 24,
      'commentCount': 3,
      'shareCount': 2,
      'tags': <String>['mural'],
      'location': <String, dynamic>{
        'name': 'Cukrarna',
        'lat': 46.0517,
        'lng': 14.5131,
      },
    },
    <String, dynamic>{
      'id': 'shot-2',
      'authorId': 'user-2',
      'authorName': 'Maja Novak',
      'content': 'Notes from the opening: three rooms, one river.',
      'createdAt': now.subtract(const Duration(hours: 5)).toIso8601String(),
      'likeCount': 7,
      'commentCount': 0,
    },
  ];
}

List<Map<String, dynamic>> _repost() {
  final now = DateTime.now().toUtc();
  return <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'shot-repost',
      'authorId': 'user-2',
      'authorName': 'Maja Novak',
      'content': 'Worth the walk.',
      'createdAt': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'likeCount': 4,
      'commentCount': 1,
      'postType': 'repost',
      'originalPostId': 'shot-1',
      'originalPost': <String, dynamic>{
        ..._posts().first,
        'content': 'The light finally reached the far wall at six. Worth the '
            'wait. We walked the whole riverside twice, once with the camera '
            'and once without it, and the second walk showed more. A long '
            'caption keeps its first lines and offers the rest, so the '
            'picture stays in view while the words stay one tap away.',
        'mediaUrls': <String>[
          'https://example.test/uploads/a.jpg',
          'https://example.test/uploads/b.jpg',
          'https://example.test/uploads/c.jpg',
        ],
      },
    },
  ];
}

/// The search suggestions and groups the screenshot backend serves.
const List<Map<String, dynamic>> _suggestions = <Map<String, dynamic>>[
  <String, dynamic>{
    'type': 'profile',
    'label': 'Mura Kos',
    'id': 'wallet-mura',
    'walletAddress': 'wallet-mura',
    'detail': '@mura',
  },
  <String, dynamic>{
    'type': 'artwork',
    'label': 'Mural by the river',
    'id': 'art-mural',
    'detail': 'Ana Umetnica',
  },
];

List<Map<String, dynamic>> _groups() => <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'g-walls',
        'name': 'Wall readers',
        'description': 'One wall a week, read together.',
        'isPublic': true,
        'ownerWallet': '',
        'memberCount': 9,
        'isMember': true,
        'isOwner': false,
      },
      <String, dynamic>{
        'id': 'g-river',
        'name': 'River walkers',
        'description': 'We walk the river and look at the walls.',
        'isPublic': true,
        'ownerWallet': '',
        'memberCount': 4,
        'isMember': false,
        'isOwner': false,
        'latestPost': <String, dynamic>{
          'id': 'gp-1',
          'content': 'A new mural under the bridge.',
          'createdAt': DateTime.now()
              .subtract(const Duration(hours: 3))
              .toUtc()
              .toIso8601String(),
        },
      },
    ];

/// An Art section already loaded with two posts, one of them in a group.
Future<CommunityArtDiscoveryProvider> _artDiscovery({
  bool reload = false,
  bool empty = false,
}) async {
  final discovery =
      reload ? RepeatArtSources() : CommunityArtDiscoveryProvider();
  final now = DateTime.now();
  await discovery.refresh(ArtDiscoverySources(
    artFeed: (lat, lng, radius, {int limit = 30}) async => const [],
    publicPosts: ({int limit = 30}) async => empty
        ? const <CommunityPost>[]
        : [
            CommunityPost(
              id: 'post-art',
              authorIdentityData: ProfileIdentityData.fromIdentityPayload({
                'author': {
                  'displayName': 'Ana Umetnica',
                  'username': 'ana',
                  'walletAddress': 'w-ana',
                }
              }, fallbackLabel: 'x'),
              content: 'A drop by the river.',
              timestamp: now.subtract(const Duration(hours: 1)),
              tags: const ['river'],
              category: 'art_drop',
            ),
            CommunityPost(
              id: 'post-art-group',
              authorIdentityData: ProfileIdentityData.fromIdentityPayload({
                'author': {
                  'displayName': 'Bor Slikar',
                  'username': 'bor',
                  'walletAddress': 'w-bor',
                }
              }, fallbackLabel: 'x'),
              content: 'A wall the group found.',
              timestamp: now.subtract(const Duration(hours: 2)),
              group: const CommunityGroupReference(
                id: 'g-river',
                name: 'River walkers',
              ),
              location: const CommunityLocation(name: 'Cukrarna'),
            ),
          ],
    artworks: () async => const <Artwork>[],
    exhibitions: (location, radius) async => const <Exhibition>[],
    signals: () async => ArtDiscoverySignals.none,
    selectedArea: () => null,
    mapCenter: () => null,
    deviceLocation: ({required bool prompt}) async => null,
    savedLocation: () async => null,
    saveLocation: (l) async {},
    now: () => now,
  ));
  return discovery;
}

Future<void> _write(
  String output,
  String name,
  WidgetTester tester,
  List<String> errors,
) async {
  final bytes = await _capture(tester);
  final dir = Directory(output)..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(bytes);
  File('${dir.path}/$name.errors.txt').writeAsStringSync(errors.join('\n'));
}

/// Lets the fake client's answers land and the screen settle.
Future<void> _land(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _SilentChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}
}

Future<List<String>> _pumpFeed(
  WidgetTester tester, {
  required Size size,
  Locale locale = const Locale('en'),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  List<Map<String, dynamic>> posts = const <Map<String, dynamic>>[],
  CommunityArtDiscoveryProvider? discovery,
  Completer<void>? hold,
  bool failGroups = false,
  bool groupFeed = false,
  bool failGroupRefresh = false,
  bool failComments = false,
  bool failCommentRefresh = false,
  Completer<void>? holdGroupSearch,
  Completer<void>? holdReload,
  ChatProvider? chat,
  CollabProvider? collab,
  List<Map<String, dynamic>>? comments,
}) async {
  var commentReads = 0;
  var groupReads = 0;
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.method == 'GET' &&
        request.url.path == '/api/community/interactions/state') {
      // Signed-in comment reads resolve the viewer's likes separately.
      return http.Response(
        jsonEncode({
          'data': {
            'posts': [],
            'comments': [
              for (final id in (request.url.queryParameters['commentIds'] ?? '')
                  .split(','))
                if (id.isNotEmpty) {'id': id, 'isLiked': false, 'likeCount': 0},
            ],
          }
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (chat != null &&
        request.method == 'POST' &&
        request.url.path.endsWith('/comments')) {
      throw http.ClientException('dropped');
    }
    if (request.method == 'GET' &&
        (request.url.path == '/api/community/posts' ||
            request.url.path == '/api/groups/g-river/posts')) {
      if (hold != null) await hold.future;
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': posts}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (request.method == 'GET' &&
        request.url.path == '/api/search/suggestions') {
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': _suggestions}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (failCommentRefresh && request.url.path.endsWith('/comments')) {
      if (++commentReads > 1) return http.Response('{"success":false}', 500);
      return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'c1',
                'authorId': 'user-9',
                'authorName': 'Bor Slikar',
                'content': 'Lovely.',
                'createdAt': DateTime.now().toUtc().toIso8601String()
              }
            ]
          }),
          200,
          headers: const {'content-type': 'application/json'});
    }
    if (failComments && request.url.path.endsWith('/comments')) {
      if (request.method == 'POST') {
        return http.Response(
            jsonEncode({
              'data': {
                'id': 'c4',
                'authorId': 'user-9',
                'authorName': 'Bor Slikar',
                'content': 'Lovely.',
                'createdAt': DateTime.now().toUtc().toIso8601String()
              }
            }),
            201,
            headers: const {'content-type': 'application/json'});
      }
      return http.Response('{"success":false}', 500);
    }
    if (comments != null &&
        request.method == 'GET' &&
        request.url.path.endsWith('/comments')) {
      if (holdReload != null && commentReads++ > 0) await holdReload.future;
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': comments}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (request.method == 'GET' && request.url.path == '/api/groups') {
      if (holdReload != null && groupReads++ > 0) await holdReload.future;
      if (failGroups || (failGroupRefresh && groupReads++ > 0)) {
        return http.Response('{"success":false}', 500);
      }
      if (request.url.queryParameters.containsValue('mura')) {
        await holdGroupSearch?.future;
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true, 'data': _groups()}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    return http.Response('{}', 404);
  }));
  addTearDown(() => BackendApiService().setHttpClient(http.Client()));
  final handler = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: groupFeed
        ? const GroupFeedScreen(
            group: CommunityGroupSummary(
                id: 'g-river',
                name: 'River walkers',
                isPublic: true,
                ownerWallet: '',
                memberCount: 4,
                isMember: false,
                isOwner: false))
        : Builder(builder: ShellRoutes.builders[ShellRoutes.community]!),
    size: size,
    locale: locale,
    textScale: textScale,
    brightness: brightness,
    signedInProfile: chat == null
        ? null
        : UserProfile(
            id: 'owner',
            userId: 'owner',
            walletAddress: '',
            username: 'ana',
            displayName: 'Ana',
            bio: '',
            avatar: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026)),
    extraProviders: [
      if (chat != null) ChangeNotifierProvider<ChatProvider>.value(value: chat),
      if (collab != null)
        ChangeNotifierProvider<CollabProvider>.value(value: collab),
      ChangeNotifierProvider(
          create: (_) => discovery ?? CommunityArtDiscoveryProvider()),
      ChangeNotifierProvider(create: (_) => DeferredOnboardingProvider()),
      ChangeNotifierProvider(create: (_) => PresenceProvider()),
      ChangeNotifierProvider(create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider(create: (_) => ActivationPromptProvider()),
      ChangeNotifierProvider(create: (_) => PublicEntityTakeoverProvider()),
    ],
    settle: const Duration(milliseconds: 600),
  );
  FlutterError.onError = handler;
  // The fake client answers outside the test clock: let it land.
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  // Let the entrance animation finish.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return errors;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

Future<List<int>> _capture(WidgetTester tester) async {
  final boundary = tester.binding.rootElement!.renderObject!;
  final layer = boundary.debugLayer! as OffsetLayer;
  late final List<int> bytes;
  await tester.runAsync(() async {
    final image = await layer.toImage(boundary.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    bytes = data!.buffer.asUint8List();
    image.dispose();
  });
  return bytes;
}
