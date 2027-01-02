import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/portfolio_entry.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/portfolio_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/web3/artist/artist_portfolio_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/artwork_wall.dart';
import 'package:art_kubus/widgets/common/kubus_entity_card.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/qa_font_loader.dart';

const String _createdAt = '2026-03-17T10:00:00.000Z';

Map<String, Object?> _record(
  String id,
  String title, {
  bool isPublic = true,
  bool isActive = true,
  String category = 'General',
}) =>
    <String, Object?>{
      'id': id,
      'title': title,
      'artist': 'Ana',
      'description': 'Description',
      'latitude': 46.05,
      'longitude': 14.5,
      'rewards': 5,
      'createdAt': _createdAt,
      'isPublic': isPublic,
      'isActive': isActive,
      'category': category,
    };

Map<String, Object?> _scoped(
  String id,
  String title, {
  String? category,
}) =>
    <String, Object?>{
      'id': id,
      'title': title,
      'artistName': 'Ana',
      'createdAt': _createdAt,
      if (category != null) 'category': category,
    };

class _Account {
  const _Account({
    this.authored = const <Map<String, Object?>>[],
    this.records = const <Map<String, Object?>>[],
    this.collections = const <Map<String, Object?>>[],
    this.exhibitions = const <Map<String, Object?>>[],
  });

  final List<Map<String, Object?>> authored;
  final List<Map<String, Object?>> records;
  final List<Map<String, Object?>> collections;
  final List<Map<String, Object?>> exhibitions;
}

class _Backend {
  _Backend({
    this.accounts = const <String, _Account>{},
    this.honour = true,
    this.failAuthoredOnce = false,
    this.failCollections = false,
  });

  final Map<String, _Account> accounts;
  final bool honour;
  bool failAuthoredOnce;
  final bool failCollections;
  String signedIn = 'wallet-1';
  final Map<String, Completer<void>> gates = <String, Completer<void>>{};
  final List<http.Request> requests = <http.Request>[];

  _Account _account(String wallet) => accounts[wallet] ?? const _Account();

  http.Response _json(Object? body) => http.Response(
        jsonEncode(body),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );

  http.Client client() => MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        final query = request.url.queryParameters;
        if (path == '/api/artworks') {
          return _json(<String, Object?>{
            'success': true,
            'data': _account(query['wallet'] ?? '').records,
          });
        }
        final profile =
            RegExp(r'^/api/profiles/([^/]+)/artworks$').firstMatch(path);
        if (profile != null) {
          final wallet = profile.group(1)!;
          final gate = gates[wallet];
          if (gate != null) await gate.future;
          final relationship = query['relationship'];
          if (relationship == 'authored' && failAuthoredOnce) {
            failAuthoredOnce = false;
            return http.Response('temporary failure', 503);
          }
          final rows = relationship == 'authored'
              ? _account(wallet).authored
              : const <Map<String, Object?>>[];
          final offset = int.tryParse(query['offset'] ?? '') ?? 0;
          final limit = int.tryParse(query['limit'] ?? '') ?? 20;
          return _json(<String, Object?>{
            'success': true,
            if (honour) 'relationship': relationship,
            'data': rows.skip(offset).take(limit).toList(growable: false),
            'pagination': <String, Object?>{
              'limit': limit,
              'offset': offset,
              'total': rows.length,
            },
          });
        }
        if (path == '/api/collections') {
          if (failCollections) return http.Response('failure', 500);
          final account = _account(query['walletAddress'] ?? '');
          final page = int.tryParse(query['page'] ?? '') ?? 1;
          final limit = int.tryParse(query['limit'] ?? '') ?? 50;
          final start = (page - 1) * limit;
          return _json(<String, Object?>{
            'success': true,
            'data': account.collections.skip(start).take(limit).toList(),
          });
        }
        if (path == '/api/art-markers/mine') {
          return _json(<String, Object?>{'success': true, 'data': <Object?>[]});
        }
        if (path == '/api/exhibitions') {
          final account = _account(signedIn);
          final offset = int.tryParse(query['offset'] ?? '') ?? 0;
          final limit = int.tryParse(query['limit'] ?? '') ?? 50;
          return _json(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'exhibitions': account.exhibitions
                  .skip(offset)
                  .take(limit)
                  .toList(growable: false),
            },
          });
        }
        if (RegExp(r'^/api/artworks/[^/]+/(un)?publish$').hasMatch(path)) {
          return http.Response('{"error":"refused"}', 500);
        }
        if (request.method == 'DELETE') {
          return _json(<String, Object?>{'success': true});
        }
        if (path == '/api/diagnostics/error') return http.Response('{}', 200);
        throw StateError(
            'Unexpected request: ${request.method} ${request.url}');
      });
}

