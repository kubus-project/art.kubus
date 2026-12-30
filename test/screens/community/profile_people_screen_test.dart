import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/community/profile_people_screen.dart';
import 'package:art_kubus/screens/community/profile_screen_methods.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/profile/profile_people_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/spatial_page_test_harness.dart';

const _subject = 'subject-wallet-000000000000000000000000000000000000';

List<Map<String, dynamic>> _rows(int start, int count) => List.generate(
      count,
      (index) => <String, dynamic>{
        'walletAddress':
            'person-${start + index}-000000000000000000000000000000000000',
        'displayName': 'Person ${start + index}',
        'username': 'person_${start + index}',
      },
    );

Future<void> _pumpPeoplePage(
  WidgetTester tester, {
  required ProfilePeoplePageLoader pageLoader,
  int? totalCount,
  ProfilePeopleScreenKind kind = ProfilePeopleScreenKind.followers,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  ProfileProvider? profileProvider,
  PendingActionProvider? pendingProvider,
  List<Map<String, dynamic>>? initialRows,
  bool refreshOnOpen = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final profile = profileProvider ?? ProfileProvider();
  if (profileProvider == null) addTearDown(profile.dispose);
  final page = spatialPageTestHarness(
    accountId: 'people-screen-test',
    profileProvider: profile,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: brightness == Brightness.dark
          ? ThemeProvider().darkTheme
          : ThemeProvider().lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: ProfilePeopleScreen(
          walletAddress: _subject,
          kind: kind,
          totalCount: totalCount,
          initialRows: initialRows,
          refreshOnOpen: refreshOnOpen,
          pageLoader: pageLoader,
          prefetchPeople: false,
        ),
      ),
    ),
  );
  await tester.pumpWidget(
    pendingProvider == null
        ? page
        : ChangeNotifierProvider<PendingActionProvider>.value(
            value: pendingProvider,
            child: page,
          ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => BackendApiService().setAuthTokenForTesting(null));

  testWidgets('reads 120 rows from server pages and keeps the profile total',
      (tester) async {
    final requestedPages = <int>[];
    await _pumpPeoplePage(
      tester,
      totalCount: 120,
      pageLoader: (page, {required force}) async {
        requestedPages.add(page);
        return switch (page) {
          1 => _rows(0, 50),
          2 => _rows(50, 50),
          3 => _rows(100, 20),
          _ => const <Map<String, dynamic>>[],
        };
      },
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusSquareTitle && widget.title == 'Followers',
      ),
      findsOneWidget,
    );
    expect(find.text('120'), findsOneWidget);
    expect(find.text('Person 49'), findsOneWidget);
    expect(find.text('Person 50'), findsNothing);

    await _tapVisible(tester, find.text('Load more'));
    expect(find.text('Person 99'), findsOneWidget);
    await _tapVisible(tester, find.text('Load more'));
    expect(find.text('Person 119'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
    expect(requestedPages, <int>[1, 2, 3]);
  });

  testWidgets('an unknown profile total is not replaced with zero',
      (tester) async {
    await _pumpPeoplePage(
      tester,
      pageLoader: (page, {required force}) async => _rows(0, 1),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusSquareTitle && widget.title == 'Followers',
      ),
      findsOneWidget,
    );
    expect(find.text('0'), findsNothing);
  });

  testWidgets('a person named on two pages stands once', (tester) async {
    await _pumpPeoplePage(
      tester,
      totalCount: 100,
      pageLoader: (page, {required force}) async => page == 1
          ? _rows(0, 50)
          : <Map<String, dynamic>>[_rows(0, 1).single, ..._rows(50, 48)],
    );
    await _tapVisible(tester, find.text('Load more'));

    expect(find.text('Person 0'), findsOneWidget);
    expect(find.text('Person 97'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
    expect(find.text('Load more'), findsNothing);

    // The title and its figure have left the tree at the foot of the list.
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pump();
    expect(find.text('98'), findsOneWidget);
  });

  testWidgets('a hidden profile named on two pages is counted once',
      (tester) async {
    // The server's shape: nobody is named, the moment of the follow is there.
    Map<String, dynamic> hidden(String followedAt) => <String, dynamic>{
          'walletAddress': null,
          'username': null,
          'displayName': null,
          'avatar': null,
          'followedAt': followedAt,
        };
    final twice = hidden('2026-12-01T10:00:00.123Z');
    await _pumpPeoplePage(
      tester,
      totalCount: 51,
      pageLoader: (page, {required force}) async => page == 1
          ? [..._rows(0, 48), twice, hidden('2026-12-01T10:00:00.123Z')]
          : [twice, hidden('2026-11-30T09:00:00.456Z')],
    );
    await _tapVisible(tester, find.text('Load more'));

    // Two people followed at the very same moment, one more earlier.
    expect(find.text('3 profiles are not public.'), findsOneWidget);
  });

  testWidgets('people without a public profile are counted, not a failed read',
      (tester) async {
    await _pumpPeoplePage(
      tester,
      totalCount: 4,
      pageLoader: (page, {required force}) async => <Map<String, dynamic>>[
        ..._rows(0, 1),
        // The server's shape for a profile that is private or closed.
        for (var i = 0; i < 2; i++)
          <String, dynamic>{
            'walletAddress': null,
            'username': null,
            'displayName': null,
            'avatar': null,
          },
        <String, dynamic>{
          'walletAddress': null,
          'username': 'walletless',
          'displayName': 'Somebody without a wallet',
        },
      ],
    );

    expect(find.text('Person 0'), findsOneWidget);
    expect(find.text('Somebody without a wallet'), findsOneWidget);
    expect(find.text('2 profiles are not public.'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
  });

  testWidgets('a list shorter than the profile figure shows its own length',
      (tester) async {
    await _pumpPeoplePage(
      tester,
      totalCount: 12,
      pageLoader: (page, {required force}) async => _rows(0, 3),
    );

    expect(find.text('3'), findsOneWidget);
    expect(find.text('12'), findsNothing);
    expect(find.text('This did not load.'), findsNothing);
  });

  testWidgets('a failed next page keeps the rows and repeats that page',
      (tester) async {
    final pages = <int>[];
    var fail = true;
    await _pumpPeoplePage(
      tester,
      totalCount: 60,
      pageLoader: (page, {required force}) async {
        pages.add(page);
        if (page == 1) return _rows(0, 50);
        if (fail) throw StateError('private');
        return _rows(50, 10);
      },
    );
    await _tapVisible(tester, find.text('Load more'));
    expect(find.text('Person 49'), findsOneWidget);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('This did not load.')).dy,
      greaterThan(tester.getTopLeft(find.text('Person 49')).dy),
    );
    fail = false;
    await _tapVisible(tester, find.text('Retry'));
    expect(find.text('Person 59'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
    expect(pages, <int>[1, 2, 2]);
  });

  for (final width in const [1100.0, 1440.0, 2000.0]) {
    // Above 1440 the page keeps its measure and stands in the middle.
    final centred = width > 1440 ? (width - 1440) / 2 : 0.0;
    testWidgets('the wide list starts on the page line at $width',
        (tester) async {
      await _pumpPeoplePage(tester,
          size: Size(width, 900),
          pageLoader: (page, {required force}) async => _rows(0, 1));
      expect(tester.getTopLeft(find.byType(ProfilePeopleList)).dx,
          closeTo(centred + KubusGrid.forWidth(width).readingX, .5));
    });
  }

  testWidgets("another person's list never speaks to its reader as the owner",
      (tester) async {
    await _pumpPeoplePage(
      tester,
      kind: ProfilePeopleScreenKind.following,
      locale: const Locale('sl'),
      pageLoader: (page, {required force}) async =>
          const <Map<String, dynamic>>[],
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is KubusSquareTitle && widget.title == 'Sledi',
      ),
      findsOneWidget,
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ProfilePeopleScreen)),
    )!;
    expect(find.text(l10n.userProfileNoFollowingTitle), findsOneWidget);
    expect(find.text(l10n.userProfileNoFollowingDescription), findsNothing);
  });

  testWidgets('a failed first read is not shown as an empty list',
      (tester) async {
    await _pumpPeoplePage(
      tester,
      totalCount: 12,
      pageLoader: (page, {required force}) async => throw StateError('private'),
    );

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('No followers yet'), findsNothing);
    expect(find.textContaining('private'), findsNothing);
  });

  testWidgets('a failed refresh keeps previously read rows under the line',
      (tester) async {
    await _pumpPeoplePage(
      tester,
      totalCount: 1,
      initialRows: _rows(0, 1),
      refreshOnOpen: true,
      pageLoader: (page, {required force}) async => throw StateError('private'),
    );

    expect(find.text('Person 0'), findsOneWidget);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('This did not load.')).dy,
      lessThan(tester.getTopLeft(find.text('Person 0')).dy),
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
    expect(find.text('No followers yet'), findsNothing);
  });

  testWidgets('a late page read is discarded after an account switch',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('people-load-A');
    AccountIdentity.notifyListenersChanged();
    addTearDown(AccountIdentity.resetForTesting);
    final oldStarted = Completer<void>();
    final oldPage = Completer<List<Map<String, dynamic>>>();
    final nextStarted = Completer<void>();
    final nextPage = Completer<List<Map<String, dynamic>>>();
    var reads = 0;
    await _pumpPeoplePage(
      tester,
      totalCount: 1,
      pageLoader: (page, {required force}) {
        reads++;
        if (reads == 1) {
          oldStarted.complete();
          return oldPage.future;
        }
        nextStarted.complete();
        return nextPage.future;
      },
    );
    await tester.runAsync(() => oldStarted.future);

    AccountIdentity.setAccountKey('people-load-B');
    AccountIdentity.notifyListenersChanged();
    await tester.runAsync(() => nextStarted.future);
    nextPage.complete(_rows(10, 1));
    await tester.pump();
    oldPage.complete(_rows(0, 1));
    await tester.pump();

    expect(find.text('Person 10'), findsOneWidget);
    expect(find.text('Person 0'), findsNothing);
  });

  testWidgets('guest sees a Follow action without toggle state',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpPeoplePage(
      tester,
      totalCount: 1,
      pageLoader: (page, {required force}) async => _rows(0, 1),
    );
    final follow = find.text('Follow');

    expect(follow, findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Follow Person 0')),
      isSemantics(label: 'Follow Person 0', isButton: true),
    );
    semantics.dispose();
  });

  testWidgets(
      'guest Follow opens the family account sheet with the action kept',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final pending = PendingActionProvider();
    addTearDown(pending.dispose);
    await _pumpPeoplePage(
      tester,
      totalCount: 1,
      pendingProvider: pending,
      pageLoader: (page, {required force}) async => _rows(0, 1),
    );
    await _tapVisible(tester, find.text('Follow'));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.text('Person 0')))!;
    expect(find.text(l10n.activationGateFollowTitle), findsOneWidget);
    expect(find.text(l10n.introActionBeforeMethod), findsOneWidget);
    expect(pending.pending?.actionType, PendingActionType.follow);
    expect(pending.pending?.targetType, PendingActionTargetType.user);
    expect(
      pending.pending?.returnRoute,
      '/u/${Uri.encodeComponent(_subject)}',
    );
  });

  testWidgets('Back returns to the profile at its existing scroll offset',
      (tester) async {
    final api = BackendApiService();
    api.setHttpClient(
      MockClient((request) async => http.Response(
            jsonEncode(<String, Object?>{'data': <Object?>[]}),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          )),
    );
    addTearDown(() => api.setHttpClient(http.Client()));
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      spatialPageTestHarness(
        accountId: 'people-back-test',
        profileProvider: profile,
        child: ChangeNotifierProvider<WalletProvider>(
          create: (_) => WalletProvider(deferInit: true),
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: ThemeProvider().lightTheme,
            home: SingleChildScrollView(
              controller: scroll,
              child: Column(children: [
                const SizedBox(height: 1100),
                Builder(
                  builder: (context) => TextButton(
                    key: const ValueKey<String>('open-people'),
                    onPressed: () => ProfileScreenMethods.showFollowers(
                      context,
                      walletAddress: _subject,
                    ),
                    child: const Text('Open followers'),
                  ),
                ),
                const SizedBox(height: 1100),
              ]),
            ),
          ),
        ),
      ),
    );
    final opener = find.byKey(const ValueKey<String>('open-people'));
    await tester.ensureVisible(opener);
    await tester.pump();
    final offset = scroll.offset;
    await tester.tap(opener);
    await tester.pump();
    await tester.pump();
    await _tapVisible(tester, find.byKey(const ValueKey<String>('page_back')));

    expect(scroll.offset, offset);
  });
}
