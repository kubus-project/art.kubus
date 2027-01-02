import 'dart:convert';
import 'dart:async';
import 'dart:ui' show Size;

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/profile_package_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/profile_fixtures.dart';
import '../support/profile_screen_harness.dart';

http.Response _json(Object? payload) {
  return http.Response(
    jsonEncode(payload),
    200,
    headers: const <String, String>{'content-type': 'application/json'},
  );
}

/// The shown profile exists: the page reads it and its posts while it is open.
http.Response? _shownProfile(http.Request request) {
  if (request.url.path == '/api/community/posts') {
    return _json(<String, Object?>{'data': <Object?>[]});
  }
  if (!request.url.path.startsWith('/api/profiles/')) return null;
  final user = ProfileFixtures.user(isArtist: true);
  return _json(<String, Object?>{
    'data': <String, Object?>{
      'walletAddress': user.walletAddress,
      'username': user.username,
      'displayName': user.name,
      'bio': user.bio,
      'isArtist': true,
    },
  });
}

/// Fake `/artworks` endpoint. Honouring backends echo `relationship` and return
/// only the requested scope; older backends ignore it and return the mixed list.
MockClient _artworksClient({
  required List<String> authoredIds,
  required List<String> documentedIds,
  bool honourScope = true,
}) {
  return MockClient((request) async {
    if (!request.url.path.endsWith('/artworks')) {
      return http.Response('Not found', 404);
    }
    if (!honourScope) {
      final mixed = <String>[...authoredIds, ...documentedIds];
      return _json(<String, Object?>{
        'data': <Map<String, Object?>>[
          for (final id in mixed) <String, Object?>{'id': id},
        ],
        'pagination': <String, Object?>{'total': mixed.length},
      });
    }
    final relationship = request.url.queryParameters['relationship'];
    final ids = switch (relationship) {
      'authored' => authoredIds,
      'documented' => documentedIds,
      _ => null,
    };
    if (ids == null) {
      return http.Response('Unexpected scope', 400);
    }
    return _json(<String, Object?>{
      'data': <Map<String, Object?>>[
        for (final id in ids) <String, Object?>{'id': id},
      ],
      'relationship': relationship,
      'pagination': <String, Object?>{'total': ids.length},
    });
  });
}

