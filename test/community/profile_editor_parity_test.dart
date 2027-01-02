import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/profile_edit_error_messages.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import 'package:art_kubus/widgets/profile/profile_edit_view.dart';

class _ProfileApi implements ProfileBackendApi {
  @override
  Future<Map<String, dynamic>> registerWallet({
    required String walletAddress,
    String? username,
  }) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async =>
      <String, dynamic>{'walletAddress': walletAddress};

  @override
  Future<Map<String, dynamic>> getMyProfile() async =>
      <String, dynamic>{'success': false, 'status': 404};

  @override
  Future<Map<String, dynamic>> saveProfile(
    Map<String, dynamic> profileData,
  ) async =>
      <String, dynamic>{...profileData};

  @override
  Future<Map<String, dynamic>> updateProfile(
    String walletAddress,
    Map<String, dynamic> updates,
  ) async =>
      <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> uploadAvatarToProfile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
  }) async =>
      <String, dynamic>{'uploadedUrl': '/uploads/$fileName'};

  @override
  Future<bool> isFollowing(String walletAddress) async => false;
}

class _ProfileEditorProvider extends ProfileProvider {
  _ProfileEditorProvider() : super(apiService: _ProfileApi()) {
    setCurrentUser(
      UserProfile(
        id: 'editor-parity',
        userId: 'editor-parity',
        walletAddress: 'EditorWallet1111111111111111111111111111111',
        username: 'artist_user',
        displayName: 'Artist User',
        bio: 'Existing bio',
        avatar: '/uploads/profiles/avatars/current.png',
        coverImage: '/uploads/profiles/cover/current.png',
        social: const <String, String>{
          'twitter': 'old_twitter',
          'instagram': 'old_instagram',
          'website': 'https://old.example',
        },
        isArtist: true,
        artistInfo: ArtistInfo(
          specialty: const <String>['Painting'],
          yearsActive: 8,
        ),
        preferences: ProfilePreferences(shareLastVisitedLocation: true),
        createdAt: DateTime.utc(2026, 3, 31),
        updatedAt: DateTime.utc(2026, 3, 31),
      ),
    );
  }

  static const walletAddress = 'EditorWallet1111111111111111111111111111111';
  final List<Map<String, Object?>> calls = <Map<String, Object?>>[];
  bool preferencesAccepted = true;
  bool profileAccepted = true;
  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }

  int get profileWrites =>
      calls.where((call) => call['kind'] == 'profile').length;

  @override
  Future<bool> updatePreferences({
    bool? privateProfile,
    bool? notificationsEnabled,
    NotificationPreferenceSettings? notificationPreferences,
    bool? showActivityStatus,
    bool? showAchievements,
    bool? shareLastVisitedLocation,
    bool? showCollection,
    bool? allowMessages,
    bool rollbackOnFailure = false,
  }) async {
    calls.add(<String, Object?>{
      'kind': 'preferences',
      'privateProfile': privateProfile,
      'showActivityStatus': showActivityStatus,
      'shareLastVisitedLocation': shareLastVisitedLocation,
      'showCollection': showCollection,
      'allowMessages': allowMessages,
      'rollbackOnFailure': rollbackOnFailure,
    });
    return preferencesAccepted;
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
    calls.add(<String, Object?>{
      'kind': 'profile',
      'walletAddress': walletAddress,
      if (username != null) 'username': username,
      if (displayName != null) 'displayName': displayName,
      if (bio != null) 'bio': bio,
      if (avatar != null) 'avatar': avatar,
      if (coverImage != null) 'coverImage': coverImage,
      if (social != null) 'social': social,
      if (fieldOfWork != null) 'fieldOfWork': fieldOfWork,
      if (yearsActive != null) 'yearsActive': yearsActive,
      if (isArtist != null) 'isArtist': isArtist,
      if (isInstitution != null) 'isInstitution': isInstitution,
      if (preferences != null) 'preferences': preferences,
    });
    return profileAccepted;
  }
}

Future<void> _pumpEditor(
  WidgetTester tester,
  ProfileProvider profile,
  Widget screen,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(
          create: (_) => CollabProvider(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    ),
  );
  await tester.pump();
}

