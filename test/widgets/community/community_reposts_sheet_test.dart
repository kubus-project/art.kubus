import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/community/community_likes_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _wallet = 'RepostWa11etAddressForTheSheetRow1111111AAAA';

void main() {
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
}

/// The waiting drawing never stops moving, so frames are counted instead.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
