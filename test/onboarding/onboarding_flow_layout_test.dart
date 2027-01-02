import 'package:art_kubus/screens/introduction/approval_page.dart';
import '../auth/browser_session_backend_test.dart' show HeldSignInPreference;
import '../support/qa_font_loader.dart';
import '../support/two_factor_answers.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/preferred_auth_method.dart';
import 'package:art_kubus/models/onboarding_completion_navigation.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_wallet_link_service.dart';
import 'package:art_kubus/services/encrypted_wallet_backup_service.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:art_kubus/providers/account_verification_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/screens/auth/email_verification_success_screen.dart';
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/wallet_utils.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Exercise the pending-intent write order at the real preferences boundary.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import '../helpers/secure_storage_absent.dart';

import '../support/account_session_fixture.dart';
import '../support/introduction_page_fixtures.dart';

Widget _buildTestApp({
  required Widget child,
  required Locale locale,
  double viewInsetsBottom = 0,
  Size size = const Size(390, 844),
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode themeMode = ThemeMode.system,
  ProfileProvider? profileProvider,
  PendingActionProvider? pendingActionProvider,
  SavedItemsProvider? savedItemsProvider,
  WalletProvider? walletProvider,
}) {
  final resolvedProfileProvider = profileProvider ?? ProfileProvider();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      ChangeNotifierProvider<AccountVerificationProvider>(
          create: (_) => AccountVerificationProvider()),
      ChangeNotifierProvider<ProfileProvider>.value(
          value: resolvedProfileProvider),
      if (pendingActionProvider != null)
        ChangeNotifierProvider<PendingActionProvider>.value(
          value: pendingActionProvider,
        ),
      if (pendingActionProvider != null)
        ChangeNotifierProvider<ArtworkProvider>(
          create: (_) => ArtworkProvider(),
        ),
      if (pendingActionProvider != null)
        ChangeNotifierProvider<SavedItemsProvider>(
          create: (_) => savedItemsProvider ?? SavedItemsProvider(),
        ),
      if (walletProvider == null)
        ChangeNotifierProvider<WalletProvider>(
          create: (_) => WalletProvider(deferInit: true),
        )
      else
        ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
    ],
    child: MaterialApp(
      theme: theme ?? ThemeData.light(useMaterial3: true),
      darkTheme: darkTheme ?? ThemeData.dark(useMaterial3: true),
      themeMode: themeMode,
      routes: <String, WidgetBuilder>{
        '/main': (_) => const Scaffold(body: Text('Main shell')),
        '/map': (_) => const Scaffold(body: Text('Map shell')),
        '/work': (_) => const Scaffold(body: Text('Work shell')),
        '/forgot-password': (_) =>
            const Scaffold(body: Text('Password reset route')),
        '/account-closure': (_) =>
            const Scaffold(body: Text('Account closure test route')),
      },
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          viewInsets: EdgeInsets.only(bottom: viewInsetsBottom),
        ),
        child: child,
      ),
    ),
  );
}

class _PasskeyMismatchWalletProvider extends WalletProvider {
  _PasskeyMismatchWalletProvider() : super(deferInit: true);

  static const String ownWallet =
      '4Nd1m5sP3v1bE7c9Q2w6z8YkLmNoPrStUvWxYzABcDeF';
  static const String otherWallet =
      '7s4LQzMpY3cD2uV8kN6aR5bT1xWq9hGfEoJ2mKpA3sZ';
  int enrollmentCalls = 0;
  int backupCreationCalls = 0;

  @override
  String? get currentWalletAddress => ownWallet;

  @override
  bool get hasWalletIdentity => true;

  @override
  bool get hasSigner => true;

  @override
  bool get isReadOnlySession => false;

  @override
  Future<bool> isMnemonicBackupRequired({String? walletAddress}) async => true;

  @override
  Future<bool> isMnemonicBackupConfirmed({String? walletAddress}) async =>
      false;

  @override
  Future<EncryptedWalletBackupDefinition?> getEncryptedWalletBackup({
    String? walletAddress,
    bool refresh = false,
  }) async =>
      EncryptedWalletBackupDefinition(
        walletAddress: ownWallet,
        version: 1,
        kdfName: 'argon2id',
        kdfParams: const <String, dynamic>{},
        salt: 'salt',
        wrappedDekNonce: 'nonce',
        wrappedDekCiphertext: 'ciphertext',
        mnemonicNonce: 'mnemonic-nonce',
        mnemonicCiphertext: 'mnemonic-ciphertext',
      );

  @override
  Future<WalletBackupPasskeyDefinition?> enrollEncryptedWalletBackupPasskey({
    required String nickname,
    String? walletAddress,
  }) async {
    enrollmentCalls++;
    throw const WalletRecoveryPhraseWalletMismatchException(otherWallet);
  }

  @override
  Future<EncryptedWalletBackupDefinition?> createEncryptedWalletBackup({
    required String recoveryPassword,
    String? walletAddress,
    String? mnemonic,
  }) async {
    backupCreationCalls++;
    throw const WalletRecoveryPhraseWalletMismatchException(otherWallet);
  }
}

AppLocalizations _flowL10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;

Future<void> _pumpOnboardingReady(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final frameCount =
      timeout.inMilliseconds <= 0 ? 1 : (timeout.inMilliseconds + 119) ~/ 120;
  for (var frame = 0; frame < frameCount; frame++) {
    await tester.pump(const Duration(milliseconds: 120));
    final hasLoading = find.byType(InlineLoading).evaluate().isNotEmpty;
    if (!hasLoading) {
      return;
    }
  }
}

class _RecordingVerificationEmailWriteStore
    extends InMemorySharedPreferencesStore {
  _RecordingVerificationEmailWriteStore({this.rejectedKey, this.thrownKey})
      : super.empty();

  final String? rejectedKey;
  final String? thrownKey;
  final List<String> writes = <String>[];
  int rejectedWrites = 0;
  int failedReloads = 0;

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    writes.add(key);
    if (key == thrownKey) {
      throw StateError('synthetic preference write failure');
    }
    if (key == rejectedKey) {
      rejectedWrites += 1;
      return Future<bool>.value(false);
    }
    return super.setValue(valueType, key, value);
  }

  @override
  Future<Map<String, Object>> getAll() async {
    if (failedReloads > 0) {
      failedReloads -= 1;
      throw StateError('synthetic preference reload failure');
    }
    return super.getAll();
  }
}

void _installBackendMock(
  Future<http.Response> Function(http.Request request) handler,
) {
  BackendApiService().setHttpClient(MockClient(handler));
}

String _buildJwt({
  required String email,
  String? walletAddress,
}) {
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode(<String, Object>{
            'email': email,
            if (walletAddress != null) 'walletAddress': walletAddress,
            'sub': 'test',
          }),
        ),
      )
      .replaceAll('=', '');
  return 'e30.$payload.';
}

Map<String, dynamic> _profileJson({
  required String walletAddress,
  String username = 'role_user',
  String displayName = 'Role User',
  String? persona,
}) {
  return <String, dynamic>{
    'id': 'profile_$walletAddress',
    'walletAddress': walletAddress,
    'username': username,
    'displayName': displayName,
    'bio': '',
    'avatar': '',
    'preferences': <String, dynamic>{
      if (persona != null) 'persona': persona,
    },
    'createdAt': DateTime(2026, 3, 16).toIso8601String(),
    'updatedAt': DateTime(2026, 3, 16).toIso8601String(),
  };
}

class _RejectWalletProgressOnce extends HeldSignInPreference {
  _RejectWalletProgressOnce() : super('unused');
  bool refused = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!refused &&
        key.startsWith('flutter.onboarding_completed_steps_v2') &&
        value is List &&
        value.contains('walletConnect')) {
      refused = true;
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

class _RejectVerifyProgressOnce extends HeldSignInPreference {
  _RejectVerifyProgressOnce() : super('unused');

  bool refused = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!refused &&
        key.startsWith('flutter.onboarding_completed_steps_v2') &&
        value is List &&
        value.contains('verifyEmail')) {
      refused = true;
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

class _EmailOnboardingBackend {
  _EmailOnboardingBackend({
    required this.email,
    required this.accountId,
    required this.username,
    required this.displayName,
  });

  final String email;
  final String accountId;
  final String username;
  final String displayName;
  bool emailVerified = false;
  int registrationRequests = 0;
  String? submittedDisplayName;
  int loginRequests = 0;

  void install() {
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/register/email') {
        registrationRequests += 1;
        submittedDisplayName =
            jsonDecode(request.body)['displayName'] as String?;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'emailVerificationSent': true,
              'requiresEmailVerification': true,
              'user': <String, dynamic>{
                'id': accountId,
                'userId': accountId,
                'email': email,
                'username': username,
                'displayName': displayName,
              },
            },
          }),
          201,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/auth/email-status') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'verified': emailVerified,
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/auth/login/email') {
        loginRequests += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'token': AccountSessionFixture.jwt(
                accountId: accountId,
                email: email,
              ),
              'user': <String, dynamic>{'id': accountId, 'email': email},
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/profiles/me') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              ..._profileJson(
                walletAddress: '',
                username: username,
                displayName: displayName,
              ),
              'userId': accountId,
              'requiresWalletSetup': false,
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': <String, dynamic>{},
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
  }
}

Future<void> _registerEmailAccountThroughFlow(
  WidgetTester tester, {
  required AppLocalizations l10n,
  required String email,
  required String username,
}) async {
  await tester.tap(find.text(l10n.authContinueWithEmail).last);
  await tester.pump();
  final fields = find.byType(TextField);
  expect(fields, findsNWidgets(4));
  await tester.enterText(fields.at(0), email);
  await tester.enterText(fields.at(1), 'A-password-123!');
  await tester.enterText(fields.at(2), 'A-password-123!');
  await tester.enterText(fields.at(3), username);
  await tester.tap(find.text(l10n.authContinueWithEmail).last);
  await _pumpUntilFound(
    tester,
    findIntroductionTitle(l10n.introAlmostTitle),
  );
}

/// Fake [ProfileProvider] that avoids real network/upload work so we can assert
/// the onboarding avatar flush + hydration logic in isolation.
class _FakeAvatarProfileProvider extends ProfileProvider {
  _FakeAvatarProfileProvider(UserProfile user) {
    // An account journey runs behind a live session.
    AccountSessionFixture.start(
      accountId: user.userId ?? user.id,
      wallet: user.walletAddress,
    );
    setCurrentUser(user);
  }

  String uploadResult = 'https://cdn.example/onboarding-avatar.png';
  Object? uploadError;

  /// When non-null, [loadAuthenticatedProfile] rewrites the avatar to this
  /// value (use '' to simulate a backend reload that briefly drops the avatar).
  String? reloadAvatar;
  int reloadCount = 0;
  final List<Map<String, Object?>> savedProfiles = <Map<String, Object?>>[];
  final List<String> avatarUploadWallets = <String>[];

  /// When false, [saveProfile] reports a backend failure by returning false
  /// (the walletless path never throws for this case).
  bool saveSucceeds = true;
  Object? saveError;

  @override
  Future<String> uploadAvatarBytes({
    required List<int> fileBytes,
    required String fileName,
    required String walletAddress,
    String? mimeType,
  }) async {
    avatarUploadWallets.add(walletAddress);
    final error = uploadError;
    if (error != null) throw error;
    return uploadResult;
  }

  @override
  Future<bool> saveProfile({
    required String walletAddress,
    String? username,
    String? displayName,
    String? bio,
    String? avatar,
    String? coverImage,
    Map<String, String>? social,
    List<String>? fieldOfWork,
    int? yearsActive,
    bool? isArtist,
    bool? isInstitution,
    ProfilePreferences? preferences,
    bool reloadStats = true,
  }) async {
    final error = saveError;
    if (error != null) throw error;
    savedProfiles.add(<String, Object?>{
      'walletAddress': walletAddress,
      'username': username,
      'displayName': displayName,
      'bio': bio,
      'avatar': avatar,
      'social': social,
      'fieldOfWork': fieldOfWork,
      'yearsActive': yearsActive,
    });
    if (!saveSucceeds) return false;
    final current = currentUser;
    if (current != null && avatar != null) {
      setCurrentUser(current.copyWith(avatar: avatar));
    }
    return true;
  }

  @override
  Future<void> loadAuthenticatedProfile() async {
    reloadCount += 1;
    final current = currentUser;
    final next = reloadAvatar;
    if (current != null && next != null) {
      setCurrentUser(current.copyWith(avatar: next));
    }
  }
}

class _VerificationProfile extends ProfileProvider {
  int continuations = 0;

  @override
  Future<void> loadAuthenticatedProfile() async {
    continuations++;
    await super.loadAuthenticatedProfile();
  }
}

class _RecordingIntroActionExecutor implements PendingActionExecutor {
  int calls = 0;

  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) async {
    calls += 1;
    return const PendingActionExecutionResult(PendingActionOutcome.completed);
  }
}

class _ReadySavedItemsProvider extends SavedItemsProvider {
  @override
  Future<void> initialize({bool syncBackend = true}) async {}
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 120));
    if (finder.evaluate().isNotEmpty) return;
  }
}

