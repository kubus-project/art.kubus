import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/models/user.dart';
import 'package:art_kubus/screens/community/profile_people_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_fixtures.dart';
import '../../support/profile_screen_harness.dart';

void main() {
  setUp(() {
    PublicEntryNavigation.instance.resetForTest();
    AccountIdentity.resetForTesting();
  });

  tearDown(() {
    PublicEntryNavigation.instance.resetForTest();
    AccountIdentity.resetForTesting();
  });

  testWidgets('stacked desktop profiles expose their own page address', (
    tester,
  ) async {
    final first = _shareableUser('profile-one');
    final second = _shareableUser('profile-two');
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      user: first,
      shellRoot: const _AddressPage('/en/posts/post-underneath'),
    );

    final navigation = PublicEntryNavigation.instance;
    expect(navigation.visiblePageAddress, '/en/profiles/profile-one');

    final shell = DesktopShellScope.of(
      tester.element(find.byType(desktop.UserProfileScreen)),
    )!;
    shell.pushScreen(
      desktop.UserProfileScreen(
        userId: second.id,
        initialCriticalPackage: ProfileFixtures.critical(user: second),
        initialExtendedPackageFuture: Future.value(ProfileFixtures.extended()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    expect(navigation.visiblePageAddress, '/en/profiles/profile-two');

    DesktopShellScope.of(
      tester.element(find.byType(desktop.UserProfileScreen)),
    )!
        .popScreen();
    await tester.pump();
    expect(navigation.visiblePageAddress, '/en/profiles/profile-one');

    DesktopShellScope.of(
      tester.element(find.byType(desktop.UserProfileScreen)),
    )!
        .popScreen();
    await tester.pump();
    expect(navigation.visiblePageAddress, '/en/posts/post-underneath');

    await tester.pumpWidget(const SizedBox.shrink());
    expect(navigation.visiblePageAddress, isNull);
  });

  testWidgets('profile page addresses follow localized direct links', (
    tester,
  ) async {
    for (final (locale, id, path) in const <(Locale, String, String)>[
      (Locale('en'), 'profile-en', '/en/profiles/profile-en'),
      (Locale('sl'), 'profile-sl', '/sl/profili/profile-sl'),
    ]) {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublic,
        size: const Size(1440, 900),
        locale: locale,
        publicEntityView: true,
        user: _shareableUser(id),
      );
      expect(PublicEntryNavigation.instance.visiblePageAddress, path);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(PublicEntryNavigation.instance.visiblePageAddress, isNull);
    }
  });

  testWidgets('a profile without a share target leaves the post address', (
    tester,
  ) async {
    final privateTarget = ProfileFixtures.user(
      id: 'internal-person',
    ).copyWith(walletAddress: '', profileId: '');
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      user: privateTarget,
      shellRoot: const _AddressPage('/en/posts/post-underneath'),
    );

    expect(
      PublicEntryNavigation.instance.visiblePageAddress,
      '/en/posts/post-underneath',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(PublicEntryNavigation.instance.visiblePageAddress, isNull);
  });

  testWidgets('followers and following stand above the pushed profile', (
    tester,
  ) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      user: _shareableUser('profile-relations'),
    );
    final navigation = PublicEntryNavigation.instance;
    expect(navigation.visiblePageAddress, '/en/profiles/profile-relations');

    for (final label in const <String>['Followers', 'Following']) {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ProfilePeopleScreen), findsOneWidget);
      expect(
        find.byType(desktop.UserProfileScreen, skipOffstage: false),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('page_back')));
      await tester.pump();
      expect(find.byType(ProfilePeopleScreen), findsNothing);
      expect(find.byType(ProfilePageBody), findsOneWidget);
      expect(navigation.visiblePageAddress, '/en/profiles/profile-relations');
    }

    await tester.pumpWidget(const SizedBox.shrink());
    expect(navigation.visiblePageAddress, isNull);
  });

  testWidgets(
    'a viewer account switch keeps only the visible profile address',
    (tester) async {
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublicInShellStack,
        size: const Size(1440, 900),
        user: _shareableUser('profile-viewed'),
      );
      final navigation = PublicEntryNavigation.instance;
      AccountIdentity.setAccountKey('viewer-after-switch');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(navigation.visiblePageAddress, '/en/profiles/profile-viewed');

      await tester.pumpWidget(const SizedBox.shrink());
      expect(navigation.visiblePageAddress, isNull);
    },
  );
}

User _shareableUser(String id) =>
    ProfileFixtures.user(id: id).copyWith(walletAddress: id, profileId: id);

class _AddressPage extends StatefulWidget {
  const _AddressPage(this.pageAddress);

  final String pageAddress;

  @override
  State<_AddressPage> createState() => _AddressPageState();
}

class _AddressPageState extends State<_AddressPage> {
  Object? _claim;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _claim ??= PublicEntryNavigation.instance.claimPageAddress(
      context,
      address: () => widget.pageAddress,
      restore: (_) => false,
    );
  }

  @override
  void dispose() {
    PublicEntryNavigation.instance.releasePageAddress(_claim);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Text('Post beneath profile');
}
