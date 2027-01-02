import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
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

class _HeldMediaProvider extends ProfileProvider {
  _HeldMediaProvider() : super(apiService: _ProfileApi()) {
    setCurrentUser(
      UserProfile(
        id: 'spinner-test',
        userId: 'spinner-test',
        walletAddress: 'SpinnerWallet111111111111111111111111111111',
        username: 'spinner_test',
        displayName: 'Spinner Test',
        bio: '',
        avatar: '/uploads/profiles/avatars/current.png',
        coverImage: '/uploads/profiles/cover/current.png',
        preferences: ProfilePreferences(),
        createdAt: DateTime.utc(2026, 3, 31),
        updatedAt: DateTime.utc(2026, 3, 31),
      ),
    );
  }

  final Completer<void> avatarStarted = Completer<void>();
  final Completer<String> avatarAnswer = Completer<String>();
  final Completer<void> coverStarted = Completer<void>();
  final Completer<Map<String, dynamic>> coverAnswer =
      Completer<Map<String, dynamic>>();
  final List<bool> reloadStatsValues = <bool>[];
  String? savedAvatar;
  String? savedCover;
  int avatarRequests = 0;
  int coverRequests = 0;
  int profileWrites = 0;

  @override
  String? get error => null;

  @override
  Future<String> uploadAvatarBytes({
    required List<int> fileBytes,
    required String fileName,
    required String walletAddress,
    String? mimeType,
  }) async {
    avatarRequests++;
    if (avatarRequests == 1) {
      avatarStarted.complete();
      return avatarAnswer.future;
    }
    return '/uploads/profiles/avatars/$fileName';
  }

  @override
  Future<Map<String, dynamic>> uploadProfileCoverBytes({
    required List<int> fileBytes,
    required String fileName,
    required String walletAddress,
  }) async {
    coverRequests++;
    if (coverRequests == 1) {
      coverStarted.complete();
      return coverAnswer.future;
    }
    return <String, dynamic>{
      'uploadedUrl': '/uploads/profiles/cover/$fileName'
    };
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
    profileWrites++;
    reloadStatsValues.add(reloadStats);
    savedAvatar = avatar;
    savedCover = coverImage;
    final current = currentUser!;
    setCurrentUser(
      current.copyWith(
        avatar: avatar ?? current.avatar,
        coverImage: coverImage ?? current.coverImage,
      ),
    );
    return true;
  }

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
  }) async =>
      true;

  @override
  Future<void> loadProfile(
    String walletAddress, {
    bool allowWalletAutoRegister = false,
  }) async {}
}

Future<void> _pumpEditor(
  WidgetTester tester,
  _HeldMediaProvider provider,
  Widget screen,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: provider),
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

