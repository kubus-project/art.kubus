import 'package:art_kubus/providers/email_preferences_provider.dart';
import 'package:art_kubus/providers/platform_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/forced_sign_out_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart';
import '../../support/qa_font_loader.dart';
import '../../support/qa_platform_provider.dart';
import 'identity_test_wallets.dart';
import 'package:art_kubus/providers/promotion_provider.dart';
import '../../support/quiet_promotions.dart';

/// Mobile Settings already gates its account panel on a live session; this
/// pins it so the consolidation keeps it identical when signed in and neutral
/// after a forced sign-out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  List<SingleChildWidget> providers(String wallet) => [
        ...heldWalletProviders(wallet),
        ChangeNotifierProvider<PromotionProvider>(
            create: (_) => QuietPromotions()),
        ChangeNotifierProvider<PlatformProvider>.value(
          value: qaPlatformProvider(),
        ),
        ChangeNotifierProvider<SecurityGateProvider>(
            create: (_) => SecurityGateProvider()),
        ChangeNotifierProvider<EmailPreferencesProvider>(
            create: (_) => EmailPreferencesProvider()),
        ChangeNotifierProvider<SupportCenterProvider>(
            create: (_) => SupportCenterProvider(supportEnabled: true)),
      ];

  testWidgets('signed in: the account panel shows the account', (tester) async {
    final prior = FlutterError.onError;
    final owner = qaOwner(isArtist: true);
    await pumpProductSurface(
      tester,
      child: const SettingsScreen(),
      signedInProfile: owner,
      extraProviders: providers(owner.walletAddress),
    );
    FlutterError.onError = prior;
    expect(find.text(owner.displayName), findsWidgets);
  });

  for (final (scale, beside) in [(1.0, true), (2.0, false)]) {
    testWidgets('the person stands beside the word only with room, x$scale',
        (tester) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      final prior = FlutterError.onError;
      final owner =
          qaOwner(isArtist: true).copyWith(displayName: 'Aleksandra Kovačevič');
      await pumpProductSurface(
        tester,
        child: const SettingsScreen(),
        size: const Size(390, 844),
        textScale: scale,
        signedInProfile: owner,
        extraProviders: providers(owner.walletAddress),
      );
      FlutterError.onError = prior;
      final name = find.text(owner.displayName).first;
      final word = tester.getRect(find.byType(KubusSquareTitle));
      expect(tester.getRect(name).top,
          beside ? lessThan(word.bottom) : greaterThanOrEqualTo(word.bottom));
      // No word is cut in two.
      final line = tester.renderObject<RenderParagraph>(
          find.descendant(of: name, matching: find.byType(RichText)));
      var from = 0;
      for (final part in owner.displayName.split(' ')) {
        expect(
          line
              .getBoxesForSelection(TextSelection(
                  baseOffset: from, extentOffset: from + part.length))
              .map((box) => box.top)
              .toSet(),
          hasLength(1),
          reason: part,
        );
        from += part.length + 1;
      }
    });
  }

  testWidgets('after a forced sign-out: no held account in the panel',
      (tester) async {
    final prior = FlutterError.onError;
    final held = await loadForcedSignOutProfile(tester);
    await pumpProductSurface(
      tester,
      child: const SettingsScreen(),
      profileProvider: held,
      extraProviders: providers(forcedSignOutWallet),
    );
    FlutterError.onError = prior;
    expect(held.isSignedIn, isFalse);
    expect(find.text(forcedSignOutDisplayName), findsNothing);
    expect(find.textContaining('@$forcedSignOutUsername'), findsNothing);
  });
}
