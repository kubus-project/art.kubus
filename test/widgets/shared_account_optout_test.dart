import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Profile extends ProfileProvider {
  UserProfile? user = UserProfile(
    id: 'x',
    userId: 'x',
    walletAddress: 'wallet-x',
    username: 'x',
    displayName: 'x',
    bio: '',
    avatar: '',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  @override
  UserProfile? get currentUser => user;

  void leave() {
    user = null;
    notifyListeners();
  }
}

void main() {
  testWidgets('a dialog of the sign-out itself may stay', (tester) async {
    final profile = _Profile();
    addTearDown(profile.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<ProfileProvider>.value(
      value: profile,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showKubusDialog<void>(
              context: context,
              builder: (_) => const KubusAlertDialog(
                closesWithAccount: false,
                title: Text('dialog'),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    profile.leave();
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);
  });

  testWidgets('art.kubus in a heading: art. regular, kubus bold italic',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: KubusStateView(kind: KubusFailureKind.server),
      ),
    ));
    final title = tester.widget<Text>(find.textContaining('having trouble'));
    final runs = <(String, FontWeight?, FontStyle?)>[];
    title.textSpan!.visitChildren((span) {
      final text = (span as TextSpan).text;
      if (text != null) {
        runs.add((text, span.style?.fontWeight, span.style?.fontStyle));
      }
      return true;
    });
    expect(
        runs.map((r) => r.$1), containsAllInOrder(<String>['art.', 'kubus']));
    expect(runs.firstWhere((r) => r.$1 == 'art.').$2, FontWeight.w400);
    final kubus = runs.firstWhere((r) => r.$1 == 'kubus');
    expect(kubus.$2, FontWeight.w800);
    expect(kubus.$3, FontStyle.italic);
  });
}
