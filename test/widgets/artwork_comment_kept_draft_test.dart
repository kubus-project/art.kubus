import 'dart:async';

import 'package:art_kubus/core/record_page_memory.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/detail/artwork_engagement_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/artwork_page_fixture.dart';

/// Records what is sent, and can refuse it.
class _SentComments extends SampleProvider {
  bool refuse = false;

  /// Holds an answer back until it completes.
  Completer<void>? held;
  final sent = <(String, String?)>[];

  @override
  Future<void> addComment({
    required String artworkId,
    required String content,
    String? parentCommentId,
  }) async {
    sent.add((content, parentCommentId));
    await held?.future;
    if (refuse) throw Exception('refused');
  }
}

UserProfile _viewer() => UserProfile(
      id: 'fixture-owner',
      userId: 'fixture-owner',
      walletAddress: '',
      username: 'fixture-owner',
      displayName: 'fixture-owner',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

PendingActionIntent _kept({String? parent, String? author}) =>
    PendingActionIntent.create(
      actionType: PendingActionType.comment,
      targetType: PendingActionTargetType.artwork,
      targetId: artworkKey,
      returnRoute: '/a/$artworkKey',
      sourceScreen: 'artwork_engagement',
      draftText: 'Words before sign in',
      replyToCommentId: parent,
      replyToAuthorName: author,
    )!;

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  const service = PendingActionService();

  setUp(RecordPageMemory.resetForTest);

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// The comments card of an artwork, for the signed-in account of the page
  /// fixture, with a provider for kept actions above it.
  Future<PendingActionProvider> showCard(
    WidgetTester tester,
    _SentComments provider, {
    ValueNotifier<Artwork?>? shown,
    double sideGutter = 21,
    bool initiallyExpanded = true,
    VoidCallback? onClose,
  }) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showWork(tester, const Size(390, 844),
        edited: true, sample: provider, initialProfile: _viewer());
    final viewer = provider.viewer;
    final pending = PendingActionProvider(service: service)
      ..bindIdentityOwner(viewer);
    addTearDown(pending.dispose);
    await pending.restore();
    final work = provider.getArtworkById(artworkKey)!;
    shown?.value = work;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
        ChangeNotifierProvider<ProfileProvider>.value(value: viewer),
        ChangeNotifierProvider<PendingActionProvider>.value(value: pending),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ValueListenableBuilder<Artwork?>(
              valueListenable: shown ?? ValueNotifier(work),
              builder: (_, artwork, __) => ArtworkCommentsExpandableCard(
                artwork: artwork!,
                isSignedIn: true,
                sideGutter: sideGutter,
                initiallyExpanded: initiallyExpanded,
                onClose: onClose,
              ),
            ),
          ),
        ),
      ),
    ));
    await frames(tester);
    return pending;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets('a composer that kept its words still ends the kept comment',
      (tester) async {
    final provider = _SentComments();
    final pending = await showCard(tester, provider);
    expect(tester.getRect(find.textContaining(l10n.commonComments).first).left,
        21);
    // The composer stayed open under the sign-in with its words in it.
    await tester.enterText(find.byType(TextField), 'Words before sign in');
    await tester.pump();
    await service.save(_kept().copyWith(
      status: PendingActionStatus.entryRestored,
      capturedByUserId: 'fixture-owner',
    ));
    await pending.restore();
    await frames(tester);
    expect(pending.pending, isNotNull);

    await tester.tap(find.widgetWithText(KubusSquareButton, l10n.commonSend));
    await frames(tester);

    expect(provider.sent, [('Words before sign in', null)]);
    expect(await service.read(), isNull,
        reason: 'a sent comment is not offered again as a draft');
    await close(tester);
  });

  testWidgets('map comments can meet the surrounding panel gutter',
      (tester) async {
    await showCard(tester, _SentComments(), sideGutter: 0);

    expect(
        tester.getRect(find.textContaining(l10n.commonComments).first).left, 0);
    await close(tester);
  });

  testWidgets('comments stay open in a sheet with a close action',
      (tester) async {
    var closeTaps = 0;
    await showCard(
      tester,
      _SentComments(),
      initiallyExpanded: false,
      onClose: () => closeTaps++,
    );

    expect(find.byTooltip(l10n.commonCollapse), findsNothing);
    expect(find.byTooltip(l10n.commonRefresh), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    final closeIcon = find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.close,
    );
    expect(closeIcon, findsOneWidget);
    final panelRect = tester.getRect(
      find.byKey(const ValueKey<String>('map-comments-ground')),
    );
    expect(tester.getRect(closeIcon).right, closeTo(panelRect.right - 21, 0.5));

    final closeTarget = find.byTooltip(l10n.commonClose);
    expect(tester.getSize(closeTarget), const Size(44, 44));
    await tester.tap(closeTarget);
    expect(closeTaps, 1);
    await close(tester);
  });

  testWidgets('a late answer leaves the words begun meanwhile', (tester) async {
    final provider = _SentComments()..held = Completer<void>();
    final shown = ValueNotifier<Artwork?>(null);
    addTearDown(shown.dispose);
    await showCard(tester, provider, shown: shown);
    String words() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    final send = find.widgetWithText(KubusSquareButton, l10n.commonSend);

    // The map's panel goes on to the next work while the first one answers.
    await tester.enterText(find.byType(TextField), 'About the first work');
    await tester.tap(send);
    await frames(tester);
    expect(provider.sent, [('About the first work', null)]);
    shown.value = shown.value!.copyWith(id: 'work-3');
    await frames(tester);
    expect(words(), isEmpty);
    await tester.enterText(find.byType(TextField), 'About the second');
    provider.held!.complete();
    await frames(tester);
    expect(words(), 'About the second');

    // Its own answer still empties the field.
    await tester.tap(send);
    await frames(tester);
    expect(words(), isEmpty);
    await close(tester);
  });

  testWidgets('words begun stay when the card closes, until they are sent',
      (tester) async {
    final provider = _SentComments();
    final shown = ValueNotifier<Artwork?>(null);
    addTearDown(shown.dispose);
    await showCard(tester, provider, shown: shown);
    String words() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    await tester.enterText(find.byType(TextField), 'Half a thought');
    await close(tester);

    await showCard(tester, provider, shown: shown);
    expect(words(), 'Half a thought');
    // The next work has its own words, and the first one keeps its.
    final first = shown.value!;
    shown.value = first.copyWith(id: 'work-3');
    await frames(tester);
    expect(words(), isEmpty);
    shown.value = first;
    await frames(tester);
    expect(words(), 'Half a thought');

    // Sent while the card closes: not offered again.
    provider.held = Completer<void>();
    await tester.tap(find.widgetWithText(KubusSquareButton, l10n.commonSend));
    await frames(tester);
    await close(tester);
    provider.held!.complete();
    await tester.pump(const Duration(seconds: 1));
    await showCard(tester, provider, shown: shown);
    expect(provider.sent, [('Half a thought', null)]);
    expect(words(), isEmpty);
    await close(tester);
  });

  testWidgets('a late answer leaves the words of the next account',
      (tester) async {
    final provider = _SentComments()..held = Completer<void>();
    await showCard(tester, provider);
    await tester.enterText(find.byType(TextField), 'The same words');
    await tester.tap(find.widgetWithText(KubusSquareButton, l10n.commonSend));
    await frames(tester);
    expect(provider.sent, hasLength(1));

    // The account is left while the comment is still on its way, and the next
    // one begins the same words on the same work.
    RecordPageMemory.forget();
    final next =
        RecordPageMemory.of(ShareEntityType.artwork, 'comments/$artworkKey')
          ..write(
              text: 'The same words',
              replyToCommentId: null,
              replyToAuthorName: null);
    provider.held!.complete();
    await frames(tester);
    expect(next.draft?.text, 'The same words');
    await close(tester);
  });

  testWidgets('leaving a restored reply keeps whom it answers', (tester) async {
    final provider = _SentComments();
    final pending = await showCard(tester, provider);
    await service.save(_kept(parent: 'first', author: 'Ana').copyWith(
      status: PendingActionStatus.entryRestored,
      capturedByUserId: 'fixture-owner',
    ));
    await pending.restore();
    await frames(tester);
    expect(find.text(l10n.postDetailReplyingToLabel('Ana')), findsOneWidget);

    await close(tester);

    final kept = await service.read();
    expect(kept?.draftText, 'Words before sign in');
    expect(kept?.replyToCommentId, 'first');
    expect(kept?.replyToAuthorName, 'Ana');
  });

  testWidgets('a refused reply is still a reply when it is sent again',
      (tester) async {
    final provider = _SentComments()..refuse = true;
    final pending = await showCard(tester, provider);
    await service.save(_kept(parent: 'first', author: 'Ana').copyWith(
      status: PendingActionStatus.entryRestored,
      capturedByUserId: 'fixture-owner',
    ));
    await pending.restore();
    await frames(tester);

    await tester.tap(find.widgetWithText(KubusSquareButton, l10n.commonSend));
    await frames(tester);
    expect(find.text(l10n.postDetailReplyingToLabel('Ana')), findsOneWidget);
    provider.refuse = false;
    await tester.tap(find.widgetWithText(KubusSquareButton, l10n.commonSend));
    await frames(tester);

    expect(provider.sent, [
      ('Words before sign in', 'first'),
      ('Words before sign in', 'first'),
    ]);
    expect(find.text(l10n.postDetailReplyingToLabel('Ana')), findsNothing);
    expect(await service.read(), isNull);
    await close(tester);
  });
}
