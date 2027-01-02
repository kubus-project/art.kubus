import 'dart:async';
import 'dart:io';

import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_cover_placement_screen.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/account_session_fixture.dart';
import 'package:art_kubus/widgets/profile/profile_edit_view.dart';

class _FakeProfileApi implements ProfileBackendApi {
  Map<String, dynamic>? nextSaveResponse;
  Map<String, dynamic>? lastSavedProfile;

  @override
  Future<Map<String, dynamic>> getProfileByWallet(String walletAddress) async {
    return <String, dynamic>{'walletAddress': walletAddress};
  }

  @override
  Future<Map<String, dynamic>> getMyProfile() async {
    return <String, dynamic>{'success': false, 'status': 404};
  }

  @override
  Future<Map<String, dynamic>> registerWallet({
    required String walletAddress,
    String? username,
  }) async {
    return <String, dynamic>{'success': true};
  }

  @override
  Future<Map<String, dynamic>> saveProfile(
    Map<String, dynamic> profileData,
  ) async {
    lastSavedProfile = Map<String, dynamic>.from(profileData);
    return nextSaveResponse ??
        <String, dynamic>{
          'walletAddress': profileData['walletAddress'],
          'username': profileData['username'] ?? 'artist_user',
          'displayName': profileData['displayName'] ?? 'Artist User',
          'bio': profileData['bio'] ?? '',
          'avatar': profileData['avatar'] ?? '',
          'coverImage': profileData['coverImage'],
          'createdAt': '2026-03-31T00:00:00.000Z',
          'updatedAt': '2026-03-31T00:00:00.000Z',
        };
  }

  @override
  Future<Map<String, dynamic>> updateProfile(
    String walletAddress,
    Map<String, dynamic> updates,
  ) async {
    return <String, dynamic>{'success': true};
  }

  @override
  Future<Map<String, dynamic>> uploadAvatarToProfile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
  }) async {
    return <String, dynamic>{
      'uploadedUrl': '/uploads/profiles/avatars/$fileName',
    };
  }

  @override
  Future<bool> isFollowing(String walletAddress) async => false;
}

class _HeldProfileReadApi extends _FakeProfileApi {
  final Completer<void> readStarted = Completer<void>();
  final Completer<Map<String, dynamic>> heldRead =
      Completer<Map<String, dynamic>>();

  @override
  Future<Map<String, dynamic>> getMyProfile() {
    if (!readStarted.isCompleted) readStarted.complete();
    return heldRead.future;
  }
}

class _ThrowThenPickPlatform extends ImagePickerPlatform {
  _ThrowThenPickPlatform(this.bytes);

  final Uint8List bytes;
  int imageCalls = 0;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    imageCalls++;
    if (imageCalls == 1) throw StateError('gallery unavailable');
    return XFile.fromData(
      bytes,
      // On the VM a file made from bytes takes its name from the path.
      path: 'retry.png',
      name: 'retry.png',
      mimeType: 'image/png',
    );
  }
}

class _SingleImagePlatform extends ImagePickerPlatform {
  _SingleImagePlatform(this.bytes);

  final Uint8List bytes;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async =>
      XFile.fromData(bytes, name: 'selected-cover.png', mimeType: 'image/png');
}

const Object _useInitialProfileAvatar = Object();

class _ProfileEditTestProvider extends ProfileProvider {
  _ProfileEditTestProvider({
    Object? avatar = _useInitialProfileAvatar,
    String? coverImage,
    String privacy = 'public',
  }) : super(apiService: _FakeProfileApi()) {
    final avatarValue = identical(avatar, _useInitialProfileAvatar)
        ? _initialProfile.avatar
        : avatar?.toString() ?? '';
    setCurrentUser(
      _initialProfile.copyWith(
        avatar: avatarValue,
        coverImage: coverImage ?? _initialProfile.coverImage,
        preferences: ProfilePreferences(privacy: privacy),
      ),
    );
  }

  static final _initialProfile = UserProfile(
    id: 'profile-1',
    userId: 'profile-1',
    walletAddress: 'ArtistWallet111111111111111111111111111111111',
    username: 'artist_user',
    displayName: 'Artist User',
    bio: 'Existing bio',
    avatar: '/uploads/profiles/avatars/current.png',
    coverImage: '/uploads/profiles/cover/current.png',
    createdAt: DateTime.parse('2026-03-31T00:00:00.000Z'),
    updatedAt: DateTime.parse('2026-03-31T00:00:00.000Z'),
  );

