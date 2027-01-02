import 'dart:async';
import 'dart:io';

import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('profile follow failures reconcile back to authoritative state',
      () async {
    final target = _followTarget(isFollowing: false);
    final controller = ProfilePackageController(
      walletAddress: target.id,
      initialPackage: ProfilePackage(user: target, isComplete: true),
      followMutation: (target, shouldFollow) async {
        expect(shouldFollow, isTrue);
        throw StateError('simulated failed follow');
      },
      followStateResolver: (_) async => false,
    );

    final result = await controller.toggleFollow();

    expect(result?.requestedIsFollowing, isTrue);
    expect(result?.isFollowing, isFalse);
    expect(controller.user?.isFollowing, isFalse);
    controller.dispose();
  });

  test('profile follow applies the confirmed server state', () async {
    final target = _followTarget(isFollowing: false);
    final controller = ProfilePackageController(
      walletAddress: target.id,
      initialPackage: ProfilePackage(user: target, isComplete: true),
      followMutation: (target, shouldFollow) async => UserFollowMutationResult(
        isFollowing: shouldFollow,
        targetWallet: target.id,
        followersCount: 12,
        hasCanonicalPayload: true,
      ),
      followStateResolver: (_) async => fail('unexpected reconcile'),
    );

    final result = await controller.toggleFollow();

    expect(result?.isFollowing, isTrue);
    expect(controller.user?.isFollowing, isTrue);
    expect(controller.user?.followersCount, 12);
    controller.dispose();
  });

  test('settled pending follows refresh phone and desktop profiles', () {
    for (final path in const <String>[
      'lib/screens/community/user_profile_screen.dart',
      'lib/screens/desktop/community/desktop_user_profile_screen.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, contains('with VisitorProfileBase<'), reason: path);
    }
    final shared = File('lib/screens/community/visitor_profile_base.dart')
        .readAsStringSync();
    expect(shared, contains('addListener(_onPendingActionsChanged)'));
    expect(shared, contains('PendingActionType.follow'));
    expect(shared, contains('PendingActionOutcome.completed'));
    expect(shared, contains('refreshFollowStateFromServer'));
    expect(shared, contains('forceRefresh: true'));
  });

  test('viewer identity change clears a previous account follow state', () {
    AccountIdentity.resetForTesting();
    final target = _followTarget(isFollowing: true);
    final controller = ProfilePackageController(
      walletAddress: target.id,
      initialPackage: ProfilePackage(user: target, isComplete: true),
    );

    AccountIdentity.notifyListenersChanged();

    expect(controller.user?.isFollowing, isFalse);
    controller.dispose();
    AccountIdentity.resetForTesting();
  });

  test('unknown follow reconciliation remains pending instead of success',
      () async {
    final target = _followTarget(isFollowing: false);
    var statusReads = 0;
    final controller = ProfilePackageController(
      walletAddress: target.id,
      initialPackage: ProfilePackage(user: target, isComplete: true),
      followMutation: (target, shouldFollow) async => UserFollowMutationResult(
        isFollowing: false,
        targetWallet: target.id,
        pending: true,
        requestedIsFollowing: shouldFollow,
      ),
      followStateResolver: (_) async {
        statusReads += 1;
        return false;
      },
    );

    final result = await controller.toggleFollow();

    expect(result?.pending, isTrue);
    expect(result?.isFollowing, isFalse);
    expect(statusReads, 0,
        reason: 'a queued action waits for the outbox terminal result');
    expect(controller.user?.isFollowing, isFalse);
    controller.dispose();
  });

  test('late account follow completion is dropped after identity switch',
      () async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('profile-follow-account-A');
    final mutationStarted = Completer<void>();
    final releaseMutation = Completer<UserFollowMutationResult>();
    final target = _followTarget(isFollowing: false);
    final controller = ProfilePackageController(
      walletAddress: target.id,
      initialPackage: ProfilePackage(user: target, isComplete: true),
      followMutation: (target, shouldFollow) {
        expect(shouldFollow, isTrue);
        if (!mutationStarted.isCompleted) mutationStarted.complete();
        return releaseMutation.future;
      },
    );

    final pending = controller.toggleFollow();
    await mutationStarted.future;
    AccountIdentity.setAccountKey('profile-follow-account-B');
    releaseMutation.complete(
      UserFollowMutationResult(
        isFollowing: true,
        targetWallet: target.id,
        hasCanonicalPayload: true,
      ),
    );

    expect(await pending, isNull);
    expect(controller.user?.isFollowing, isFalse);
    controller.dispose();
    AccountIdentity.resetForTesting();
  });

  test('profile and institution actions retain auth gates and one controller',
      () {
    final visitorHost = File('lib/screens/community/visitor_profile_base.dart')
        .readAsStringSync();
    final institution =
        File('lib/screens/web3/institution/institution_detail_screen.dart')
            .readAsStringSync();
    final overlay = File(
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p1.dart',
    ).readAsStringSync();

    for (final screen in [visitorHost, institution, overlay]) {
      expect(screen, contains('ContextualAuthGate'));
      expect(screen, contains('ProfilePackageController'));
    }
    expect(institution, contains('InstitutionFollowButton'));
  });

  test('community posts no longer use the second follow preference store', () {
    final community =
        File('lib/community/community_interactions.dart').readAsStringSync();
    expect(community, isNot(contains("'community_follows'")));
    expect(community, isNot(contains('static Future<void> toggleFollow(')));
    expect(community, isNot(contains('post.isFollowing =')));
  });

  test('the old toggle-follow wrappers are gone', () {
    final service = File('lib/services/user_service.dart').readAsStringSync();
    expect(service, isNot(contains(' toggleFollow(')));
    expect(service, isNot(contains('toggleFollowWithResult')));
  });

  test('no profile surface paints the brand splash for a loading part', () {
    for (final path in <String>[
      'lib/screens/community/owner_profile_base.dart',
      'lib/screens/community/profile_screen.dart',
      'lib/screens/community/profile_screen_methods.dart',
      'lib/screens/community/user_profile_screen.dart',
      'lib/screens/community/visitor_profile_base.dart',
      'lib/screens/desktop/community/desktop_profile_screen.dart',
      'lib/screens/desktop/community/desktop_user_profile_screen.dart',
    ]) {
      expect(File(path).readAsStringSync(), isNot(contains('AppLoading(')),
          reason: path);
    }
  });

  test('profile package cache mutations go through mutation tracker', () {
    final allowed = {
      'lib/providers/profile_package_controller.dart',
      'lib/services/profile_package_mutation_tracker.dart',
      'lib/services/profile_package_service.dart',
    };
    final mutationCalls = RegExp(
      r'ProfilePackageService\.(invalidate|invalidateMany|'
      r'invalidateExtended|'
      r'patchUser|patchStats|patchPosts|patchAchievementResult)\s*\(',
    );

    final offenders = <String>[];
    for (final file in _dartFilesUnder('lib')) {
      final path = _slash(file.path);
      if (allowed.contains(path)) continue;
      final contents = file.readAsStringSync();
      if (mutationCalls.hasMatch(contents)) {
        offenders.add(path);
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'Profile-affecting cache writes must use '
          'ProfilePackageMutationTracker so invalidation policy stays '
          'centralized and debuggable.',
    );
  });

  test('profile-affecting screen writes are tracker-aware', () {
    const providerManagedScreens = {
      'lib/screens/web3/artist/artist_portfolio_screen.dart',
    };
    // Writes through CommunityInteractionsProvider and ArtworkProvider are
    // noted by the provider.
    final writeCalls = RegExp(
      r'(?<!interactions\.)(?<!CommunityInteractionsProvider>\(\)\s*\.)'
      r'(?<!artworkProvider\.)'
      r'\b(createCommunityPost|createGroupPost|updateCommunityPost|'
      r'deleteCommunityPost|deleteRepost|deleteArtwork|'
      r'addComment|deleteComment)\s*\(',
    );

    // Screen libraries may be split across `<name>_parts/` part files
    // (god-file decomposition); evaluate the whole library as one unit.
    final libraries = <String, StringBuffer>{};
    for (final root in const ['lib/screens', 'lib/widgets/community']) {
      for (final file in _dartFilesUnder(root)) {
        final path = _slash(file.path);
        final partsMatch =
            RegExp(r'^(.*)/([^/]+)_parts/[^/]+\.dart$').firstMatch(path);
        final key = partsMatch != null
            ? '${partsMatch.group(1)}/${partsMatch.group(2)}.dart'
            : path;
        libraries
            .putIfAbsent(key, StringBuffer.new)
            .writeln(file.readAsStringSync());
      }
    }

    final offenders = <String>[];
    libraries.forEach((path, buffer) {
      if (providerManagedScreens.contains(path)) return;
      final contents = buffer.toString();
      if (!writeCalls.hasMatch(contents)) return;
      if (!contents.contains('ProfilePackageMutationTracker')) {
        offenders.add(path);
      }
    });

    expect(
      offenders,
      isEmpty,
      reason: 'Screens that perform profile-affecting writes must call the '
          'profile package mutation tracker in the same write flow.',
    );
  });

  test('profile-affecting providers are tracker-aware or documented boundaries',
      () {
    final writeCalls = RegExp(
      r'(createCommunityPost|createGroupPost|updateCommunityPost|'
      r'deleteCommunityPost|deleteRepost|followUserWithResponse|'
      r'unfollowUserWithResponse|toggleFollowWithResult|createArtworkRecord|'
      r'updateArtwork|deleteArtwork|publishArtwork|unpublishArtwork|'
      r'createCollection|updateCollection|deleteCollection|'
      r'addArtworkToCollection|removeArtworkFromCollection|createEvent|'
      r'updateEvent|deleteEvent|saveProfile|saveProfileMedia|'
      r'recordAchievementEvent)\s*\(',
    );
    const documentedBoundaries = {
      'lib/providers/community_comments_provider.dart',
      'lib/providers/collectibles_provider.dart',
      'lib/providers/institution_provider.dart',
    };

    final offenders = <String>[];
    for (final root in const ['lib/providers', 'lib/services']) {
      for (final file in _dartFilesUnder(root)) {
        final path = _slash(file.path);
        if (path.contains('backend_api_service')) continue;
        if (path == 'lib/services/profile_package_service.dart') continue;
        if (path == 'lib/services/profile_package_mutation_tracker.dart') {
          continue;
        }
        if (documentedBoundaries.contains(path)) continue;
        final contents = file.readAsStringSync();
        if (!writeCalls.hasMatch(contents)) continue;
        if (!contents.contains('ProfilePackageMutationTracker')) {
          offenders.add(path);
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Provider/service write boundaries that can affect profile packages '
          'must be tracker-aware. Excluded files are provider-mediated or '
          'local-only boundaries that do not have enough wallet context to '
          'touch profile packages directly.',
    );
  });
}

User _followTarget({required bool isFollowing}) => User(
      id: 'target-wallet',
      userId: 'target-account',
      name: 'Target profile',
      username: 'target.profile',
      bio: '',
      followersCount: 3,
      followingCount: 4,
      postsCount: 5,
      isFollowing: isFollowing,
      isVerified: false,
      joinedDate: 'Joined 6/2026',
    );

Iterable<File> _dartFilesUnder(String root) sync* {
  final directory = Directory(root);
  if (!directory.existsSync()) return;
  for (final entity in directory.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      yield entity;
    }
  }
}

String _slash(String path) => path.replaceAll(r'\', '/');
