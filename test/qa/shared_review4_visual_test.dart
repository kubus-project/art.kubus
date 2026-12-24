import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/core/dialog_cover_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/widgets/account_data_export_dialog.dart';
import 'package:art_kubus/widgets/analytics_consent_prompt.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart' as qa;
import '../support/qa_font_loader.dart';
import '../support/settings_navigation.dart';

/// Frames of review 4; runs only when KUBUS_SHARED_FRAMES names a folder.
class _RefusingChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) async =>
      const ConversationCreateOutcome(recipientUnavailable: true);
}

class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
  @override
  Future<bool> hasPin() async => false;
  @override
  Future<bool> hasPinOrThrow() async => false;
  @override
  Future<bool> canUseBiometrics() async => false;
}

void main() {
  final folder = Platform.environment['KUBUS_SHARED_FRAMES'];
  const looks = <(String, Size, Brightness, Locale, double)>[
    ('390-light-en', Size(390, 844), Brightness.light, Locale('en'), 1),
    ('390-dark-sl', Size(390, 844), Brightness.dark, Locale('sl'), 1),
    ('320x2-light-sl', Size(320, 700), Brightness.light, Locale('sl'), 2),
  ];

  setUpAll(() async {
    if (folder == null) return;
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(MockClient((_) async => http.Response('{}', 404)));
  });
  tearDown(() => BackendApiService().setHttpClient(http.Client()));

  Future<void> frames(WidgetTester tester, [int count = 12]) async {
    for (var i = 0; i < count; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> capture(WidgetTester tester, String name, Size size) async {
    await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & size);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final (name, size, brightness, locale, scale) in looks) {
    final l10n = lookupAppLocalizations(locale);

    void textScale(WidgetTester tester) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    Future<void> pump(WidgetTester tester, Widget child,
        {List<SingleChildWidget> extra = const []}) async {
      textScale(tester);
      final prior = FlutterError.onError;
      await pumpProductSurface(tester,
          child: child,
          size: size,
          brightness: brightness,
          locale: locale,
          textScale: scale,
          signedInProfile: qa.qaOwner(),
          extraProviders: extra);
      FlutterError.onError = prior;
      await frames(tester);
    }

    testWidgets('recipient unavailable $name', skip: folder == null,
        (tester) async {
      final chat = _RefusingChat();
      await pump(tester, const MessagesScreen(),
          extra: [ChangeNotifierProvider<ChatProvider>.value(value: chat)]);
      await tester.tap(find.text(l10n.messagesEmptyStartChatAction).first);
      await frames(tester, 5);
      await tester.ensureVisible(find.text(l10n.commonCreate));
      await tester.tap(find.text(l10n.commonCreate));
      await frames(tester, 5);
      await capture(tester, 'recipient-$name', size);
      SocketService().disconnect();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
      chat.dispose();
    });

    testWidgets('data export and notices $name', skip: folder == null,
        (tester) async {
      late BuildContext page;
      await pump(tester, Builder(builder: (context) {
        page = context;
        return const Scaffold();
      }));
      showAccountDataExportDialog(page);
      await frames(tester, 6);
      await capture(tester, 'export-$name', size);
      Navigator.of(page, rootNavigator: true).pop();
      await frames(tester, 4);
      for (final (color, kind, words) in [
        (Colors.red, 'error', l10n.authWalletSignInFailed),
        (Colors.green, 'success', l10n.connectWalletCreateSuccessToast),
      ]) {
        ScaffoldMessenger.of(page).showKubusSnackBar(
            SnackBar(content: Text(words), backgroundColor: color));
        await frames(tester, 3);
        await capture(tester, 'notice-$kind-$name', size);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets('consent and a dialog $name', skip: folder == null,
        (tester) async {
      textScale(tester);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final consent = OptionalAnalyticsConsent.forTesting(
        preferencesGetter: SharedPreferences.getInstance,
        familyContextGetter: () => null,
      );
      final cover = DialogCoverObserver();
      final theme = ThemeProvider();
      late BuildContext page;
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme:
            brightness == Brightness.dark ? theme.darkTheme : theme.lightTheme,
        navigatorObservers: [cover],
        builder: (context, child) => AnalyticsConsentHost(
          consent: consent,
          collectionPossible: () => true,
          cover: cover.covered,
          child: child!,
        ),
        home: Builder(builder: (context) {
          page = context;
          return const Scaffold();
        }),
      ));
      await tester.runAsync(() => consent.refresh());
      await frames(tester, 4);
      await capture(tester, 'consent-page-$name', size);
      showKubusDialog<void>(
        context: page,
        builder: (_) => KubusAlertDialog(
          title: Text(l10n.commentDeleteConfirmTitle),
          content: Text(l10n.commentDeleteConfirmMessage),
          actions: [
            TextButton(onPressed: () {}, child: Text(l10n.commonCancel)),
            FilledButton(
                style: kubusDestructiveStyle(page),
                onPressed: () {},
                child: Text(l10n.commonDelete)),
          ],
        ),
      );
      await frames(tester, 4);
      await capture(tester, 'consent-dialog-$name', size);
      consent.dispose();
    });
  }

  // One test for the three looks: the PIN work queues in a static future,
  // which a second test's fake clock never completes.
  testWidgets('set PIN', skip: folder == null, (tester) async {
    for (final (name, size, brightness, locale, scale) in looks) {
      final l10n = lookupAppLocalizations(locale);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final prior = FlutterError.onError;
      await pumpProductSurface(tester,
          child: const SettingsScreen(),
          size: size,
          brightness: brightness,
          locale: locale,
          textScale: scale,
          signedInProfile: qa.qaOwner(),
          extraProviders: [
            ChangeNotifierProvider<WalletProvider>(create: (_) => _Wallet()),
            ChangeNotifierProvider<SecurityGateProvider>(
                create: (_) => SecurityGateProvider()),
          ]);
      FlutterError.onError = prior;
      await frames(tester);
      await openSetting(tester, 'settings_row_security');
      await frames(tester);
      final row = find.text(l10n.settingsSetPinTileTitle);
      await tester.scrollUntilVisible(row, 300,
          scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(row);
      await tester.tap(row);
      await frames(tester, 4);
      final fields = find.descendant(
          of: find.byType(KubusAlertDialog), matching: find.byType(TextField));
      await tester.enterText(fields.first, '1234');
      await tester.enterText(fields.last, '9999');
      await tester.ensureVisible(find.text(l10n.commonSave));
      await tester.tap(find.text(l10n.commonSave));
      await frames(tester, 4);
      final said = find.text(l10n.settingsPinMismatchError);
      expect(said, findsOneWidget);
      await tester.ensureVisible(said);
      await tester.pump();
      await capture(tester, 'pin-$name', size);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
    }
  });
}