Future<void> _expectVisibleSaveParity(
  WidgetTester tester,
  Widget screen,
  String switchKeyPrefix,
  Key saveKey,
) async {
  final provider = _ProfileEditorProvider();
  addTearDown(provider.dispose);
  await _pumpEditor(tester, provider, screen);

  const updatedFields = <String>[
    'changed_user',
    'Changed Artist',
    'Changed bio',
    'new_twitter',
    'new_instagram',
    'https://new.example',
    'Sculpture, Drawing',
    '12',
  ];
  final fields = find.byType(TextFormField);
  expect(fields, findsNWidgets(updatedFields.length));
  for (var index = 0; index < updatedFields.length; index++) {
    final field = fields.at(index);
    await tester.ensureVisible(field);
    await tester.enterText(field, updatedFields[index]);
  }
  // Let the focused field finish bringing its caret into view.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  for (final suffix in <String>[
    'private_profile',
    'share_last_visited_location',
    'show_activity_status',
    'show_collection',
    'allow_messages',
  ]) {
    final privacy = find.byKey(Key(switchKeyPrefix + suffix));
    await tester.ensureVisible(privacy);
    await tester.pump();
    await tester.tap(privacy);
    if (suffix == 'share_last_visited_location') {
      await tester.pump();
      final state = tester.state(find.byType(ProfileEditView)) as dynamic;
      expect(state.debugControllerForTesting.shareLastVisitedLocation, isFalse);
    }
  }
  // The phone's top Save is off screen once the last switch is in view.
  await tester.ensureVisible(find.byKey(saveKey, skipOffstage: false));
  await tester.pump();
  final save = find.byKey(saveKey);
  await tester.tap(save);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));

  expect(provider.profileWrites, 1);
  expect(provider.calls, <Map<String, Object?>>[
    <String, Object?>{
      'kind': 'preferences',
      'privateProfile': true,
      'showActivityStatus': false,
      'shareLastVisitedLocation': false,
      'showCollection': false,
      'allowMessages': false,
      'rollbackOnFailure': true,
    },
    <String, Object?>{
      'kind': 'profile',
      'walletAddress': _ProfileEditorProvider.walletAddress,
      'username': 'changed_user',
      'displayName': 'Changed Artist',
      'bio': 'Changed bio',
      'social': <String, String>{
        'twitter': 'new_twitter',
        'instagram': 'new_instagram',
        'website': 'https://new.example',
      },
      'fieldOfWork': <String>['Sculpture', 'Drawing'],
      'yearsActive': 12,
    },
  ]);
}

void _setLogicalSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// Opens [screen] from a page below it, so that it can leave.
Future<Future<Object?>> _openEditor(
  WidgetTester tester,
  ProfileProvider profile,
  Widget screen,
) async {
  // A plain Provider adds no listener of its own, so the count is the editor's.
  Provider.debugCheckInvalidValueType = null;
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider(),
        ),
        ChangeNotifierProvider<CollabProvider>(
          create: (_) => CollabProvider(),
        ),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routes: <String, WidgetBuilder>{
          '/main': (_) => const Text('main page'),
        },
        home: const Scaffold(),
      ),
    ),
  );
  final result = navigator.currentState!
      .push<Object?>(MaterialPageRoute<Object?>(builder: (_) => screen));
  await _settleRoute(tester);
  return result;
}

