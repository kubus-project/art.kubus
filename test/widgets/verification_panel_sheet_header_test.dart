import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/glass_components.dart';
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

/// On a phone the family sheet has its handle, one heading and a quiet way out;
/// on a wide window it is the centred panel with a close cross.
Future<void> _expectFamilySheet(
  WidgetTester tester,
  Future<bool> Function(BuildContext) open,
  String Function(AppLocalizations) titleOf,
) async {
  addTearDown(tester.view.reset);
  tester.view.devicePixelRatio = 1;
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    tester.view.physicalSize = size;
    await tester.pumpWidget(const SizedBox.shrink());
    await _openSheet(tester, open);
    final phone = size.width < 900;
    final context = tester.element(find.byType(Form).evaluate().isEmpty
        ? find.byKey(const ValueKey('institution-directory-search'))
        : find.byType(Form));
    final l10n = AppLocalizations.of(context)!;
    final title = find.text(titleOf(l10n));
    expect(title, findsOneWidget);
    expect(tester.widget<Text>(title).style?.fontSize,
        KubusFamilyType.of(context).subheading.fontSize);
    expect(
        find.byType(BackdropGlassSheet), phone ? findsOneWidget : findsNothing);
    expect(
        find.byType(KubusAlertDialog), phone ? findsNothing : findsOneWidget);
    if (phone) {
      final cancel = find.text(l10n.commonCancel);
      await tester.ensureVisible(cancel);
      await tester.pumpAndSettle();
      await tester.tap(cancel);
    } else {
      await tester.tap(
          find.byTooltip(MaterialLocalizations.of(context).closeButtonTooltip));
    }
    await tester.pumpAndSettle();
    expect(title, findsNothing);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => BackendApiService().setAuthTokenForTesting('signed-in'));
  tearDown(() => BackendApiService().setAuthTokenForTesting(null));

  testWidgets('a guest is asked for an account before writing an application',
      (tester) async {
    BackendApiService().setAuthTokenForTesting(null);
    await _openSheet(tester, showArtistApplicationSheet);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.byType(Form), findsNothing);
    expect(find.text(l10n.verificationArtistCtaApply), findsOneWidget);
    await tester.tap(find.text(l10n.activationGateNotNow));
    await tester.pumpAndSettle();
    expect(find.byType(Form), findsNothing);
  });

  testWidgets(
      'the artist application is a family sheet with a way out',
      (tester) => _expectFamilySheet(tester, showArtistApplicationSheet,
          (l10n) => l10n.verificationArtistFormTitle));

  testWidgets(
      'the institution directory is a family sheet with a way out',
      (tester) => _expectFamilySheet(tester, showInstitutionDirectorySheet,
          (l10n) => l10n.verificationInstitutionClaimTitle));

  testWidgets(
      'the institution request is a family sheet with a way out',
      (tester) => _expectFamilySheet(
          tester,
          showInstitutionPresenceRequestSheet,
          (l10n) => l10n.verificationInstitutionRequestTitle));
}
