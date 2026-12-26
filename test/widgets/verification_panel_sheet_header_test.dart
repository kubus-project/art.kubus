import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/verification/artist_verification_panel.dart';
import 'package:art_kubus/widgets/verification/institution_verification_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Future<void> _openSheet(
  WidgetTester tester,
  Future<bool> Function(BuildContext) open,
) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: ChangeNotifierProvider<AccountVerificationProvider>(
      create: (_) => AccountVerificationProvider(),
      child: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const Key('open-verification-sheet'),
            onPressed: () async {
              await open(context);
            },
            child: const Text('Open verification sheet'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const Key('open-verification-sheet')));
  await tester.pumpAndSettle();
}

Future<void> _expectClosableFamilyHeader(
  WidgetTester tester,
  String title,
) async {
  final headerFinder = find.byType(KubusSheetHeader);
  expect(headerFinder, findsOneWidget);
  expect(find.text(title), findsOneWidget);
  final header = tester.widget<KubusSheetHeader>(headerFinder);
  expect(header.showHandle, isTrue);
  expect(header.titleStyle?.fontSize, 21);
  expect(header.subtitleStyle?.fontSize, 15);

  final closeTooltip =
      MaterialLocalizations.of(tester.element(headerFinder)).closeButtonTooltip;
  final close = find.byTooltip(closeTooltip);
  expect(close, findsOneWidget);
  await tester.tap(close);
  await tester.pumpAndSettle();
  expect(find.byType(KubusSheetHeader), findsNothing);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('artist application keeps a family title, handle and close',
      (tester) async {
    await _openSheet(tester, showArtistApplicationSheet);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusSheetHeader)))!;

    await _expectClosableFamilyHeader(tester, l10n.verificationArtistFormTitle);
  });

  testWidgets('institution directory keeps a family title, handle and close',
      (tester) async {
    await _openSheet(tester, showInstitutionDirectorySheet);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusSheetHeader)))!;

    await _expectClosableFamilyHeader(
      tester,
      l10n.verificationInstitutionClaimTitle,
    );
  });

  testWidgets('institution request keeps a family title, handle and close',
      (tester) async {
    await _openSheet(tester, showInstitutionPresenceRequestSheet);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(KubusSheetHeader)))!;

    await _expectClosableFamilyHeader(
      tester,
      l10n.verificationInstitutionRequestTitle,
    );
  });
}