  Object? avatarUploadError;
  ProfileRequestFailure? avatarUploadFailure;
  Completer<String>? heldAvatarUpload;
  final List<String> avatarUploadWallets = <String>[];
  Object? coverUploadError;
  final List<String> coverUploadWallets = <String>[];
  Completer<void>? coverUploadStarted;
  Completer<Map<String, dynamic>>? heldCoverUpload;
  int loadAuthenticatedProfileCalls = 0;
  bool saveShouldTimeout = false;
  bool privacyUpdateSucceeds = true;
  bool? lastPrivateProfileRequested;
  String? lastError;
  String? savedAvatar;
  String? savedCover;
  Map<String, Object?>? lastProfileSaveFields;
  final List<bool> reloadStatsCalls = <bool>[];
  int loadProfileCalls = 0;
  int profileSaveCalls = 0;

  @override
  String? get error => lastError;

  @override
  Future<String> uploadAvatarBytes({
    required List<int> fileBytes,
    required String fileName,
    required String walletAddress,
    String? mimeType,
  }) async {
    avatarUploadWallets.add(walletAddress);
    final held = heldAvatarUpload;
    if (held != null) return held.future;
    final failure = avatarUploadFailure;
    if (failure != null) throw failure;
    final error = avatarUploadError;
    if (error != null) {
      if (error is TimeoutException) throw error;
      throw Exception(error.toString());
    }
    return '/uploads/profiles/avatars/$fileName';
  }

  @override
  Future<Map<String, dynamic>> uploadProfileCoverBytes({
    required List<int> fileBytes,
    required String fileName,
    required String walletAddress,
  }) async {
    coverUploadWallets.add(walletAddress);
    final held = heldCoverUpload;
    if (held != null) {
      final started = coverUploadStarted;
      if (started != null && !started.isCompleted) started.complete();
      return held.future;
    }
    final error = coverUploadError;
    if (error != null) {
      if (error is TimeoutException) throw error;
      throw Exception(error.toString());
    }
    return <String, dynamic>{
      'uploadedUrl': '/uploads/profiles/cover/$fileName',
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
    profileSaveCalls++;
    reloadStatsCalls.add(reloadStats);
    if (saveShouldTimeout) {
      lastError =
          'Profile save timed out. Your connection may be slow. Please retry.';
      notifyListeners();
      return false;
    }

    final current = currentUser ?? _initialProfile;
    savedAvatar = avatar;
    savedCover = coverImage;
    lastProfileSaveFields = <String, Object?>{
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
    };
    setCurrentUser(
      current.copyWith(
        username: username ?? current.username,
        displayName: displayName ?? current.displayName,
        bio: bio ?? current.bio,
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
  }) async {
    lastPrivateProfileRequested = privateProfile;
    return privacyUpdateSucceeds;
  }

  @override
  Future<void> loadProfile(
    String walletAddress, {
    bool allowWalletAutoRegister = false,
  }) async {
    loadProfileCalls += 1;
  }

  @override
  Future<void> loadAuthenticatedProfile() async {
    loadAuthenticatedProfileCalls += 1;
  }
}

Future<ProfileProvider> _seedProfile(_FakeProfileApi api) async {
  final provider = ProfileProvider(apiService: api);
  api.nextSaveResponse = <String, dynamic>{
    'walletAddress': 'ArtistWallet111111111111111111111111111111111',
    'username': 'artist_user',
    'displayName': 'Artist User',
    'bio': 'Initial bio',
    'avatar': '/uploads/profiles/avatars/current.png',
    'coverImage': '/uploads/profiles/cover/current.png',
    'createdAt': '2026-03-31T00:00:00.000Z',
    'updatedAt': '2026-03-31T00:00:00.000Z',
  };
  await provider.saveProfile(
    walletAddress: 'ArtistWallet111111111111111111111111111111111',
    username: 'artist_user',
    displayName: 'Artist User',
    bio: 'Initial bio',
    avatar: '/uploads/profiles/avatars/current.png',
    coverImage: '/uploads/profiles/cover/current.png',
    reloadStats: false,
  );
  return provider;
}

Future<void> _pumpEditScreen(
  WidgetTester tester,
  ProfileProvider provider,
  Widget child,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: provider),
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        // The app provides this above every screen; the phone island reads it.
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
        home: child,
      ),
    ),
  );
  await tester.pump();
}

