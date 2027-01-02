import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/settings_navigation.dart';

/// The errors of the PIN and lock dialogs are said inside them: a notice of
/// the page would be behind the dialog on a phone.
class _Wallet extends WalletProvider {
  _Wallet() : super(deferInit: true);
  bool broken = false;
  bool pinSet = false;
  @override
  Future<bool> hasPin() async => pinSet;
  @override
  Future<bool> hasPinOrThrow() async {
    if (broken) throw Exception('storage');
    return pinSet;
  }

  @override
  Future<bool> canUseBiometrics() async => false;
}

final _me = UserProfile(
  id: 'sample',
  userId: 'sample',
  walletAddress: '',
  username: 'maja',
  displayName: 'Maja Novak',
  bio: '',
  avatar: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

class _Collab extends CollabProvider {
  @override
  List<CollabMember> collaboratorsFor(String entityType, String entityId) =>
      const [CollabMember(userId: 'other', role: 'editor')];
  @override
  Future<List<CollabMember>> loadCollaborators(
          String entityType, String entityId,
          {bool refresh = true, bool showLoadingIndicator = true}) async =>
      collaboratorsFor(entityType, entityId);
}

class _Refusing extends SecurityGateProvider {
  @override
  Future<bool> requireSensitiveActionVerification() async => false;
}

void main() {
  final folder = Platform.environment['KUBUS_SHARED_FRAMES'];
  final l10n = lookupAppLocalizations(const Locale('en'));
  late _Wallet wallet;

  setUpAll(() async {
    if (folder == null) return;
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    wallet = _Wallet();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setHttpClient(MockClient((_) async => http.Response('{}', 404)))
      ..setAuthTokenForTesting('test-token');
  });
  tearDown(() => BackendApiService()
    ..setAuthTokenForTesting(null)
    ..setHttpClient(http.Client()));

  Future<void> frames(WidgetTester tester, [int count = 12]) async {
    for (var i = 0; i < count; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> open(WidgetTester tester, String row,
      {Size size = const Size(390, 844),
      Brightness brightness = Brightness.light,
      bool pinSet = false}) async {
    wallet = _Wallet()..pinSet = pinSet;
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const SettingsScreen(),
      size: size,
      brightness: brightness,
      signedInProfile: _me,
      extraProviders: [
        ChangeNotifierProvider<WalletProvider>(create: (_) => wallet),
        ChangeNotifierProvider<SecurityGateProvider>(
            create: (_) => _Refusing()),
      ],
    );
    FlutterError.onError = prior;
    await frames(tester);
    await openSetting(tester, 'settings_row_security');
    await frames(tester);
    final target = find.text(row);
    await tester.scrollUntilVisible(target, 300,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(target);
    await frames(tester, 4);
  }

  void expectSaidInside(WidgetTester tester, String message, {Finder? card}) {
    final said = find.descendant(
        of: card ?? find.byType(KubusAlertDialog),
        matching: find.text(message));
    expect(said, findsOneWidget);
    expect(said.hitTestable(), findsOneWidget);
    final handle = tester.ensureSemantics();
    final live = tester.getSemantics(said).flagsCollection.isLiveRegion;
    handle.dispose();
    expect(live, isTrue, reason: 'the message is spoken');
    expect(find.byType(SnackBar), findsNothing);
  }

  Future<void> enter(WidgetTester tester, String pin, String again) async {
    final fields = find.descendant(
        of: find.byType(KubusAlertDialog), matching: find.byType(TextField));
    await tester.enterText(fields.first, pin);
    await tester.enterText(fields.last, again);
    await tester.tap(find.text(l10n.commonSave));
    await frames(tester, 4);
  }

  Future<void> capture(WidgetTester tester, String name, Size size) async {
    if (folder == null) return;
    await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & size);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  // One test for every PIN case: the PIN work queues in a static future, which
  // a second test's fake clock never completes.
  testWidgets('PIN errors are said in the dialog, which is then pictured',
      (tester) async {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      for (final brightness in Brightness.values) {
        final name = '${size.width.toInt()}-${brightness.name}';
        await open(tester, l10n.settingsSetPinTileTitle,
            size: size, brightness: brightness, pinSet: true);
        await enter(tester, '1234', '9999');
        expectSaidInside(tester, l10n.settingsPinMismatchError);
        await capture(tester, 'pin-error-$name', size);
        await enter(tester, '1', '1');
        expectSaidInside(tester, l10n.settingsPinMinLengthError);
        wallet.broken = true;
        await tester.tap(find.text(l10n.settingsClearPinButton));
        await frames(tester, 4);
        expectSaidInside(tester, l10n.settingsPinClearFailedToast);
        await tester.pumpWidget(const SizedBox.shrink());

        final prior = FlutterError.onError;
        await pumpProductSurface(
          tester,
          child: const Scaffold(
            body: SingleChildScrollView(
              child: CollaborationPanel(
                  entityType: 'events', entityId: 'e1', myRole: 'owner'),
            ),
          ),
          size: size,
          brightness: brightness,
          signedInProfile: _me,
          extraProviders: [
            ChangeNotifierProvider<CollabProvider>(create: (_) => _Collab()),
          ],
        );
        FlutterError.onError = prior;
        await frames(tester);
        await tester.tap(find.byTooltip(l10n.commonRemove));
        await frames(tester, 4);
        await capture(tester, 'delete-confirm-$name', size);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      }
    }
  });

  testWidgets('Clear PIN appears only when this device has a PIN',
      (tester) async {
    await open(tester, l10n.settingsSetPinTileTitle);

    expect(find.text(l10n.settingsClearPinButton), findsNothing);
  });

  testWidgets('a refused verification is said in the auto-lock dialog',
      (tester) async {
    await open(tester, l10n.settingsAutoLockTileTitle);
    final card = find.byKey(const Key('settings_choice'));
    final never = find.descendant(
        of: card, matching: find.text(l10n.settingsAutoLockNever));
    await tester.ensureVisible(never);
    await tester.tap(never);
    await frames(tester, 4);
    expectSaidInside(tester, l10n.securityHubAuthenticationFailed, card: card);
  });
}