class _SignedIn extends ProfileProvider {
  @override
  bool get isSignedIn => true;
}

_Account get _owner => _Account(
      authored: <Map<String, Object?>>[
        _scoped('a1', 'Own work'),
        _scoped('a2', 'Draft work'),
      ],
      records: <Map<String, Object?>>[
        _record('a1', 'Own work'),
        _record('a2', 'Draft work', isPublic: false),
      ],
    );

Future<PortfolioProvider> _pump(
  WidgetTester tester, {
  required _Backend backend,
  String wallet = 'wallet-1',
  String? accountId,
  Size size = const Size(1440, 1000),
  PortfolioProvider? provider,
  VoidCallback? onCreateRequested,
  bool settle = true,
}) async {
  final api = BackendApiService();
  api.setAuthTokenForTesting('test-token');
  api.setHttpClient(backend.client());
  final portfolio = provider ?? PortfolioProvider(api: api);
  final themeProvider = ThemeProvider();
  await themeProvider.setThemeMode(ThemeMode.light);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<ProfileProvider>(create: (_) => _SignedIn()),
        // No wallet: publishing and deleting a work ask for none.
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => WalletProvider(deferInit: true)),
        ChangeNotifierProvider<ArtworkProvider>(
            create: (_) => ArtworkProvider()),
      ],
      child: ChangeNotifierProvider<PortfolioProvider>.value(
        value: portfolio,
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: RepaintBoundary(
                    child: ArtistPortfolioScreen(
                      walletAddress: wallet,
                      accountId: accountId,
                      onCreateRequested: onCreateRequested,
                      onOpenEntry: (context, entry) async => _opened.add(entry),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return portfolio;
}

final List<PortfolioEntry> _opened = <PortfolioEntry>[];

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(ArtistPortfolioScreen)))!;