Future<void> _settleRoute(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _tapShown(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key, skipOffstage: false));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await _settleRoute(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.start(
      accountId: 'editor-parity',
      wallet: 'EditorWallet1111111111111111111111111111111',
    );
  });
  tearDown(AccountSessionFixture.end);

  testWidgets('390 wide phone editor submits every field and all settings',
      (tester) async {
    _setLogicalSize(tester, const Size(390, 1000));
    await _expectVisibleSaveParity(
      tester,
      const mobile.ProfileEditScreen(),
      'profile_edit_privacy_',
      const Key('profile_edit_save_top'),
    );
  });

  for (final (width, screen, prefix) in <(double, Widget, String)>[
    (390, const mobile.ProfileEditScreen(), 'profile_edit_privacy_'),
    (1440, const desktop.ProfileEditScreen(), 'desktop_profile_edit_privacy_'),
  ]) {
    final privacy = Key('${prefix}private_profile');
    const save = Key('profile_edit_save');

    testWidgets('$width: a refused save keeps the draft for the next Save',
        (tester) async {
      _setLogicalSize(tester, Size(width, 700));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final provider = _ProfileEditorProvider()
        ..preferencesAccepted = false
        ..profileAccepted = false;
      addTearDown(provider.dispose);
      await _openEditor(tester, provider, screen);

      final name = find.byType(TextFormField).at(1);
      await tester.ensureVisible(name);
      await tester.enterText(name, 'Changed Artist');
      await _settleRoute(tester);
      await _tapShown(tester, privacy);
      await tester.ensureVisible(find.byKey(save, skipOffstage: false));
      await tester.pump();
      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      expect(scroll.offset, greaterThan(0));
      await tester.tap(find.byKey(save));
      await _settleRoute(tester);

      expect(tester.takeException(), isNull);
      expect(scroll.offset, 0);
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(find.text(profileEditSaveErrorMessage(l10n, null)).hitTestable(),
          findsOneWidget);
      expect(
        tester
            .widget<KubusCheckSquare>(find.descendant(
                of: find.byKey(privacy, skipOffstage: false),
                matching: find.byType(KubusCheckSquare, skipOffstage: false),
                skipOffstage: false))
            .value,
        isTrue,
      );
      expect(find.text('Changed Artist', skipOffstage: false), findsOneWidget);

      provider
        ..preferencesAccepted = true
        ..profileAccepted = true;
      await _tapShown(tester, save);

      expect(
        provider.calls
            .where((call) => call['kind'] == 'preferences')
            .map((call) => call['privateProfile']),
        <bool>[true, true],
      );
      expect(provider.calls.last['displayName'], 'Changed Artist');
      expect(find.byType(screen.runtimeType), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('$width: an accepted profile alone warns and closes',
        (tester) async {
      _setLogicalSize(tester, Size(width, 1000));
      final provider = _ProfileEditorProvider()..preferencesAccepted = false;
      addTearDown(provider.dispose);
      final result = await _openEditor(tester, provider, screen);
      await _tapShown(tester, privacy);
      await _tapShown(tester, save);

      expect(
        find.text(lookupAppLocalizations(const Locale('en'))
            .profileEditPrivacySaveFailedToast),
        findsOneWidget,
      );
      expect(find.byType(screen.runtimeType), findsNothing);
      expect(await result, isTrue);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('$width: one profile listener while open, none after',
        (tester) async {
      _setLogicalSize(tester, Size(width, 1000));
      final provider = _ProfileEditorProvider();
      addTearDown(provider.dispose);
      await _openEditor(tester, provider, screen);
      expect(provider.listeners, 1);

      tester.view.physicalSize = Size(width, 900);
      await _settleRoute(tester);
      expect(provider.listeners, 1);

      await tester.binding.handlePopRoute();
      await _settleRoute(tester);
      expect(find.byType(screen.runtimeType), findsNothing);
      expect(provider.listeners, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop: a save tells the shell, then closes', (tester) async {
    _setLogicalSize(tester, const Size(1440, 1000));
    final provider = _ProfileEditorProvider();
    addTearDown(provider.dispose);
    var saved = 0;
    await _openEditor(
      tester,
      provider,
      desktop.ProfileEditScreen(onSaved: () async => saved++),
    );
    await _tapShown(tester, const Key('profile_edit_save'));

    expect(saved, 1);
    expect(find.byType(desktop.ProfileEditScreen), findsNothing);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('1440 wide editor buttons submit every field and all settings',
      (tester) async {
    _setLogicalSize(tester, const Size(1440, 1000));
    for (final saveKey in <Key>[
      const Key('profile_edit_save_top'),
      const Key('profile_edit_save'),
    ]) {
      await _expectVisibleSaveParity(
        tester,
        const desktop.ProfileEditScreen(),
        'desktop_profile_edit_privacy_',
        saveKey,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