Future<void> _settleProfileCoverPlacement(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  // A signed-in surface has a live session behind its held profile.
  setUp(() => AccountSessionFixture.start(
        accountId: 'profile-1',
        wallet: 'ArtistWallet111111111111111111111111111111111',
      ));
  tearDown(AccountSessionFixture.end);

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final (name, screen) in <(String, Widget)>[
    ('mobile', const mobile.ProfileEditScreen()),
    ('desktop', const desktop.ProfileEditScreen()),
  ]) {
    testWidgets('$name profile avatar picker can retry after a gallery error',
        (tester) async {
      final provider = _ProfileEditTestProvider();
      final previousPicker = ImagePickerPlatform.instance;
      final picker = _ThrowThenPickPlatform(
        File('test/fixtures/community/photo-0.png').readAsBytesSync(),
      );
      ImagePickerPlatform.instance = picker;
      addTearDown(() => ImagePickerPlatform.instance = previousPicker);
      await _pumpEditScreen(tester, provider, screen);

      final button = find.byKey(const Key('profile_edit_upload_avatar'));
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
      final l10n = AppLocalizations.of(tester.element(button))!;
      expect(find.text(l10n.profileEditPickImageFailedToast), findsOneWidget);

      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(picker.imageCalls, 2);
      expect(provider.savedAvatar, '/uploads/profiles/avatars/retry.png');
    });
  }

  for (final (name, screen) in <(String, Widget)>[
    ('mobile', const mobile.ProfileEditScreen()),
    ('desktop', const desktop.ProfileEditScreen()),
  ]) {
    for (final cover in <bool>[false, true]) {
      for (final accepted in <bool>[true, false]) {
        final picture = cover ? 'cover' : 'avatar';
        final answer = accepted ? 'accepted' : 'refused';
        testWidgets('$name: a $picture upload is sent once and $answer',
            (tester) async {
          final heldAvatar = Completer<String>();
          final heldCover = Completer<Map<String, dynamic>>();
          final provider = _ProfileEditTestProvider()
            ..heldAvatarUpload = heldAvatar
            ..heldCoverUpload = heldCover;
          final previousPicker = ImagePickerPlatform.instance;
          ImagePickerPlatform.instance = _SingleImagePlatform(
              File('test/fixtures/community/photo-0.png').readAsBytesSync());
          addTearDown(() => ImagePickerPlatform.instance = previousPicker);
          await _pumpEditScreen(tester, provider, screen);
          final dynamic state = tester.state(find.byType(ProfileEditView));

          final button = find.byKey(Key('profile_edit_upload_$picture'));
          await tester.ensureVisible(button);
          await tester.pump();
          await tester.tap(button);
          await _settleProfileCoverPlacement(tester);
          if (cover) {
            final use = find.byKey(const Key('profile_cover_use'));
            await tester.ensureVisible(use);
            await tester.pump();
            await tester.tap(use);
            await _settleProfileCoverPlacement(tester);
          }
          final attempts = cover
              ? provider.coverUploadWallets
              : provider.avatarUploadWallets;
          expect(attempts, hasLength(1));

          await state.debugControllerForTesting.saveProfile();
          expect(provider.profileSaveCalls, 0);

          if (!accepted) {
            cover
                ? heldCover.completeError(StateError('refused'))
                : heldAvatar.completeError(StateError('refused'));
          } else if (cover) {
            heldCover.complete(<String, dynamic>{
              'uploadedUrl': '/uploads/profiles/cover/new.png',
            });
          } else {
            heldAvatar.complete('/uploads/profiles/avatars/new.png');
          }
          await _settleProfileCoverPlacement(tester);
          expect(provider.profileSaveCalls, accepted ? 1 : 0);

          state.debugControllerForTesting.controllers.bio.text = 'New text';
          await state.debugControllerForTesting.saveProfile();
          await tester.pump();

          expect(attempts, hasLength(1));
          expect(provider.profileSaveCalls, accepted ? 2 : 1);
          expect(provider.lastProfileSaveFields,
              <String, Object?>{'bio': 'New text'});
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 10));
        });
      }
    }
  }

  testWidgets('cover button retries a refused placement with its crop kept',
      (tester) async {
    final provider = _ProfileEditTestProvider()
      ..coverUploadError = StateError('cover refused');
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _SingleImagePlatform(
        File('test/fixtures/community/photo-0.png').readAsBytesSync());
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final coverButton = find.byKey(const Key('profile_edit_upload_cover'));
    await tester.ensureVisible(coverButton);
    await tester.pump();
    await tester.tap(coverButton);
    await _settleProfileCoverPlacement(tester);
    expect(find.byType(ProfileCoverPlacementScreen), findsOneWidget);

    final zoom = find.byKey(const Key('profile_cover_zoom'));
    await tester.ensureVisible(zoom);
    await tester.pump();
    final zoomRect = tester.getRect(zoom);
    await tester.tapAt(Offset(zoomRect.right - 8, zoomRect.center.dy));
    await _settleProfileCoverPlacement(tester);
    final placement =
        tester.state(find.byType(ProfileCoverPlacementScreen)) as dynamic;
    final selectedFocus = placement.debugFocus;
    final selectedZoom = placement.debugZoom;
    expect(selectedZoom, greaterThan(1));

    await tester.ensureVisible(find.byKey(const Key('profile_cover_use')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('profile_cover_use')));
    await _settleProfileCoverPlacement(tester);
    expect(
      find.text('Cover image upload failed. Please try again.'),
      findsOneWidget,
    );
    expect(placement.debugFocus, selectedFocus);
    expect(placement.debugZoom, selectedZoom);
    expect(provider.profileSaveCalls, 0);

    provider.coverUploadError = null;
    await tester.tap(find.byKey(const Key('profile_cover_retry')));
    await _settleProfileCoverPlacement(tester);

    expect(find.byType(ProfileCoverPlacementScreen), findsNothing);
    expect(provider.coverUploadWallets, hasLength(2));
    expect(provider.profileSaveCalls, 1);
    expect(provider.savedCover, startsWith('/uploads/profiles/cover/'));
    expect(provider.savedCover, isNot('/uploads/profiles/cover/current.png'));
  });

  testWidgets('cover answer after an account switch is discarded',
      (tester) async {
    final provider = _ProfileEditTestProvider()
      ..coverUploadStarted = Completer<void>()
      ..heldCoverUpload = Completer<Map<String, dynamic>>();
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _SingleImagePlatform(
        File('test/fixtures/community/photo-0.png').readAsBytesSync());
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final coverButton = find.byKey(const Key('profile_edit_upload_cover'));
    await tester.ensureVisible(coverButton);
    await tester.pump();
    await tester.tap(coverButton);
    await _settleProfileCoverPlacement(tester);
    await tester.ensureVisible(find.byKey(const Key('profile_cover_use')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('profile_cover_use')));
    await tester.pump();
    await _settleProfileCoverPlacement(tester);
    await provider.coverUploadStarted!.future;

    AccountCacheStore.bindAccount('profile-next');
    AccountSessionFixture.start(
      accountId: 'profile-next',
      wallet: 'OtherWallet11111111111111111111111111111111',
    );
    provider.setCurrentUser(
      _ProfileEditTestProvider._initialProfile.copyWith(
        walletAddress: 'OtherWallet11111111111111111111111111111111',
      ),
    );
    provider.heldCoverUpload!.complete(<String, dynamic>{
      'uploadedUrl': '/uploads/profiles/cover/stale.png',
    });
    await _settleProfileCoverPlacement(tester);

    expect(provider.profileSaveCalls, 0);
    expect(provider.savedCover, isNull);
    expect(find.byType(ProfileCoverPlacementScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('an accepted profile save supersedes an older held profile read',
      () async {
    AccountSessionFixture.start(accountId: 'profile-1');
    final api = _HeldProfileReadApi();
    final provider = ProfileProvider(apiService: api);
    addTearDown(provider.dispose);

    final olderRead = provider.loadAuthenticatedProfile();
    await api.readStarted.future;
    api.nextSaveResponse = <String, dynamic>{
      'id': 'profile-1',
      'userId': 'profile-1',
      'walletAddress': '',
      'username': 'artist_user',
      'displayName': 'New saved name',
      'bio': 'Saved profile',
      'avatar': '/uploads/profiles/avatars/new.png',
      'coverImage': '/uploads/profiles/cover/current.png',
      'createdAt': '2026-03-31T00:00:00.000Z',
      'updatedAt': '2026-03-31T00:00:00.000Z',
    };

    final saved = await provider.saveProfile(
      walletAddress: '',
      displayName: 'New saved name',
      avatar: '/uploads/profiles/avatars/new.png',
      reloadStats: false,
    );

    expect(saved, isTrue);
    expect(provider.currentUser?.displayName, 'New saved name');
    expect(provider.currentUser?.avatar,
        'https://api.kubus.site/uploads/profiles/avatars/new.png');
    expect(provider.isLoading, isFalse);

    api.heldRead.complete(<String, dynamic>{
      'id': 'profile-1',
      'userId': 'profile-1',
      'walletAddress': '',
      'username': 'artist_user',
      'displayName': 'Old read name',
      'bio': 'Older profile',
      'avatar': '/uploads/profiles/avatars/old.png',
      'createdAt': '2026-03-31T00:00:00.000Z',
      'updatedAt': '2026-03-31T00:00:00.000Z',
    });
    await olderRead;

    expect(provider.currentUser?.displayName, 'New saved name');
    expect(provider.currentUser?.avatar,
        'https://api.kubus.site/uploads/profiles/avatars/new.png');
    expect(provider.isLoading, isFalse);
    expect(provider.isAccountArriving, isFalse);
  });

  testWidgets('mobile edit profile listener clears provider-cleared media',
      (tester) async {
    final api = _FakeProfileApi();
    final provider = await _seedProfile(api);
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    expect(
      state.debugControllerForTesting.avatarUrl,
      'https://api.kubus.site/uploads/profiles/avatars/current.png',
    );
    expect(
      state.debugControllerForTesting.coverImageUrl,
      'https://api.kubus.site/uploads/profiles/cover/current.png',
    );

    api.nextSaveResponse = <String, dynamic>{
      'walletAddress': 'ArtistWallet111111111111111111111111111111111',
      'username': 'artist_user',
      'displayName': 'Artist User',
      'bio': 'Provisional',
      'avatar': '',
      'coverImage': '',
      'createdAt': '2026-03-31T00:00:00.000Z',
      'updatedAt': '2026-03-31T00:00:00.000Z',
    };
    await provider.saveProfile(
      walletAddress: 'ArtistWallet111111111111111111111111111111111',
      username: 'artist_user',
      displayName: 'Artist User',
      bio: 'Provisional',
      reloadStats: false,
    );
    await tester.pump();

    expect(state.debugControllerForTesting.avatarUrl, isNull);
    expect(state.debugControllerForTesting.coverImageUrl, isNull);
    final portrait =
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(portrait.isInstitution, isFalse);
    expect(portrait.subjectId, isNot('anonymous'));
  });

  test('cover-only save sends no cached identity and keeps omitted fields',
      () async {
    final api = _FakeProfileApi();
    final provider = await _seedProfile(api);
    provider.setCurrentUser(
      provider.currentUser!.copyWith(
        social: const <String, String>{
          'twitter': 'old-handle',
          'discord': 'old-community',
          'website': 'https://old.example',
        },
        isArtist: true,
        isInstitution: true,
        artistInfo: ArtistInfo(
          specialty: const <String>['Painting'],
          yearsActive: 8,
        ),
      ),
    );
    api.nextSaveResponse = <String, dynamic>{
      'walletAddress': 'ArtistWallet111111111111111111111111111111111',
      'coverImage': '/uploads/profiles/cover/changed.png',
    };

    final saved = await provider.saveProfile(
      walletAddress: 'ArtistWallet111111111111111111111111111111111',
      coverImage: '/uploads/profiles/cover/changed.png',
      reloadStats: false,
    );

    expect(saved, isTrue);
    expect(api.lastSavedProfile, <String, dynamic>{
      'walletAddress': 'ArtistWallet111111111111111111111111111111111',
      'coverImage': '/uploads/profiles/cover/changed.png',
    });
    expect(provider.currentUser?.username, 'artist_user');
    expect(provider.currentUser?.displayName, 'Artist User');
    expect(provider.currentUser?.bio, 'Initial bio');
    expect(provider.currentUser?.social['twitter'], 'old-handle');
    expect(provider.currentUser?.social['discord'], 'old-community');
    expect(provider.currentUser?.social['website'], 'https://old.example');
    expect(provider.currentUser?.isArtist, isTrue);
    expect(provider.currentUser?.isInstitution, isTrue);
    expect(provider.currentUser?.artistInfo?.specialty, <String>['Painting']);
    expect(provider.currentUser?.artistInfo?.yearsActive, 8);
    expect(
      provider.currentUser?.coverImage,
      '/uploads/profiles/cover/changed.png',
    );
  });

  test('social save sends only the supplied keys and keeps the rest in view',
      () async {
    final api = _FakeProfileApi();
    final provider = await _seedProfile(api);
    provider.setCurrentUser(
      provider.currentUser!.copyWith(
        social: const <String, String>{
          'twitter': 'old-handle',
          'website': 'https://kept.example',
        },
      ),
    );
    api.nextSaveResponse = <String, dynamic>{
      'walletAddress': 'ArtistWallet111111111111111111111111111111111',
      'social': <String, String>{'twitter': 'new-handle'},
    };

    final saved = await provider.saveProfile(
      walletAddress: 'ArtistWallet111111111111111111111111111111111',
      social: const <String, String>{'twitter': 'new-handle'},
      reloadStats: false,
    );

    expect(saved, isTrue);
    expect(api.lastSavedProfile, <String, dynamic>{
      'walletAddress': 'ArtistWallet111111111111111111111111111111111',
      'social': <String, String>{'twitter': 'new-handle'},
    });
    expect(provider.currentUser?.social['twitter'], 'new-handle');
    expect(provider.currentUser?.social['website'], 'https://kept.example');
  });

  testWidgets('mobile profile save omits fields the person did not change',
      (tester) async {
    final provider = _ProfileEditTestProvider();
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.saveProfile();

    expect(provider.lastProfileSaveFields, isEmpty);
  });

  testWidgets('desktop profile save omits fields the person did not change',
      (tester) async {
    final provider = _ProfileEditTestProvider();
    await _pumpEditScreen(tester, provider, const desktop.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.saveProfile();

    expect(provider.lastProfileSaveFields, isEmpty);
  });

  testWidgets('desktop edit profile listener clears provider-cleared media',
      (tester) async {
    final api = _FakeProfileApi();
    final provider = await _seedProfile(api);
    await _pumpEditScreen(tester, provider, const desktop.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    expect(
      state.debugControllerForTesting.avatarUrl,
      'https://api.kubus.site/uploads/profiles/avatars/current.png',
    );
    expect(
      state.debugControllerForTesting.coverImageUrl,
      'https://api.kubus.site/uploads/profiles/cover/current.png',
    );

    api.nextSaveResponse = <String, dynamic>{
      'walletAddress': 'ArtistWallet111111111111111111111111111111111',
      'username': 'artist_user',
      'displayName': 'Artist User',
      'bio': 'Cleared media',
      'avatar': '',
      'coverImage': '',
      'createdAt': '2026-03-31T00:00:00.000Z',
      'updatedAt': '2026-03-31T00:00:00.000Z',
    };
    await provider.saveProfile(
      walletAddress: 'ArtistWallet111111111111111111111111111111111',
      username: 'artist_user',
      displayName: 'Artist User',
      bio: 'Cleared media',
      reloadStats: false,
    );
    await tester.pump();

    expect(state.debugControllerForTesting.avatarUrl, isNull);
    expect(state.debugControllerForTesting.coverImageUrl, isNull);
    final portrait =
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(portrait.isInstitution, isFalse);
    expect(portrait.subjectId, isNot('anonymous'));
  });

  testWidgets(
      'desktop edit profile listener ignores provider media during upload',
      (tester) async {
    final api = _FakeProfileApi();
    final provider = await _seedProfile(api);
    await _pumpEditScreen(tester, provider, const desktop.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    state.debugControllerForTesting.debugSetMediaSyncState(
      isUploadingAvatar: true,
      isUploadingCover: true,
    );
    await tester.pump();

    api.nextSaveResponse = <String, dynamic>{
      'walletAddress': 'ArtistWallet111111111111111111111111111111111',
      'username': 'artist_user',
      'displayName': 'Artist User',
      'bio': 'Upload race',
      'avatar': '/uploads/profiles/avatars/provider.png',
      'coverImage': '/uploads/profiles/cover/provider.png',
      'createdAt': '2026-03-31T00:00:00.000Z',
      'updatedAt': '2026-03-31T00:00:00.000Z',
    };
    await provider.saveProfile(
      walletAddress: 'ArtistWallet111111111111111111111111111111111',
      username: 'artist_user',
      displayName: 'Artist User',
      bio: 'Upload race',
      avatar: '/uploads/profiles/avatars/provider.png',
      coverImage: '/uploads/profiles/cover/provider.png',
      reloadStats: false,
    );
    await tester.pump();

    expect(
      state.debugControllerForTesting.avatarUrl,
      'https://api.kubus.site/uploads/profiles/avatars/current.png',
    );
    expect(
      state.debugControllerForTesting.coverImageUrl,
      'https://api.kubus.site/uploads/profiles/cover/current.png',
    );
  });

  testWidgets('avatar upload timeout resets state and shows timeout message',
      (tester) async {
    final provider = _ProfileEditTestProvider()
      ..avatarUploadError = TimeoutException('avatar slow');
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.uploadAvatarBytes(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'avatar.png',
      mimeType: 'image/png',
    );
    await tester.pump();

    expect(
      find.text(
        'Profile image upload timed out. Please try a smaller image or retry.',
      ),
      findsOneWidget,
    );
    expect(state.debugControllerForTesting.isUploadingAvatar, isFalse);
    expect(state.debugControllerForTesting.hasLocalAvatarBytes, isFalse);
    expect(
        provider.currentUser?.avatar, '/uploads/profiles/avatars/current.png');
  });

  testWidgets('cover upload timeout resets state and shows timeout message',
      (tester) async {
    final provider = _ProfileEditTestProvider()
      ..coverUploadError = TimeoutException('cover slow');
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.uploadCoverBytes(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'cover.png',
    );
    await tester.pump();

    expect(
      find.text(
        'Cover image upload timed out. Please try a smaller image or retry.',
      ),
      findsOneWidget,
    );
    expect(state.debugControllerForTesting.isUploadingCover, isFalse);
    expect(state.debugControllerForTesting.hasLocalCoverBytes, isFalse);
    expect(provider.currentUser?.coverImage,
        '/uploads/profiles/cover/current.png');
  });

  testWidgets('profile save timeout resets save state and preserves values',
      (tester) async {
    final provider = _ProfileEditTestProvider()..saveShouldTimeout = true;
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.saveProfile();
    await tester.pump();

    expect(
      find.text(
        'Profile save timed out. Your connection may be slow. Please retry.',
      ),
      findsOneWidget,
    );
    expect(state.debugControllerForTesting.isSavingProfile, isFalse);
    expect(provider.currentUser?.displayName, 'Artist User');
    expect(provider.currentUser?.bio, 'Existing bio');
    expect(
        provider.currentUser?.avatar, '/uploads/profiles/avatars/current.png');
    expect(provider.currentUser?.coverImage,
        '/uploads/profiles/cover/current.png');
  });

  for (final (name, screen, switchKey) in <(
    String,
    Widget,
    Key,
  )>[
    (
      'mobile',
      const mobile.ProfileEditScreen(),
      const Key('profile_edit_privacy_private_profile'),
    ),
    (
      'desktop',
      const desktop.ProfileEditScreen(),
      const Key('desktop_profile_edit_privacy_private_profile'),
    ),
  ]) {
    testWidgets('$name profile editor treats server friends privacy as private',
        (tester) async {
      final provider = _ProfileEditTestProvider(privacy: 'friends');
      await _pumpEditScreen(tester, provider, screen);

      expect(
          tester
              .widget<KubusCheckSquare>(find.descendant(
                  of: find.byKey(switchKey),
                  matching: find.byType(KubusCheckSquare)))
              .value,
          isTrue);
      expect(provider.preferences.isPrivate, isTrue);
    });

    testWidgets(
      '$name profile save reports a failed privacy write and keeps server value',
      (tester) async {
        final provider = _ProfileEditTestProvider()
          ..privacyUpdateSucceeds = false;
        await _pumpEditScreen(tester, provider, screen);

        final privacySwitch = find.byKey(switchKey);
        expect(
            tester
                .widget<KubusCheckSquare>(find.descendant(
                    of: privacySwitch, matching: find.byType(KubusCheckSquare)))
                .enabled,
            isTrue);
        await tester.ensureVisible(privacySwitch);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(privacySwitch);
        await tester.pump();
        final state = tester.state(find.byType(ProfileEditView)) as dynamic;
        await state.debugControllerForTesting.saveProfile();
        await tester.pump();

        expect(provider.lastPrivateProfileRequested, isTrue);
        expect(provider.preferences.isPrivate, isFalse);
        expect(
            tester
                .widget<KubusCheckSquare>(find.descendant(
                    of: find.byKey(switchKey),
                    matching: find.byType(KubusCheckSquare)))
                .value,
            isFalse);
        expect(
          find.text(
            'Your profile was saved, but the privacy setting was not. '
            'Try again in Settings.',
          ),
          findsOneWidget,
        );
        expect(find.text('Profile updated.'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('email-only session uploads and saves avatar without a wallet',
      (tester) async {
    final provider = _ProfileEditTestProvider();
    provider.setCurrentUser(
      _ProfileEditTestProvider._initialProfile.copyWith(walletAddress: ''),
    );
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.uploadAvatarBytes(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'email-avatar.png',
      mimeType: 'image/png',
    );
    await tester.pump();

    expect(provider.avatarUploadWallets, <String>['']);
    expect(provider.savedAvatar, '/uploads/profiles/avatars/email-avatar.png');
    expect(state.debugControllerForTesting.isUploadingAvatar, isFalse);
    expect(state.debugControllerForTesting.hasLocalAvatarBytes, isFalse);
    expect(find.textContaining('Sign in first'), findsNothing);
  });

  testWidgets('avatar upload error code shows its specific message',
      (tester) async {
    final provider = _ProfileEditTestProvider()
      ..avatarUploadFailure = const ProfileRequestFailure(
        errorCode: 'FILE_TOO_LARGE',
        statusCode: 413,
      );
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.uploadAvatarBytes(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'huge.png',
      mimeType: 'image/png',
    );
    await tester.pump();

    expect(
      find.text(
        'This image is too large. Choose a smaller image and try again.',
      ),
      findsOneWidget,
    );
    expect(state.debugControllerForTesting.isUploadingAvatar, isFalse);
    expect(provider.savedAvatar, isNull);
    expect(
        provider.currentUser?.avatar, '/uploads/profiles/avatars/current.png');
  });

  for (final (name, pump) in <(
    String,
    Widget,
  )>[
    (
      'mobile',
      const mobile.ProfileEditScreen(),
    ),
    (
      'desktop',
      const desktop.ProfileEditScreen(),
    ),
  ]) {
    testWidgets('$name: a walletless session uploads and saves its cover',
        (tester) async {
      final provider = _ProfileEditTestProvider();
      provider.setCurrentUser(
        _ProfileEditTestProvider._initialProfile.copyWith(walletAddress: ''),
      );
      await _pumpEditScreen(tester, provider, pump);

      final state = tester.state(find.byType(ProfileEditView)) as dynamic;
      await state.debugControllerForTesting.uploadCoverBytes(
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
        fileName: 'email-cover.png',
      );
      await tester.pump();

      expect(provider.coverUploadWallets, <String>['']);
      expect(provider.savedCover, '/uploads/profiles/cover/email-cover.png');
      // No wallet to reload by: the authenticated account is reloaded.
      expect(provider.loadProfileCalls, 0);
      expect(provider.loadAuthenticatedProfileCalls, 1);
      expect(state.debugControllerForTesting.isUploadingCover, isFalse);
      expect(state.debugControllerForTesting.hasLocalCoverBytes, isFalse);
      expect(find.textContaining('Sign in first'), findsNothing);
    });
  }

  testWidgets('a guest cover upload resets spinner and preview',
      (tester) async {
    // No current user: nobody is signed in.
    final provider = ProfileProvider(apiService: _FakeProfileApi());
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.uploadCoverBytes(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'cover.png',
    );
    await tester.pump();

    expect(state.debugControllerForTesting.isUploadingCover, isFalse);
    expect(state.debugControllerForTesting.hasLocalCoverBytes, isFalse);
    expect(find.textContaining('Sign in first'), findsOneWidget);
  });

  testWidgets('successful avatar upload saves avatar and reloads profile',
      (tester) async {
    final provider = _ProfileEditTestProvider();
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.uploadAvatarBytes(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'fresh.png',
      mimeType: 'image/png',
    );
    await tester.pump();

    expect(provider.savedAvatar, '/uploads/profiles/avatars/fresh.png');
    expect(provider.savedCover, isNull);
    expect(provider.loadProfileCalls, 1);
    expect(provider.reloadStatsCalls, <bool>[false]);
    expect(
      state.debugControllerForTesting.avatarUrl,
      '/uploads/profiles/avatars/fresh.png',
    );
    expect(state.debugControllerForTesting.isUploadingAvatar, isFalse);
    expect(state.debugControllerForTesting.hasLocalAvatarBytes, isFalse);
  });

  testWidgets('successful cover upload saves cover and reloads profile',
      (tester) async {
    final provider = _ProfileEditTestProvider();
    await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());

    final state = tester.state(find.byType(ProfileEditView)) as dynamic;
    await state.debugControllerForTesting.uploadCoverBytes(
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'fresh-cover.png',
    );
    await tester.pump();

    expect(provider.savedCover, '/uploads/profiles/cover/fresh-cover.png');
    expect(provider.savedAvatar, isNull);
    expect(provider.loadProfileCalls, 1);
    expect(provider.reloadStatsCalls, <bool>[false]);
    expect(state.debugControllerForTesting.isUploadingCover, isFalse);
    expect(state.debugControllerForTesting.hasLocalCoverBytes, isFalse);
  });

  testWidgets(
      'mobile edit profile initializes with null, empty, or generated avatar',
      (tester) async {
    for (final avatar in <String?>[
      null,
      '',
      '/api/avatar/ArtistWallet111111111111111111111111111111111?style=identicon&format=png',
      'https://api.dicebear.com/9.x/identicon/png?seed=ArtistWallet111111111111111111111111111111111',
    ]) {
      final provider = _ProfileEditTestProvider(avatar: avatar);
      await _pumpEditScreen(tester, provider, const mobile.ProfileEditScreen());
      final state = tester.state(find.byType(ProfileEditView)) as dynamic;
      expect(state.debugControllerForTesting.avatarUrl, isNull);
    }
  });
}
