import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/community/community_repost_flow.dart';
import 'package:art_kubus/widgets/community/community_likes_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const _wallet = 'RepostWa11etAddressForTheSheetRow1111111AAAA';

final _post = CommunityPost(
  id: 'post',
  authorId: 'author',
  authorName: 'Maja',
  content: 'Words',
  timestamp: DateTime(2026, 12, 12),
);

const _viewerId = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';

CommunityPost _repostBy(String accountId) => CommunityPost(
      id: 'repost-$accountId',
      authorIdentityData: ProfileIdentityData.fromIdentityPayload(
        {
          'author': {'userId': accountId, 'displayName': 'Maja'}
        },
        fallbackLabel: 'Unknown author',
      ),
      content: 'Words',
      postType: 'repost',
      timestamp: DateTime(2026, 12, 12),
    );

class _Viewer extends ProfileProvider {
  @override
  bool isCurrentAccountActor({String? accountId, String? wallet}) =>
      accountId == _viewerId;
}

void main() {
  setUp(() => BackendApiService().setAuthTokenForTesting('signed-in'));
  tearDown(() => BackendApiService().setAuthTokenForTesting(null));

  Future<AppLocalizations> open(
    WidgetTester tester,
    Future<List<Map<String, dynamic>>> Function() loader,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                showCommunityRepostsSheet(
                  context: context,
                  loader: loader,
                  formatTimeAgo: (at) => 'on day ${at.day}',
                );
              },
              child: const Text('Open reposts'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open reposts'));
    await settle(tester);
    return AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
  }

  testWidgets('a repost shows who, their words and when, never raw data',
      (tester) async {
    final l10n = await open(
      tester,
      () async => [
        {
          'user': {
            'walletAddress': _wallet,
            'displayName': 'Neža Kralj',
            'username': 'neza',
          },
          'repostComment': 'Go and see this one.',
          'createdAt': '2026-12-20T10:00:00.000Z',
        },
        {
          'user': {
            'walletAddress': _wallet,
            'displayName': 'Quiet person',
            'username': 'quiet',
          },
          'repostComment': '',
          'createdAt': null,
        },
      ],
    );

    expect(find.text(l10n.communityRepostedByTitle), findsOneWidget);
    expect(find.text('Neža Kralj'), findsOneWidget);
    expect(find.text('@neza'), findsOneWidget);
    expect(find.text('Go and see this one.'), findsOneWidget);
    expect(find.text('on day 20'), findsOneWidget);
    expect(find.text('Quiet person'), findsOneWidget);
    expect(find.textContaining('on day'), findsOneWidget);
    expect(find.textContaining('2026-12-20'), findsNothing);
    expect(find.textContaining('Wa11et'), findsNothing);
  });

  testWidgets('two people without a handle can be told apart', (tester) async {
    await open(
      tester,
      () async => [
        for (final wallet in const [
          'FirstWa11etAddressForTheSheetRow1111111AAAA',
          'SecondWa11etAddressForTheSheetRow111111BBBB',
        ])
          {
            'user': {'walletAddress': wallet, 'displayName': 'Same name'},
            'createdAt': '2026-12-20T10:00:00.000Z',
          },
      ],
    );

    expect(find.text('Same name'), findsNWidgets(2));
    expect(
      find.text('Firs...AAAA'),
      AppConfig.web3Enabled ? findsOneWidget : findsNothing,
    );
    expect(
      find.text('Seco...BBBB'),
      AppConfig.web3Enabled ? findsOneWidget : findsNothing,
    );
    expect(find.textContaining('Wa11et'), findsNothing);
  });

  testWidgets('the sheet is as tall as the people in it', (tester) async {
    Map<String, dynamic> person(int i) => {
          'user': {
            'walletAddress': _wallet,
            'displayName': 'Person $i',
            'username': 'person$i',
          },
          'createdAt': '2026-12-20T10:00:00.000Z',
        };
    await open(tester, () async => [person(1)]);
    expect(tester.getSize(find.byType(ListView)).height, lessThan(120));
    await tester.pumpWidget(const SizedBox());
    await open(tester, () async => [for (var i = 0; i < 40; i++) person(i)]);
    expect(tester.getSize(find.byType(ListView)).height, closeTo(360, 1));
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await settle(tester);
    expect(find.text('Person 39'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no reposts yet says so', (tester) async {
    final l10n = await open(tester, () async => const []);
    expect(find.text(l10n.communityNoRepostsTitle), findsOneWidget);
    expect(find.text(l10n.communityNoRepostsDescription), findsOneWidget);
  });

  testWidgets('a failed read offers Retry and then shows its answer',
      (tester) async {
    var reads = 0;
    final l10n = await open(tester, () async {
      reads++;
      if (reads == 1) throw StateError('read failed');
      return [
        {
          'user': {'displayName': 'Neža Kralj', 'username': 'neza'},
          'createdAt': '2026-12-20T10:00:00.000Z',
        },
      ];
    });
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.communityNoRepostsTitle), findsNothing);

    await tester.tap(find.text(l10n.commonRetry));
    await settle(tester);
    expect(reads, 2);
    expect(find.text('Neža Kralj'), findsOneWidget);
  });

  testWidgets('repost asks quick or with comment before writing',
      (tester) async {
    CommunityRepostChoice? choice;
    var quickCalls = 0;
    var writeCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                choice = await showCommunityRepostFlow(
                  context,
                  post: _post,
                  onQuickRepost: () {
                    quickCalls++;
                  },
                  onWriteRepost: () {
                    writeCalls++;
                  },
                );
              },
              child: const Text('Open repost choices'),
            ),
          ),
        ),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    await tester.tap(find.text('Open repost choices'));
    await settle(tester);
    expect(find.text(l10n.communityQuickRepostAction), findsOneWidget);
    expect(find.text(l10n.communityRepostWithCommentAction), findsOneWidget);
    expect(find.text(l10n.communityUnrepostAction), findsNothing);

    await tester.tap(find.text(l10n.communityRepostWithCommentAction));
    await settle(tester);
    expect(choice, CommunityRepostChoice.withComment);
    expect(quickCalls, 0);
    expect(writeCalls, 1);
  });

  testWidgets('a guest who reposts is asked for an account first',
      (tester) async {
    BackendApiService().setAuthTokenForTesting(null);
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showCommunityRepostFlow(
                context,
                post: _post,
                onQuickRepost: () => calls++,
                onWriteRepost: () => calls++,
              ),
              child: const Text('Open repost choices'),
            ),
          ),
        ),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    await tester.tap(find.text('Open repost choices'));
    await settle(tester);
    expect(find.text(l10n.communityQuickRepostAction), findsNothing);
    expect(find.text(l10n.activationGateHaveAccount), findsOneWidget);
    await tester.tap(find.text(l10n.activationGateNotNow));
    await settle(tester);
    expect(find.text(l10n.communityQuickRepostAction), findsNothing);
    expect(calls, 0);
  });

  testWidgets('the viewer\'s own repost offers undo as its only action',
      (tester) async {
    CommunityRepostChoice? choice;
    var undoCalls = 0;
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileProvider>(
        create: (_) => _Viewer(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: ValueListenableBuilder(
            valueListenable: shown,
            builder: (_, on, __) => !on
                ? const SizedBox()
                : Builder(
                    builder: (context) => Scaffold(
                      body: Column(
                        children: [
                          for (final (words, author) in [
                            ('Open existing repost choices', _viewerId),
                            ('Open another repost', 'someone-else'),
                          ])
                            TextButton(
                              onPressed: () async {
                                choice = await showCommunityRepostFlow(
                                  context,
                                  post: _repostBy(author),
                                  onQuickRepost: () {},
                                  onWriteRepost: () {},
                                  onUndo: () {
                                    undoCalls++;
                                  },
                                );
                              },
                              child: Text(words),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    await tester.tap(find.text('Open existing repost choices'));
    await settle(tester);
    expect(find.text(l10n.communityUnrepostAction), findsOneWidget);
    expect(find.text(l10n.communityQuickRepostAction), findsNothing);
    expect(find.text(l10n.communityRepostWithCommentAction), findsNothing);

    await tester.tap(find.text(l10n.communityUnrepostAction));
    await settle(tester);
    expect(choice, CommunityRepostChoice.undo);
    expect(undoCalls, 1);

    // A page that went away under the sheet takes nothing back.
    await tester.tap(find.text('Open existing repost choices'));
    await settle(tester);
    shown.value = false;
    await settle(tester);
    await tester.tap(find.text(l10n.communityUnrepostAction));
    await settle(tester);
    expect(undoCalls, 1);
    shown.value = true;
    await settle(tester);

    await tester.tap(find.text('Open another repost'));
    await settle(tester);
    expect(find.text(l10n.communityUnrepostAction), findsNothing);
    expect(find.text(l10n.communityQuickRepostAction), findsOneWidget);
  });
}

/// The waiting drawing never stops moving, so frames are counted instead.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
