import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/screens/art/artwork_edit_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_profile_screen.dart'
    as desktop_profile;
import 'package:art_kubus/screens/desktop/components/desktop_widgets.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_governance_hub_screen.dart';
import 'package:art_kubus/screens/desktop/web3/desktop_wallet_screen.dart';
import 'package:art_kubus/screens/web3/artist/artist_studio.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_home.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/widgets/artist_badge.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/institution_badge.dart';
import 'package:art_kubus/widgets/wallet_custody_status_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';

/// Wave 5A-S semantic contract: one semantic idea, one primary expression.
/// See docs/DESIGN_SYSTEM.md.
void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues(<String, Object>{
      'Artist Studio_onboarding_completed': true,
      'Institution Hub_onboarding_completed': true,
      'DAO_onboarding_completed': true,
    }),
  );

  group('role badges', () {
    Future<void> pumpBadge(WidgetTester tester, Widget badge) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(body: Center(child: badge)),
        ),
      );
    }

    testWidgets('labelled pills say the role once, in words', (tester) async {
      await pumpBadge(tester, const ArtistBadge());
      expect(find.byType(Icon), findsNothing);
      expect(find.text('ARTIST'), findsOneWidget);
      await pumpBadge(tester, const InstitutionBadge());
      expect(find.byType(Icon), findsNothing);
      expect(find.text('INSTITUTION'), findsOneWidget);
    });

    testWidgets('icon-only badges still announce the role', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpBadge(tester, const ArtistBadge(iconOnly: true));
      expect(find.bySemanticsLabel('Artist'), findsOneWidget);
      await pumpBadge(tester, const InstitutionBadge(iconOnly: true));
      expect(find.bySemanticsLabel('Institution'), findsOneWidget);
      handle.dispose();
    });
  });

  group('screen compositions', () {
    /// Lets the screens' storage/socket timers lapse in fake time.
    Future<void> drain(WidgetTester tester) async {
      SocketService().disconnect();
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    }

    Future<AppLocalizations> pumpScreen(
      WidgetTester tester,
      Widget screen, {
      required Size size,
      UserProfile? signedIn,
      List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
    }) async {
      final prior = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: screen,
        size: size,
        signedInProfile: signedIn,
        extraProviders: extraProviders,
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      // A failing expect under the harness's error collector would hang.
      FlutterError.onError = prior;
      return AppLocalizations.of(tester.element(find.byType(Text).first))!;
    }

    int textCount(WidgetTester tester, String value) => tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').toLowerCase() == value.toLowerCase())
        .length;

    testWidgets(
      'desktop wallet: one signing state, one Refresh, one custody panel',
      (tester) async {
        final l10n = await pumpScreen(
          tester,
          const DesktopWalletScreen(),
          size: const Size(1440, 1000),
          signedIn: qaOwner(),
          extraProviders: [qaWalletProvider()],
        );
        expect(textCount(tester, l10n.walletSessionSignerMissing), 1);
        await tester.tap(find.byTooltip(l10n.commonMore));
        await tester.pumpAndSettle();
        expect(textCount(tester, l10n.commonRefresh), 1);
        expect(find.byType(WalletCustodyStatusPanel), findsOneWidget);
        await drain(tester);
      },
    );

    testWidgets('mobile wallet: the balance hero does not list the tokens', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const WalletHome(),
        size: const Size(390, 2400),
        signedIn: qaOwner(),
        extraProviders: [qaWalletProvider()],
      );
      final tokens = find.byKey(
        const ValueKey<String>('wallet_tokens_section'),
      );
      expect(tokens, findsOneWidget);
      // The impostor token appears once, in the inventory, not the hero.
      expect(find.text('Not kubit'), findsOneWidget);
      expect(
        find.descendant(of: tokens, matching: find.text('Not kubit')),
        findsOneWidget,
      );
      await drain(tester);
    });

    testWidgets('studio (mobile): one review CTA for the locked state', (
      tester,
    ) async {
      final l10n = await pumpScreen(
        tester,
        const ArtistStudio(),
        size: const Size(390, 1300),
        signedIn: qaOwner(isArtist: true),
        extraProviders: [qaAccountVerification()],
      );
      expect(textCount(tester, l10n.verificationArtistCtaApply), 1);
      expect(find.text(l10n.artistStudioLockedTitle), findsOneWidget);
      await drain(tester);
    });

    testWidgets('institution hub (mobile): one review CTA, lock is named', (
      tester,
    ) async {
      final l10n = await pumpScreen(
        tester,
        const InstitutionHub(),
        size: const Size(390, 1300),
        signedIn: qaOwner(isInstitution: true),
        extraProviders: [qaAccountVerification()],
      );
      expect(textCount(tester, l10n.hubFindPlace), 1);
      expect(find.text(l10n.hubOpenTitle), findsOneWidget);
      // The page title is said by the dashboard header, not again by the bar.
      // draft5: the page's one title is the word "Hub" in squares.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is KubusSquareTitle && widget.title == l10n.hubTitle,
        ),
        findsOneWidget,
      );
      expect(textCount(tester, l10n.navigationScreenInstitutionHub), 0);
      await drain(tester);
    });

    testWidgets('artwork editor: one explicit cover upload action', (
      tester,
    ) async {
      final artworks = ArtworkProvider()
        // The editor opens only for the one whose work it is.
        ..addOrUpdateArtwork(qaArtwork().copyWith(
          walletAddress: qaOwner().walletAddress,
        ));
      final l10n = await pumpScreen(
        tester,
        qaShellHost(
          const ArtworkEditScreen(
            artworkId: 'art-a',
            chrome: ArtworkEditChrome.workspace,
          ),
        ),
        size: const Size(1440, 1000),
        signedIn: qaOwner(isArtist: true),
        extraProviders: [
          ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
          ChangeNotifierProvider<CollabProvider>(
            create: (_) => CollabProvider(api: QaFixtureCollabApi()),
          ),
        ],
      );
      expect(find.text(l10n.mapMarkerDialogUploadCover), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == l10n.commonEdit,
        ),
        findsNothing,
      );
      final collab = Provider.of<CollabProvider>(
        tester.element(find.byType(ArtworkEditScreen)),
        listen: false,
      );
      collab.stopInvitePolling();
      await drain(tester);
    });

    testWidgets('DAO onboarding: the flow title is not repeated three times', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final l10n = await pumpScreen(
        tester,
        const DesktopGovernanceHubScreen(),
        size: const Size(1440, 1000),
        signedIn: qaOwner(),
      );
      expect(
        textCount(tester, l10n.governancePageTitle),
        lessThanOrEqualTo(2),
      );
      await drain(tester);
    });

    testWidgets('desktop profile: empty states are not cards inside cards', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        qaShellHost(const desktop_profile.ProfileScreen()),
        size: const Size(1440, 1500),
        signedIn: qaOwner(isArtist: true),
      );
      // R61.2 (packet section 4): an empty section of a profile is left out,
      // so there is no empty card to be found at all.
      expect(find.byType(EmptyStateCard), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DesktopCard),
          matching: find.byType(EmptyStateCard),
        ),
        findsNothing,
      );
      await drain(tester);
    });
  });
}
