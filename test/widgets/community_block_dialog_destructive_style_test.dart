import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/community/community_block_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
