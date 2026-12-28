import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/widgets/home/home_labs.dart';
import 'package:art_kubus/widgets/home/home_panels.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/node/kubus_node_screen.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_labs_feature.dart';
import 'package:art_kubus/widgets/common/kubus_labs_adornment.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Node remains available independently of wallet capability.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Home stair', () {
    test(
        'Node follows Studio and Institution, with no cube for a missing capability',
        () {
      final l = AppLocalizationsEn();
      void hit() {}
      expect(
          homeStair(l, studio: hit, institution: hit, node: hit)
              .map((p) => p.glyph),
          [KubusGlyph.studio, KubusGlyph.institution, KubusGlyph.node]);
      expect(
          homeStair(l, studio: hit).map((p) => p.glyph), [KubusGlyph.studio]);
      expect(homeStair(l), isEmpty);
    });
    for (final desktop in [false, true]) {
      testWidgets(
          'Node opens without a wallet on ${desktop ? "desktop" : "phone"}',
          (tester) async {
        var opened = 0;
        void open() => opened++;
        await tester.pumpWidget(MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
                body: Center(
                    child: desktop
                        ? HomeInfrastructure(node: open)
                        : KubusCube(
                            item: homeStair(AppLocalizationsEn(), node: open)
                                .single,
                            width: 94)))));
        await tester.pumpAndSettle();
        await tester.tap(desktop
            ? find.byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.node)
            : find.byType(KubusCube));
        await tester.pump();
        expect(opened, 1);
        expect(tester.takeException(), isNull);
      });
    }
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

    // R11: a rebuilt page draws its own head, so there is one Back and no app
    // bar above it.
    testWidgets('standalone owns its Back', (tester) async {
      await pump(tester, embedded: false);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
    });

    testWidgets('embedded leaves the chrome to the shell', (tester) async {
      await pump(tester, embedded: true);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byKey(const Key('page_back')), findsNothing);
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