/// Scrolls the page until [what] can really be pressed.
Future<void> _reach(WidgetTester tester, Finder what) async {
  for (var step = 0; step < 60; step++) {
    if (what.hitTestable().evaluate().isNotEmpty) return;
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -400),
        warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('never reached $what');
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _opened.clear();
  });

  testWidgets('phone Studio wall keeps the new work action visible',
      (tester) async {
    await _pump(
      tester,
      backend: _Backend(accounts: <String, _Account>{'wallet-1': _owner}),
      size: const Size(390, 844),
    );
    expect(find.byType(ArtworkWall), findsOneWidget);
    expect(find.byKey(const ValueKey('studio-new-work-tile')), findsOneWidget);
    expect(find.text('New work'), findsOneWidget);
    expect(find.text('Own work'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting a work asks, writes once and says so', (tester) async {
    final backend = _Backend(accounts: <String, _Account>{'wallet-1': _owner});
    await _pump(tester, backend: backend);
    final l10n = _l10n(tester);
    final artworks = Provider.of<ArtworkProvider>(
        tester.element(find.byType(ArtistPortfolioScreen)),
        listen: false);
    Iterable<http.Request> deletes() =>
        backend.requests.where((request) => request.method == 'DELETE');
    Future<void> chooseDelete() async {
      final actions =
          find.byTooltip(l10n.artistPortfolioCardActionsLabel('Own work'));
      await _reach(tester, actions.first);
      await tester.tap(actions.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonDelete).last);
      await tester.pumpAndSettle();
    }

    await chooseDelete();
    await tester.tap(find.text(l10n.commonCancel).last);
    await tester.pumpAndSettle();
    expect(deletes(), isEmpty);
    expect(artworks.isArtworkReserved('a1'), isFalse);

    await chooseDelete();
    await tester.tap(find.text(l10n.commonDelete).last);
    await tester.pumpAndSettle();
    expect(deletes().single.url.path, '/api/artworks/a1');
    expect(find.byType(SnackBar), findsOneWidget);
    expect(artworks.isArtworkReserved('a1'), isFalse);
  });

  testWidgets('unhonoured relationship reads stay hidden with their reason',
      (tester) async {
    await _pump(
      tester,
      backend: _Backend(
        honour: false,
        accounts: <String, _Account>{'wallet-1': _owner},
      ),
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.artistPortfolioAuthoredUnsupported), findsOneWidget);
    expect(find.text(l10n.artistPortfolioPublicArtUnsupported), findsOneWidget);
    expect(find.text('Own work'), findsNothing);
  });

  testWidgets('owner draft stays private and uses owner credentials',
      (tester) async {
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _owner,
    });
    await _pump(tester, backend: backend);
    final draft = find.ancestor(
      of: find.text('Draft work'),
      matching: find.byType(KubusEntityCard),
    );
    expect(draft, findsOneWidget);
    expect(
      find.descendant(
        of: draft,
        matching: find.text(_l10n(tester).artistGalleryFilterDraft),
      ),
      findsOneWidget,
    );
    final authoredRequest = backend.requests.firstWhere(
      (request) => request.url.queryParameters['relationship'] == 'authored',
    );
    expect(authoredRequest.headers['authorization'], isNotNull);
  });

  testWidgets('failed first authored page shows retry without load more',
      (tester) async {
    final backend = _Backend(failAuthoredOnce: true);
    await _pump(tester, backend: backend);
    final l10n = _l10n(tester);
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(l10n.artistPortfolioLoadMore), findsNothing);
    expect(find.text(l10n.artistGalleryEmptyDescription), findsNothing);
  });

  testWidgets('authored pagination appends the next page', (tester) async {
    final authored = <Map<String, Object?>>[
      for (var index = 0; index < 30; index++)
        _scoped('p$index', 'Piece $index'),
    ];
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _Account(
        authored: authored,
        records: <Map<String, Object?>>[
          for (var index = 0; index < 30; index++)
            _record('p$index', 'Piece $index'),
        ],
      ),
    });
    final provider = await _pump(tester, backend: backend);
    final loadMore = find.text(_l10n(tester).artistPortfolioLoadMore);
    expect(provider.entriesFor(PortfolioStudioSection.authoredArtworks),
        hasLength(24));
    await _reach(tester, loadMore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(provider.entriesFor(PortfolioStudioSection.authoredArtworks),
        hasLength(30));
    expect(find.text(_l10n(tester).artistPortfolioLoadMore), findsNothing);
    expect(
      backend.requests
          .where((request) =>
              request.url.queryParameters['relationship'] == 'authored')
          .map((request) => request.url.queryParameters['offset']),
      <String?>['0', '24'],
    );
  });

  testWidgets('collections and exhibitions expose another page',
      (tester) async {
    final collections = <Map<String, Object?>>[
      for (var index = 0; index < 51; index++)
        <String, Object?>{
          'id': 'c$index',
          'name': 'Collection $index',
          'walletAddress': 'wallet-1',
          'isPublic': true,
          'createdAt': _createdAt,
        },
    ];
    final exhibitions = <Map<String, Object?>>[
      for (var index = 0; index < 51; index++)
        <String, Object?>{
          'id': 'e$index',
          'title': 'Exhibition $index',
          'status': 'published',
          'createdAt': _createdAt,
        },
    ];
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _Account(
        collections: collections,
        exhibitions: exhibitions,
      ),
    });
    final provider = await _pump(tester, backend: backend);
    expect(tester.takeException(), isNull);
    expect(find.text('Collection 0'), findsOneWidget);
    expect(find.text('Exhibition 0'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>(
        'assets/programme_covers/exhibition-small-light.svg',
      )),
      findsWidgets,
    );
    expect(
      find.byKey(const ValueKey<String>(
        'artwork-wall-drawing:c0:light',
      )),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey<String>(
        'artwork-wall-drawing:c0:light',
      ))),
      const Size(55, 55),
    );
    expect(
      provider.entriesFor(PortfolioStudioSection.collectionsAndExhibitions),
      hasLength(100),
    );
    final loadMore = find.text(_l10n(tester).artistPortfolioLoadMore);
    await _reach(tester, loadMore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(
      provider.entriesFor(PortfolioStudioSection.collectionsAndExhibitions),
      hasLength(102),
    );
    expect(
      backend.requests
          .where((request) => request.url.path == '/api/collections')
          .map((request) => request.url.queryParameters['page']),
      <String?>['1', '2'],
    );
    expect(
      backend.requests
          .where((request) => request.url.path == '/api/exhibitions')
          .map((request) => request.url.queryParameters['offset']),
      <String?>['0', '50'],
    );
  });

  testWidgets('collections that did not load leave the exhibitions standing',
      (tester) async {
    final backend = _Backend(
      failCollections: true,
      accounts: <String, _Account>{
        'wallet-1': const _Account(exhibitions: <Map<String, Object?>>[
          <String, Object?>{
            'id': 'e0',
            'title': 'Exhibition 0',
            'status': 'published',
            'createdAt': _createdAt,
          },
        ]),
      },
    );
    await _pump(tester, backend: backend);
    expect(find.text('Exhibition 0'), findsOneWidget);
    expect(find.text(_l10n(tester).commonDidNotLoad), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Studio work captions use known kinds and drafts only',
      (tester) async {
    final authored = <Map<String, Object?>>[
      _scoped('mural-1', 'River wall', category: 'mural'),
      _scoped('sculpture-1', 'Stone form', category: 'sculpture'),
      _scoped('unknown-1', 'Practice piece', category: 'General'),
      _scoped('draft-1', 'Untitled study', category: 'General'),
    ];
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _Account(
        authored: authored,
        records: <Map<String, Object?>>[
          _record('mural-1', 'River wall', category: 'mural'),
          _record('sculpture-1', 'Stone form', category: 'sculpture'),
          _record('unknown-1', 'Practice piece'),
          _record('draft-1', 'Untitled study', isPublic: false),
        ],
      ),
    });
    await _pump(tester, backend: backend);

    final l10n = _l10n(tester);
    expect(find.text(l10n.markerWorkMural), findsOneWidget);
    expect(find.text(l10n.artworkCreatorKindSculpture), findsOneWidget);
    expect(find.text(l10n.artistGalleryFilterDraft), findsOneWidget);
    expect(find.text('General'), findsNothing);
    expect(find.text(l10n.commonArtwork), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('artwork-wall-drawing:mural-1:light')),
      findsOneWidget,
    );
  });

  testWidgets('account switch clears the wall until the new read completes',
      (tester) async {
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _owner,
    });
    final provider = await _pump(
      tester,
      backend: backend,
      accountId: 'account-a',
    );
    expect(find.text('Own work'), findsOneWidget);
    final gate = Completer<void>();
    backend.gates['wallet-1'] = gate;
    await _pump(
      tester,
      backend: backend,
      provider: provider,
      accountId: 'account-b',
      settle: false,
    );
    expect(find.text('Own work'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Own work'), findsOneWidget);
  });

  testWidgets('a late response for the previous account is discarded',
      (tester) async {
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _Account(
        authored: <Map<String, Object?>>[_scoped('a1', 'Old account work')],
        records: <Map<String, Object?>>[_record('a1', 'Old account work')],
      ),
      'wallet-2': _Account(
        authored: <Map<String, Object?>>[_scoped('b1', 'New account work')],
        records: <Map<String, Object?>>[_record('b1', 'New account work')],
      ),
    });
    final gate = Completer<void>();
    backend.gates['wallet-1'] = gate;
    final provider = await _pump(tester, backend: backend, settle: false);
    provider.setWalletAddress('wallet-2');
    await tester.pumpAndSettle();
    expect(find.text('New account work'), findsOneWidget);
    expect(find.text('Old account work'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Old account work'), findsNothing);
    expect(find.text('New account work'), findsOneWidget);
  });

  testWidgets('store Studio lists exhibitions without a collections heading',
      (tester) async {
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _Account(
        collections: <Map<String, Object?>>[
          <String, Object?>{
            'id': 'c1',
            'name': 'Private collection',
            'walletAddress': 'wallet-1',
            'isPublic': true,
            'createdAt': _createdAt,
          },
        ],
        exhibitions: <Map<String, Object?>>[
          <String, Object?>{
            'id': 'e1',
            'title': 'My exhibition',
            'status': 'published',
            'createdAt': _createdAt,
          },
        ],
      ),
    });
    await _pump(tester, backend: backend);
    expect(find.text('Private collection'), findsNothing);
    final heading = tester.widget<Text>(find.byKey(const ValueKey(
      'studio-list-heading-collectionsAndExhibitions',
    )));
    expect(heading.data, _l10n(tester).artistStudioTabExhibitions);
    expect(find.text(_l10n(tester).userProfileCollectionsTitle), findsNothing);
  }, skip: AppConfig.web3Enabled || !AppConfig.isFeatureEnabled('exhibitions'));

  testWidgets('1440 pixel held-read layout does not overflow', (tester) async {
    final backend = _Backend(accounts: <String, _Account>{
      'wallet-1': _owner,
    });
    final gate = Completer<void>();
    backend.gates['wallet-1'] = gate;
    await _pump(tester, backend: backend, settle: false);
    await tester.pump();
    expect(tester.takeException(), isNull);
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('card menu stays separate from opening the work', (tester) async {
    await _pump(
      tester,
      backend: _Backend(accounts: <String, _Account>{'wallet-1': _owner}),
    );
    final menu = find.byTooltip(
      _l10n(tester).artistPortfolioCardActionsLabel('Own work'),
    );
    expect(menu, findsOneWidget);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(_opened, isEmpty);
    expect(find.byType(KubusAlertDialog), findsOneWidget);
  });

  for (final (title, publish) in const [
    ('Own work', false),
    ('Draft work', true),
  ]) {
    testWidgets(
        'a refused ${publish ? 'Publish' : 'Unpublish'} says that it failed',
        (tester) async {
      final backend =
          _Backend(accounts: <String, _Account>{'wallet-1': _owner});
      final portfolio = await _pump(tester, backend: backend);
      final l10n = _l10n(tester);
      final id = publish ? 'a2' : 'a1';
      await tester.tap(
        find.byTooltip(l10n.artistPortfolioCardActionsLabel(title)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(publish ? l10n.commonPublish : l10n.commonUnpublish),
      );
      await tester.pumpAndSettle();
      expect(
        backend.requests
            .where((request) => request.url.path.endsWith('publish')),
        hasLength(1),
      );
      expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
      expect(find.text(l10n.commonSavedToast), findsNothing);
      expect(portfolio.artworkById(id)!.isPublic, !publish);
      expect(tester.takeException(), isNull);
    });
  }
}
