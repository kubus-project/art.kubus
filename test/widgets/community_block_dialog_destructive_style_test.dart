import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/community/community_block_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Profile extends ProfileProvider {
  _Profile(this.isSignedIn);

  @override
  final bool isSignedIn;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phone block confirmation paints a destructive action',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => unawaited(
                  confirmCommunityBlock(
                    context,
                    name: 'Profile fixture',
                    targetId: '11111111-1111-4111-8111-111111111111',
                  ),
                ),
                child: const Text('Open block confirmation'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open block confirmation'));
    await tester.pumpAndSettle();

    final block = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(block.style, isNotNull);

    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.tap(find.text(l10n.userProfileBlockButtonLabel));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonUndo), findsOneWidget);
  });

  for (final signedIn in <bool>[true, false]) {
    testWidgets(
        'the question says what a block does, '
        '${signedIn ? 'signed in' : 'as a guest'}', (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.pumpWidget(
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => _Profile(signedIn),
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => unawaited(confirmCommunityBlock(
                    context,
                    name: 'Profile fixture',
                    targetId: '11111111-1111-4111-8111-111111111111',
                  )),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(
        find.text(l10n.userProfileBlockDialogAccountDescription),
        signedIn ? findsOneWidget : findsNothing,
      );
      expect(
        find.text(l10n.userProfileBlockDialogDescription),
        signedIn ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets('Slovenian account block copy is direct and guest copy stays put',
      (tester) async {
    Future<void> pump(bool signedIn) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<ProfileProvider>(
          // A key per state: without it the second pump keeps the first person.
          key: ValueKey<bool>(signedIn),
          create: (_) => _Profile(signedIn),
          child: MaterialApp(
            locale: const Locale('sl'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => unawaited(confirmCommunityBlock(
                    context,
                    name: 'Profile fixture',
                    targetId: '11111111-1111-4111-8111-111111111111',
                  )),
                  child: const Text('Open Slovenian block dialog'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Slovenian block dialog'));
      await tester.pumpAndSettle();
    }

    await pump(true);
    expect(
      find.text(
        'Ta oseba ti ne bo mogla pisati, slediti ali pošiljati obvestil. '
        'Njenih objav v tvojem viru ne bo več.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Prekliči'));
    await tester.pumpAndSettle();

    await pump(false);
    expect(
      find.text('V viru na tej napravi bodo objave te osebe skrite.'),
      findsOneWidget,
    );
  });
}