MockClient _publicProfileDataClient({
  required String wallet,
  String? profileLookupId,
  required bool Function() failProfileRead,
  void Function(http.Request request)? onRequest,
}) =>
    MockClient((request) async {
      onRequest?.call(request);
      final path = request.url.path;
      if (path == '/api/profiles/${profileLookupId ?? wallet}') {
        if (failProfileRead()) {
          return http.Response('Unavailable', 503);
        }
        return _json(<String, Object?>{
          'data': <String, Object?>{
            'walletAddress': wallet,
            'userId': '10000000-0000-4000-8000-000000000033',
            'profileId': '10000000-0000-4000-8000-000000000034',
            'username': 'fresh.public.profile',
            'displayName': 'Fresh public name',
            'bio': 'Fresh public biography',
            'profileImageUrl': 'https://example.test/public-portrait.png',
            'coverImageUrl': 'https://example.test/public-cover.png',
            'isArtist': true,
            'artistInfo': <String, Object?>{
              'specialty': <String>['Linocut'],
              'yearsActive': 12,
            },
          },
        });
      }
      if (path.startsWith('/api/achievements/users/')) {
        return _json(<String, Object?>{
          'success': true,
          'definitions': <Object?>[],
          'progress': <Object?>[],
          'unlocked': <Object?>[],
        });
      }
      if (path.startsWith('/api/stats/user/')) {
        return _json(<String, Object?>{
          'data': <String, Object?>{
            'entityType': 'user',
            'entityId': wallet,
            'scope': 'public',
            'metrics': <String>[
              'posts',
              'followers',
              'following',
              'publicStreetArtAdded',
              'authoredArtworks',
              'documentedArtworks',
            ],
            'counters': <String, int>{
              'posts': 1,
              'followers': 2,
              'following': 3,
              'publicStreetArtAdded': 1,
              'authoredArtworks': 1,
              'documentedArtworks': 1,
            },
          },
        });
      }
      if (path == '/api/community/posts') {
        return _json(<String, Object?>{
          'data': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'public-post',
              'authorWallet': wallet,
              'author': <String, Object?>{
                'walletAddress': wallet,
                'displayName': 'Fresh public name',
              },
              'content': 'Public profile post',
              'createdAt': '2026-12-20T12:00:00.000Z',
              'isPublic': true,
            },
            <String, Object?>{
              'id': 'private-post',
              'authorWallet': wallet,
              'content': 'Private profile post',
              'createdAt': '2026-12-20T11:00:00.000Z',
              'isPublic': false,
            },
            <String, Object?>{
              'id': 'draft-post',
              'authorWallet': wallet,
              'content': 'Draft profile post',
              'createdAt': '2026-12-20T10:00:00.000Z',
              'isPublic': true,
              'status': 'draft',
            },
          ],
        });
      }
      if (path.endsWith('/artworks')) {
        final relationship = request.url.queryParameters['relationship'];
        final publicId =
            relationship == 'documented' ? 'public-art' : 'public-work';
        return _json(<String, Object?>{
          'relationship': relationship,
          'pagination': <String, Object?>{'total': 3},
          'data': <Map<String, Object?>>[
            <String, Object?>{
              'id': publicId,
              'title':
                  relationship == 'documented' ? 'Public art' : 'Public work',
              'markerType': 'street_art',
              'artistName': 'Mira Novak',
              'isPublic': true,
            },
            <String, Object?>{
              'id': 'private-$publicId',
              'title': 'Private showcase item',
              'isPublic': false,
            },
            <String, Object?>{
              'id': 'draft-$publicId',
              'title': 'Draft showcase item',
              'status': 'draft',
            },
          ],
        });
      }
      if (path == '/api/collections') {
        return _json(<String, Object?>{
          'data': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'public-collection',
              'name': 'Public collection',
              'isPublic': true,
            },
            <String, Object?>{
              'id': 'private-collection',
              'name': 'Private collection',
              'isPublic': false,
            },
            <String, Object?>{
              'id': 'draft-collection',
              'name': 'Draft collection',
              'status': 'draft',
            },
          ],
        });
      }
      if (path == '/api/events') {
        return _json(<String, Object?>{
          'data': <String, Object?>{
            'events': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'public-event',
                'createdBy': wallet,
                'title': 'Public event',
                'isPublic': true,
              },
              <String, Object?>{
                'id': 'private-event',
                'createdBy': wallet,
                'title': 'Private event',
                'isPublic': false,
              },
              <String, Object?>{
                'id': 'draft-event',
                'createdBy': wallet,
                'title': 'Draft event',
                'status': 'draft',
              },
            ],
          },
        });
      }
      return http.Response('Not found', 404);
    });

