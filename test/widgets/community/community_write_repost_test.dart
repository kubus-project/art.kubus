import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/community/community_post_text_limits.dart';
import 'package:art_kubus/core/account_route_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/community/community_repost_flow.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

CommunityPost _post({List<String> mediaUrls = const <String>[]}) =>
    CommunityPost(
      id: 'original-post',
      authorName: 'Ada Kralj',
      content: 'A work worth a closer look.',
      mediaUrls: mediaUrls,
      timestamp: DateTime.utc(2026, 12, 20),
    );

CommunityPost _repost(CommunityPost original) => CommunityPost(
      id: 'created-repost',
      authorIdentityData: original.authorIdentityData,
      content: '',
      timestamp: DateTime.utc(2026, 12, 26),
      postType: 'repost',
      originalPostId: original.id,
      originalPost: original,
    );

class _ScriptedInteractions extends CommunityInteractionsProvider {
  int sends = 0;
  Future<CommunityPost> Function(CommunityPost original, String? content)? run;

  @override
  Future<CommunityPost> createRepost({
    required CommunityPost originalPost,
    String? content,
  }) {
    sends++;
    return run!(originalPost, content);
  }
}

Future<void> _open(
  WidgetTester tester,
  _ScriptedInteractions interactions, {
  CommunityPost? post,
  void Function(CommunityPost repost, String? content)? onSent,
  NavigatorObserver? observer,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      navigatorObservers: observer == null
          ? const <NavigatorObserver>[]
          : <NavigatorObserver>[observer],
      home: ChangeNotifierProvider<CommunityInteractionsProvider>.value(
        value: interactions,
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showCommunityWriteRepost(
                context,
                post: post ?? _post(),
                onSent: onSent ?? (_, __) {},
              ),
              child: const Text('Write repost'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Write repost'));
  await tester.pumpAndSettle();
}

Finder _repostField() => find.byType(TextFormField).last;

/// The title of the form says the same word.
Finder _repostButton() =>
    find.byKey(const ValueKey<String>('community_composer_submit'));

void main() {
  setUp(AccountIdentity.resetForTesting);

  testWidgets('a posterless film in a repost draft shows the film glyph',
      (tester) async {
    final interactions = _ScriptedInteractions()
      ..run = (post, content) async => _repost(post);
    await _open(
      tester,
      interactions,
      post: _post(mediaUrls: const ['https://example.test/clip.mp4']),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.video,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((widget) {
        if (widget is! Image) return false;
        final image = widget.image;
        return image is NetworkImage && image.url.endsWith('.mp4');
      }),
      findsNothing,
    );
  });

  testWidgets('a mixed repost preview keeps its still and remaining count',
      (tester) async {
    final interactions = _ScriptedInteractions()
      ..run = (post, content) async => _repost(post);
    await _open(
      tester,
      interactions,
      post: _post(mediaUrls: const <String>[
        'https://example.test/clip.mp4',
        'https://example.test/frame.jpg',
      ]),
    );

    expect(
        find.text('+1'),
        AppConfig.isFeatureEnabled('communityMultiMedia')
            ? findsOneWidget
            : findsNothing);
    expect(
      find.byWidgetPredicate((widget) {
        if (widget is! Image) return false;
        final image = widget.image;
        return image is NetworkImage && image.url.endsWith('/frame.jpg');
      }),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((widget) {
        if (widget is! Image) return false;
        final image = widget.image;
        return image is NetworkImage && image.url.endsWith('.mp4');
      }),
      findsNothing,
    );
  });

  testWidgets('a failed send keeps the text and offers an inline retry',
      (tester) async {
    final interactions = _ScriptedInteractions();
    interactions.run = (post, content) async {
      if (interactions.sends == 1) throw StateError('send failed');
      return _repost(post);
    };
    await _open(tester, interactions);

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    await tester.enterText(_repostField(), 'Keep these words.');
    await tester.pump();
    await tester.tap(_repostButton());
    await tester.pumpAndSettle();

    expect(find.text(l10n.communityComposerSendFailedInline), findsOneWidget);
    expect(tester.widget<TextFormField>(_repostField()).controller!.text,
        'Keep these words.');
    expect(find.text(l10n.commonRetry), findsOneWidget);

    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(interactions.sends, 2);
  });

  testWidgets('Back with words asks before closing the repost form',
      (tester) async {
    final interactions = _ScriptedInteractions()
      ..run = (post, _) async => _repost(post);
    await _open(tester, interactions);
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    await tester.enterText(_repostField(), 'Keep these words.');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text(l10n.communityComposerDiscardDraft), findsOneWidget);
    expect(tester.widget<TextFormField>(_repostField()).controller!.text,
        'Keep these words.');
  });

  testWidgets('words over the limit are not sent and stay', (tester) async {
    final interactions = _ScriptedInteractions();
    interactions.run = (post, _) async => _repost(post);
    await _open(tester, interactions);
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    final long = 'a' * (kCommunityPostMaxCharacters + 1);
    final sentence = l10n
        .communityComposerCharacterLimitExceeded(kCommunityPostMaxCharacters);

    await tester.enterText(_repostField(), long);
    await tester.pump();
    await tester.ensureVisible(_repostButton());
    await tester.tap(_repostButton());
    await tester.pumpAndSettle();

    expect(interactions.sends, 0);
    expect(find.text(sentence), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsNothing);
    expect(tester.widget<TextFormField>(_repostField()).controller!.text, long);

    await tester.enterText(_repostField(), 'Shorter.');
    await tester.pump();
    expect(find.text(sentence), findsNothing);
    await tester.ensureVisible(_repostButton());
    await tester.tap(_repostButton());
    await tester.pumpAndSettle();
    expect(interactions.sends, 1);
  });

  testWidgets('a second tap while sending creates only one repost',
      (tester) async {
    final interactions = _ScriptedInteractions();
    final pending = Completer<CommunityPost>();
    interactions.run = (_, __) => pending.future;
    await _open(tester, interactions);

    await tester.tap(_repostButton());
    await tester.pump();
    await tester.tap(
      _repostButton(),
      warnIfMissed: false,
    );
    expect(interactions.sends, 1);

    pending.complete(_repost(_post()));
    await tester.pumpAndSettle();
    expect(interactions.sends, 1);
  });

  testWidgets('leaving still asks about words after the session changes',
      (tester) async {
    final interactions = _ScriptedInteractions()
      ..run = (post, content) async => _repost(post);
    await _open(tester, interactions);
    await tester.enterText(_repostField(), 'Keep these words.');
    await tester.pump();
    AccountIdentity.setAccountKey('account-a');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();

    final cancel = find.text(
      AppLocalizations.of(tester.element(find.byType(Scaffold)))!.commonCancel,
    );
    await tester.tap(cancel.first);
    await tester.pumpAndSettle();
    expect(find.text('Keep these words.'), findsOneWidget);
    expect(
      find.text(AppLocalizations.of(tester.element(find.byType(Scaffold)))!
          .communityComposerDiscardDraft),
      findsOneWidget,
    );
  });

  testWidgets('an outdated repost answer ends busy without an error',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final pending = Completer<CommunityPost>();
    final interactions = _ScriptedInteractions()
      ..run = (_, __) => pending.future;
    var sent = 0;
    await _open(
      tester,
      interactions,
      onSent: (_, __) => sent++,
    );

    await tester.tap(_repostButton());
    await tester.pump();
    expect(interactions.sends, 1);
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    pending.complete(_repost(_post()));
    await tester.pumpAndSettle();

    final submit = tester.widget<KubusSquareButton>(_repostButton());
    expect(submit.isLoading, isFalse);
    expect(find.text('Keep these words.'), findsNothing);
    expect(sent, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('another account takeover closes the repost sheet',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final observer = AccountRouteObserver();
    addTearDown(observer.dispose);
    final interactions = _ScriptedInteractions()
      ..run = (post, content) async => _repost(post);
    await _open(tester, interactions, observer: observer);
    expect(_repostButton(), findsOneWidget);

    AccountIdentity.setAccountKey('account-b');
    await tester.pumpAndSettle();
    expect(_repostButton(), findsNothing);
  });
}