/// Reads a screen source together with its `<name>_parts/` part files, so
/// source-contract scans keep working after god-file decomposition split
/// screen libraries across parts.
String _read(String path) {
  final buffer = StringBuffer(File(path).readAsStringSync());
  final base = path.substring(0, path.length - '.dart'.length);
  final partsDir = Directory('${base}_parts');
  if (partsDir.existsSync()) {
    final parts = partsDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in parts) {
      buffer.writeln(f.readAsStringSync());
    }
  }
  return buffer.toString();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.start(
      accountId: 'spinner-test',
      wallet: 'SpinnerWallet111111111111111111111111111111',
    );
  });
  tearDown(AccountSessionFixture.end);

  for (final (name, screen) in <(String, Widget)>[
    (
      'mobile',
      const mobile.ProfileEditScreen(),
    ),
    (
      'desktop',
      const desktop.ProfileEditScreen(),
    ),
  ]) {
    testWidgets('$name avatar and cover uploads fail, clear and retry',
        (tester) async {
      final provider = _HeldMediaProvider();
      addTearDown(provider.dispose);
      await _pumpEditor(tester, provider, screen);
      final dynamic state = tester.state(find.byType(ProfileEditView));
      final editor = state.debugControllerForTesting;
      final bytes = Uint8List.fromList(<int>[1, 2, 3]);

      final avatarAttempt = editor.uploadAvatarBytes(
        bytes: bytes,
        fileName: 'retry-avatar.png',
      );
      await provider.avatarStarted.future;
      expect(editor.isUploadingAvatar, isTrue);
      await tester.pump();
      for (final key in <Key>[
        const Key('profile_edit_save_top'),
        const Key('profile_edit_save'),
      ]) {
        expect(
          tester.widget<KubusSquareButton>(find.byKey(key)).onPressed,
          isNull,
        );
      }
      provider.avatarAnswer.completeError(StateError('avatar refused'));
      await avatarAttempt;
      await tester.pump();
      expect(editor.isUploadingAvatar, isFalse);
      expect(editor.hasLocalAvatarBytes, isFalse);
      expect(provider.profileWrites, 0);
      for (final key in <Key>[
        const Key('profile_edit_save_top'),
        const Key('profile_edit_save'),
      ]) {
        expect(
          tester.widget<KubusSquareButton>(find.byKey(key)).onPressed,
          isNotNull,
        );
      }

      await editor.uploadAvatarBytes(
        bytes: bytes,
        fileName: 'retry-avatar.png',
      );
      await tester.pump();
      expect(provider.avatarRequests, 2);
      expect(
          provider.savedAvatar, '/uploads/profiles/avatars/retry-avatar.png');
      expect(provider.reloadStatsValues, <bool>[false]);

      final coverAttempt = editor.uploadCoverBytes(
        bytes: bytes,
        fileName: 'retry-cover.png',
      );
      await provider.coverStarted.future;
      expect(editor.isUploadingCover, isTrue);
      await tester.pump();
      for (final key in <Key>[
        const Key('profile_edit_save_top'),
        const Key('profile_edit_save'),
      ]) {
        expect(
          tester.widget<KubusSquareButton>(find.byKey(key)).onPressed,
          isNull,
        );
      }
      provider.coverAnswer.completeError(StateError('cover refused'));
      expect(await coverAttempt, isFalse);
      await tester.pump();
      expect(editor.isUploadingCover, isFalse);
      expect(editor.hasLocalCoverBytes, isFalse);
      expect(provider.profileWrites, 1);
      for (final key in <Key>[
        const Key('profile_edit_save_top'),
        const Key('profile_edit_save'),
      ]) {
        expect(
          tester.widget<KubusSquareButton>(find.byKey(key)).onPressed,
          isNotNull,
        );
      }

      expect(
        await editor.uploadCoverBytes(
          bytes: bytes,
          fileName: 'retry-cover.png',
        ),
        isTrue,
      );
      await tester.pump();
      expect(provider.coverRequests, 2);
      expect(provider.savedCover, '/uploads/profiles/cover/retry-cover.png');
      expect(provider.profileWrites, 2);
      expect(provider.reloadStatsValues, <bool>[false, false]);
    });
  }

  test('community composer and group upload flags clear from finally blocks',
      () {
    final community = _read('lib/screens/community/community_screen.dart');
    final groupFeed = _read('lib/screens/community/group_feed_screen.dart');
    final desktop =
        _read('lib/screens/desktop/community/desktop_community_screen.dart');

    expect(
      community,
      matches(
          RegExp(r'finally\s*\{[\s\S]*composerDraft\.isPosting\s*=\s*false')),
    );
    expect(
      groupFeed,
      matches(RegExp(r'finally\s*\{[\s\S]*_posting\s*=\s*false')),
    );
    expect(
      desktop,
      matches(RegExp(r'finally\s*\{[\s\S]*_isPosting\s*=\s*false')),
    );
  });

  test('artwork upload save flag clears from a finally block', () {
    final artworkEdit = _read('lib/screens/art/artwork_edit_screen.dart');

    expect(artworkEdit, contains('uploadFile('));
    expect(
      artworkEdit,
      matches(RegExp(r'finally\s*\{[\s\S]*_isSaving\s*=\s*false')),
    );
  });
}