Future<void> _pumpProfileLoads(WidgetTester tester) async {
  for (var frame = 0; frame < 20; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Text inside the documented-artworks sheet, not the section's preview behind.
Finder _sheetText(String text) => find.descendant(
      of: find.byKey(const ValueKey<String>('profile-documented-sheet')),
      matching: find.text(text),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final wasDisabled = SocketService.debugDisableConnect;
    SocketService.debugDisableConnect = true;
    addTearDown(() => SocketService.debugDisableConnect = wasDisabled);
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ProfilePackageService.clearMemoryCacheForTesting();
    BackendApiService().setAuthTokenForTesting(null);
  });

  tearDown(() async {
    ProfilePackageService.clearMemoryCacheForTesting();
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  test('authored and documented sections never share items', () async {
    BackendApiService().setHttpClient(
      _artworksClient(
        authoredIds: const <String>['authored-1', 'authored-2'],
        documentedIds: const <String>['documented-1'],
      ),
    );

    final sections = await ProfilePackageService.loadProfileArtworkSections(
      'profile_showcase_wallet',
    );

    expect(
      sections.authored.map((item) => item['id']),
      <Object?>['authored-1', 'authored-2'],
    );
    expect(
      sections.documented.map((item) => item['id']),
      <Object?>['documented-1'],
    );
    final authoredIds = sections.authored.map((item) => item['id']).toSet();
    final documentedIds = sections.documented.map((item) => item['id']).toSet();
    expect(authoredIds.intersection(documentedIds), isEmpty);
    expect(sections.authoredTotal, 2);
    expect(sections.documentedTotal, 1);
  });

  test('documented section stays empty when the profile documented nothing',
      () async {
    BackendApiService().setHttpClient(
      _artworksClient(
        authoredIds: const <String>['authored-1'],
        documentedIds: const <String>[],
      ),
    );

    final sections = await ProfilePackageService.loadProfileArtworkSections(
      'profile_showcase_wallet',
    );

    expect(
        sections.authored.map((item) => item['id']), <Object?>['authored-1']);
    expect(sections.documented, isEmpty);
    expect(sections.documentedTotal, 0);
  });

  test('public art that was read stays when the authored list fails', () async {
    final answering = _artworksClient(
      authoredIds: const <String>['authored-1'],
      documentedIds: const <String>['documented-1'],
    );
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.queryParameters['relationship'] == 'authored') {
        return http.Response('{}', 400);
      }
      return http.Response.fromStream(
          await answering.send(http.Request(request.method, request.url)));
    }));

    final sections = await ProfilePackageService.loadProfileArtworkSections(
      'profile_showcase_wallet',
    );

    expect(sections.authoredUnavailable, isTrue);
    expect(sections.documentedUnavailable, isFalse);
    expect(
      sections.documented.map((item) => item['id']),
      <Object?>['documented-1'],
    );
    expect(sections.documentedTotal, 1);
  });

  test('older backend keeps the legacy list as authored only', () async {
    BackendApiService().setHttpClient(
      _artworksClient(
        authoredIds: const <String>['legacy-1'],
        documentedIds: const <String>['legacy-2'],
        honourScope: false,
      ),
    );

    final sections = await ProfilePackageService.loadProfileArtworkSections(
      'profile_showcase_wallet',
    );

    expect(
      sections.authored.map((item) => item['id']),
      <Object?>['legacy-1', 'legacy-2'],
    );
    expect(sections.documented, isEmpty);
    expect(sections.authoredTotal, isNull);
    expect(sections.documentedTotal, isNull);
  });

  test('profile preview showcase keeps only public non-draft records',
      () async {
    final requests = <http.Request>[];
    BackendApiService().setAuthTokenForTesting('owner-test-token');
    BackendApiService().setHttpClient(MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (path == '/api/community/posts') {
        return _json(<String, Object?>{
          'data': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'public-post',
              'authorWallet': ProfileFixtures.wallet,
              'content': 'Public profile post',
              'createdAt': '2026-12-20T12:00:00.000Z',
              'isPublic': true,
            },
            <String, Object?>{
              'id': 'private-post',
              'authorWallet': ProfileFixtures.wallet,
              'content': 'Private profile post',
              'createdAt': '2026-12-20T11:00:00.000Z',
              'isPublic': false,
            },
            <String, Object?>{
              'id': 'draft-post',
              'authorWallet': ProfileFixtures.wallet,
              'content': 'Draft profile post',
              'createdAt': '2026-12-20T10:00:00.000Z',
              'isPublic': true,
              'status': 'draft',
            },
          ],
        });
      }
      if (path.endsWith('/artworks')) {
        final relationship = request.url.queryParameters['relationship'];
        final prefix =
            relationship == 'documented' ? 'public-art' : 'public-work';
        return _json(<String, Object?>{
          'relationship': relationship,
          'pagination': <String, Object?>{'total': 3},
          'data': <Map<String, Object?>>[
            <String, Object?>{'id': prefix, 'title': 'Public record'},
            <String, Object?>{
              'id': 'private-$prefix',
              'title': 'Private record',
              'isPublic': false,
            },
            <String, Object?>{
              'id': 'draft-$prefix',
              'title': 'Draft record',
              'status': 'draft',
            },
          ],
        });
      }
      if (path == '/api/collections') {
        return _json(<String, Object?>{
          'data': <Map<String, Object?>>[
            <String, Object?>{'id': 'public-collection', 'isPublic': true},
            <String, Object?>{'id': 'private-collection', 'isPublic': false},
            <String, Object?>{'id': 'draft-collection', 'status': 'draft'},
          ],
        });
      }
      if (path == '/api/events') {
        return _json(<String, Object?>{
          'data': <String, Object?>{
            'events': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'public-event',
                'createdBy': ProfileFixtures.wallet,
                'isPublic': true,
              },
              <String, Object?>{
                'id': 'private-event',
                'createdBy': ProfileFixtures.wallet,
                'isPublic': false,
              },
              <String, Object?>{
                'id': 'draft-event',
                'createdBy': ProfileFixtures.wallet,
                'status': 'draft',
              },
            ],
          },
        });
      }
      return http.Response('Not found', 404);
    }));

    final package =
        await ProfilePackageService.loadPublicProfileExtendedPackage(
      ProfileFixtures.wallet,
      forceRefresh: true,
      user: ProfileFixtures.user(isArtist: true),
    );

    expect(package, isNotNull);
    expect(
        package!.initialPosts!.map((post) => post.id), <String>['public-post']);
    expect(package.artistArtworks.map((item) => item['id']),
        <Object?>['public-work']);
    expect(package.documentedArtworks.map((item) => item['id']),
        <Object?>['public-art']);
    expect(package.artistCollections.map((item) => item['id']),
        <Object?>['public-collection']);
    expect(package.artistEvents.map((item) => item['id']),
        <Object?>['public-event']);
    final packageReads = requests.where((request) =>
        request.url.path == '/api/community/posts' ||
        request.url.path.endsWith('/artworks') ||
        request.url.path == '/api/collections' ||
        request.url.path == '/api/events');
    expect(packageReads, isNotEmpty);
    expect(
      packageReads
          .every((request) => !request.headers.containsKey('authorization')),
      isTrue,
    );
  });

  for (final (name, surface, size) in <(String, ProfileSurface, Size)>[
    ('phone', ProfileSurface.mobileOwner, const Size(390, 844)),
    ('desktop', ProfileSurface.desktopOwner, const Size(1440, 900)),
  ]) {
    testWidgets('$name Public view loads the visitor profile and public lists',
        (tester) async {
      const ownerAccountId = '10000000-0000-4000-8000-000000000033';
      var previewStarted = false;
      var followStateReads = 0;
      var viewWrites = 0;
      final profilePaths = <String>[];
      final profileProvider = ProfileProvider();
      addTearDown(profileProvider.dispose);
      expect(
        UserProfile(
          id: 'database-profile-row',
          userId: ownerAccountId,
          walletAddress: ProfileFixtures.wallet,
          username: 'owner',
          displayName: 'Owner',
          bio: '',
          avatar: '',
          createdAt: ProfileFixtures.fetchedAt,
          updatedAt: ProfileFixtures.fetchedAt,
        ).publicProfileLookupId,
        'database-profile-row',
      );
      expect(
        UserProfile(
          id: 'profile_local',
          userId: ownerAccountId,
          walletAddress: ProfileFixtures.wallet,
          username: 'owner',
          displayName: 'Owner',
          bio: '',
          avatar: '',
          createdAt: ProfileFixtures.fetchedAt,
          updatedAt: ProfileFixtures.fetchedAt,
        ).publicProfileLookupId,
        ownerAccountId,
      );
      expect(
        UserProfile(
          id: 'profile_local',
          walletAddress: ProfileFixtures.wallet,
          username: 'owner',
          displayName: 'Owner',
          bio: '',
          avatar: '',
          createdAt: ProfileFixtures.fetchedAt,
          updatedAt: ProfileFixtures.fetchedAt,
        ).publicProfileLookupId,
        ProfileFixtures.wallet,
      );
      BackendApiService().setHttpClient(_publicProfileDataClient(
        wallet: ProfileFixtures.wallet,
        profileLookupId: ownerAccountId,
        failProfileRead: () => false,
        onRequest: (request) {
          if (!previewStarted) return;
          if (request.url.path.startsWith('/api/profiles/')) {
            profilePaths.add(request.url.path);
          }
          if (request.url.path.contains('/api/community/follow/')) {
            followStateReads++;
          }
          if (request.url.path.contains('/api/presence/visit') ||
              request.url.path.contains('/api/profile/views')) {
            viewWrites++;
          }
        },
      ));
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user().copyWith(
          userId: ownerAccountId,
          walletAddress: ProfileFixtures.wallet,
          name: 'Owner cached name',
          isArtist: true,
        ),
        injectedProfileProvider: profileProvider,
        size: size,
      );
      profileProvider.setCurrentUser(
        UserProfile(
          id: 'profile_${ProfileFixtures.wallet.substring(0, 8)}',
          userId: ownerAccountId,
          walletAddress: ProfileFixtures.wallet,
          username: 'owner_cached_name',
          displayName: 'Owner cached name',
          bio: 'Owner cached biography',
          avatar: '',
          createdAt: ProfileFixtures.fetchedAt,
          updatedAt: ProfileFixtures.fetchedAt,
        ),
      );
      await tester.pump();

      final publicView = find.byKey(
        const ValueKey<String>('profile-public-view-button'),
      );
      expect(publicView, findsOneWidget);
      previewStarted = true;
      await tester.ensureVisible(publicView);
      await tester.pump();
      await tester.tap(publicView);
      await _pumpProfileLoads(tester);

      expect(profilePaths, contains('/api/profiles/$ownerAccountId'));
      expect(
        profilePaths,
        isNot(contains(
            '/api/profiles/profile_${ProfileFixtures.wallet.substring(0, 8)}')),
      );
      expect(find.text('Fresh public name'), findsWidgets);
      expect(find.text('Fresh public biography'), findsOneWidget);
      expect(find.text('Public profile post'), findsOneWidget);
      expect(find.text('Public work'), findsOneWidget);
      expect(find.text('Public art'), findsOneWidget);
      expect(find.text('Public collection'), findsOneWidget);
      expect(find.text('Public event'), findsOneWidget);
      for (final privateText in <String>[
        'Private profile post',
        'Draft profile post',
        'Private showcase item',
        'Draft showcase item',
        'Private collection',
        'Draft collection',
        'Private event',
        'Draft event',
      ]) {
        expect(find.text(privateText), findsNothing, reason: privateText);
      }
      expect(find.byKey(const ValueKey<String>('profile-edit-button')),
          findsNothing);
      expect(followStateReads, 0);
      expect(viewWrites, 0);
      expectNoUnexpectedRenderErrors();
    });

    testWidgets('$name Public view shows Retry after a failed public read',
        (tester) async {
      var previewStarted = false;
      var failPublicProfile = false;
      BackendApiService().setHttpClient(_publicProfileDataClient(
        wallet: ProfileFixtures.wallet,
        failProfileRead: () => previewStarted && failPublicProfile,
      ));
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
      );

      final publicView = find.byKey(
        const ValueKey<String>('profile-public-view-button'),
      );
      previewStarted = true;
      failPublicProfile = true;
      await tester.ensureVisible(publicView);
      await tester.pump();
      await tester.tap(publicView);
      await _pumpProfileLoads(tester);

      expect(find.text('This did not load.'), findsOneWidget);
      final retry = find.text('Retry');
      expect(retry, findsOneWidget);
      failPublicProfile = false;
      await tester.tap(retry);
      await _pumpProfileLoads(tester);
      expect(find.text('Fresh public name'), findsWidgets);
      expect(find.text('This did not load.'), findsNothing);
      expectNoUnexpectedRenderErrors();
    });
  }

  for (final (name, surface, size, viewerIsSubject)
      in <(String, ProfileSurface, Size, bool)>[
    // The owner's phone page builds its sections lazily.
    ('phone owner', ProfileSurface.mobileOwner, const Size(390, 3200), true),
    ('desktop owner', ProfileSurface.desktopOwner, const Size(1440, 900), true),
    (
      'phone public own',
      ProfileSurface.mobilePublic,
      const Size(390, 844),
      true
    ),
    (
      'phone public other',
      ProfileSurface.mobilePublic,
      const Size(390, 844),
      false
    ),
    (
      'desktop public own',
      ProfileSurface.desktopPublic,
      const Size(1440, 900),
      true
    ),
    (
      'desktop public other',
      ProfileSurface.desktopPublic,
      const Size(1440, 900),
      false
    ),
  ]) {
    testWidgets('$name View all pages only documented public art',
        (tester) async {
      final requests = <http.Request>[];
      BackendApiService().setHttpClient(MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path.endsWith('/artworks')) {
          final relationship = request.url.queryParameters['relationship'];
          final offset =
              int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;
          final limit =
              int.tryParse(request.url.queryParameters['limit'] ?? '0') ?? 0;
          if (relationship == 'authored') {
            return _json(<String, Object?>{
              'relationship': 'authored',
              'pagination': <String, Object?>{'total': 1},
              'data': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'authored-decoy',
                  'title': 'Authored decoy',
                  'isPublic': true,
                },
              ],
            });
          }
          if (relationship == 'documented') {
            final start = limit == 6 ? 0 : offset;
            final count = limit == 6 ? 2 : (21 - start).clamp(0, limit);
            return _json(<String, Object?>{
              'relationship': 'documented',
              'pagination': <String, Object?>{'total': 21},
              'data': <Map<String, Object?>>[
                for (var index = start; index < start + count; index++)
                  <String, Object?>{
                    'id': 'documented-${index + 1}',
                    'title':
                        'Documented row ${(index + 1).toString().padLeft(2, '0')}',
                    'markerType': 'street_art',
                    'artistName': 'Mira Novak',
                    'isPublic': true,
                  },
              ],
            });
          }
        }
        if (path == '/api/artworks') {
          return _json(<String, Object?>{
            'data': <Map<String, Object?>>[
              <String, Object?>{
                'id': 'authored-decoy',
                'title': 'Authored decoy',
              },
            ],
          });
        }
        if (path == '/api/collections') {
          return _json(<String, Object?>{'data': <Object?>[]});
        }
        if (path == '/api/events') {
          return _json(<String, Object?>{
            'data': <String, Object?>{'events': <Object?>[]},
          });
        }
        if (path == '/api/community/posts') {
          return _json(<String, Object?>{'data': <Object?>[]});
        }
        return _shownProfile(request) ?? http.Response('Not found', 404);
      }));

      final visibleDocumented = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'visible-documented-1',
          'title': 'Visible documented one',
          'markerType': 'street_art',
          'artistName': 'Mira Novak',
        },
        <String, dynamic>{
          'id': 'visible-documented-2',
          'title': 'Visible documented two',
          'markerType': 'street_art',
          'artistName': 'Mira Novak',
        },
      ];
      await pumpProfileSurface(
        tester,
        surface: surface,
        user: ProfileFixtures.user(isArtist: true),
        size: size,
        viewerIsSubject: viewerIsSubject,
        initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.value(
          ProfileExtendedPackage(
            documentedArtworks: visibleDocumented,
            documentedArtworksTotal: 21,
            fetchedAt: DateTime.now(),
          ),
        ),
      );

      final section = find.byWidgetPredicate(
        (widget) =>
            widget is ProfileArtworkWallSection &&
            widget.title == 'Public art added',
      );
      expect(section, findsOneWidget);
      final viewAll = find.descendant(
        of: section,
        matching: find.text('View all'),
      );
      expect(viewAll, findsOneWidget);
      await tester.ensureVisible(viewAll);
      await tester.pump();
      final firstSheetRequest = requests.length;
      await tester.tap(viewAll);
      await _pumpProfileLoads(tester);

      expect(find.text('Public art added (21)'), findsOneWidget);
      expect(_sheetText('Documented row 01'), findsOneWidget);
      final sheetReads = requests.skip(firstSheetRequest).where(
            (request) => request.url.path.endsWith('/artworks'),
          );
      expect(sheetReads, isNotEmpty);

      final loadMore = find.text('Load more');
      expect(loadMore, findsOneWidget);
      await tester.ensureVisible(loadMore);
      await tester.pump();
      await tester.tap(loadMore);
      await _pumpProfileLoads(tester);
      expect(_sheetText('Documented row 21'), findsOneWidget);
      expect(
        sheetReads.every((request) =>
            request.url.queryParameters['relationship'] == 'documented'),
        isTrue,
      );
      expect(
        sheetReads.map((request) => request.url.queryParameters['offset']),
        <String?>['0', '20'],
      );
      final ownerPage = surface == ProfileSurface.mobileOwner ||
          surface == ProfileSurface.desktopOwner;
      expect(
        sheetReads.map((request) => request.headers['Authorization']),
        ownerPage ? everyElement(startsWith('Bearer ')) : everyElement(isNull),
      );
      expectNoUnexpectedRenderErrors();
    });
  }

  testWidgets('documented art sheet keeps rows when the next page fails',
      (tester) async {
    var failNextSecondPage = true;
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/artworks') &&
          request.url.queryParameters['relationship'] == 'documented') {
        final offset =
            int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;
        if (offset >= 20 && failNextSecondPage) {
          failNextSecondPage = false;
          return http.Response('Unavailable', 503);
        }
        final start = offset;
        final count = (21 - start).clamp(0, 20);
        return _json(<String, Object?>{
          'relationship': 'documented',
          'pagination': <String, Object?>{'total': 21},
          'data': <Map<String, Object?>>[
            for (var index = start; index < start + count; index++)
              <String, Object?>{
                'id': 'documented-${index + 1}',
                'title':
                    'Documented row ${(index + 1).toString().padLeft(2, '0')}',
                'markerType': 'street_art',
                'artistName': 'Mira Novak',
                'isPublic': true,
              },
          ],
        });
      }
      return _shownProfile(request) ?? http.Response('Not found', 404);
    }));
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(isArtist: true),
      viewerIsSubject: false,
      initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.value(
        ProfileExtendedPackage(
          documentedArtworks: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'visible-doc-1',
              'title': 'Visible documented one',
              'markerType': 'street_art',
            },
          ],
          documentedArtworksTotal: 21,
          fetchedAt: DateTime.now(),
        ),
      ),
    );

    final section = find.byWidgetPredicate(
      (widget) =>
          widget is ProfileArtworkWallSection &&
          widget.title == 'Public art added',
    );
    final viewAll =
        find.descendant(of: section, matching: find.text('View all'));
    await tester.ensureVisible(viewAll);
    await tester.pump();
    await tester.tap(viewAll);
    await _pumpProfileLoads(tester);
    expect(_sheetText('Documented row 01'), findsOneWidget);

    final loadMore = find.text('Load more');
    await tester.ensureVisible(loadMore);
    await tester.pump();
    await tester.tap(loadMore);
    await _pumpProfileLoads(tester);
    expect(_sheetText('This did not load.'), findsOneWidget);
    // Retry stands where the reader is, not above the rows already scrolled by.
    expect(_sheetText('Retry').hitTestable(), findsOneWidget);
    expect(_sheetText('Documented row 01'), findsOneWidget);
    expect(_sheetText('Documented row 21'), findsNothing);

    await tester.tap(_sheetText('Retry'));
    await _pumpProfileLoads(tester);
    expect(_sheetText('Documented row 01'), findsOneWidget);
    expect(_sheetText('Documented row 21'), findsOneWidget);
    expect(_sheetText('This did not load.'), findsNothing);
    expectNoUnexpectedRenderErrors();
  });

  testWidgets('a documented page arriving after account change is dropped',
      (tester) async {
    final pendingPage = Completer<http.Response>();
    final pageReadStarted = Completer<void>();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/artworks') &&
          request.url.queryParameters['relationship'] == 'documented') {
        if (!pageReadStarted.isCompleted) pageReadStarted.complete();
        return pendingPage.future;
      }
      return _shownProfile(request) ?? http.Response('Not found', 404);
    }));
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      user: ProfileFixtures.user(isArtist: true),
      initialExtendedPackageFuture: Future<ProfileExtendedPackage?>.value(
        ProfileExtendedPackage(
          documentedArtworks: const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'visible-doc-1',
              'title': 'Visible documented one',
              'markerType': 'street_art',
            },
          ],
          documentedArtworksTotal: 4,
          fetchedAt: DateTime.now(),
        ),
      ),
    );

    final section = find.byWidgetPredicate(
      (widget) =>
          widget is ProfileArtworkWallSection &&
          widget.title == 'Public art added',
    );
    final viewAll =
        find.descendant(of: section, matching: find.text('View all'));
    await tester.ensureVisible(viewAll);
    await tester.pump();
    await tester.tap(viewAll);
    // The sheet reads after its first frame: without one nothing starts.
    await _pumpProfileLoads(tester);
    expect(pageReadStarted.isCompleted, isTrue);

    AccountIdentity.setAccountKey('another-account');
    AccountIdentity.notifyListenersChanged();
    pendingPage.complete(_json(<String, Object?>{
      'relationship': 'documented',
      'pagination': <String, Object?>{'total': 4},
      'data': <Map<String, Object?>>[
        <String, Object?>{
          'id': 'late-document',
          'title': 'Late documented work',
          'markerType': 'street_art',
          'isPublic': true,
        },
      ],
    }));
    await _pumpProfileLoads(tester);

    expect(find.text('Late documented work'), findsNothing);
    expectNoUnexpectedRenderErrors();
  });

  test('missing author filter echo marks public showcase unavailable',
      () async {
    const profileId = '10000000-0000-4000-8000-000000000021';
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path == '/api/artworks') {
        return _json(<String, Object?>{'data': <Object?>[]});
      }
      return _json(<String, Object?>{'data': <Object?>[]});
    }));

    final package =
        await ProfilePackageService.loadPublicProfileExtendedPackage(
      profileId,
      forceRefresh: true,
      includePosts: false,
      user: ProfileFixtures.user(id: profileId, isArtist: true)
          .copyWith(profileId: profileId),
    );

    expect(package, isNotNull);
    expect(package!.authoredArtworksUnavailable, isTrue);
    expect(package.artistArtworks, isEmpty);
  });

  for (final (name, surface, size) in <(String, ProfileSurface, Size)>[
    ('mobile', ProfileSurface.mobilePublic, const Size(390, 2400)),
    ('desktop', ProfileSurface.desktopPublic, const Size(1440, 1600)),
  ]) {
    for (final isOwner in <bool>[false, true]) {
      testWidgets(
          '$name ${isOwner ? 'own' : 'foreign'} showcase reports unsupported author filter',
          (tester) async {
        const profileId = '10000000-0000-4000-8000-000000000022';
        BackendApiService().setHttpClient(legacyProfileClient());
        final user = ProfileFixtures.user(id: profileId, isArtist: true)
            .copyWith(profileId: profileId);
        await pumpProfileSurface(
          tester,
          surface: surface,
          user: user,
          size: size,
          viewerIsSubject: isOwner,
          ownerWalletless: isOwner,
          authoredArtworksUnavailable: true,
        );

        expect(find.text('This did not load.'), findsWidgets);
        expect(find.text('Retry'), findsWidgets);
      });
    }
  }
}