/// These flows run faster than any hand. A notice stands three to four seconds
/// at the lower edge, so the next tap waits until it has gone, like a person.
Future<void> _pumpUntilNoticesAreGone(WidgetTester tester) async {
  for (var i = 0; i < 40 && find.byType(SnackBar).evaluate().isNotEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  expect(find.byType(SnackBar), findsNothing);
}

Future<void> _pumpUntilCondition(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 120));
    if (condition()) return;
  }
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setPreferredWalletAddress(null);
    BackendApiService().resetCredentialStoreForTesting();
    _installBackendMock((_) async => http.Response(
          jsonEncode(<String, dynamic>{'success': false}),
          404,
          headers: <String, String>{'content-type': 'application/json'},
        ));
  });

  tearDown(() {
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.setHttpClient(createPlatformHttpClient());
  });

  testWidgets('rapid guest advancement advances once and retires its page',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(),
      locale: const Locale('en'),
    ));
    await _pumpOnboardingReady(tester);
    final lookAround = find.widgetWithText(
      TextButton,
      _flowL10n(tester).introHelloLookAround,
    );
    await tester.ensureVisible(lookAround);
    await tester.pump();
    await tester.tap(lookAround);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final dynamic state = tester.state(find.byType(OnboardingFlowScreen));
    expect(state.debugCurrentStepId, 'guestPermissions');
    final first = state.debugTriggerPrimaryAction() as Future<void>;
    final repeated = state.debugTriggerPrimaryAction() as Future<void>;
    await tester.runAsync(() => Future.wait([first, repeated]));
    await tester.pump();
    expect(state.debugCurrentStepId, 'done');
    // Allow is the last page: it stays, once, until the map opens.
    expect(
      findIntroductionTitle(_flowL10n(tester).introAllowTitle),
      findsOneWidget,
    );
    expect(find.text('Main shell'), findsNothing);
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      findIntroductionTitle(_flowL10n(tester).introAllowTitle),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('first visit starts on the drawn Hello page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(),
        locale: const Locale('en'),
      ),
    );
    await _pumpOnboardingReady(tester);

    expect(find.byType(PageView), findsNothing);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(findHelloHeadline(l10n.introHelloHeadline), findsOneWidget);
    expect(find.text(l10n.introHelloMakeAccount), findsWidgets);
    expect(find.text(l10n.introHelloLookAround), findsWidgets);
    expect(find.text(l10n.introHelloExistingAccount), findsOneWidget);
  });

  UserProfile walletless(String id) => UserProfile(
        id: id,
        userId: id,
        walletAddress: '',
        displayName: id,
        username: id,
        avatar: '',
        bio: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  for (final step in ['profile', 'role', 'verification']) {
    testWidgets('a stalled $step save cannot submit after A changes to B',
        (tester) async {
      const a = 'draft-a';
      const b = 'draft-b';
      final held = HeldSignInPreference('onboarding_persona_draft_v3.$a')
        ..install();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_persona_draft_v3.$b', 'creator');
      await prefs.setString(
          'onboarding_dao_application_draft_v1.$b',
          jsonEncode({
            'portfolioUrl': 'https://example.test/b',
            'medium': 'paint',
            'statement': 'A different application',
          }));
      final writes = <String>[];
      _installBackendMock((request) async {
        if (request.method == 'POST') writes.add(request.url.path);
        return jsonAnswer(200, {'success': true, 'data': {}});
      });
      final profile = _FakeAvatarProfileProvider(walletless(a));
      await tester.pumpWidget(_buildTestApp(
        child: OnboardingFlowScreen(
            initialStepId: step, isNewAccountJourney: true),
        locale: const Locale('en'),
        profileProvider: profile,
      ));
      await _pumpOnboardingReady(tester);
      final element = tester.element(find.byType(OnboardingFlowScreen));
      final verification =
          Provider.of<AccountVerificationProvider>(element, listen: false)
            ..bindAccount(accountId: a, isSignedIn: true);
      await tester.pump();
      final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
      expect(flow.debugCurrentStepId, step);
      Future<void> submit() async {
        if (step == 'profile') {
          await flow.debugSaveInlineProfile(
              displayName: 'Private A',
              username: 'private_a',
              bio: '',
              avatar: null,
              website: '',
              fieldOfWork: '',
              yearsActive: '');
        } else if (step == 'role') {
          await flow.debugTriggerPrimaryAction();
        } else {
          await tester.widget<ApprovalPage>(find.byType(ApprovalPage)).onSend(
              const IntroductionApprovalDraft(
                  portfolio: 'https://example.test/a',
                  focus: 'ink',
                  statement: 'Private A'));
        }
      }

      final pending = submit();
      await tester.pump();
      expect(held.started, isTrue);
      AccountSessionFixture.start(accountId: b);
      AccountIdentity.notifyListenersChanged();
      profile.setCurrentUser(walletless(b));
      verification.bindAccount(accountId: b, isSignedIn: true);
      await _pumpOnboardingReady(tester);
      expect(profile.heldProfile?.accountId, b);
      final before = flow.debugCompletedStepIds;
      writes.clear();
      held.release.complete();
      await pending;
      await tester.pump();
      expect(profile.savedProfiles, isEmpty);
      expect(writes, isEmpty);
      expect(flow.debugCompletedStepIds, before);
    });
  }

  testWidgets('A automatically signs in after another tab registered B',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const email = 'first@example.invalid';
    const username = 'first_private';
    final backend = _EmailOnboardingBackend(
        email: email,
        accountId: 'first',
        username: username,
        displayName: 'Private First')
      ..install();
    await tester.pumpWidget(_buildTestApp(
      child: const Stack(children: [
        OnboardingFlowScreen(
            initialStepId: 'account', isNewAccountJourney: true),
        Offstage(
            child: OnboardingFlowScreen(
                key: ValueKey('other-tab'),
                initialStepId: 'account',
                isNewAccountJourney: true)),
      ]),
      locale: const Locale('en'),
    ));
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    await _registerEmailAccountThroughFlow(tester,
        l10n: l10n, email: email, username: username);
    final prefs = await SharedPreferences.getInstance();
    const key = 'onboarding_profile_draft_v3';
    const guest = '$key.${OnboardingStateService.guestDraftScopeKey}';
    Set<String> drafts() => prefs
        .getKeys()
        .where((key) => key.startsWith('onboarding_registration_v1.'))
        .toSet();
    final first = drafts().single;
    expect(prefs.getStringList(first)!.last, contains(username));
    final dynamic other = tester
        .state(find.byKey(const ValueKey('other-tab'), skipOffstage: false));
    await other.debugCaptureEmailRegistration(
        email: 'b@example.invalid',
        typedUsername: 'private_b',
        displayName: 'Private B');
    await prefs.reload();
    final b = drafts().difference({first}).single;
    expect(prefs.getStringList(b)!.last, contains('private_b'));
    expect(prefs.getString(guest), isNull);
    backend.emailVerified = true;
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text(l10n.onboardingFlowVerifyContinue));
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introYouTitle));
    expect(findIntroductionTitle(l10n.introYouTitle), findsOneWidget);
    expect(backend.loginRequests, 1);
    expect(prefs.getString('$key.first'), contains(username));
    expect(prefs.getString('$key.first'), contains('Private First'));
    expect(prefs.getString('$key.first'), isNot(contains('private_b')));
    expect(drafts(), {b});
    expect(prefs.getStringList(b)!.last, contains('Private B'));
    expect(prefs.getString(guest), isNull);
    for (final field in OnboardingStateService.legacyLocalDraftPreferenceKeys) {
      expect(
          prefs.containsKey(
              '$field.${OnboardingStateService.guestDraftScopeKey}'),
          isFalse,
          reason: field);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await BackendApiService().clearAuth();
    final second = _EmailOnboardingBackend(
        email: 'second@example.invalid',
        accountId: 'second',
        username: 'second_user',
        displayName: 'Second')
      ..install();
    await BackendApiService().registerWithEmail(
        email: second.email,
        password: 'B-password-123!',
        username: second.username);
    second.emailVerified = true;
    await BackendApiService()
        .loginWithEmail(email: second.email, password: 'B-password-123!');
    expect(second.registrationRequests, 1);
    expect(BackendApiService().authAccountKey, 'second');
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(
          initialStepId: 'profile', isNewAccountJourney: true),
      locale: const Locale('en'),
    ));
    await _pumpOnboardingReady(tester);
    final dynamic next = tester.state(find.byType(OnboardingFlowScreen));
    expect(next.debugLocalProfileDraftUsername, isNull);
    expect(next.debugLocalProfileDraftDisplayName, isNull);
    expect(prefs.getString('$key.second'), isNull);
  });

  testWidgets('sign-out during A transfer leaves B free to register',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final held = HeldSignInPreference('onboarding_profile_draft_v3.first')
      ..install();
    final store = await SharedPreferences.getInstance();
    await store.setString(
        'onboarding_profile_draft_v3.${OnboardingStateService.guestDraftScopeKey}',
        '{"displayName":"Unrelated guest"}');
    Future<void> register(String id) async {
      final backend = _EmailOnboardingBackend(
          email: '$id@example.invalid',
          accountId: id,
          username: '${id}_private',
          displayName: 'Private $id')
        ..install();
      await tester.pumpWidget(_buildTestApp(
        child: const OnboardingFlowScreen(
            initialStepId: 'account', isNewAccountJourney: true),
        locale: const Locale('en'),
      ));
      await _pumpOnboardingReady(tester);
      final l10n = _flowL10n(tester);
      await _registerEmailAccountThroughFlow(tester,
          l10n: l10n, email: backend.email, username: backend.username);
      expect(backend.registrationRequests, 1);
      expect(backend.submittedDisplayName, backend.username);
      expect(findIntroductionTitle(l10n.introAlmostTitle), findsOneWidget);
      if (id == 'first') {
        backend.emailVerified = true;
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.text(l10n.onboardingFlowVerifyContinue));
        await _pumpUntilCondition(tester, () => held.started);
        expect(held.started, isTrue);
      }
    }

    await register('first');
    await BackendApiService().clearAuth();
    await tester.pumpWidget(const SizedBox.shrink());
    held.release.complete();
    await tester.pump();
    await register('second');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('onboarding_profile_draft_v3.second'), isNull);
  });

  testWidgets(
      'a reload while a confirmation is awaited offers the account step',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final reloaded in [false, true]) {
      await tester.pumpWidget(_buildTestApp(
        child: const OnboardingFlowScreen(
            initialStepId: 'account', isNewAccountJourney: true),
        locale: const Locale('en'),
      ));
      await _pumpOnboardingReady(tester);
      final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
      expect(flow.debugCurrentStepId, 'account', reason: 'reload $reloaded');
      final l10n = _flowL10n(tester);
      if (!reloaded) {
        final backend = _EmailOnboardingBackend(
            email: 'waiting@example.invalid',
            accountId: 'waiting',
            username: 'waiting_private',
            displayName: 'Private waiting')
          ..install();
        await _registerEmailAccountThroughFlow(tester,
            l10n: l10n, email: backend.email, username: backend.username);
        expect(flow.debugCurrentStepId, 'verifyEmail');
        await tester.pumpWidget(const SizedBox.shrink());
      } else {
        expect(find.text(l10n.authContinueWithEmail), findsWidgets);
      }
    }
  });

  for (final count in [1, 2]) {
    testWidgets('confirmation return with $count matching registration drafts',
        (tester) async {
      const email = 'return@example.invalid';
      for (var tab = 0; tab < count; tab++) {
        await tester.pumpWidget(_buildTestApp(
          child: const OnboardingFlowScreen(initialStepId: 'account'),
          locale: const Locale('en'),
        ));
        await _pumpOnboardingReady(tester);
        final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
        await flow.debugCaptureEmailRegistration(
            email: email, typedUsername: 'private_$tab');
        await tester.pumpWidget(const SizedBox.shrink());
      }
      _EmailOnboardingBackend(
              email: email,
              accountId: 'returning',
              username: 'server_name',
              displayName: 'Server name')
          .install();
      await BackendApiService()
          .loginWithEmail(email: email, password: 'synthetic-password');
      await tester.pumpWidget(_buildTestApp(
        child: const OnboardingFlowScreen(
            initialStepId: 'profile', isNewAccountJourney: true),
        locale: const Locale('en'),
      ));
      await _pumpOnboardingReady(tester);
      final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
      expect(
          flow.debugLocalProfileDraftUsername, count == 1 ? 'private_0' : null);
    });
  }

  for (final legacy in [true, false]) {
    testWidgets(
        'onboarding profile diagnostics exclude private fields and tokens (legacy $legacy)',
        (tester) async {
      AccountSessionFixture.start(accountId: 'private');
      final profile = ProfileProvider()..setCurrentUser(walletless('private'));
      await tester.pumpWidget(_buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        profileProvider: profile,
      ));
      await _pumpOnboardingReady(tester);
      final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
      final token = BackendApiService().getAuthToken()!;
      var saves = 0;
      _installBackendMock((request) async {
        if (request.url.path == '/api/profiles' && request.method == 'POST') {
          saves++;
          final answer = {
            ..._profileJson(
                walletAddress: '', displayName: 'secret-returned-name'),
            'id': 'private',
            'userId': 'private',
            'token': token,
            'bio': 'private-answer-only',
          };
          return jsonAnswer(
              200, legacy ? answer : {'success': true, 'data': answer});
        }
        return jsonAnswer(200, {'success': true, 'data': {}});
      });
      final messages = <String>[];
      final prior = debugPrint;
      debugPrint = (String? text, {int? wrapWidth}) => messages.add(text ?? '');
      try {
        await flow.debugSaveInlineProfile(
            displayName: 'Name',
            username: 'person',
            bio: '',
            avatar: null,
            website: '',
            fieldOfWork: '',
            yearsActive: '');
        await tester.pump();
      } finally {
        debugPrint = prior;
      }
      expect(saves, 1);
      expect(flow.debugCompletedStepIds, contains('profile'));
      for (final value in [
        token,
        'secret-returned-name',
        'private-answer-only'
      ]) {
        expect(messages.join(), isNot(contains(value)));
      }
    });
  }

  testWidgets('a timed-out A draft cannot save B after hydration',
      (tester) async {
    const a = 'draft-a';
    const b = 'draft-b';
    final held = HeldSignInPreference('onboarding_persona_draft_v3.$a')
      ..install();
    final prefs = await SharedPreferences.getInstance();
    for (final id in [a, b]) {
      await prefs.setString(
          'onboarding_profile_draft_v3.$id', jsonEncode({'displayName': id}));
      await prefs.setString(
          'onboarding_verification_email_v3.$id', '$id@example.test');
      await prefs.setString('onboarding_dao_application_draft_v1.$id',
          jsonEncode({'statement': id}));
    }
    AccountSessionFixture.start(accountId: a);
    addTearDown(AccountSessionFixture.end);
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(initialStepId: 'profile'),
      locale: const Locale('en'),
    ));
    await _pumpOnboardingReady(tester);
    final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
    expect(flow.debugLocalProfileDraftDisplayName, a);
    final Future<void> saving =
        flow.debugCaptureEmailRegistration(email: '$a@example.test');
    var timedOut = false;
    final deadline = saving.timeout(const Duration(seconds: 2), onTimeout: () {
      timedOut = true;
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await deadline;
    expect(timedOut, isTrue);
    expect(held.started, isTrue);
    Future<void> switchTo(String id) async {
      AccountSessionFixture.start(accountId: id);
      AccountIdentity.notifyListenersChanged();
      await _pumpOnboardingReady(tester);
      expect(flow.debugLocalProfileDraftDisplayName, id);
    }

    await switchTo(b);
    held.release.complete();
    await saving;
    await switchTo(a);
    expect(prefs.getString('onboarding_dao_application_draft_v1.$a'),
        jsonEncode({'statement': a}));
    expect(prefs.getString('onboarding_verification_email_v3.$a'),
        '$a@example.test');
  });

  testWidgets('profile draft stays with its account after sign out and sign in',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(AccountSessionFixture.end);

    const accountA = 'intro-draft-account-a';
    const accountB = 'intro-draft-account-b';
    const profileDraftKey = 'onboarding_profile_draft_v3';
    final accountAKey = AccountIdentity.scopedKey(
      profileDraftKey,
      accountKey: accountA,
    )!;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'user_id': accountA,
      profileDraftKey: jsonEncode(<String, String>{
        'displayName': 'A private introduction',
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.markFullIntroductionPending(
      prefs: prefs,
      scopeKey: 'user:$accountA',
    );

    final profileA = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_a',
        userId: accountA,
        walletAddress: '',
        username: 'intro_draft_a',
        displayName: 'Account A',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileA,
      ),
    );
    await _pumpOnboardingReady(tester);
    final accountAState =
        tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(accountAState.debugLocalProfileDraftDisplayName,
        'A private introduction');
    expect(prefs.containsKey(profileDraftKey), isFalse);
    expect(prefs.containsKey(accountAKey), isTrue,
        reason: 'only A can adopt the old unfinished draft');

    // Signing out clears A's in-memory draft immediately; signing in as A
    // reloads the account-scoped value from storage.
    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    expect(accountAState.debugLocalProfileDraftDisplayName, isNull);

    final returningProfileA = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_a_returning',
        userId: accountA,
        walletAddress: '',
        username: 'intro_draft_a',
        displayName: 'Account A',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: returningProfileA,
      ),
    );
    await _pumpOnboardingReady(tester);
    expect(accountAState.debugLocalProfileDraftDisplayName,
        'A private introduction');

    // The old global key made this exact value visible after B signed in.
    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    final profileB = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_b',
        userId: accountB,
        walletAddress: '',
        username: 'intro_draft_b',
        displayName: 'Account B',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileB,
      ),
    );
    await _pumpOnboardingReady(tester);
    final accountBState =
        tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(accountBState.debugLocalProfileDraftDisplayName, isNull);
    expect(find.text('A private introduction'), findsNothing);
  });

  testWidgets('a new account cannot claim an unidentified guest profile',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(AccountSessionFixture.end);

    const accountId = 'intro-draft-new-account';
    const profileDraftKey = 'onboarding_profile_draft_v3';
    final guestKey = AccountIdentity.scopedKey(
      profileDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    SharedPreferences.setMockInitialValues(<String, Object>{
      guestKey: jsonEncode(<String, String>{
        'displayName': 'Guest introduction',
      }),
      'user_id': accountId,
    });
    final profile = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_new',
        userId: accountId,
        walletAddress: '',
        username: 'intro_draft_new',
        displayName: 'New Account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'profile',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profile,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugLocalProfileDraftDisplayName, isNull);
    final accountKey = AccountIdentity.scopedKey(
      profileDraftKey,
      accountKey: accountId,
    )!;
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(accountKey), isFalse);
    expect(jsonDecode(prefs.getString(guestKey)!)['displayName'],
        'Guest introduction');
  });

  testWidgets('an unidentified guest draft stays private across two accounts',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(AccountSessionFixture.end);

    const accountId = 'intro-draft-existing-account';
    const profileDraftKey = 'onboarding_profile_draft_v3';
    final guestKey = AccountIdentity.scopedKey(
      profileDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    SharedPreferences.setMockInitialValues(<String, Object>{
      guestKey: jsonEncode(<String, String>{
        'displayName': 'Guest-only introduction',
      }),
    });
    final profile = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_existing',
        userId: accountId,
        walletAddress: '',
        username: 'intro_draft_existing',
        displayName: 'Existing Account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profile,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugLocalProfileDraftDisplayName, isNull);
    expect(find.text('Guest-only introduction'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(guestKey), isTrue,
        reason: 'an existing account cannot claim or erase the guest draft');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    AccountSessionFixture.end();
    AccountIdentity.notifyListenersChanged();
    const newAccountId = 'intro-draft-created-account';
    final newAccountProfile = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_created',
        userId: newAccountId,
        walletAddress: '',
        username: 'intro_draft_created',
        displayName: 'Created Account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'profile',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: newAccountProfile,
      ),
    );
    await _pumpOnboardingReady(tester);

    final createdState =
        tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final createdAccountKey = AccountIdentity.scopedKey(
      profileDraftKey,
      accountKey: newAccountId,
    )!;
    expect(createdState.debugLocalProfileDraftDisplayName, isNull);
    expect(prefs.containsKey(createdAccountKey), isFalse);
    expect(jsonDecode(prefs.getString(guestKey)!)['displayName'],
        'Guest-only introduction');
  });

  testWidgets('legacy draft migrates once only for an unfinished introduction',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(AccountSessionFixture.end);

    const accountId = 'intro-draft-legacy-account';
    const profileDraftKey = 'onboarding_profile_draft_v3';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'user_id': accountId,
      profileDraftKey: jsonEncode(<String, String>{
        'displayName': 'Legacy unfinished introduction',
      }),
      OnboardingStateService.verificationEmailDraftKey:
          'unfinished@example.test',
      OnboardingStateService.pendingEmailVerificationKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    await OnboardingStateService.markFullIntroductionPending(
      prefs: prefs,
      scopeKey: 'user:$accountId',
    );
    final profile = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_legacy',
        userId: accountId,
        walletAddress: '',
        username: 'intro_draft_legacy',
        displayName: 'Legacy Account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profile,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugLocalProfileDraftDisplayName,
        'Legacy unfinished introduction');
    final accountKey = AccountIdentity.scopedKey(
      profileDraftKey,
      accountKey: accountId,
    )!;
    expect(prefs.containsKey(profileDraftKey), isFalse);
    expect(jsonDecode(prefs.getString(accountKey)!)['displayName'],
        'Legacy unfinished introduction');
    final migratedEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: accountId,
    )!;
    final migratedEmailPendingKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingEmailVerificationKey,
      accountKey: accountId,
    )!;
    expect(prefs.getString(migratedEmailKey), 'unfinished@example.test');
    expect(prefs.getBool(migratedEmailPendingKey), isTrue);

    const otherAccountId = 'intro-draft-legacy-other-account';
    AccountSessionFixture.end();
    final otherProfile = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_legacy_other',
        userId: otherAccountId,
        walletAddress: '',
        username: 'intro_draft_legacy_other',
        displayName: 'Other Account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: otherProfile,
      ),
    );
    await _pumpOnboardingReady(tester);
    final otherState =
        tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(otherState.debugLocalProfileDraftDisplayName, isNull);
    final otherEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: otherAccountId,
    )!;
    expect(prefs.containsKey(otherEmailKey), isFalse);
  });

  testWidgets('legacy draft is deleted when the account journey is complete',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(AccountSessionFixture.end);

    const accountId = 'intro-draft-complete-account';
    const profileDraftKey = 'onboarding_profile_draft_v3';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'user_id': accountId,
      profileDraftKey: jsonEncode(<String, String>{
        'displayName': 'Must not migrate',
      }),
    });
    final profile = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_draft_complete',
        userId: accountId,
        walletAddress: '',
        username: 'intro_draft_complete',
        displayName: 'Complete Account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profile,
      ),
    );
    await _pumpOnboardingReady(tester);

    final accountKey = AccountIdentity.scopedKey(
      profileDraftKey,
      accountKey: accountId,
    )!;
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(profileDraftKey), isFalse);
    expect(prefs.containsKey(accountKey), isFalse);
  });

  testWidgets('Hello offers new account and guest branches', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(),
        locale: const Locale('en'),
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    final createAccountButton = find.text(l10n.introHelloMakeAccount);
    final discoverArtButton = find.text(l10n.introHelloLookAround);
    expect(createAccountButton, findsWidgets);
    expect(discoverArtButton, findsWidgets);
    expect(findHelloHeadline(l10n.introHelloHeadline), findsOneWidget);
  });

  testWidgets('guest branch opens Allow with optional permissions',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(),
        locale: const Locale('en'),
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    final lookAround = find.widgetWithText(
      TextButton,
      l10n.introHelloLookAround,
    );
    await tester.ensureVisible(lookAround);
    await tester.pump();
    await tester.tap(lookAround);
    await tester.pump();

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCurrentStepId, 'guestPermissions');
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introAllowTitle));
    expect(findIntroductionTitle(l10n.introAllowTitle), findsOneWidget);
    expect(find.text(l10n.introAllowLocation), findsOneWidget);
    expect(find.text(l10n.introAllowNotifications), findsOneWidget);
  });

  for (final width in <double>[390, 1440]) {
    testWidgets('guest Allow Back returns to Welcome at $width px',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1200));
      addTearDown(() async => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(),
          locale: const Locale('en'),
          size: Size(width, 1200),
        ),
      );
      await _pumpOnboardingReady(tester);

      final l10n = _flowL10n(tester);
      await tester.tap(find.text(l10n.introHelloLookAround));
      await _pumpUntilFound(
        tester,
        findIntroductionTitle(l10n.introAllowTitle),
      );
      final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
      expect(state.debugCurrentStepId, 'guestPermissions');

      await tester.tap(find.byTooltip(l10n.commonBack).first);
      await _pumpUntilFound(
        tester,
        findIntroductionTitle(l10n.introHelloHeadline),
      );

      expect(state.debugCurrentStepId, 'welcome');
      expect(find.text(l10n.introHelloLookAround), findsOneWidget);
      expect(find.text(l10n.introHelloMakeAccount), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('account branch opens New account with the auth panel',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(),
        locale: const Locale('en'),
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    final makeAccount = find.widgetWithText(
      KubusButton,
      l10n.introHelloMakeAccount,
    );
    await tester.ensureVisible(makeAccount);
    await tester.pump();
    await tester.tap(makeAccount);
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introNewAccountTitle),
    );

    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
  });

  testWidgets('on a wide screen New account starts under the head controls',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(1440, 900),
      ),
    );
    await _pumpOnboardingReady(tester);
    final globe = find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.globe)
        .first;
    expect(
      tester.getTopLeft(find.byType(AuthMethodsPanel)).dy,
      greaterThan(tester.getBottomLeft(globe).dy + 21),
    );
  });

  testWidgets('Back from New account returns to Hello after the first page',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.commonBack));
    await tester.pumpAndSettle();

    expect(findHelloHeadline(l10n.introHelloHeadline), findsOneWidget);
    expect(find.text(l10n.introHelloMakeAccount), findsWidgets);
  });

  testWidgets('a signed-in person is never asked to register another account',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final profile = _FakeAvatarProfileProvider(UserProfile(
      id: 'profile_signed_in_a',
      userId: 'account_signed_in_a',
      walletAddress: '',
      username: 'signed_in_a',
      displayName: 'Account A',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026, 3, 16),
      updatedAt: DateTime(2026, 3, 16),
    ));
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(),
      locale: const Locale('en'),
      size: const Size(390, 1200),
      profileProvider: profile,
    ));
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    await tester.tap(find.text(l10n.commonContinue).first);
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introYouTitle));
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsNothing);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCompletedStepIds, contains('account'));
  });

  testWidgets('Back never reaches registration in a session without a profile',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    AccountSessionFixture.start(accountId: 'account_no_profile');
    addTearDown(AccountSessionFixture.end);
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(
          initialStepId: 'account', isNewAccountJourney: true),
      locale: const Locale('en'),
      size: const Size(390, 1200),
    ));
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCurrentStepId, isNot('account'));
    await state.debugGoBackStep();
    await tester.pump();
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsNothing);
  });

  for (final method in [
    PreferredAuthMethod.email,
    PreferredAuthMethod.google
  ]) {
    testWidgets(
        'an action that asks for an account makes one by ${method.name}',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildTestApp(
        child: OnboardingFlowScreen(
          initialStepId: 'account',
          requirements: ProtectedActionRequirements.accountOnly,
          preferredAuthMethod: method,
          completionNavigation: OnboardingCompletionNavigation.returnToOrigin,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ));
      await _pumpOnboardingReady(tester);
      await tester.pump();
      final l10n = _flowL10n(tester);

      expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
      expect(find.byType(AuthMethodsPanel), findsOneWidget);
      expect(find.byType(SignInScreen), findsNothing);
      if (method == PreferredAuthMethod.email) {
        // The way was chosen in the question: its form stands there at once.
        expect(find.byType(TextField), findsNWidgets(4));
      }

      // Whoever has an account goes over to signing in, and back again.
      Future<void> change(String link) async {
        await tester.ensureVisible(find.text(link));
        await tester.tap(find.text(link));
        await tester.pump();
        await tester.pump();
      }

      await change(l10n.authHaveAccountSignIn);
      expect(findIntroductionTitle(l10n.commonSignIn), findsOneWidget);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(AuthMethodsPanel), findsNothing);
      await change(l10n.authNeedAccountRegister);
      expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
      expect(find.byType(AuthMethodsPanel), findsOneWidget);
    });
  }

  testWidgets('a button that promises an account opens the form that makes one',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(
        initialStepId: 'account',
        requirements: ProtectedActionRequirements.accountOnly,
        makesAccount: true,
        completionNavigation: OnboardingCompletionNavigation.returnToOrigin,
      ),
      locale: const Locale('en'),
      size: const Size(390, 1200),
    ));
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    // No way was named, so all of them stand there.
    expect(find.text(l10n.authHaveAccountSignIn), findsOneWidget);
  });

  testWidgets('embedded account links start at the email form edge',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(
        initialStepId: 'account',
        requirements: ProtectedActionRequirements.accountOnly,
        preferredAuthMethod: PreferredAuthMethod.email,
        completionNavigation: OnboardingCompletionNavigation.returnToOrigin,
      ),
      locale: const Locale('en'),
      size: const Size(390, 1200),
    ));
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    final panel = find.byType(AuthMethodsPanel);
    final emailField = find.byType(TextField).first;
    final showOtherOptions = find.text(l10n.authShowOtherOptions);
    final haveAccount = find.text(l10n.authHaveAccountSignIn);

    expect(panel, findsOneWidget);
    expect(showOtherOptions, findsOneWidget);
    expect(haveAccount, findsOneWidget);
    expect(
      find.descendant(of: panel, matching: find.text(l10n.commonBack)),
      findsNothing,
    );
    final formLeft = tester.getTopLeft(emailField).dx;
    expect(tester.getTopLeft(showOtherOptions).dx, closeTo(formLeft, 0.5));
    expect(tester.getTopLeft(haveAccount).dx, closeTo(formLeft, 0.5));
  });

  testWidgets('the typed address goes along to the other form and back',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(
        initialStepId: 'account',
        requirements: ProtectedActionRequirements.accountOnly,
        preferredAuthMethod: PreferredAuthMethod.email,
        completionNavigation: OnboardingCompletionNavigation.returnToOrigin,
      ),
      locale: const Locale('en'),
      size: const Size(390, 1200),
    ));
    await _pumpOnboardingReady(tester);
    await tester.pump();
    final l10n = _flowL10n(tester);

    Future<void> change(String link) async {
      await tester.ensureVisible(find.text(link));
      await tester.tap(find.text(link));
      await tester.pump();
      await tester.pump();
    }

    Finder address(String typed) => find.byWidgetPredicate(
        (widget) => widget is EditableText && widget.controller.text == typed);

    await tester.enterText(
        find.byType(EditableText).first, 'neza@example.invalid');
    await change(l10n.authHaveAccountSignIn);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(address('neza@example.invalid'), findsOneWidget);

    await tester.enterText(
        address('neza@example.invalid'), 'lan@example.invalid');
    await change(l10n.authNeedAccountRegister);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
    expect(address('lan@example.invalid'), findsOneWidget);
  });

  testWidgets('an interrupted sign-in signs in and says so', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(initialStepId: 'account'),
      locale: const Locale('en'),
      size: const Size(390, 1200),
    ));
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    expect(findIntroductionTitle(l10n.commonSignIn), findsOneWidget);
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(l10n.authNeedAccountRegister), findsOneWidget);
  });

  testWidgets('Back on the first page returns to the page that asked',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildTestApp(
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const OnboardingFlowScreen(
              initialStepId: 'account',
              requirements: ProtectedActionRequirements.accountOnly,
              preferredAuthMethod: PreferredAuthMethod.email,
              completionNavigation:
                  OnboardingCompletionNavigation.returnToOrigin,
            ),
          )),
          child: const Text('Ask me'),
        ),
      ),
      locale: const Locale('en'),
      size: const Size(390, 1200),
    ));
    await tester.tap(find.text('Ask me'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await _pumpOnboardingReady(tester);
    expect(find.byType(AuthMethodsPanel), findsOneWidget);
    await (tester.state(find.byType(OnboardingFlowScreen)) as dynamic)
        .debugGoBackStep();
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingFlowScreen), findsNothing);
    expect(find.text('Ask me'), findsOneWidget);
    expect(find.text('Main shell'), findsNothing);
  });

  testWidgets('leaving after the first step resumes at New account',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    await tester.tap(find.text(l10n.introHelloMakeAccount).first);
    await _pumpUntilFound(
        tester, findIntroductionTitle(l10n.introNewAccountTitle));
    final firstRunState =
        tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(firstRunState.debugCurrentStepId, 'account');
    expect(firstRunState.debugCompletedStepIds, contains('welcome'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(isNewAccountJourney: true),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    final resumedState =
        tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(resumedState.debugCurrentStepId, 'account');
    expect(resumedState.debugCompletedStepIds, contains('welcome'));
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
  });

  testWidgets(
      'embedded sign-in to an existing account skips intro and settles the kept action once',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const accountId = 'account_existing_embedded_signin';
    const email = 'existing-embedded-signin@example.invalid';
    final profileProvider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_existing_embedded_signin',
        userId: accountId,
        walletAddress: '',
        username: 'existing_signin',
        displayName: 'Existing Sign In',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 12, 24),
        updatedAt: DateTime(2026, 12, 24),
      ),
    );
    // Nobody is signed in while the page offers an account.
    AccountSessionFixture.end();
    final executor = _RecordingIntroActionExecutor();
    final pendingActions = PendingActionProvider(executor: executor);
    addTearDown(pendingActions.dispose);
    await pendingActions.capture(
      PendingActionIntent.create(
        actionType: PendingActionType.save,
        targetType: PendingActionTargetType.artwork,
        targetId: 'artwork-existing-signin',
        targetLabel: 'Blue Door',
        returnRoute: '/a/artwork-existing-signin',
        sourceScreen: 'map_marker',
      )!,
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
          hasKeptAction: true,
          completionRoute: '/work',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileProvider,
        pendingActionProvider: pendingActions,
        savedItemsProvider: _ReadySavedItemsProvider(),
      ),
    );
    await _pumpOnboardingReady(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final l10n = _flowL10n(tester);
    expect(state.debugCurrentStepId, 'account');
    expect(state.debugIsNewAccountJourney, isTrue);
    // The form itself goes there when the address already has an account.
    tester
        .widget<AuthMethodsPanel>(find.byType(AuthMethodsPanel))
        .onSwitchToSignIn!('');
    await tester.pump();
    expect(find.byType(SignInScreen), findsOneWidget);

    AccountSessionFixture.start(accountId: accountId);
    await state.debugHandleEmbeddedSignInSuccess(
      <String, dynamic>{
        'data': <String, dynamic>{
          'user': <String, dynamic>{'id': accountId, 'email': email},
        },
      },
    );
    await tester.pumpAndSettle();

    expect(find.text('Work shell'), findsOneWidget);
    expect(find.text(l10n.introYouTitle), findsNothing);
    expect(executor.calls, 1);
    expect(pendingActions.status, PendingActionStatus.done);
  });

  testWidgets('explicit not-created answer keeps registration out of intro',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const accountId = 'account_explicit_existing_registration';
    const email = 'explicit-existing-registration@example.invalid';
    final profileProvider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_explicit_existing_registration',
        userId: accountId,
        walletAddress: '',
        username: 'explicit_existing',
        displayName: 'Explicit Existing',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 12, 24),
        updatedAt: DateTime(2026, 12, 24),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
          completionRoute: '/work',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;

    await state.debugHandleEmbeddedRegistrationSuccess(
      <String, dynamic>{
        'data': <String, dynamic>{
          'user': <String, dynamic>{
            'id': accountId,
            'email': email,
            'isNewUser': false,
          },
        },
      },
    );
    await tester.pumpAndSettle();

    expect(find.text('Work shell'), findsOneWidget);
    expect(find.text(l10n.introYouTitle), findsNothing);
    expect(state.debugIsNewAccountJourney, isFalse);
  });

  testWidgets(
      'reload keeps the pending new-account answer for its waiting email',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const accountId = 'account_pending_creation_reload';
    const email = 'pending-creation-reload@example.invalid';
    SharedPreferences.setMockInitialValues(<String, Object>{
      OnboardingStateService.verificationEmailDraftKey: email,
      OnboardingStateService.pendingEmailVerificationKey: true,
      OnboardingStateService.pendingAccountCreationForVerificationKey: true,
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
          completionRoute: '/work',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final l10n = _flowL10n(tester);
    await state.debugHandleEmbeddedSignInSuccess(<String, dynamic>{
      'data': <String, dynamic>{
        'user': <String, dynamic>{'id': accountId, 'email': email},
      },
    });
    await tester.pumpAndSettle();

    expect(state.debugIsNewAccountJourney, isTrue);
    expect(findIntroductionTitle(l10n.introYouTitle), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    final guestCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    expect(prefs.containsKey(guestCreationKey), isFalse);
  });

  testWidgets(
      'switching to sign-in clears the new-account answer for an older account',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const accountId = 'account_older_after_registration_switch';
    const email = 'older-after-registration-switch@example.invalid';
    SharedPreferences.setMockInitialValues(<String, Object>{
      OnboardingStateService.verificationEmailDraftKey: email,
      OnboardingStateService.pendingEmailVerificationKey: true,
      OnboardingStateService.pendingAccountCreationForVerificationKey: true,
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
          completionRoute: '/work',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final l10n = _flowL10n(tester);
    tester
        .widget<AuthMethodsPanel>(find.byType(AuthMethodsPanel))
        .onSwitchToSignIn!('');
    await tester.pump();

    final prefs = await SharedPreferences.getInstance();
    final guestCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    expect(prefs.containsKey(guestCreationKey), isFalse);
    await state.debugHandleEmbeddedSignInSuccess(<String, dynamic>{
      'data': <String, dynamic>{
        'user': <String, dynamic>{'id': accountId, 'email': email},
      },
    });
    await tester.pumpAndSettle();

    expect(find.text('Work shell'), findsOneWidget);
    expect(find.text(l10n.introYouTitle), findsNothing);
    expect(state.debugIsNewAccountJourney, isFalse);
  });

  testWidgets(
      'account method copy mentions e-mail only after the e-mail method is chosen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final pendingActions = PendingActionProvider();
    addTearDown(pendingActions.dispose);
    await pendingActions.capture(PendingActionIntent.create(
      actionType: PendingActionType.comment,
      targetType: PendingActionTargetType.post,
      targetId: 'post-account-method-copy',
      returnRoute: '/p/post-account-method-copy',
      sourceScreen: 'post_detail',
      draftText: 'A kept comment',
    )!);

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
          hasKeptAction: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        pendingActionProvider: pendingActions,
        savedItemsProvider: _ReadySavedItemsProvider(),
      ),
    );
    await _pumpOnboardingReady(tester);
    expect(
      find.text(
          'What you started is kept. Create an account or sign in to go on.'),
      findsOneWidget,
    );
    expect(find.textContaining('confirm your e‑mail'), findsNothing);

    await pendingActions.waitForEmailConfirmation();
    await tester.pumpAndSettle();
    expect(
      find.text('After you confirm your e‑mail, you can send your comment.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'kept save waits for email, then runs once before You, Profile and Allow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const email = 'kept-save@example.invalid';
    const accountId = 'account_kept_save';
    final executor = _RecordingIntroActionExecutor();
    final pendingActions = PendingActionProvider(executor: executor);
    addTearDown(pendingActions.dispose);
    final intent = PendingActionIntent.create(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: 'artwork-kept-save',
      targetLabel: 'Blue Door',
      returnRoute: '/artworks/artwork-kept-save',
      sourceScreen: 'map_marker',
    )!;
    await pendingActions.capture(intent);

    final backend = _EmailOnboardingBackend(
      email: email,
      accountId: accountId,
      username: 'kept_save',
      displayName: 'Kept Save',
    )..install();
    final savedItems = _ReadySavedItemsProvider();
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
          hasKeptAction: true,
          completionRoute: '/work',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        pendingActionProvider: pendingActions,
        savedItemsProvider: savedItems,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
    await _registerEmailAccountThroughFlow(
      tester,
      l10n: l10n,
      email: email,
      username: 'kept_save',
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(state.debugCurrentStepId, 'verifyEmail');
    expect(backend.registrationRequests, 1);
    expect(pendingActions.status, PendingActionStatus.waitingForEmail);
    expect(executor.calls, 0);

    backend.emailVerified = true;
    await tester.tap(find.text(l10n.onboardingFlowVerifyContinue));
    await _pumpUntilFound(
      tester,
      find.text(l10n.introHelloActionSaved('Blue Door')),
    );
    expect(backend.loginRequests, 1);
    expect(pendingActions.status, PendingActionStatus.done);
    expect(executor.calls, 1);
    // The page says it itself; a notice would lie over its button.
    expect(find.text(l10n.onboardingFlowVerifySignedInSuccess), findsNothing);

    await tester.tap(find.text(l10n.introContinue));
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introYouTitle));
    await tester.tap(find.text(l10n.introYouLookSubtitle));
    await tester.pump();
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await _pumpUntilFound(
        tester, findIntroductionTitle(l10n.introProfileTitle));
    await tester.tap(find.text(l10n.introProfileLater));
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introAllowTitle));

    expect(find.text(l10n.introAllowBackToWork('Blue Door')), findsOneWidget);
    await _pumpUntilNoticesAreGone(tester);
    await tester.tap(find.byKey(const Key('introduction-allow-finish')));
    await tester.pumpAndSettle();
    expect(find.text('Work shell'), findsOneWidget);
    expect(executor.calls, 1);
    expect(pendingActions.status, PendingActionStatus.done);
    expect(state.debugDeferredStepIds, contains('profile'));
  });

  testWidgets('a kept like of a post, which has no title, is called a post',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const email = 'kept-post@example.invalid';
    const accountId = 'account_kept_post';
    final executor = _RecordingIntroActionExecutor();
    final pendingActions = PendingActionProvider(executor: executor);
    addTearDown(pendingActions.dispose);
    final intent = PendingActionIntent.create(
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: 'post-kept-like',
      returnRoute: '/community',
      sourceScreen: 'community_feed',
    )!;
    await pendingActions.capture(intent);

    final backend = _EmailOnboardingBackend(
      email: email,
      accountId: accountId,
      username: 'kept_save',
      displayName: 'Kept Post',
    )..install();
    final savedItems = _ReadySavedItemsProvider();
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
          isNewAccountJourney: true,
          hasKeptAction: true,
          completionRoute: '/work',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        pendingActionProvider: pendingActions,
        savedItemsProvider: savedItems,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(findIntroductionTitle(l10n.introNewAccountTitle), findsOneWidget);
    await _registerEmailAccountThroughFlow(
      tester,
      l10n: l10n,
      email: email,
      username: 'kept_save',
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(state.debugCurrentStepId, 'verifyEmail');
    expect(backend.registrationRequests, 1);
    expect(pendingActions.status, PendingActionStatus.waitingForEmail);
    expect(executor.calls, 0);

    backend.emailVerified = true;
    await tester.tap(find.text(l10n.onboardingFlowVerifyContinue));
    await _pumpUntilFound(
      tester,
      find.text('You liked this post.'),
    );
    expect(executor.calls, 1);
  });

  testWidgets(
      'new account without a kept action walks Hello to Allow and opens the map',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const email = 'no-kept-action@example.invalid';
    const accountId = 'account_no_kept_action';
    final backend = _EmailOnboardingBackend(
      email: email,
      accountId: accountId,
      username: 'intro_user',
      displayName: 'Intro User',
    )..install();
    final profileProvider = ProfileProvider();
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          completionRoute: '/main',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(findHelloHeadline(l10n.introHelloHeadline), findsOneWidget);
    await tester.tap(find.text(l10n.introHelloMakeAccount).first);
    await _pumpUntilFound(
        tester, findIntroductionTitle(l10n.introNewAccountTitle));
    await _registerEmailAccountThroughFlow(
      tester,
      l10n: l10n,
      email: email,
      username: 'intro_user',
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(state.debugCurrentStepId, 'verifyEmail');
    expect(backend.registrationRequests, 1);

    backend.emailVerified = true;
    await tester.tap(find.text(l10n.onboardingFlowVerifyContinue));
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introYouTitle));
    expect(backend.loginRequests, 1);
    expect(state.debugCompletedStepIds, contains('welcome'));
    expect(state.debugCurrentStepId, 'role');
    await tester.tap(find.text(l10n.introYouLookSubtitle));
    await tester.pump();
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await _pumpUntilFound(
        tester, findIntroductionTitle(l10n.introProfileTitle));
    expect(state.debugCurrentStepId, 'profile');

    await tester.tap(find.text(l10n.introProfileLater));
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introAllowTitle));
    expect(state.debugDeferredStepIds, contains('profile'));
    expect(find.text(l10n.introAllowOpenMap), findsOneWidget);
    expect(state.debugStepIds, isNot(contains('walletConnect')));
    expect(state.debugStepIds, isNot(contains('walletBackupIntro')));
    await _pumpUntilNoticesAreGone(tester);
    await tester.tap(find.byKey(const Key('introduction-allow-finish')));
    await tester.pumpAndSettle();

    expect(find.text('Map shell'), findsOneWidget);
    expect(profileProvider.currentUser?.walletAddress, isEmpty);
  });

  testWidgets('walletless account omits Wallet and Backup in this build',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_store_walletless',
        userId: 'account_store_walletless',
        walletAddress: '',
        username: 'store_walletless',
        displayName: 'Store Walletless',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'role',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugStepIds, isNot(contains('walletConnect')));
    expect(state.debugStepIds, isNot(contains('walletBackupIntro')));
    expect(state.debugStepIds, isNot(contains('walletBackup')));
    expect(provider.currentUser?.walletAddress, isEmpty);
  });

  testWidgets(
      'incomplete wallet backup inserts the optional walletBackupIntro step once and never the legacy gate',
      (tester) async {
    // Wallet backup is recommended, not required: when the recovery phrase is
    // flagged as not yet backed up, the account flow surfaces exactly one
    // optional `walletBackupIntro` step (after wallet setup) and never the
    // legacy `walletBackup` gate.
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const walletAddress = '4Nd1m5sP3v1bE7c9Q2w6z8YkLmNoPrStUvWxYzABcDeF';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': walletAddress,
      '${PreferenceKeys.walletMnemonicBackupRequiredV1Prefix}:$walletAddress':
          true,
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final List<String> stepIds = List<String>.from(state.debugStepIds);

    if (!AppConfig.enableWeb3) {
      expect(stepIds, isNot(contains('walletBackupIntro')));
      expect(stepIds, isNot(contains('walletBackup')));
      expect(stepIds, isNot(contains('walletConnect')));
      expect(state.debugCurrentStepId, 'profile');
      return;
    }
    // The optional intro appears exactly once; the legacy gate never does.
    expect(stepIds.where((id) => id == 'walletBackupIntro').length, 1);
    expect(stepIds, isNot(contains('walletBackup')));

    // Order: ... profile → walletBackupIntro → accountPermissions → done.
    expect(
      stepIds.indexOf('walletBackupIntro'),
      greaterThan(stepIds.indexOf('profile')),
    );
    expect(
      stepIds.indexOf('walletBackupIntro'),
      lessThan(stepIds.indexOf('accountPermissions')),
    );

    // The user is never parked on the backup step on entry.
    expect(state.debugCurrentStepId, 'profile');
  });

  testWidgets('passkey mismatch names the wallet in onboarding',
      (tester) async {
    final wallet = _PasskeyMismatchWalletProvider();
    addTearDown(wallet.dispose);
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'walletBackupIntro'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        walletProvider: wallet,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    expect(
      (tester.state(find.byType(OnboardingFlowScreen)) as dynamic)
          .debugCurrentStepId,
      'walletBackupIntro',
    );
    final addPasskey = find.text(l10n.introWalletConnect).last;
    await tester.ensureVisible(addPasskey);
    await tester.tap(addPasskey);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextFormField),
      l10n.onboardingFlowWalletBackupPasskeyDialogDefaultName,
    );
    await tester.tap(
      find.text(l10n.onboardingFlowWalletBackupPasskeyDialogAction),
    );
    await tester.pumpAndSettle();

    expect(wallet.enrollmentCalls, 1);
    expect(
      find.text(l10n.walletRecoveryPhraseBelongsToWallet(
        WalletUtils.shortAddress(_PasskeyMismatchWalletProvider.otherWallet),
      )),
      findsOneWidget,
    );
    expect(find.text(l10n.commonActionFailedToast), findsNothing);
    expect(
      find.text(l10n.onboardingFlowWalletBackupPasskeyAdded('')),
      findsNothing,
    );
  },
      skip: !kIsWeb ||
          !AppConfig.enableWeb3 ||
          !AppConfig.isFeatureEnabled('walletBackupOnboarding') ||
          !AppConfig.isFeatureEnabled('walletBackupPasskeyWeb'));

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets(
        'encrypted backup mismatch names the wallet in onboarding '
        '(${locale.languageCode})', (tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final wallet = _PasskeyMismatchWalletProvider();
      addTearDown(wallet.dispose);
      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(initialStepId: 'walletBackupIntro'),
          locale: locale,
          size: const Size(390, 1200),
          walletProvider: wallet,
        ),
      );
      await _pumpOnboardingReady(tester);
      final l10n = _flowL10n(tester);

      final create = find.text(l10n.introWalletCreate).last;
      await tester.ensureVisible(create);
      await tester.pump();
      await tester.tap(create);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'recovery-password-123');
      await tester.enterText(fields.at(1), 'recovery-password-123');
      await tester.tap(
        find.text(l10n.onboardingFlowWalletBackupCreateEncryptedAction),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(wallet.backupCreationCalls, 1);
      expect(
        find.text(l10n.walletRecoveryPhraseBelongsToWallet(
          WalletUtils.shortAddress(_PasskeyMismatchWalletProvider.otherWallet),
        )),
        findsOneWidget,
      );
      expect(find.text(l10n.commonActionFailedToast), findsNothing);
    },
        skip: !AppConfig.enableWeb3 ||
            !AppConfig.isFeatureEnabled('walletBackupOnboarding') ||
            !AppConfig.isFeatureEnabled('encryptedWalletBackup'));
  }

  testWidgets('Later skips optional walletBackupIntro without any backup',
      (tester) async {
    // The recovery phrase is still flagged as not backed up, yet the primary
    // action must move forward (acting as "Do this later") instead of gating.
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const walletAddress = '4Nd1m5sP3v1bE7c9Q2w6z8YkLmNoPrStUvWxYzABcDeF';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': walletAddress,
      '${PreferenceKeys.walletMnemonicBackupRequiredV1Prefix}:$walletAddress':
          true,
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'walletBackupIntro'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    expect(tester.takeException(), isNull);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    if (!AppConfig.enableWeb3) {
      expect(state.debugStepIds, isNot(contains('walletBackupIntro')));
      expect(state.debugCurrentStepId, isNot('walletBackupIntro'));
      return;
    }
    // Routing lands the user on the optional step itself.
    expect(state.debugCurrentStepId, 'walletBackupIntro');

    final l10n = _flowL10n(tester);
    await tester.tap(find.text(l10n.introWalletBackupLater));
    await tester.pumpAndSettle();

    // Advanced past the backup step; it was marked complete, not gated.
    expect(state.debugCurrentStepId, isNot('walletBackupIntro'));
    expect(state.debugCurrentStepId, isNot('walletBackup'));
    expect(state.debugDeferredStepIds, contains('walletBackupIntro'));
  });

  for (final (language, expectedTitle) in const <(String, String)>[
    ('en', 'Backup'),
    ('sl', 'Kopija'),
  ]) {
    for (final width in const <double>[320, 390]) {
      testWidgets('$language Backup copy names both recovery paths at $width',
          (tester) async {
        if (!AppConfig.enableWeb3) return;
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const walletAddress = '4Nd1m5sP3v1bE7c9Q2w6z8YkLmNoPrStUvWxYzABcDeF';
        SharedPreferences.setMockInitialValues(<String, Object>{
          'wallet_address': walletAddress,
          '${PreferenceKeys.walletMnemonicBackupRequiredV1Prefix}:$walletAddress':
              true,
        });
        await tester.pumpWidget(
          _buildTestApp(
            child: const OnboardingFlowScreen(
              initialStepId: 'walletBackupIntro',
            ),
            locale: Locale(language),
            size: Size(width, 900),
          ),
        );
        await tester.pumpAndSettle();

        final l10n = _flowL10n(tester);
        final title = findIntroductionTitle(l10n.introWalletBackupTitle);
        expect(l10n.introWalletBackupTitle, expectedTitle);
        expect(title, findsOneWidget);
        expect(
          l10n.onboardingFlowWalletBackupIntroRecoveryPhraseBody,
          language == 'en'
              ? 'Back up your wallet by copying its recovery phrase and storing it safely offline.'
              : 'Varnostno kopijo denarnice ustvari tako, da obnovitveno frazo kopiraš in varno shraniš brez povezave.',
        );
        expect(
          find.text(l10n.onboardingFlowWalletBackupIntroRecoveryPhraseBody),
          findsOneWidget,
        );
        expect(
          find.text(l10n.onboardingFlowWalletBackupIntroEncryptedBackupBody),
          findsOneWidget,
        );
        expect(find.text(l10n.introWalletBackupLater), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, skip: !AppConfig.enableWeb3);
    }
  }

  for (final lateReply in [true, false]) {
    testWidgets(
        'wallet Retry completes despite stale reload, late POST $lateReply',
        (tester) async {
      if (!AppConfig.enableWeb3) return;
      await tester.binding.setSurfaceSize(const Size(390, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      FlutterSecureStorage.setMockInitialValues({});
      WalletProvider.resetMnemonicCacheIntentForTesting();
      final progress = _RejectWalletProgressOnce();
      if (!lateReply) progress.install();
      const id = 'wallet-retry';
      final api = BackendApiService();
      final gate = Completer<void>();
      final chat = ChatProvider();
      final profile = ProfileProvider();
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
        FlutterSecureStorage.setMockInitialValues({});
        api.debugSetBrowserSessionForTesting(null);
        AccountWalletLinkService.forgetChecksForTesting();
        chat.dispose();
        profile.dispose();
      });
      String token([String? wallet]) {
        final payload = jsonEncode({
          'id': id,
          'bsid': 'test-family',
          'exp': 2100000000,
          if (wallet != null) 'walletAddress': wallet,
        });
        return 'e30.${base64Url.encode(utf8.encode(payload)).replaceAll('=', '')}.test';
      }

      var binds = 0;
      var challenges = 0;
      var restores = 0;
      var retry = false;
      var reads = 0;
      String? address;
      final client = MockClient((request) async {
        if (request.url.path == '/restore') {
          restores++;
          return jsonAnswer(200, {
            'data': {'token': token(address)}
          });
        }
        if (request.url.path.endsWith('/challenge')) {
          challenges++;
          return jsonAnswer(200, {'message': 'Test wallet challenge'});
        }
        if (request.url.path.endsWith('/bind-wallet')) {
          binds++;
          address = jsonDecode(request.body)['walletAddress'] as String;
          await gate.future;
          return jsonAnswer(200, {
            'success': true,
            'data': {'token': token(address)}
          });
        }
        if (request.url.path.endsWith('/profiles/me')) {
          // Only the verification read sees the link. All hydration is stale.
          final verified = retry && ++reads == 1;
          return jsonAnswer(200, {
            'success': true,
            'data': {
              ..._profileJson(walletAddress: verified ? address! : ''),
              'userId': id,
            }
          });
        }
        return jsonAnswer(404, {});
      });
      api.setHttpClient(client);
      api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
      api.debugSetBrowserSessionForTesting(
          BrowserSessionController(
            api: HttpBrowserSessionApi(
                client: client,
                endpointUri: (path) =>
                    Uri.parse('https://example.invalid/$path')),
            lock: InProcessBrowserSessionLock(),
          ),
          isWeb: () => true);
      expect(await api.restoreBrowserSessionForStart(), isTrue);
      AccountIdentity.notifyListenersChanged();
      profile.setCurrentUser(walletless(id));
      await tester.pumpWidget(_buildTestApp(
        child: ChangeNotifierProvider<ChatProvider>.value(
          value: chat,
          child: const OnboardingFlowScreen(
              initialStepId: 'walletConnect',
              requiresWalletSetup: true,
              isNewAccountJourney: true),
        ),
        profileProvider: profile,
        locale: const Locale('en'),
        size: const Size(390, 1600),
      ));
      await _pumpOnboardingReady(tester);
      final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
      final wallet = tester
          .element(find.byType(OnboardingFlowScreen))
          .read<WalletProvider>();
      final signer =
          await tester.runAsync(() => wallet.createOrResumeAccountWallet(id));
      expect(signer, isNotEmpty);
      await tester.tap(find.text('Create wallet'));
      for (var i = 0; i < 40 && binds == 0; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(binds, 1);
      expect(address, signer);
      final retryButton = find.byWidgetPredicate((widget) =>
          widget is KubusButton &&
          widget.label == 'Retry' &&
          widget.onPressed != null);
      await tester.pump(const Duration(seconds: 11));
      await _pumpUntilFound(tester, retryButton);
      expect(retryButton, findsOneWidget);
      expect(AccountWalletLinkService.walletToCheck(id), signer);
      expect(api.getAuthToken(), token());
      if (!lateReply) {
        gate.complete();
        await tester.pump();
      }
      // Chat already has this wallet, so no socket subscription is needed.
      chat.setCurrentWalletForTesting(signer);
      retry = true;
      await tester.tap(retryButton);
      if (!lateReply) {
        await _pumpUntilCondition(tester, () => progress.refused);
        await tester.pump(const Duration(milliseconds: 300));
        expect(progress.refused, isTrue);
        expect(flow.debugCurrentStepId, 'walletConnect');
        expect(flow.debugCompletedStepIds, isNot(contains('walletConnect')));
        expect(find.text('Wallet linked to this account.'), findsNothing);
        expect(find.text('Retry'), findsOneWidget);
        expect(AccountWalletLinkService.walletToCheck(id), signer);
        expect(reads, 2);
        reads = 0;
        expect(retryButton, findsOneWidget);
        await tester.tap(retryButton);
      }
      await _pumpUntilCondition(tester,
          () => flow.debugCompletedStepIds.contains('walletConnect') as bool);
      expect(api.getAuthToken(), token(signer));
      expect(restores, lateReply ? 2 : 3);
      expect(reads, 2, reason: 'one proof and one stale provider hydration');
      expect(profile.heldProfile?.walletAddress, isEmpty);
      expect(flow.debugCompletedStepIds, contains('walletConnect'));
      expect(flow.debugCurrentStepId, isNot('walletConnect'));
      if (lateReply) gate.complete();
      await tester.pump();
      expect(AccountWalletLinkService.walletToCheck(id), isNull);
      expect(binds, 1);
      expect(challenges, 1);
      expect(api.getAuthToken(), token(signer));
    });
  }

  testWidgets('Later skips optional Wallet and continues to Backup',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const wallet = '0xoptionalwallet';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': wallet,
      '${PreferenceKeys.walletMnemonicBackupRequiredV1Prefix}:$wallet': true,
    });
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_optional_wallet',
        userId: 'account_optional_wallet',
        walletAddress: wallet,
        username: 'optional_wallet',
        displayName: 'Optional Wallet',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'walletConnect',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    if (!AppConfig.enableWeb3) {
      expect(state.debugStepIds, isNot(contains('walletConnect')));
      return;
    }
    expect(state.debugCurrentStepId, 'walletConnect');
    final l10n = _flowL10n(tester);
    expect(find.text(l10n.introWalletLater), findsOneWidget);
    await tester.tap(find.text(l10n.introWalletLater));
    await _pumpUntilFound(
        tester, findIntroductionTitle(l10n.introWalletBackupTitle));

    expect(state.debugDeferredStepIds, contains('walletConnect'));
    expect(state.debugCurrentStepId, 'walletBackupIntro');
  });

  testWidgets(
      'routing to legacy walletBackup id never parks the user on the legacy gate',
      (tester) async {
    // Older builds (and AuthOnboardingService resume) may still hand us a
    // legacy `walletBackup` initial step id. The flow migrates forward to a
    // real visible step instead of trapping on the removed gate.
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const walletAddress = '4Nd1m5sP3v1bE7c9Q2w6z8YkLmNoPrStUvWxYzABcDeF';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'wallet_address': walletAddress,
      '${PreferenceKeys.walletMnemonicBackupRequiredV1Prefix}:$walletAddress':
          true,
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'walletBackup'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    expect(tester.takeException(), isNull);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    // The legacy gate is never a visible step and never the current step.
    expect(state.debugStepIds, isNot(contains('walletBackup')));
    expect(state.debugCurrentStepId, isNot('walletBackup'));
  });

  testWidgets(
      'staged onboarding avatar is flushed and pinned before reaching main shell',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const wallet = '0xavataronboarding';
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_avatar',
        walletAddress: wallet,
        username: 'avatar_user',
        displayName: 'Avatar User',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;

    await state.debugStageAvatar(
      bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
      fileName: 'avatar.png',
      mimeType: 'image/png',
    );

    final uploaded = await state.debugFlushPendingAvatarUpload() as String?;
    expect(uploaded, provider.uploadResult);
    // Flush pins the resolved avatar onto the in-memory profile + local draft.
    expect(provider.currentUser?.avatar, provider.uploadResult);
    expect(state.debugLocalProfileDraftAvatar, provider.uploadResult);

    // Simulate a backend reload that briefly returns no avatar right after the
    // upload: hydration must keep the uploaded URL so the shell shows it now.
    provider.reloadAvatar = '';
    await state.debugEnsureAvatarHydratedForMainShell(uploaded);
    expect(provider.reloadCount, greaterThanOrEqualTo(1));
    expect(provider.currentUser?.avatar, provider.uploadResult);
  });

  testWidgets(
      'failed avatar profile save keeps staged bytes for retry and reports it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const wallet = '0xavatarsavefail';
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_avatar_save_fail',
        walletAddress: wallet,
        username: 'avatar_save_fail',
        displayName: 'Avatar Save Fail',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    await state.debugStageAvatar(
      bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
      fileName: 'avatar.png',
      mimeType: 'image/png',
    );

    // Upload succeeds but the backend save reports failure (returns false).
    provider.saveSucceeds = false;
    final failed = await state.debugFlushPendingAvatarUpload() as String?;
    expect(failed, isNull);
    // Bytes stay staged, and the avatar is not treated as persisted locally.
    expect(state.debugHasStagedAvatar, isTrue);
    expect(state.debugLocalProfileDraftAvatar, isNot(provider.uploadResult));
    expect(provider.currentUser?.avatar, isNot(provider.uploadResult));
    await tester.pump();
    expect(
      find.text('Unable to update avatar right now.'),
      findsOneWidget,
    );

    // A retry once the backend accepts the save persists and clears staging.
    provider.saveSucceeds = true;
    final retried = await state.debugFlushPendingAvatarUpload() as String?;
    expect(retried, provider.uploadResult);
    expect(state.debugHasStagedAvatar, isFalse);
    expect(provider.currentUser?.avatar, provider.uploadResult);
    expect(state.debugLocalProfileDraftAvatar, provider.uploadResult);
  });

  testWidgets(
      'walletless account saves profile fields and staged photo to the server',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_walletless_intro',
        userId: 'account_walletless_intro',
        walletAddress: '',
        username: 'before',
        displayName: 'Before',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    await state.debugStageAvatar(
      bytes: Uint8List.fromList(<int>[5, 6, 7, 8]),
      fileName: 'profile-photo.png',
      mimeType: 'image/png',
    );
    await state.debugSaveInlineProfile(
      displayName: 'Walletless Artist',
      username: 'walletless_artist',
      bio: 'A short profile',
      avatar: '',
      website: 'https://artist.example',
      fieldOfWork: 'Painting',
      yearsActive: '8',
    );

    expect(provider.savedProfiles, hasLength(2));
    expect(provider.savedProfiles.first['walletAddress'], isEmpty);
    expect(provider.savedProfiles.first['displayName'], 'Walletless Artist');
    expect(provider.savedProfiles.first['username'], 'walletless_artist');
    expect(provider.avatarUploadWallets, <String>['']);
    expect(provider.savedProfiles.last['avatar'], provider.uploadResult);
    expect(state.debugHasStagedAvatar, isFalse);
  });

  testWidgets('Later discards a staged profile photo that was never saved',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_unsaved_later_photo',
        userId: 'account_unsaved_later_photo',
        walletAddress: '',
        username: 'unsaved_photo',
        displayName: 'Unsaved Photo',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 12, 24),
        updatedAt: DateTime(2026, 12, 24),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'profile',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    await state.debugStageAvatar(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'unsaved-photo.png',
      mimeType: 'image/png',
    );
    expect(state.debugHasStagedAvatar, isTrue);

    await state.debugDeferCurrentStep();
    expect(state.debugHasStagedAvatar, isFalse);
    final result = await state.debugFinishOnboarding();

    expect(result.didComplete, isTrue);
    expect(provider.avatarUploadWallets, isEmpty);
  });

  testWidgets(
      'Later retries a profile photo after its explicit save upload failed',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_saved_later_photo',
        userId: 'account_saved_later_photo',
        walletAddress: '',
        username: 'saved_photo',
        displayName: 'Saved Photo',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 12, 24),
        updatedAt: DateTime(2026, 12, 24),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'profile',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);
    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    await state.debugStageAvatar(
      bytes: Uint8List.fromList(<int>[4, 5, 6]),
      fileName: 'saved-photo.png',
      mimeType: 'image/png',
    );
    provider.uploadError = StateError('upload unavailable');
    await state.debugSaveInlineProfile(
      displayName: 'Saved Photo',
      username: 'saved_photo',
      bio: '',
      avatar: '',
      website: '',
      fieldOfWork: '',
      yearsActive: '',
    );
    expect(provider.avatarUploadWallets, hasLength(1));
    expect(state.debugHasStagedAvatar, isTrue);

    await state.debugDeferCurrentStep();
    expect(state.debugHasStagedAvatar, isTrue);
    provider.uploadError = null;
    final result = await state.debugFinishOnboarding();

    expect(result.didComplete, isTrue);
    expect(provider.avatarUploadWallets, hasLength(2));
    expect(state.debugHasStagedAvatar, isFalse);
  });

  testWidgets('Later on profile skips only profile and keeps the journey open',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'profile',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCurrentStepId, 'profile');
    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(find.text(l10n.introProfileLater), findsOneWidget);
    await tester.tap(find.text(l10n.introProfileLater));
    await tester.pumpAndSettle();

    expect(state.debugDeferredStepIds, contains('profile'));
    expect(state.debugCurrentStepId, 'accountPermissions');
    expect(state.debugCompletedStepIds, isNot(contains('accountPermissions')));
  });

  testWidgets('Later on approval skips only approval and keeps Allow ahead',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_creator_later',
        userId: 'account_creator_later',
        walletAddress: '',
        username: 'creator_later',
        displayName: 'Creator Later',
        bio: '',
        avatar: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'verification',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCurrentStepId, 'verification');
    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(find.text(l10n.introApprovalLater), findsOneWidget);
    await tester.tap(find.text(l10n.introApprovalLater));
    await tester.pumpAndSettle();

    expect(state.debugDeferredStepIds, contains('verification'));
    expect(state.debugCurrentStepId, 'accountPermissions');
  });

  testWidgets('finish returns success only after walletless profile sync',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_profile_draft_v3': jsonEncode(<String, String>{
        'displayName': 'Finished Artist',
        'username': 'finished_artist',
      }),
    });
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_finish_walletless',
        userId: 'account_finish_walletless',
        walletAddress: '',
        username: 'before',
        displayName: 'Before',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'accountPermissions',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCurrentStepId, 'accountPermissions');
    await _pumpUntilNoticesAreGone(tester);
    await tester.tap(find.byKey(const Key('introduction-allow-finish')));
    await tester.pumpAndSettle();

    expect(provider.savedProfiles, hasLength(1));
    expect(provider.savedProfiles.single['walletAddress'], isEmpty);
    expect(provider.savedProfiles.single['displayName'], 'Finished Artist');
    expect(find.text('Map shell'), findsOneWidget);
  });

  testWidgets('Allow reports a failed profile save and stays on the page',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_profile_draft_v3': jsonEncode(<String, String>{
        'displayName': 'Unsaved Artist',
      }),
    });
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_finish_failure',
        userId: 'account_finish_failure',
        walletAddress: '',
        username: 'before',
        displayName: 'Before',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    )..saveError = StateError('private profile write detail');
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'accountPermissions',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final l10n = _flowL10n(tester);
    await _pumpUntilNoticesAreGone(tester);
    await tester.tap(find.byKey(const Key('introduction-allow-finish')));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingFlowScreen), findsOneWidget);
    expect(state.debugCurrentStepId, 'accountPermissions');
    expect(find.text(l10n.introActionFailed), findsOneWidget);
    expect(find.textContaining('private profile write detail'), findsNothing);
  });

  testWidgets('failed profile Save stays on Profile with a plain sentence',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_save_failure',
        userId: 'account_intro_save_failure',
        walletAddress: '',
        username: 'before',
        displayName: 'Before',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    )..saveError = StateError('private profile write detail');
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'profile',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final l10n = _flowL10n(tester);
    await tester.tap(find.byKey(const Key('introduction-profile-save')));
    await tester.pumpAndSettle();

    expect(state.debugCurrentStepId, 'profile');
    expect(state.debugCompletedStepIds, isNot(contains('profile')));
    expect(find.text(l10n.introProfileSaveFailed), findsOneWidget);
    expect(find.textContaining('private profile write detail'), findsNothing);
  });

  testWidgets(
      'Back keeps every artist profile field and staged photo when the role returns',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_back',
        userId: 'account_intro_back',
        walletAddress: '',
        username: 'before',
        displayName: 'Before',
        bio: 'Stored bio',
        avatar: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    addTearDown(AccountSessionFixture.end);
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'role',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    await tester.tap(find.text(l10n.introYouMakeSubtitle));
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introProfileTitle),
    );
    final fields = find.byType(TextFormField);
    const expected = <int, String>{
      0: 'A new display name',
      1: 'new_artist_name',
      2: 'First line of the unsaved bio.\nSecond line stays here.',
      3: 'Painting, printmaking',
      4: '12',
    };
    for (final entry in expected.entries) {
      final field = fields.at(entry.key);
      await tester.ensureVisible(field);
      await tester.pump();
      await tester.enterText(field, entry.value);
    }
    final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
    // A picture the engine can read, one transparent square.
    await flow.debugStageAvatar(
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      ),
      fileName: 'unfinished-introduction.png',
      mimeType: 'image/png',
    );
    await tester.pump();

    await tester.tap(find.byTooltip(l10n.commonBack).first);
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introYouTitle));
    expect(find.text(l10n.introYouMakeSubtitle), findsOneWidget);
    await tester.tap(find.text(l10n.introYouMakeSubtitle));
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introProfileTitle),
    );

    final returnedFields = find.byType(TextFormField);
    for (final entry in expected.entries) {
      expect(
        tester
            .widget<TextFormField>(returnedFields.at(entry.key))
            .controller!
            .text,
        entry.value,
        reason: 'profile field ${entry.key} survives Back and role selection',
      );
    }
    expect(flow.debugHasStagedAvatar, isTrue);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is MemoryImage,
      ),
      findsOneWidget,
      reason: 'the chosen photo is still shown after the real Back round trip',
    );
    expect(
      provider.savedProfiles.where((saved) =>
          saved['displayName'] == 'A new display name' ||
          saved['bio'] ==
              'First line of the unsaved bio.\nSecond line stays here.'),
      isEmpty,
      reason: 'typing and Back do not save profile fields',
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().any((key) =>
          prefs.get(key)?.toString().contains('A new display name') ?? false),
      isFalse,
      reason: 'unsaved profile values are not stored on the device',
    );
    await flow.debugDeferCurrentStep();
    await flow.debugFinishOnboarding();
    expect(
      provider.savedProfiles.where((saved) =>
          saved['displayName'] == 'A new display name' ||
          saved['bio'] ==
              'First line of the unsaved bio.\nSecond line stays here.'),
      isEmpty,
      reason: 'Finish does not send the unsaved profile form',
    );
  });

  testWidgets('Back keeps the institution website field when its role returns',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_institution_back',
        userId: 'account_intro_institution_back',
        walletAddress: '',
        username: 'before_institution',
        displayName: 'Before institution',
        bio: 'Stored institution text',
        avatar: '',
        preferences: ProfilePreferences(persona: 'institution'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    addTearDown(AccountSessionFixture.end);
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'role',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    await tester.tap(find.text(l10n.introYouShowSubtitle));
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introProfileTitle),
    );
    final fields = find.byType(TextFormField);
    const website = 'https://institution.example.test/collection';
    final websiteField = fields.last;
    await tester.ensureVisible(websiteField);
    await tester.pump();
    await tester.enterText(websiteField, website);

    await tester.tap(find.byTooltip(l10n.commonBack).first);
    await _pumpUntilFound(tester, findIntroductionTitle(l10n.introYouTitle));
    await tester.tap(find.text(l10n.introYouShowSubtitle));
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introProfileTitle),
    );

    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).last)
          .controller!
          .text,
      website,
    );
    expect(provider.savedProfiles.where((saved) => '$saved'.contains(website)),
        isEmpty,
        reason: 'the institution website is still only an unsaved form value');
  });

  testWidgets('unsaved introduction fields are cleared when account changes',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_account_a',
        userId: 'account_intro_a',
        walletAddress: '',
        username: 'intro_account_a',
        displayName: 'Account A',
        bio: '',
        avatar: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    addTearDown(AccountSessionFixture.end);
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    final about = find.byType(TextFormField).at(2);
    await tester.ensureVisible(about);
    await tester.pump();
    await tester.enterText(about, 'Account A private multiline bio.\nOnly A');
    final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
    await flow.debugStageAvatar(
      bytes: Uint8List.fromList(<int>[9, 10, 11]),
      fileName: 'account-a.png',
      mimeType: 'image/png',
    );

    AccountSessionFixture.end();
    AccountSessionFixture.start(accountId: 'account_intro_b');
    AccountIdentity.notifyListenersChanged();
    provider.setCurrentUser(
      UserProfile(
        id: 'profile_intro_account_b',
        userId: 'account_intro_b',
        walletAddress: '',
        username: 'intro_account_b',
        displayName: 'Account B',
        bio: 'Account B saved bio',
        avatar: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await _pumpOnboardingReady(tester);

    expect(flow.debugLocalProfileDraftDisplayName, isNull);
    expect(flow.debugHasStagedAvatar, isFalse);
    expect(find.text('Account A private multiline bio.\nOnly A'), findsNothing);
    expect(find.text(l10n.introProfileTitle), findsNothing,
        reason: 'the unrelated account does not inherit the open form');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back to Profile keeps an unsent artist statement in memory',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_intro_approval_back',
        userId: 'account_intro_approval_back',
        walletAddress: '',
        username: 'approval_artist',
        displayName: 'Approval Artist',
        bio: 'Saved profile text',
        avatar: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    final applicationBodies = <Map<String, dynamic>>[];
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/dao/artist-applications') {
          applicationBodies.add(
            jsonDecode(request.body) as Map<String, dynamic>,
          );
        }
        return http.Response('{}', 404);
      }),
    );
    addTearDown(AccountSessionFixture.end);
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'verification',
          isNewAccountJourney: true,
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n = _flowL10n(tester);
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introApprovalTitle),
    );
    final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
    final fields = find.byType(TextFormField);
    const expected = <int, String>{
      0: 'https://portfolio.example.test/artist',
      1: 'Ink and wood',
      2: 'A statement with several lines.\nThe last line is still unsent.',
    };
    for (final entry in expected.entries) {
      final field = fields.at(entry.key);
      await tester.ensureVisible(field);
      await tester.pump();
      await tester.enterText(field, entry.value);
    }
    await tester.pump();
    await tester.tap(find.byTooltip(l10n.commonBack).first);
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introProfileTitle),
    );

    final save = find.byKey(const Key('introduction-profile-save'));
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    await _pumpUntilFound(
      tester,
      findIntroductionTitle(l10n.introApprovalTitle),
    );

    final returnedFields = find.byType(TextFormField);
    for (final entry in expected.entries) {
      expect(
        tester
            .widget<TextFormField>(returnedFields.at(entry.key))
            .controller!
            .text,
        entry.value,
        reason:
            'approval field ${entry.key} survives the profile save round trip',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().any((key) =>
          prefs.get(key)?.toString().contains('last line is still unsent') ??
          false),
      isFalse,
      reason: 'unsent approval text is not persisted with onboarding drafts',
    );
    expect(provider.savedProfiles, hasLength(1));

    await flow.debugDeferCurrentStep();
    await flow.debugFinishOnboarding();
    expect(applicationBodies, isEmpty,
        reason: 'Finish does not submit the unsent approval form');
    final finishedPrefs = await SharedPreferences.getInstance();
    expect(
      finishedPrefs.getKeys().any((key) =>
          finishedPrefs
              .get(key)
              ?.toString()
              .contains('last line is still unsent') ??
          false),
      isFalse,
      reason: 'Finish does not persist the unsent approval form',
    );
  });

  for (final persona in <UserPersona>[
    UserPersona.creator,
    UserPersona.institution,
  ]) {
    testWidgets('${persona.storageValue} Approval has five progress squares',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      final provider = _FakeAvatarProfileProvider(
        UserProfile(
          id: 'profile_${persona.storageValue}_approval',
          userId: 'account_${persona.storageValue}_approval',
          walletAddress: '',
          username: 'approval_${persona.storageValue}',
          displayName: 'Approval account',
          bio: '',
          avatar: '',
          preferences: ProfilePreferences(persona: persona.storageValue),
          createdAt: DateTime(2026, 3, 16),
          updatedAt: DateTime(2026, 3, 16),
        ),
      );
      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(
            initialStepId: 'verification',
            isNewAccountJourney: true,
          ),
          locale: const Locale('en'),
          size: const Size(390, 1200),
          profileProvider: provider,
        ),
      );
      await _pumpOnboardingReady(tester);

      final l10n = _flowL10n(tester);
      final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
      expect(findIntroductionTitle(l10n.introApprovalTitle), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        expect(
            find.byKey(Key('introduction_progress_square_$i')), findsOneWidget);
      }
      final laterLabel = persona == UserPersona.institution
          ? l10n.introApprovalInstitutionLater
          : l10n.introApprovalLater;
      await tester.tap(find.text(laterLabel));
      await tester.pumpAndSettle();
      expect(state.debugDeferredStepIds, contains('verification'));
      expect(state.debugCurrentStepId, 'accountPermissions');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('avatar hydration keeps a fresh reloaded avatar from the backend',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const wallet = '0xavatarreload';
    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_avatar_reload',
        walletAddress: wallet,
        username: 'avatar_reload',
        displayName: 'Avatar Reload',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;

    const reloaded = 'https://cdn.example/reloaded-avatar.png';
    provider.reloadAvatar = reloaded;
    await state.debugEnsureAvatarHydratedForMainShell(
      'https://cdn.example/uploaded-avatar.png',
    );
    // A valid reloaded avatar wins; the uploaded fallback does not clobber it.
    expect(provider.currentUser?.avatar, reloaded);
  });

  testWidgets(
      'verification manual check keeps onboarding on verify step while pending',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': 'pending@example.com',
    });

    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/email-status') {
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true, 'verified': false}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await _pumpOnboardingReady(tester);
    expect(find.text('I opened the link'), findsWidgets);

    final prefs = await SharedPreferences.getInstance();
    final guestEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    expect(prefs.getString(guestEmailKey), 'pending@example.com');
    expect(prefs.containsKey('onboarding_verification_email_v3'), isFalse);

    // A fresh onboarding page after app restart rehydrates the guest-scoped
    // waiting address and keeps the verification check available.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    expect(find.text('I opened the link'), findsWidgets);

    await tester.tap(find.text('I opened the link').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final l10n = _flowL10n(tester);
    expect(state.debugCurrentStepId, 'verifyEmail');
    expect(findIntroductionTitle(l10n.introAlmostTitle), findsOneWidget);
    expect(find.text(l10n.authVerifyEmailSignInHint), findsNothing);
    expect(findIntroductionTitle(l10n.introAllowTitle), findsNothing);
  });

  testWidgets(
      'the embedded 403 handler writes sign-in intent before its address',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = _RecordingVerificationEmailWriteStore();
    SharedPreferencesStorePlatform.instance = store;
    _installBackendMock(
        (request) async => request.url.path.endsWith('/api/auth/login/email')
            ? http.Response(
                '{"success":false,"requiresEmailVerification":true}',
                403,
                headers: const {'content-type': 'application/json'},
              )
            : http.Response('{}', 404));
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'account',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    await _pumpUntilFound(tester, find.text(l10n.authContinueWithEmail));
    await tester.tap(find.text(l10n.authContinueWithEmail));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(SignInScreen), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'sign-in@example.test',
    );
    await tester.enterText(find.byType(TextField).last, 'Pass1234A');
    await tester.tap(
      find.widgetWithText(KubusButton, l10n.authSignInWithEmail),
    );
    await _pumpOnboardingReady(tester);
    for (var i = 0; i < 32; i++) {
      await Future<void>.value();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final intentKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final emailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final storedIntentKey = 'flutter.$intentKey';
    final storedEmailKey = 'flutter.$emailKey';
    expect(store.writes, contains(storedIntentKey));
    expect(store.writes, contains(storedEmailKey));
    expect(
      store.writes.indexOf(storedIntentKey),
      lessThan(store.writes.indexOf(storedEmailKey)),
    );
    expect(prefs.getBool(intentKey), isFalse);
    expect(prefs.getString(emailKey), 'sign-in@example.test');
    expect(
      OnboardingStateService.pendingVerificationEmailSync(
        prefs,
        accountKey: OnboardingStateService.guestDraftScopeKey,
        signedInEmail: 'sign-in@example.test',
      ),
      isNull,
    );
  });

  testWidgets('a rejected sign-in intent keeps Resend available in memory',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final intentKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final emailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final store = _RecordingVerificationEmailWriteStore(
      rejectedKey: 'flutter.$intentKey',
    );
    SharedPreferencesStorePlatform.instance = store;
    String? resentAddress;
    _installBackendMock((request) async {
      if (request.url.path.endsWith('/api/auth/login/email')) {
        return http.Response(
          '{"success":false,"requiresEmailVerification":true}',
          403,
          headers: const {'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/api/auth/resend-verification')) {
        resentAddress = (jsonDecode(request.body)
            as Map<String, dynamic>)['email'] as String?;
        return http.Response(
          '{"success":true,"data":{"emailVerificationSent":true}}',
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    await _pumpUntilFound(tester, find.text(l10n.authContinueWithEmail));
    await tester.tap(find.text(l10n.authContinueWithEmail));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(
      find.byType(TextField).first,
      'sign-in@example.test',
    );
    await tester.enterText(find.byType(TextField).last, 'Pass1234A');
    await tester.tap(
      find.widgetWithText(KubusButton, l10n.authSignInWithEmail),
    );
    await _pumpOnboardingReady(tester);
    await tester.pump(const Duration(milliseconds: 600));

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(store.rejectedWrites, 1);
    expect(store.writes, contains('flutter.$intentKey'));
    expect(store.writes, isNot(contains('flutter.$emailKey')));
    expect(prefs.getBool(intentKey), isNull);
    expect(prefs.getString(emailKey), isNull);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.text(l10n.authVerifyEmailResendButton), findsOneWidget);
    await tester.tap(find.text(l10n.authVerifyEmailResendButton));
    await _pumpOnboardingReady(tester);
    expect(resentAddress, 'sign-in@example.test');
    expect(find.text(l10n.authVerifyEmailResendToast), findsOneWidget);
  });

  for (final failure in const [
    'throwing intent write',
    'throwing email write',
    'failed reload after refused intent write',
  ]) {
    testWidgets('$failure keeps Resend in memory and the later link asks',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final intentKey = AccountIdentity.scopedKey(
        OnboardingStateService.pendingAccountCreationForVerificationKey,
        accountKey: OnboardingStateService.guestDraftScopeKey,
      )!;
      final emailKey = AccountIdentity.scopedKey(
        OnboardingStateService.verificationEmailDraftKey,
        accountKey: OnboardingStateService.guestDraftScopeKey,
      )!;
      final store = _RecordingVerificationEmailWriteStore(
        rejectedKey: failure == 'failed reload after refused intent write'
            ? 'flutter.$intentKey'
            : null,
        thrownKey: failure == 'throwing intent write'
            ? 'flutter.$intentKey'
            : failure == 'throwing email write'
                ? 'flutter.$emailKey'
                : null,
      );
      SharedPreferencesStorePlatform.instance = store;
      String? resentAddress;
      _installBackendMock((request) async {
        if (request.url.path.endsWith('/api/auth/login/email')) {
          return http.Response(
            '{"success":false,"requiresEmailVerification":true}',
            403,
            headers: const {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/api/auth/resend-verification')) {
          resentAddress = (jsonDecode(request.body)
              as Map<String, dynamic>)['email'] as String?;
          return http.Response(
            '{"success":true,"data":{"emailVerificationSent":true}}',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });
      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(initialStepId: 'account'),
          locale: const Locale('en'),
          size: const Size(390, 1200),
        ),
      );
      await _pumpOnboardingReady(tester);
      final l10n = _flowL10n(tester);
      if (failure == 'failed reload after refused intent write') {
        store.failedReloads = 1;
      }
      await _pumpUntilFound(tester, find.text(l10n.authContinueWithEmail));
      await tester.tap(find.text(l10n.authContinueWithEmail));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.enterText(
        find.byType(TextField).first,
        'sign-in@example.test',
      );
      await tester.enterText(find.byType(TextField).last, 'Pass1234A');
      store.writes.clear();
      await tester.tap(
        find.widgetWithText(KubusButton, l10n.authSignInWithEmail),
      );
      await _pumpOnboardingReady(tester);
      await tester.pump(const Duration(milliseconds: 600));

      expect(tester.takeException(), isNull);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(prefs.getString(emailKey), isNull);
      if (failure == 'throwing email write') {
        expect(
            store.writes.where((key) => key == 'flutter.$emailKey').length, 1);
      } else {
        expect(store.writes, isNot(contains('flutter.$emailKey')));
      }
      expect(find.byType(SignInScreen), findsNothing);
      expect(find.text(l10n.authVerifyEmailResendButton), findsOneWidget);
      await tester.tap(find.text(l10n.authVerifyEmailResendButton));
      await _pumpOnboardingReady(tester);
      expect(resentAddress, 'sign-in@example.test');

      _installBackendMock((request) async {
        if (request.url.path.endsWith('/api/auth/verify-email')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'token': _buildJwt(email: 'sign-in@example.test'),
                'user': {
                  'userId': 'test',
                  'email': 'sign-in@example.test',
                },
              },
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.push<void>(MaterialPageRoute<void>(
        builder: (_) => const VerifyEmailScreen(
          token: 'later-link',
          isWebForTesting: false,
        ),
      )));
      await _pumpUntilFound(
        tester,
        find.text(l10n.authVerifyEmailContinueAs('sign-in@example.test')),
      );
      expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
      expect(find.text(l10n.authVerifyEmailContinueAs('sign-in@example.test')),
          findsOneWidget);
      expect(find.text(l10n.authVerifyEmailNotMe), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  // Review 13: a first mail that did not leave is not a failed resend.
  for (final language in ['en', 'sl']) {
    testWidgets('an unsent first mail has its own sentence, $language',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});
      _installBackendMock((request) async =>
          http.Response('{"success":true,"verified":false}', 200));
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(
            initialStepId: 'account',
            isNewAccountJourney: true,
          ),
          locale: Locale(language),
          size: const Size(390, 1200),
        ),
      );
      await _pumpOnboardingReady(tester);

      final panel =
          tester.widget<AuthMethodsPanel>(find.byType(AuthMethodsPanel));
      panel.onEmailRegistrationCaptured!(const AuthEmailRegistrationCapture(
        email: 'person@example.invalid',
        response: <String, dynamic>{
          'data': <String, dynamic>{'emailVerificationSent': false},
        },
      ));
      panel.onVerificationRequired!('person@example.invalid');
      await _pumpOnboardingReady(tester);

      expect(find.text(l10n.authVerifyEmailNotSent), findsOneWidget);
      expect(find.text(l10n.authVerifyEmailResendFailedInline), findsNothing);
    });
  }

  // Review 12, 3: nothing leads away while the mail is being asked for.
  // Before the next one, whose wait outlives it.
  testWidgets('a resend under way holds the step', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': 'pending@example.com',
    });
    final held = Completer<http.Response>();
    _installBackendMock((request) async =>
        request.url.path == '/api/auth/resend-verification'
            ? held.future
            : http.Response('{"success":true,"verified":false}', 200));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    bool leaves() => tester
        .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
        .canPop;
    final before = leaves();
    await tester.tap(find.text(l10n.authVerifyEmailResendButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(before, isTrue);
    expect(leaves(), isFalse);

    held.complete(http.Response('{"success":true}', 200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(leaves(), isTrue);
    expect(find.text(l10n.authVerifyEmailResendToast), findsOneWidget);
  });

  // Review 5, 8: the server's wait is told here too.
  testWidgets('a limited resend says the wait in onboarding', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': 'pending@example.com',
    });
    _installBackendMock((request) async =>
        request.url.path == '/api/auth/resend-verification'
            ? http.Response('Too many attempts.', 429,
                headers: <String, String>{'retry-after': '120'})
            : http.Response('{"success":true,"verified":false}', 200));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    await tester.tap(find.text(l10n.authVerifyEmailResendButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(l10n.authSendAgainInMinutes(2)), findsOneWidget);
  });

  testWidgets('verified email advances after a declined progress write',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const email = 'verified-role@example.com';
    const accountId = 'test';
    final emailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: accountId,
    )!;
    final pendingKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingEmailVerificationKey,
      accountKey: accountId,
    )!;
    SharedPreferences.setMockInitialValues(<String, Object>{
      emailKey: email,
      pendingKey: true,
    });
    // The held store starts empty: it gets the waiting address too.
    final progress = _RejectVerifyProgressOnce()..install();
    await progress.setValue('String', 'flutter.$emailKey', email);
    await progress.setValue('Bool', 'flutter.$pendingKey', true);
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting(_buildJwt(email: email));
    expect(AccountIdentity.accountKey, accountId);

    var statusChecks = 0;
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/email-status') {
        statusChecks += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'verified': true,
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    // The page can paint the next title before its status request reaches the
    // mock. It asks only after its permission reads, and those plugin channels
    // answer in real time: each frame yields to it once.
    final youTitle = findIntroductionTitle(_flowL10n(tester).introYouTitle);
    for (var frame = 0;
        frame < 80 && (statusChecks == 0 || youTitle.evaluate().isEmpty);
        frame++) {
      await tester.pump(const Duration(milliseconds: 120));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    expect(statusChecks, greaterThanOrEqualTo(1));
    expect(progress.refused, isTrue);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(findIntroductionTitle(l10n.introYouTitle), findsOneWidget);
    expect(
      findIntroductionTitle(_flowL10n(tester).introProfileTitle),
      findsNothing,
    );
    expect(
      findIntroductionTitle(_flowL10n(tester).introAllowTitle),
      findsNothing,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    // The steps belong to the account whose address was confirmed.
    expect(prefs.containsKey('onboarding_completed_steps_v2'), isFalse);
    final completed =
        prefs.getStringList('onboarding_completed_steps_v2:user:test') ??
            const [];
    expect(completed, contains('account'));
    expect(completed, isNot(contains('verifyEmail')));
    expect(completed, isNot(contains('role')));
    expect(completed, isNot(contains('profile')));
    expect(completed, isNot(contains('done')));
  });

  testWidgets('verified email progress survives an accepting store reload',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const email = 'verified-role-saved@example.com';
    final emailDraftKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: 'test',
    )!;
    SharedPreferences.setMockInitialValues(<String, Object>{
      emailDraftKey: email,
    });
    final progress = HeldSignInPreference('unused')..install();
    await progress.setValue('String', 'flutter.$emailDraftKey', email);
    BackendApiService().setAuthTokenForTesting(_buildJwt(email: email));
    _installBackendMock((request) async => request.url.path ==
            '/api/auth/email-status'
        ? http.Response(
            jsonEncode(<String, dynamic>{'success': true, 'verified': true}),
            200,
            headers: const {'content-type': 'application/json'},
          )
        : http.Response(
            jsonEncode(<String, dynamic>{'success': true}),
            200,
            headers: const {'content-type': 'application/json'},
          ));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    await _pumpUntilFound(tester, find.text('I opened the link'));
    await tester.tap(find.text('I opened the link').last);
    await _pumpUntilFound(
        tester, findIntroductionTitle(_flowL10n(tester).introYouTitle));

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.containsKey('onboarding_completed_steps_v2'), isFalse);
    final completed =
        prefs.getStringList('onboarding_completed_steps_v2:user:test') ??
            const <String>[];
    expect(completed, contains('account'));
    expect(completed, contains('verifyEmail'));
    expect(completed, isNot(contains('role')));
    expect(completed, isNot(contains('profile')));
    expect(completed, isNot(contains('done')));
  });

  testWidgets('verification confirm does not sync stale profile draft',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const email = 'draft-sync@example.com';
    final profileProvider = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile_draft_sync',
        walletAddress: '0xdraftsync',
        username: 'draft_sync',
        displayName: 'Draft Sync',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': email,
      'onboarding_profile_draft_v3': jsonEncode(<String, String>{
        'displayName': 'Stale Draft',
        'username': 'stale_draft',
      }),
    });
    BackendApiService().setAuthTokenForTesting(_buildJwt(email: email));

    var statusChecks = 0;
    var profileSaves = 0;
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/email-status') {
        statusChecks += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'verified': true,
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.method == 'POST' && request.url.path == '/api/profiles') {
        profileSaves += 1;
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);
    await _pumpUntilFound(tester, find.text('I opened the link'));

    await tester.tap(find.text('I opened the link').last);
    await _pumpUntilFound(
        tester, findIntroductionTitle(_flowL10n(tester).introYouTitle));
    expect(statusChecks, greaterThanOrEqualTo(1));

    expect(
      findIntroductionTitle(_flowL10n(tester).introYouTitle),
      findsOneWidget,
    );
    expect(profileSaves, 0);

    final prefs = await SharedPreferences.getInstance();
    final guestProfileDraftKey = AccountIdentity.scopedKey(
      OnboardingStateService.profileDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final accountProfileDraftKey = AccountIdentity.scopedKey(
      OnboardingStateService.profileDraftKey,
      accountKey: AccountIdentity.accountKey,
    )!;
    expect(prefs.containsKey(OnboardingStateService.profileDraftKey), isFalse);
    expect(prefs.containsKey(accountProfileDraftKey), isFalse);
    expect(
      jsonDecode(prefs.getString(guestProfileDraftKey)!)['displayName'],
      'Stale Draft',
      reason: 'email ownership alone cannot assign a profile draft to account',
    );
  });

  testWidgets('You requires a choice before Continue advances', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'role'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    final l10n = _flowL10n(tester);
    expect(findIntroductionTitle(l10n.introYouTitle), findsOneWidget);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final continueButton = find.widgetWithText(KubusButton, l10n.introContinue);
    await tester.tap(continueButton);
    await tester.pump();

    expect(state.debugCurrentStepId, 'role');
    expect(state.debugCompletedStepIds, isNot(contains('role')));
    expect(state.debugCompletedStepIds, isNot(contains('profile')));
    expect(tester.widget<KubusButton>(continueButton).onPressed, isNull);
    expect(
      find.text(l10n.introYouRequired),
      findsOneWidget,
    );
  });

  testWidgets('role selection saves persona and advances to profile',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const wallet = '0xrolesuccess';
    BackendApiService().setAuthTokenForTesting(
      _buildJwt(email: 'role-success@example.com', walletAddress: wallet),
    );
    final profileProvider = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile_role_success',
        walletAddress: wallet,
        username: 'role_success',
        displayName: 'Role Success',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ));

    final saveCompleter = Completer<void>();
    var personaSaves = 0;
    _installBackendMock((request) async {
      if (request.method == 'POST' && request.url.path == '/api/profiles') {
        personaSaves += 1;
        await saveCompleter.future;
        return http.Response(
          jsonEncode(_profileJson(
            walletAddress: wallet,
            username: 'role_success',
            displayName: 'Role Success',
            persona: 'lover',
          )),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/profiles/$wallet') {
        return http.Response(
          jsonEncode(_profileJson(
            walletAddress: wallet,
            username: 'role_success',
            displayName: 'Role Success',
            persona: 'lover',
          )),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'role'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);

    await tester.tap(find.text('Art lover'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await tester.pump();

    expect(find.byType(InlineLoading), findsWidgets);
    await _pumpUntilCondition(tester, () => personaSaves == 1);

    saveCompleter.complete();
    await _pumpUntilFound(
        tester, findIntroductionTitle(_flowL10n(tester).introProfileTitle));

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCurrentStepId, 'profile');
    expect(state.debugCompletedStepIds, contains('role'));
  });

  testWidgets('role selection backend failure stays retryable on role',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const wallet = '0xrolefailure';
    BackendApiService().setAuthTokenForTesting(
      _buildJwt(email: 'role-failure@example.com', walletAddress: wallet),
    );
    final profileProvider = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile_role_failure',
        walletAddress: wallet,
        username: 'role_failure',
        displayName: 'Role Failure',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ));

    var personaSaves = 0;
    _installBackendMock((request) async {
      if (request.method == 'POST' && request.url.path == '/api/profiles') {
        personaSaves += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{'error': 'save failed'}),
          400,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(_profileJson(walletAddress: wallet)),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'role'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);

    await tester.tap(find.text('Art lover'));
    await tester.pump();
    final l10n = _flowL10n(tester);
    final continueButton = find.widgetWithText(KubusButton, l10n.introContinue);
    await tester.ensureVisible(continueButton);
    await tester.pump();
    await tester.tap(continueButton);
    await _pumpUntilFound(tester, find.text(l10n.introYouSaveFailed));

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(personaSaves, greaterThanOrEqualTo(1));
    expect(state.debugCurrentStepId, 'role');
    expect(state.debugCompletedStepIds, isNot(contains('role')));
    expect(
      find.text(l10n.introYouSaveFailed),
      findsOneWidget,
    );

    final attemptsAfterFirstTap = personaSaves;
    final retryButton = find.widgetWithText(KubusButton, l10n.introContinue);
    expect(tester.widget<KubusButton>(retryButton).onPressed, isNotNull);
    await tester.ensureVisible(retryButton);
    await tester.pump();
    await tester.tap(retryButton);
    await _pumpUntilCondition(
      tester,
      () => personaSaves > attemptsAfterFirstTap,
    );
    expect(personaSaves, greaterThan(attemptsAfterFirstTap));
    // The second answer and the reads behind it finish before the test ends.
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('saved You selection continues to Profile', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_persona_draft_v3': UserPersona.lover.storageValue,
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'role'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    await tester.tap(find.byKey(const Key('introduction-you-continue')));
    await _pumpUntilFound(
        tester, findIntroductionTitle(_flowL10n(tester).introProfileTitle));

    expect(state.debugCurrentStepId, 'profile');
    expect(state.debugCompletedStepIds, contains('role'));
  });

  testWidgets('verification confirm resets loading state after failure',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const email = 'confirm-fails@example.com';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': email,
    });

    var statusChecks = 0;
    final confirmStatusReady = Completer<void>();
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/login/email') {
        return http.Response(
            '{"errorCode":"EMAIL_PASSWORD_NOT_CONFIGURED"}', 400,
            headers: {'content-type': 'application/json'});
      }
      if (request.url.path == '/api/auth/email-status') {
        statusChecks += 1;
        await confirmStatusReady.future;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'verified': true,
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    await _pumpUntilFound(tester, find.text('I opened the link'));

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    final action = state.debugTriggerPrimaryAction() as Future<void>;
    await tester.pump();

    expect(state.debugVerificationConfirmInFlight, isTrue);

    confirmStatusReady.complete();
    await action;
    await tester.pump();

    expect(statusChecks, greaterThanOrEqualTo(1));
    expect(state.debugVerificationConfirmInFlight, isFalse);
    expect(
      findIntroductionTitle(_flowL10n(tester).introYouTitle),
      findsNothing,
    );
    expect(find.text('Sign in to finish'), findsOneWidget);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    await tester.enterText(find.byType(TextField).last, 'test-only-password');
    final submit = find.widgetWithText(KubusButton, l10n.commonSignIn).last;
    await tester.ensureVisible(submit);
    await tester.pump();
    await tester.tap(submit);
    // Lead's ruling of 23 December: the same sentence as a wrong password.
    final refused = AuthEmailSignInAlternatives.fromConfig()
        .refusedEmailSignInMessage(l10n);
    await _pumpUntilFound(tester, find.text(refused));
    expect(find.text(refused), findsOneWidget);
    final reset = find.text(l10n.authForgotPasswordLink);
    expect(reset, findsOneWidget);
    await tester.ensureVisible(reset);
    await tester.pump();
    await _pumpUntilNoticesAreGone(tester);
    await tester.tap(reset);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Password reset route'), findsOneWidget);
  });

  testWidgets(
      'verification auto-check on app resume shows finish sign-in prompt after verify',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': 'resume-check@example.com',
    });

    var statusChecks = 0;
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/email-status') {
        statusChecks += 1;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'verified': statusChecks >= 2,
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);
    expect(find.text('I opened the link'), findsWidgets);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpUntilFound(tester, find.text('Sign in to finish'));

    expect(statusChecks, greaterThanOrEqualTo(2));
    expect(find.text('Sign in to finish'), findsOneWidget);
    expect(
      findIntroductionTitle(_flowL10n(tester).introAllowTitle),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('verified email with active session advances to role',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const email = 'captured-login@example.com';
    final token = _buildJwt(email: email);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': email,
      'jwt_token': token,
    });

    BackendApiService().setAuthTokenForTesting(token);
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/email-status') {
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true, 'verified': true}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/profiles/me') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              ..._profileJson(
                walletAddress: '',
                username: 'captured_backend',
                displayName: 'Captured Backend',
              ),
              'userId': 'user-captured',
              'requiresWalletSetup': true,
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    var actionCompleted = false;
    unawaited(
      (state.debugTriggerPrimaryAction() as Future<void>).whenComplete(
        () => actionCompleted = true,
      ),
    );
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (!actionCompleted && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(actionCompleted, isTrue);
    await _pumpUntilFound(
        tester, findIntroductionTitle(_flowL10n(tester).introYouTitle));

    expect(state.debugVerificationConfirmInFlight, isFalse);
    expect(state.debugCurrentStepId, 'role');
    expect(state.debugCompletedStepIds, contains('verifyEmail'));
    expect(state.debugCompletedStepIds, isNot(contains('role')));
  });

  testWidgets('stale provider persona cannot skip role after verification',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const email = 'stale-persona@example.com';
    final token = _buildJwt(email: email);
    final profileProvider = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile_old',
        walletAddress: '0xoldsessionwallet',
        username: 'old_user',
        displayName: 'Old User',
        bio: '',
        avatar: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': email,
      'jwt_token': token,
    });
    BackendApiService().setAuthTokenForTesting(token);

    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/email-status') {
        return http.Response(
          jsonEncode(<String, dynamic>{'success': true, 'verified': true}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/profiles/me') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              ..._profileJson(walletAddress: ''),
              'userId': 'user-stale-persona',
              'requiresWalletSetup': true,
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    var actionCompleted = false;
    unawaited(
      (state.debugTriggerPrimaryAction() as Future<void>).whenComplete(
        () => actionCompleted = true,
      ),
    );
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (!actionCompleted && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(actionCompleted, isTrue);
    await _pumpUntilFound(
        tester, findIntroductionTitle(_flowL10n(tester).introYouTitle));

    expect(state.debugCurrentStepId, 'role');
    expect(state.debugCompletedStepIds, contains('verifyEmail'));
    expect(state.debugCompletedStepIds, isNot(contains('role')));
    expect(
      findIntroductionTitle(_flowL10n(tester).introProfileTitle),
      findsNothing,
    );
  });

  testWidgets('email registration username is preserved for profile step',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    const wallet = '0xusernameprofile';
    final profileProvider = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile_username',
        walletAddress: wallet,
        username: 'provider_username',
        displayName: 'Provider Name',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    await state.debugCaptureEmailRegistration(
      email: 'username@example.com',
      typedUsername: 'typed_username',
      backendUsername: 'backend_username',
      displayName: 'Backend Name',
      walletAddress: wallet,
    );
    expect(state.debugLocalProfileDraftUsername, 'backend_username');

    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_profile_draft_v3': jsonEncode(<String, String>{
        'username': 'backend_username',
        'displayName': 'Backend Name',
      }),
    });
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'profile'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final resumedState =
        tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(resumedState.debugLocalProfileDraftUsername, 'backend_username');
    expect(resumedState.debugLocalProfileDraftDisplayName, 'Backend Name');
  });

  testWidgets('role step shows persona picker without DAO fields',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1700));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    _installBackendMock((request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'role'),
        locale: const Locale('en'),
        size: const Size(390, 1700),
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(findIntroductionTitle(l10n.introYouTitle), findsOneWidget);
    // DAO application fields should NOT appear in onboarding
    expect(find.text('Apply for DAO review'), findsNothing);
    // No text fields for portfolio URL, medium, statement
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('verification step opens inside account onboarding branch',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1700));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    AccountSessionFixture.start(
      accountId: 'profile_creator',
      wallet: '0xcreator',
    );
    final profileProvider = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile_creator',
        walletAddress: '0xcreator',
        username: 'creator_user',
        displayName: 'Creator User',
        bio: 'Artist bio',
        avatar: '',
        preferences: ProfilePreferences(persona: 'creator'),
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verification'),
        locale: const Locale('en'),
        size: const Size(390, 1700),
        profileProvider: profileProvider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(findIntroductionTitle(l10n.introApprovalTitle), findsOneWidget);
    // The application never asks for a wallet.
    expect(find.textContaining('wallet', findRichText: true), findsNothing);
    expect(find.text('Governance review'), findsNothing);
  });

  testWidgets('onboarding cannot be left while its sign-in is out',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final held = Completer<void>();
    _installBackendMock((request) async {
      if (request.url.path.contains('/api/auth/login/')) await held.future;
      return http.Response('{"success":false}', 401);
    });
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    final continueWithEmail = find.text(l10n.authContinueWithEmail).last;
    await tester.ensureVisible(continueWithEmail);
    await tester.pump();
    await tester.tap(continueWithEmail);
    await settle();
    await tester.enterText(
        find.byType(TextField).first, 'person@example.invalid');
    await tester.enterText(find.byType(TextField).last, 'Password123');
    tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
    await settle();

    expect(find.text(l10n.commonSkip), findsNothing);
    // Inside the introduction this line under the form is the way out of it.
    TextButton formBack() => tester.widget<TextButton>(
        find.widgetWithText(TextButton, l10n.authShowOtherOptions));
    expect(formBack().onPressed, isNull);
    await tester.binding.handlePopRoute();
    await settle();
    expect(find.byType(SignInScreen), findsOneWidget);

    held.complete();
    await settle();
    expect(formBack().onPressed, isNotNull);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('introduction head controls follow theme contrast rules',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        themeMode: ThemeMode.light,
      ),
    );
    await _pumpOnboardingReady(tester);

    Color paintedIconColor(Finder icon) {
      final paint = tester.widget<CustomPaint>(
        find.descendant(of: icon, matching: find.byType(CustomPaint)).first,
      );
      return (paint.painter as KubusGlyphPainter).color;
    }

    final lightLanguageIcon = find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.globe)
        .first;
    final lightThemeIcon = find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.dark)
        .first;
    // Header controls use the foreground role: near-black on light ground.
    final lightForeground = KubusColorRoles.of(
      tester.element(find
          .byWidgetPredicate(
              (w) => w is KubusIcon && w.glyph == KubusGlyph.globe)
          .first),
    ).foreground;
    expect(paintedIconColor(lightLanguageIcon), equals(lightForeground));
    expect(paintedIconColor(lightThemeIcon), equals(lightForeground));
    expect(lightForeground.computeLuminance(), lessThan(0.1));

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        themeMode: ThemeMode.dark,
      ),
    );
    await _pumpOnboardingReady(tester);

    final darkLanguageIcon = find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.globe)
        .first;
    final darkThemeIcon = find
        .byWidgetPredicate((w) => w is KubusIcon && w.glyph == KubusGlyph.dark)
        .first;
    final darkForeground = KubusColorRoles.of(
      tester.element(find
          .byWidgetPredicate(
              (w) => w is KubusIcon && w.glyph == KubusGlyph.globe)
          .first),
    ).foreground;
    expect(paintedIconColor(darkLanguageIcon), equals(darkForeground));
    expect(paintedIconColor(darkThemeIcon), equals(darkForeground));
    expect(darkForeground.computeLuminance(), greaterThan(0.6));
  });

  testWidgets('onboarding remains stable on small mobile heights',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(),
        locale: const Locale('en'),
        size: const Size(360, 640),
      ),
    );
    await _pumpOnboardingReady(tester);
    expect(tester.takeException(), isNull);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(find.text(l10n.introHelloMakeAccount), findsWidgets);
    expect(find.text(l10n.introHelloLookAround), findsWidgets);
  });

  testWidgets(
      'sign-in on a phone is one family page that yields to the keyboard',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.reset);

    Future<void> show(double inset) async {
      tester.view.viewInsets =
          FakeViewPadding(bottom: inset * tester.view.devicePixelRatio);
      await tester.pumpWidget(
        _buildTestApp(
          child: const SignInScreen(),
          locale: const Locale('en'),
          viewInsetsBottom: inset,
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }

      // R47: the family page is the one scroll; nothing scrolls inside it.
      expect(find.byType(CustomScrollView), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(find.byType(ListView), findsNothing);
      expect(tester.takeException(), isNull);
    }

    await show(0);
    final l = AppLocalizations.of(tester.element(find.byType(SignInScreen)))!;
    await tester.tap(find.text(l.authContinueWithEmail));
    await tester.pump(const Duration(milliseconds: 600));
    final password = find.byType(EditableText).last;
    await tester.tap(password);
    await tester.pump(const Duration(milliseconds: 600));
    final before = tester.state(password);

    await show(320);
    // 844 less the keyboard.
    expect(tester.getRect(find.byType(TextField).last).bottom,
        lessThanOrEqualTo(524));
    expect(
        tester
            .getRect(find.widgetWithText(KubusButton, l.authSignInWithEmail))
            .bottom,
        lessThanOrEqualTo(524));
    expect(tester.state(password), same(before));
    expect(tester.widget<EditableText>(password).focusNode.hasFocus, isTrue);

    await show(0);
    expect(tester.state(password), same(before));
    expect(tester.widget<EditableText>(password).focusNode.hasFocus, isTrue);
  });

  // R64: the flow sets its own button theme and shows the same look.
  // Tall enough for the stand-in test font, which is wider than the app's.
  for (final size in const [Size(390, 1200), Size(1440, 1100)]) {
    testWidgets('welcome text actions at ${size.width.round()} (R64)',
        (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildTestApp(
          child: const OnboardingFlowScreen(),
          locale: const Locale('en'),
          size: size,
        ),
      );
      await _pumpOnboardingReady(tester);
      final l = AppLocalizations.of(
          tester.element(find.byType(OnboardingFlowScreen)))!;
      for (final label in [
        l.introHelloExistingAccount,
        l.introHelloCloseAccount,
      ]) {
        final link = find.text(label);
        expect(link, findsOneWidget, reason: label);
        final style = tester.widget<Text>(link).style!;
        expect(style.decoration, TextDecoration.underline, reason: label);
        expect(style.color, KubusFamilyColors.of(tester.element(link)).active,
            reason: label);
      }
      final closureLink =
          find.widgetWithText(TextButton, l.introHelloCloseAccount);
      await tester.ensureVisible(closureLink);
      await tester.pump();
      await tester.tap(closureLink);
      await _pumpUntilFound(tester, find.text('Account closure test route'));
      expect(find.text('Account closure test route'), findsOneWidget);
    });
  }

  testWidgets('introduction has no global Skip action', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    final l =
        AppLocalizations.of(tester.element(find.byType(OnboardingFlowScreen)))!;
    expect(find.text(l.commonSkip), findsNothing);
  });

  testWidgets(
      'Back from You for a signed-in new account leaves instead of reopening sign-up',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    final provider = _FakeAvatarProfileProvider(
      UserProfile(
        id: 'profile_new_account_back',
        userId: 'account_new_account_back',
        walletAddress: '',
        username: 'new_account',
        displayName: 'New Account',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026, 3, 16),
        updatedAt: DateTime(2026, 3, 16),
      ),
    );
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(
          initialStepId: 'role',
          isNewAccountJourney: true,
          completionRoute: '/main',
        ),
        locale: const Locale('en'),
        size: const Size(390, 1200),
        profileProvider: provider,
      ),
    );
    await _pumpOnboardingReady(tester);

    final state = tester.state(find.byType(OnboardingFlowScreen)) as dynamic;
    expect(state.debugCurrentStepId, 'role');
    await state.debugGoBackStep();
    await tester.pumpAndSettle();

    expect(find.text('Main shell'), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
  });

  testWidgets('onboarding keyboard inset animation resets to zero after close',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() async => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        viewInsetsBottom: 280,
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    await tester.pump(const Duration(milliseconds: 250));
    final AnimatedPadding openPadding =
        tester.widget(find.byType(AnimatedPadding).first);
    expect(openPadding.padding.resolve(TextDirection.ltr).bottom, equals(280));

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(
      _buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'account'),
        locale: const Locale('en'),
        viewInsetsBottom: 0,
        size: const Size(390, 1200),
      ),
    );
    await _pumpOnboardingReady(tester);
    await tester.pump(const Duration(milliseconds: 250));
    final AnimatedPadding closedPadding =
        tester.widget(find.byType(AnimatedPadding).first);
    expect(closedPadding.padding.resolve(TextDirection.ltr).bottom, equals(0));
  });

  testWidgets('a sign-in that answers after its wait signs nobody in',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1024));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    const email = 'slow-login@example.com';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_verification_email_v3': email,
    });
    BackendApiService().setAuthTokenForTesting(null);
    addTearDown(AccountSessionFixture.end);
    var answered = false;
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/email-status') {
        return jsonAnswer(200, {'success': true, 'verified': true});
      }
      if (request.url.path == '/api/auth/login/email') {
        await Future<void>.delayed(const Duration(seconds: 13));
        answered = true;
        return jsonAnswer(200, {
          'success': true,
          'data': {
            'token': AccountSessionFixture.jwt(accountId: 'user-slow'),
            'user': {'id': 'user-slow', 'email': email},
          },
        });
      }
      return jsonAnswer(200, {'success': true});
    });

    await tester.pumpWidget(_buildTestApp(
      child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
      locale: const Locale('en'),
      size: const Size(390, 1024),
    ));
    await _pumpOnboardingReady(tester);
    await _pumpUntilFound(tester, find.text('I opened the link'));
    final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
    flow.debugCaptureEmailCredentials(
        email: email, password: 'made-up-password');
    await tester.tap(find.text('I opened the link').last);
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(answered, isTrue);
    expect(BackendApiService().hasAuthSession, isFalse);
  });

  for (final pause in ['status', 'login', 'continue']) {
    testWidgets('verification owns the pending $pause step', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const email = 'verify@example.test';
      SharedPreferences.setMockInitialValues({
        'onboarding_verification_email_v3': email,
      });
      AccountSessionFixture.end();
      addTearDown(AccountSessionFixture.end);
      final release = Completer<void>();
      var verified = false;
      var waiting = false;
      var logins = 0;
      final profile = _VerificationProfile();
      addTearDown(profile.dispose);
      final token = AccountSessionFixture.jwt(accountId: 'test', email: email);
      _installBackendMock((request) async {
        if (request.url.path == '/api/auth/email-status') {
          if (verified && pause == 'status') {
            waiting = true;
            await release.future;
          }
          return jsonAnswer(200, {'success': true, 'verified': verified});
        }
        if (request.url.path == '/api/auth/login/email') {
          logins++;
          waiting = true;
          await release.future;
          return jsonAnswer(200, {
            'success': true,
            'data': {
              'token': token,
              'user': {'id': 'test', 'email': email},
            }
          });
        }
        return jsonAnswer(200, {
          'success': true,
          'data': {..._profileJson(walletAddress: ''), 'userId': 'test'},
        });
      });
      await tester.pumpWidget(_buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
        profileProvider: profile,
      ));
      await _pumpOnboardingReady(tester);
      await _pumpUntilFound(tester, find.text('I opened the link'));
      final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
      await flow.debugCaptureEmailCredentials(
          email: email, password: 'made-up-password');
      verified = true;
      await tester.tap(find.text('I opened the link').last);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(waiting, isTrue);
      final l = _flowL10n(tester);
      if (pause != 'status') {
        expect(find.byType(EditableText), findsNothing);
        expect(find.text(l.onboardingFlowVerifySignInTitle), findsNothing);
        expect(find.widgetWithText(KubusButton, l.commonSignIn), findsNothing);
        expect(find.text(l.onboardingFlowVerifySigningIn), findsOneWidget);
      }
      if (pause != 'continue') {
        await tester.tap(find
            .byWidgetPredicate(
                (w) => w is KubusIcon && w.glyph == KubusGlyph.back)
            .first);
        await tester.pump();
        expect(flow.debugCurrentStepId, 'account');
      }
      release.complete();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(logins, pause == 'status' ? 0 : 1);
      expect(profile.continuations, pause == 'continue' ? 1 : 0);
      expect(BackendApiService().getAuthToken(),
          pause == 'continue' ? token : isNull);
      expect(flow.debugCurrentStepId, pause == 'continue' ? 'role' : 'account');
      expect(
          flow.debugCompletedStepIds,
          pause == 'continue'
              ? contains('verifyEmail')
              : isNot(contains('verifyEmail')));
    });
  }

  for (final hint in [
    PreferenceKeys.hasCompletedAuthOnboarding,
    PreferenceKeys.authLastSignInMethodV1,
  ]) {
    testWidgets('captured login finishes once while $hint is held',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const email = 'captured@example.test';
      final token = AccountSessionFixture.jwt(accountId: 'test', email: email);
      final held = HeldSignInPreference(hint)..install();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_verification_email_v3', email);
      var logins = 0;
      var verified = false;
      _installBackendMock((request) async {
        if (request.url.path == '/api/auth/email-status') {
          return jsonAnswer(200, {'success': true, 'verified': verified});
        }
        if (request.url.path == '/api/auth/login/email') {
          logins++;
          return jsonAnswer(200, {
            'success': true,
            'data': {
              'token': token,
              'user': {'id': 'test', 'email': email},
            }
          });
        }
        return jsonAnswer(200, {
          'success': true,
          'data': {..._profileJson(walletAddress: ''), 'userId': 'test'},
        });
      });
      await tester.pumpWidget(_buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ));
      await _pumpOnboardingReady(tester);
      await _pumpUntilFound(tester, find.text('I opened the link'));
      final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
      verified = true;
      await flow.debugCaptureEmailCredentials(
          email: email, password: 'made-up-password');
      await tester.tap(find.text('I opened the link').last);
      final prompt = _flowL10n(tester).onboardingFlowVerifySignInPrompt;
      for (var i = 0; i < 65; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text(prompt), findsNothing);
      }
      expect(held.started, isTrue);
      expect(flow.debugCompletedStepIds, contains('verifyEmail'));
      held.release.complete();
      await tester.pump(const Duration(seconds: 2));
      expect(logins, 1);
      expect(BackendApiService().getAuthToken(), token);
      expect(flow.debugCurrentStepId, 'role');
      expect(find.text(prompt), findsNothing);
    });
  }

  for (final captured in [false, true]) {
    testWidgets(
        'two-step asks for the code when onboarding signs in '
        '(captured password: $captured)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 1024));
      addTearDown(() async => tester.binding.setSurfaceSize(null));
      const email = 'two-step@example.com';
      SharedPreferences.setMockInitialValues(<String, Object>{
        'onboarding_verification_email_v3': email,
      });
      BackendApiService().setAuthTokenForTesting(null);
      final logins = <Map<String, dynamic>>[];
      _installBackendMock((request) async {
        if (request.url.path == '/api/auth/email-status') {
          return jsonAnswer(200, {'success': true, 'verified': true});
        }
        if (request.url.path == '/api/auth/login/email') {
          logins.add(jsonDecode(request.body) as Map<String, dynamic>);
          return twoFactorChallenge();
        }
        return jsonAnswer(200, {'success': true});
      });

      await tester.pumpWidget(_buildTestApp(
        child: const OnboardingFlowScreen(initialStepId: 'verifyEmail'),
        locale: const Locale('en'),
        size: const Size(390, 1024),
      ));
      await _pumpOnboardingReady(tester);
      await _pumpUntilFound(tester, find.text('I opened the link'));
      if (captured) {
        // What the embedded registration form reports once it is sent.
        final dynamic flow = tester.state(find.byType(OnboardingFlowScreen));
        flow.debugCaptureEmailCredentials(
            email: email, password: 'made-up-password');
      }
      await tester.tap(find.text('I opened the link').last);
      if (!captured) {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        final password = find.byType(EditableText).last;
        await tester.ensureVisible(password);
        await tester.enterText(password, 'made-up-password');
        final l10n = AppLocalizations.of(
            tester.element(find.byType(OnboardingFlowScreen)))!;
        final submit = find.widgetWithText(KubusButton, l10n.commonSignIn).last;
        await tester.ensureVisible(submit);
        await tester.pump();
        await tester.tap(submit);
      }
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(logins.first['password'], 'made-up-password');
      expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
      // Leaving the code page ends the attempt without a second request.
      final sent = logins.length;
      await tester.binding.handlePopRoute();
      // Past the next tick of the verification poll, twice.
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(TwoFactorChallengeScreen), findsNothing);
      expect(logins, hasLength(sent));
    });
  }
}
