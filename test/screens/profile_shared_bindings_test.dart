import 'dart:async';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/community_interactions_provider.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/community/profile_screen_methods.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/profile_fixtures.dart';
import '../support/signed_in_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
  });

  tearDown(() {
    AccountIdentity.resetForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  testWidgets('the visitor binding follows only the wallet now in the tree',
      (tester) async {
    final first = _Wallet();
    final second = _Wallet();
    final controller = _Controller();
    final key = GlobalKey<_VisitorState>();
    Widget host(WalletProvider wallet) => MultiProvider(
          providers: [
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
            ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
            ChangeNotifierProvider(
              create: (_) => CommunityInteractionsProvider(),
            ),
          ],
          child: _Visitor(key: key, controller: controller, wallet: wallet),
        );

    await tester.pumpWidget(host(first));
    first.fire();
    await tester.pump();
    expect(controller.followReads, 1);

    await tester.pumpWidget(host(second));
    first.fire();
    await tester.pump();
    expect(controller.followReads, 1);
    second.fire();
    await tester.pump();
    expect(controller.followReads, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    second.fire();
    await tester.pump();
    expect(controller.followReads, 2);
    controller.dispose();
  });

  for (final desktop in <bool>[false, true]) {
    testWidgets(
        'artist loading, desktop=$desktop: an unexpected failure ends the '
        'wait, a late answer for a former owner changes nothing',
        (tester) async {
      final profile = signedInProfile(accountId: 'owner-A');
      addTearDown(profile.dispose);
      addTearDown(AccountSessionFixture.end);
      late BuildContext context;
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AccountVerificationProvider(),
          child: Builder(builder: (c) {
            context = c;
            return const SizedBox.shrink();
          }),
        ),
      );
      var reply = Completer<http.Response>();
      BackendApiService()
          .setHttpClient(MockClient((_) async => await reply.future));

      var broken = false;
      late final OwnerProfileBinding binding;
      binding = OwnerProfileBinding(
        isMounted: () => true,
        onChanged: () {
          if (broken && binding.artistDataLoading) {
            broken = false;
            throw StateError('unexpected');
          }
        },
        desktop: desktop,
      )..bind(profile);
      binding.resetForIdentity(profileConfirmed: true, profileLoading: false);

      await tester.runAsync(() async {
        final failed = binding.loadArtistData(context);
        broken = true;
        reply.complete(http.Response('', 400));
        await failed;
      });
      expect(binding.artistDataLoading, isFalse);
      expect(binding.artistAuthorshipUnavailable, isTrue);

      reply = Completer<http.Response>();
      await tester.runAsync(() async {
        final late = binding.loadArtistData(context, force: true);
        expect(binding.artistDataLoading, isTrue);
        AccountIdentity.setAccountKey('owner-B');
        binding.resetForIdentity(profileConfirmed: true, profileLoading: false);
        reply.complete(http.Response('', 400));
        await late;
      });
      expect(binding.artistDataLoaded, isFalse);
      expect(binding.artistAuthorshipUnavailable, isFalse);
      expect(binding.artistCollectionsUnavailable, isFalse);
    });
  }
}

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
  void fire() => notifyListeners();
}

class _Controller extends ProfilePackageController {
  _Controller() : super(walletAddress: ProfileFixtures.wallet);
  int followReads = 0;

  @override
  Future<void> refreshFollowStateFromServer() async => followReads++;

  @override
  Future<void> refreshPostInteractions({
    SavedItemsProvider? savedItemsProvider,
    CommunityInteractionsProvider? interactionsProvider,
  }) async {}

  @override
  List<CommunityPost> get posts => const <CommunityPost>[];
}

class _Visitor extends StatefulWidget {
  const _Visitor({super.key, required this.controller, required this.wallet});
  final ProfilePackageController controller;
  final WalletProvider wallet;

  @override
  State<_Visitor> createState() => _VisitorState();
}

class _VisitorState extends State<_Visitor> {
  late final VisitorProfileBinding binding;

  @override
  void initState() {
    super.initState();
    binding = VisitorProfileBinding(
      this,
      controller: widget.controller,
      publicPreview: false,
      userId: ProfileFixtures.wallet,
      onChanged: () => setState(() {}),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.watch<WalletProvider>();
    binding.bind();
  }

  @override
  void dispose() {
    binding.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
