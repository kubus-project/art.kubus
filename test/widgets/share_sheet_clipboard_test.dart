import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/share/share_service.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The share sheet never reports a link as copied when the clipboard refused.
void main() {
  testWidgets('a clipboard failure in the share sheet is said', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    var copies = 0;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copies++;
        throw PlatformException(code: 'denied');
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => ShareService().showShareSheet(
                  context,
                  target: ShareTarget.profile(walletAddress: 'ShareWallet1111'),
                  sourceScreen: 'test',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.text('open')))!;
    await tester.tap(find.text(l10n.postDetailCopyLink));
    await tester.pumpAndSettle();

    expect(copies, 1);
    expect(find.text(l10n.walletCopyUnavailableToast), findsOneWidget);
    expect(tester.widget<SelectableText>(find.byType(SelectableText)).data,
        contains('ShareWallet1111'));
    expect(find.text(l10n.shareLinkCopiedToast), findsNothing);
  });
}
