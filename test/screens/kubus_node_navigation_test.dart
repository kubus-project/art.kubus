import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_labs_feature.dart';
import 'package:art_kubus/widgets/common/kubus_labs_adornment.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// kubus Node is discoverable with the other advanced capabilities — a desktop
/// destination and a card on the mobile capability strip — without becoming a
/// sixth permanent bottom tab, and without being treated as a wallet surface.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mobile capability strip', () {
    test('Node sits last, after the practice and financial capabilities', () {
      expect(
        resolveHomeWeb3CardOrder(
          persona: UserPersona.creator,
          isArtist: true,
          isInstitution: false,
          nodeEnabled: true,
        ),
        <String>['artist', 'dao', 'marketplace', 'node'],
      );
      expect(
        resolveHomeWeb3CardOrder(
          persona: null,
          isArtist: false,
          isInstitution: false,
          nodeEnabled: true,
        ),
        <String>['dao', 'marketplace', 'node'],
      );
    });

    test('Node is absent when its rollout flag is off', () {
      expect(
        resolveHomeWeb3CardOrder(
          persona: null,
          isArtist: false,
          isInstitution: false,
        ),
        isNot(contains('node')),
      );
    });

    testWidgets('the Node card opens Node and needs no wallet', (tester) async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      await tester.binding.setSurfaceSize(const Size(420, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var nodeOpened = 0;
      var walletOnboarding = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: HomeWeb3CardStrip(
                // Signed out of any wallet: Node must still open directly.
                isEffectivelyConnected: false,
                persona: null,
                isArtist: false,
                isInstitution: false,
                onOpenDao: () {},
                onOpenArtistStudio: () {},
                onOpenInstitutionHub: () {},
                onOpenMarketplace: () {},
                onOpenNode: () => nodeOpened += 1,
                onShowWalletOnboarding: () => walletOnboarding += 1,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey<String>('home_web3_node'));
      await tester.dragUntilVisible(
        card,
        find.byType(SingleChildScrollView),
        const Offset(-200, 0),
      );
      await tester.tap(card);
      await tester.pump();

      expect(nodeOpened, 1);
      expect(walletOnboarding, 0,
          reason: 'Node pairing is runtime ownership, not a signing action');
    });
  });

  group('Labs identity', () {
    test('KubusLabsFeature.node: key, route, glyph, accent', () {
      const node = KubusLabsFeature.node;
      expect(node.screenKey, 'kubus_node');
      expect(node.route, '/kubus-node');
      expect(node.accent(KubusColorRoles.dark),
          KubusColorRoles.dark.web3NodeAccent);
      expect(kubusLabsFeatureForRoute('/kubus-node'), node);
      expect(kubusLabsFeatureForScreenKey('node'), node);
      expect(kubusLabsFeatureForScreenKey('kubus-node'), node);
    });

    testWidgets('the Node card on the capability strip carries Labs',
        (tester) async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: HomeWeb3CardStrip(
              isEffectivelyConnected: false,
              persona: null,
              isArtist: false,
              isInstitution: false,
              onOpenDao: () {},
              onOpenArtistStudio: () {},
              onOpenInstitutionHub: () {},
              onOpenMarketplace: () {},
              onOpenNode: () {},
              onShowWalletOnboarding: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      final card = find.byKey(const ValueKey<String>('home_web3_node'));
      expect(card, findsOneWidget);
      final labs = find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (w) => w is KubusLabsAdornment && w.feature == KubusLabsFeature.node,
        ),
      );
      if (KubusLabsFeature.node.showLabsMarker) {
        expect(labs, findsOneWidget);
      }
    });
  });

  group('the island', () {
    test('Node is a place of its own, never a wallet or labs entry', () {
      final places = resolveKubusPlaces(signedIn: true);

      expect(places, contains(KubusPlace.node));
      expect(KubusPlace.node.group, KubusPlaceGroup.yours);
      expect(KubusPlace.node.route, '/kubus-node');
      // Not a sixth place on the resting island.
      expect(KubusPlace.main, isNot(contains(KubusPlace.node)));
    });

    test('Node follows its rollout flag and not the web3 switch', () {
      expect(
        resolveKubusPlaces(signedIn: true, nodes: true, web3: false),
        contains(KubusPlace.node),
      );
      expect(
        resolveKubusPlaces(signedIn: true, nodes: false, web3: true),
        isNot(contains(KubusPlace.node)),
      );
    });

    test('a guest sees every place an account sees, locked where needed', () {
      final guest = resolveKubusPlaces(signedIn: false);
      final account = resolveKubusPlaces(signedIn: true);

      // Invitations belong to an account; everything else is shown to both.
      expect(
        guest,
        account.where((place) => place != KubusPlace.invites).toList(),
      );
      expect(
        guest.where((place) => place.needsAccount),
        containsAll(const [
          KubusPlace.studio,
          KubusPlace.institution,
          KubusPlace.node,
          KubusPlace.saved,
        ]),
      );
      for (final place in KubusPlace.main) {
        expect(place.needsAccount, isFalse, reason: place.name);
      }
    });
  });

  group('the dashboard hosted in the desktop shell', () {
    Future<void> pump(WidgetTester tester, {required bool embedded}) async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<KubusNodeProvider>(
          create: (_) => KubusNodeProvider(),
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: KubusNodeScreen(embedded: embedded),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('standalone owns an AppBar', (tester) async {
      await pump(tester, embedded: false);
      expect(find.byType(AppBar), findsOneWidget);
    });

    testWidgets('embedded leaves the chrome to the shell', (tester) async {
      await pump(tester, embedded: true);
      expect(find.byType(AppBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the Node header carries the one Labs adornment',
        (tester) async {
      await pump(tester, embedded: true);
      expect(
        find.byWidgetPredicate(
          (w) => w is KubusLabsAdornment && w.feature == KubusLabsFeature.node,
        ),
        findsOneWidget,
      );
    });
  });
}
