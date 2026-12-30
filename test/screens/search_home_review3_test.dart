/// Search and Home review 3: findings 2 and 3.
library;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/home_following_provider.dart';
import 'package:art_kubus/screens/home_metrics.dart';
import 'package:art_kubus/screens/home_screen.dart';
import 'package:art_kubus/widgets/home/home_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

class _Following extends HomeFollowingProvider {
  int refreshes = 0;
  @override
  Future<void> refresh() async => refreshes++;
}

UserProfile _person({required String wallet}) => UserProfile(
      id: 'account-1',
      userId: 'account-1',
      walletAddress: wallet,
      username: 'mail',
      displayName: 'Mail Account',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Future<void> _pump(WidgetTester tester, Widget child,
    {UserProfile? signedIn,
    Locale locale = const Locale('en'),
    List<ChangeNotifierProvider> providers = const []}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final previous = FlutterError.onError;
  await pumpProductSurface(tester,
      child: child,
      size: const Size(390, 2400),
      locale: locale,
      signedInProfile: signedIn,
      extraProviders: providers);
  FlutterError.onError = previous;
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(minutes: 5));
}

void main() {
  for (final signedIn in [true, false]) {
    testWidgets(
        '2: Home reloads what is followed '
        '${signedIn ? 'for a signed-in person' : 'never for a guest'}',
        (tester) async {
      final following = _Following();
      await _pump(tester, const HomeScreen(),
          signedIn: signedIn ? _person(wallet: '') : null,
          providers: [
            ChangeNotifierProvider<HomeFollowingProvider>.value(
                value: following),
          ]);
      final before = following.refreshes;
      // Pulling the page down is Home's one way to read it again.
      await tester.fling(find.byType(HomeFlow), const Offset(0, 700), 1400);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(following.refreshes, before + (signedIn ? 1 : 0));
      await _close(tester);
    });
  }

  for (final (locale, line) in const [
    ('en', 'Your numbers are not counted for this account yet.'),
    ('sl', 'Za ta račun številk še ne štejemo.'),
  ]) {
    testWidgets('3: an account that is not read is told so ($locale)',
        (tester) async {
      await _pump(tester, Scaffold(body: HomeMetrics(retry: () {})),
          signedIn: _person(wallet: ''), locale: Locale(locale));
      final l10n = lookupAppLocalizations(Locale(locale));
      expect(find.text(line), findsOneWidget);
      expect(find.text(l10n.homeNothingCounted), findsNothing);
      expect(find.text(l10n.commonDidNotLoad), findsNothing);
      expect(find.text(l10n.commonRetry), findsNothing);
      await _close(tester);
    });
  }
}
