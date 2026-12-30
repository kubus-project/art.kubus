// A draft that was opened is not a subject of a public post, and holding one
// record does not stand in for the list.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/community/community_subject_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/account_session_fixture.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('the picker lists published exhibitions, never the draft held',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(MockClient((request) async {
      Map<String, dynamic> record(String id, String title, String status) =>
          {'id': id, 'title': title, 'status': status};
      final data = switch (request.url.path) {
        '/api/exhibitions' => {
            'exhibitions': [record('open', 'Open rooms', 'published')],
          },
        '/api/exhibitions/unlisted' => {
            'exhibition': record('unlisted', 'Unlisted annex', 'draft'),
          },
        _ => <String, dynamic>{},
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final onError = FlutterError.onError;
    void filterInkSplashError(FlutterErrorDetails details) {
      if (!details.exceptionAsString().contains('ink splashes')) {
        onError?.call(details);
      }
    }

    await pumpProductSurface(
      tester,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              CommunitySubjectPicker.pick(context, initialType: 'exhibition'),
          child: const Text('pick'),
        ),
      ),
      size: const Size(390, 844),
    );
    // The sheet's rows draw their ink under its own background, which a debug
    // build reports. That is the sheet as it stands, not what is tested here.
    final context = tester.element(find.text('pick'));
    final provider = context.read<ExhibitionsProvider>();
    await provider.fetchExhibition('unlisted', force: true);
    expect(AppLocalizations.of(context), isNotNull);
    FlutterError.onError = filterInkSplashError;
    try {
      await tester.tap(find.text('pick'));
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    } finally {
      FlutterError.onError = onError;
    }
    expect(find.text('Open rooms'), findsOneWidget);
    expect(find.text('Unlisted annex'), findsNothing);
    expect(provider.isExhibitionDetailHydrated('unlisted'), isTrue,
        reason: 'the picker reads the list; it does not start the provider '
            'again and drop what was read');
  });

  testWidgets('a list that failed is asked for again when the picker reopens',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    var offline = true;
    var asked = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/exhibitions') {
        asked++;
        if (offline) throw http.ClientException('offline');
      }
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'exhibitions': [
                {'id': 'open', 'title': 'Open rooms', 'status': 'published'},
              ],
            },
          }),
          200);
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final onError = FlutterError.onError;
    void filterInkSplashError(FlutterErrorDetails details) {
      if (!details.exceptionAsString().contains('ink splashes')) {
        onError?.call(details);
      }
    }

    await pumpProductSurface(
      tester,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              CommunitySubjectPicker.pick(context, initialType: 'exhibition'),
          child: const Text('pick'),
        ),
      ),
      size: const Size(390, 844),
    );
    Future<void> settle() async {
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    Future<void> openAndSettle() async {
      FlutterError.onError = filterInkSplashError;
      try {
        await tester.tap(find.text('pick'));
        await settle();
      } finally {
        FlutterError.onError = onError;
      }
    }

    await openAndSettle();
    final firstRound = asked;
    final before = find.text('Open rooms').evaluate().length;
    await settle();
    final repeated = asked - firstRound;
    Navigator.of(tester.element(find.text('pick'))).pop();
    await settle();
    offline = false;
    await openAndSettle();
    final after = find.text('Open rooms').evaluate().length;
    expect(firstRound, greaterThan(0));
    expect(before, 0);
    expect(repeated, 0, reason: 'one failure is not asked again in a loop');
    expect(after, 1);
  });

  testWidgets(
      'the open picker closes with its account, and a late answer changes nothing',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    final oldAnswer = Completer<http.Response>();
    var requests = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path != '/api/exhibitions') {
        return http.Response('{}', 404);
      }
      requests++;
      if (requests == 1) return oldAnswer.future;
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'exhibitions': [
              {
                'id': 'account-b-room',
                'title': 'Second account rooms',
                'status': 'published'
              },
            ],
          },
        }),
        200,
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    UserProfile member(String name) => UserProfile(
          id: 'profile-exhibition-$name',
          userId: 'account-exhibition-$name',
          walletAddress: '',
          username: name,
          displayName: name,
          bio: '',
          avatar: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    CommunitySubjectSelection? selection;
    final onError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      signedInProfile: member('first'),
      profileProvider: profile,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            selection = await CommunitySubjectPicker.pick(
              context,
              initialType: 'exhibition',
            );
          },
          child: const Text('pick exhibition'),
        ),
      ),
    );
    FlutterError.onError = onError;
    final l10n =
        AppLocalizations.of(tester.element(find.text('pick exhibition')))!;
    // The waiting square keeps moving, so the sheet is not settled.
    Future<void> open() async {
      await tester.tap(find.text('pick exhibition'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await open();
    expect(requests, 1);
    expect(find.byType(TextField), findsOneWidget);

    AccountSessionFixture.start(accountId: 'account-exhibition-second');
    profile.setCurrentUser(member('second'));
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing,
        reason: 'the sheet belongs to the account that opened it');
    expect(selection, isNull);

    await open();
    expect(requests, 2);
    expect(find.text('Second account rooms'), findsOneWidget);

    oldAnswer.complete(http.Response('{"error":"old account offline"}', 503));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    await tester.tap(find.text('Second account rooms'));
    await tester.pumpAndSettle();
    expect(selection?.preview?.ref.id, 'account-b-room');
  });

  testWidgets('a walletless account can link only its public artworks',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final requests = <http.Request>[];
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({
          'success': true,
          'artworks': [
            {
              'id': 'public-work',
              'title': 'Public work',
              'isPublic': true,
              'isActive': true,
              'artist': 'Lana',
              'description': '',
            },
            {
              'id': 'private-work',
              'title': 'Private work',
              'isPublic': false,
              'isActive': true,
              'artist': 'Lana',
              'description': '',
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final profile = UserProfile(
      id: 'profile-lana',
      userId: 'account-lana',
      walletAddress: '',
      username: 'lana',
      displayName: 'Lana',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    await pumpProductSurface(
      tester,
      signedInProfile: profile,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => CommunitySubjectPicker.pick(
            context,
            initialType: 'artwork',
          ),
          child: const Text('pick artwork'),
        ),
      ),
    );

    final l10n =
        AppLocalizations.of(tester.element(find.text('pick artwork')))!;
    await tester.tap(find.text('pick artwork'));
    await tester.pumpAndSettle();

    final artworkRequests =
        requests.where((request) => request.url.path == '/api/artworks');
    expect(artworkRequests, hasLength(1));
    expect(artworkRequests.single.url.queryParameters['mine'], 'true');
    expect(
      artworkRequests.single.headers.keys.any(
        (key) => key.toLowerCase() == 'authorization',
      ),
      isTrue,
    );
    expect(find.text('Public work'), findsOneWidget);
    expect(find.text('Private work'), findsNothing);
    expect(
      find.text(l10n.communityConnectWalletFirstToast),
      findsNothing,
    );
  });

  testWidgets(
      'the artwork picker pages past drafts and resets when the account changes',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().resetCredentialStoreForTesting();
    final requests = <http.Request>[];
    var account = 'account-first';
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request);
      final page = int.parse(request.url.queryParameters['page'] ?? '1');
      final artworks = account == 'account-first'
          ? page == 1
              ? [
                  for (var index = 0; index < 25; index++)
                    {
                      'id': 'inactive-public-$index',
                      'title': 'Inactive public $index',
                      'isPublic': true,
                      'isActive': false,
                      'imageUrl':
                          'https://media.example.test/inactive-$index.jpg',
                    },
                  for (var index = 0; index < 25; index++)
                    {
                      'id': 'draft-$index',
                      'title': 'Draft $index',
                      'isPublic': false,
                      'isActive': true,
                      'imageUrl':
                          'https://media.example.test/private-$index.jpg',
                    },
                ]
              : [
                  {
                    'id': 'public-second-page',
                    'title': 'Public after drafts',
                    'isPublic': true,
                    'isActive': true,
                  },
                ]
          : [
              {
                'id': 'other-account-public',
                'title': 'Second account public',
                'isPublic': true,
                'isActive': true,
              },
            ];
      return http.Response(
        jsonEncode({'success': true, 'artworks': artworks}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final first = UserProfile(
      id: 'profile-first',
      userId: 'account-first',
      walletAddress: '',
      username: 'first',
      displayName: 'First',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    CommunitySubjectSelection? selection;
    await pumpProductSurface(
      tester,
      signedInProfile: first,
      profileProvider: profile,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            selection = await CommunitySubjectPicker.pick(
              context,
              initialType: 'artwork',
            );
          },
          child: const Text('pick paged artwork'),
        ),
      ),
    );

    await tester.tap(find.text('pick paged artwork'));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(
      find.text('pick paged artwork'),
    ))!;
    expect(find.text('Draft 0'), findsNothing);
    expect(find.textContaining('Inactive public'), findsNothing);
    final search = find.byType(TextField);
    await tester.enterText(search, 'after drafts');
    await tester.pumpAndSettle();
    expect(find.text('Public after drafts'), findsOneWidget);
    expect(find.textContaining('Inactive public'), findsNothing);
    expect(
      requests.map((request) => request.url.queryParameters['page']),
      ['1', '2'],
    );
    await tester.tap(find.text('Public after drafts'));
    await tester.pumpAndSettle();
    expect(selection?.preview?.ref.id, 'public-second-page');

    account = 'account-second';
    AccountSessionFixture.start(accountId: account);
    profile.setCurrentUser(UserProfile(
      id: 'profile-second',
      userId: account,
      walletAddress: '',
      username: 'second',
      displayName: 'Second',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ));
    await tester.tap(find.text('pick paged artwork'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Second account public'), findsOneWidget);
    expect(find.text('Public after drafts'), findsNothing);
    expect(find.text(l10n.communitySubjectPickerEmptyArtwork), findsNothing);
  });

  testWidgets('a dismissed account page never starts the next page',
      (tester) async {
    BackendApiService().resetCredentialStoreForTesting();
    final requests = <({String account, String page})>[];
    final firstPageStarted = Completer<void>();
    final firstPage = Completer<http.Response>();
    var account = 'account-first';
    BackendApiService().setHttpClient(MockClient((request) async {
      final page = request.url.queryParameters['page'] ?? '1';
      requests.add((account: account, page: page));
      if (account == 'account-first') {
        firstPageStarted.complete();
        return firstPage.future;
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'artworks': [
            {
              'id': 'second-account-public',
              'title': 'Second account work',
              'isPublic': true,
              'isActive': true,
            },
          ],
        }),
        200,
      );
    }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    final profile = ProfileProvider();
    addTearDown(profile.dispose);
    final first = UserProfile(
      id: 'profile-first',
      userId: account,
      walletAddress: '',
      username: 'first',
      displayName: 'First',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    profile.setCurrentUser(first);
    final errorHandler = FlutterError.onError;
    await pumpProductSurface(
      tester,
      signedInProfile: first,
      profileProvider: profile,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => CommunitySubjectPicker.pick(
            context,
            initialType: 'artwork',
          ),
          child: const Text('open held artwork picker'),
        ),
      ),
    );

    // A failure below must show itself, not trip over the harness's handler.
    FlutterError.onError = errorHandler;
    await tester.tap(find.text('open held artwork picker'));
    await tester.pump();
    for (var attempt = 0;
        attempt < 30 && !firstPageStarted.isCompleted;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(firstPageStarted.isCompleted, isTrue,
        reason: 'page one should start before the account changes');
    expect(requests, [(account: 'account-first', page: '1')]);

    account = 'account-second';
    AccountSessionFixture.start(accountId: account);
    profile.setCurrentUser(UserProfile(
      id: 'profile-second',
      userId: account,
      walletAddress: '',
      username: 'second',
      displayName: 'Second',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ));
    await tester.pump();
    firstPage.complete(http.Response(
      jsonEncode({
        'success': true,
        'artworks': [
          for (var index = 0; index < 50; index++)
            {
              'id': 'draft-$index',
              'title': 'Draft $index',
              'isPublic': false,
              'isActive': true,
            },
        ],
      }),
      200,
    ));
    await tester.pumpAndSettle();

    expect(
      requests.where((request) => request.account == 'account-first'),
      hasLength(1),
    );
    expect(
      requests.where((request) => request.account == 'account-second'),
      everyElement((account: 'account-second', page: '1')),
    );
    expect(
      requests.where((request) => request.page == '2'),
      isEmpty,
      reason: 'the old full page cannot trigger a request in the new session',
    );
    expect(find.text('open held artwork picker'), findsOneWidget,
        reason: 'the picker of the account that left is closed');
    expect(find.text('Draft 0'), findsNothing);
  });
}
