import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/user_profile.dart';
import '../../providers/account_verification_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/account_cache_store.dart';
import '../../services/account_identity.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/event_bus.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/profile_edit_error_messages.dart';
import '../../utils/profile_edit_form_utils.dart';
import '../../utils/profile_media_ref_utils.dart';
import '../kubus_snackbar.dart';
import 'profile_edit_form_body.dart';
import 'profile_edit_page.dart';

class ProfileEditImageSelection {
  const ProfileEditImageSelection({
    required this.bytes,
    required this.fileName,
    required this.saveGeneration,
    required this.accountScope,
  });

  final Uint8List bytes;
  final String fileName;
  final int saveGeneration;
  final AccountCacheScope accountScope;
}

class ProfileEditController {
  ProfileEditController({
    required bool Function() routeIsMounted,
    required BuildContext Function() context,
    required ScrollController scrollController,
    required bool Function() validateForm,
    required VoidCallback showFirstError,
    required Future<void> Function() closeUnsaved,
    required Future<void> Function() onSaved,
    required VoidCallback onChanged,
    required String debugName,
  })  : _routeIsMounted = routeIsMounted,
        _context = context,
        _scrollController = scrollController,
        _validateForm = validateForm,
        _showFirstError = showFirstError,
        _closeUnsaved = closeUnsaved,
        _onSaved = onSaved,
        _onChanged = onChanged,
        _debugName = debugName;

  final bool Function() _routeIsMounted;
  final BuildContext Function() _context;
  final ScrollController _scrollController;
  final bool Function() _validateForm;
  final VoidCallback _showFirstError;
  final Future<void> Function() _closeUnsaved;
  final Future<void> Function() _onSaved;
  final VoidCallback _onChanged;
  final String _debugName;
  final ImagePicker _picker = ImagePicker();

  ProfileProvider? _provider;
  VoidCallback? _profileListener;
  ProfileEditControllers? _controllers;
  String _initialUsername = '';
  String _initialDisplayName = '';
  String _initialBio = '';
  Map<String, String> _initialSocial = const <String, String>{};
  List<String> _initialFieldOfWork = const <String>[];
  int? _initialYearsActive;
  String _accountId = '';
  String _openedDraft = '';
  bool leaving = false;
  bool isArtist = false;
  bool isInstitution = false;
  bool privateProfile = false;
  bool showActivityStatus = true;
  bool shareLastVisitedLocation = false;
  bool showCollection = true;
  bool allowMessages = true;
  String? avatarUrl;
  String? coverImageUrl;
  Uint8List? localAvatarBytes;
  Uint8List? localCoverBytes;
  bool isUploadingAvatar = false;
  bool isUploadingCover = false;
  bool isSavingProfile = false;
  int _profileSaveGeneration = 0;
  String? formNotice;

  ProfileProvider? get profileProvider => _provider;
  ProfileEditControllers get controllers => _controllers!;
  String get openedDraft => _openedDraft;
  bool get isUploading => isUploadingAvatar || isUploadingCover;

  @visibleForTesting
  bool get hasLocalAvatarBytes => localAvatarBytes != null;

  @visibleForTesting
  bool get hasLocalCoverBytes => localCoverBytes != null;
  Listenable get textControllersListenable =>
      Listenable.merge(_textControllers);

  void bind(ProfileProvider provider) {
    if (identical(_provider, provider)) return;
    _detachProvider();
    _provider = provider;
    final profile = provider.currentUser;

    final initialUsername = (profile?.username ?? '').toString().replaceFirst(
          RegExp(r'^@+'),
          '',
        );
    _initialUsername = initialUsername.trim();
    _initialDisplayName = (profile?.displayName ?? '').trim();
    _initialBio = (profile?.bio ?? '').trim();
    final username = TextEditingController(text: initialUsername);
    final displayName = TextEditingController(text: profile?.displayName ?? '');
    final bio = TextEditingController(text: profile?.bio ?? '');

    final social = profile?.social ?? <String, String>{};
    final twitter = TextEditingController(text: social['twitter'] ?? '');
    final instagram = TextEditingController(text: social['instagram'] ?? '');
    final website = TextEditingController(text: social['website'] ?? '');
    _initialSocial = Map<String, String>.unmodifiable(social);
    _controllers = ProfileEditControllers(
      username: username,
      displayName: displayName,
      bio: bio,
      twitter: twitter,
      instagram: instagram,
      website: website,
      specialty: TextEditingController(
        text: profile?.artistInfo?.specialty.join(', ') ?? '',
      ),
      yearsActive: TextEditingController(
        text: ProfileEditFormUtils.yearsActiveText(
          profile?.artistInfo?.yearsActive,
        ),
      ),
    );

    final artistInfo = profile?.artistInfo;
    _initialFieldOfWork = (artistInfo?.specialty ?? const <String>[])
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    _initialYearsActive =
        (artistInfo?.yearsActive ?? 0) > 0 ? artistInfo!.yearsActive : null;
    avatarUrl = _editableAvatarRef(profile?.avatar);
    coverImageUrl = MediaUrlResolver.resolve(profile?.coverImage);

    final prefs = profile?.preferences ?? provider.preferences;
    privateProfile = prefs.isPrivate;
    showActivityStatus = prefs.showActivityStatus;
    shareLastVisitedLocation =
        prefs.showActivityStatus && prefs.shareLastVisitedLocation;
    showCollection = prefs.showCollection;
    allowMessages = prefs.allowMessages;
    isArtist = profile?.isArtist ?? false;
    isInstitution = profile?.isInstitution ?? false;

    try {
      final verification = Provider.of<AccountVerificationProvider>(
        _context(),
        listen: false,
      );
      if (verification.isArtist) isArtist = true;
      if (verification.hasInstitutionAccess) isInstitution = true;
    } catch (_) {
      // Profile roles remain available when this optional provider is absent.
    }

    _profileListener = () {
      if (!_routeIsMounted()) return;
      syncMedia(provider.currentUser);
    };
    provider.addListener(_profileListener!);
    _accountId = AccountIdentity.accountKey;
    _openedDraft = draft();
  }

  String draft() => [
        for (final controller in _textControllers) controller.text,
        privateProfile,
        showActivityStatus,
        shareLastVisitedLocation,
        showCollection,
        allowMessages,
      ].join('\u0000');

  ProfilePrivacyDraft get privacy => ProfilePrivacyDraft(
        privateProfile: privateProfile,
        showActivityStatus: showActivityStatus,
        shareLastVisitedLocation: shareLastVisitedLocation,
        showCollection: showCollection,
        allowMessages: allowMessages,
      );

  void privacyChanged(ProfilePrivacyField field, bool value) {
    switch (field) {
      case ProfilePrivacyField.privateProfile:
        privateProfile = value;
      case ProfilePrivacyField.showActivityStatus:
        showActivityStatus = value;
        if (!value) shareLastVisitedLocation = false;
      case ProfilePrivacyField.shareLastVisitedLocation:
        shareLastVisitedLocation = value;
      case ProfilePrivacyField.showCollection:
        showCollection = value;
      case ProfilePrivacyField.allowMessages:
        allowMessages = value;
    }
    _notify();
  }

  void syncMedia(UserProfile? profile) {
    final nextAvatar = _editableAvatarRef(profile?.avatar);
    final nextCoverDisplay = MediaUrlResolver.resolve(profile?.coverImage);
    if (!isUploadingAvatar) avatarUrl = nextAvatar;
    if (!isUploadingCover) coverImageUrl = nextCoverDisplay;
    _notify();
  }

  Future<void> pickAvatar() async {
    if (isSavingProfile) return;
    final generation = _profileSaveGeneration;
    final l10n = AppLocalizations.of(_context())!;
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (image == null ||
          !_routeIsMounted() ||
          generation != _profileSaveGeneration ||
          isSavingProfile) {
        return;
      }
      final bytes = await image.readAsBytes();
      if (!_routeIsMounted() ||
          generation != _profileSaveGeneration ||
          isSavingProfile) {
        return;
      }
      await uploadAvatarBytes(
        bytes: bytes,
        fileName:
            image.name.isNotEmpty ? image.name : path.basename(image.path),
        mimeType: image.mimeType,
      );
    } catch (_) {
      if (!_routeIsMounted()) return;
      _showSnack(
        l10n.profileEditPickImageFailedToast,
        Theme.of(_context()).colorScheme.error,
      );
    }
  }

  Future<ProfileEditImageSelection?> pickCover() async {
    if (isSavingProfile) return null;
    final generation = _profileSaveGeneration;
    final accountScope = AccountCacheScope.capture();
    bool accountIsCurrent() => isAccountCurrent(accountScope);
    final l10n = AppLocalizations.of(_context())!;
    try {
      final image = await _picker.pickImage(source: ImageSource.gallery);
      if (!accountIsCurrent() ||
          generation != _profileSaveGeneration ||
          isSavingProfile ||
          image == null) {
        return null;
      }
      final bytes = await image.readAsBytes();
      if (!accountIsCurrent() ||
          generation != _profileSaveGeneration ||
          isSavingProfile) {
        return null;
      }
      return ProfileEditImageSelection(
        bytes: bytes,
        fileName:
            image.name.isNotEmpty ? image.name : path.basename(image.path),
        saveGeneration: generation,
        accountScope: accountScope,
      );
    } catch (_) {
      if (!accountIsCurrent()) return null;
      _showSnack(
        l10n.profileEditPickImageFailedToast,
        Theme.of(_context()).colorScheme.error,
      );
      return null;
    }
  }

  void showPickerFailure() {
    if (!_routeIsMounted()) return;
    _showSnack(
      AppLocalizations.of(_context())!.profileEditPickImageFailedToast,
      Theme.of(_context()).colorScheme.error,
    );
  }

  bool selectionIsCurrent(ProfileEditImageSelection selection) =>
      isAccountCurrent(selection.accountScope) &&
      selection.saveGeneration == _profileSaveGeneration &&
      !isSavingProfile;

  Future<void> uploadAvatarBytes({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    final accountScope = AccountCacheScope.capture();
    bool accountIsCurrent() => isAccountCurrent(accountScope);
    if (!accountIsCurrent()) return;
    final context = _context();
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final messenger = ScaffoldMessenger.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    localAvatarBytes = bytes;
    isUploadingAvatar = true;
    _notify();
    try {
      final wallet = profileProvider.currentUser?.walletAddress.trim() ?? '';
      if (profileProvider.currentUser == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.profileEditNoWalletUploadAvatarToast),
            backgroundColor: colorScheme.error,
          ),
        );
        return;
      }
      if (!accountIsCurrent()) return;
      final uploadedRef = await profileProvider.uploadAvatarBytes(
        fileBytes: bytes,
        fileName: fileName,
        walletAddress: wallet,
        mimeType: mimeType,
      );
      if (!accountIsCurrent()) return;
      final persistableAvatar =
          ProfileMediaRefUtils.toPersistableAvatarRef(uploadedRef);
      if (persistableAvatar == null || persistableAvatar.isEmpty) {
        throw Exception('Failed to get uploaded avatar ref');
      }
      if (!accountIsCurrent()) return;
      final saved = await profileProvider.saveProfile(
        walletAddress: wallet,
        avatar: persistableAvatar,
        reloadStats: false,
      );
      if (!accountIsCurrent()) return;
      if (!saved) {
        throw profileProvider.lastSaveFailure ??
            Exception(profileProvider.error ?? 'Avatar save failed');
      }

      if (!_routeIsMounted()) return;
      avatarUrl = persistableAvatar;
      unawaited(
        wallet.isEmpty
            ? profileProvider.loadAuthenticatedProfile().catchError((_) {
                // A background reload cannot undo the saved avatar upload.
              })
            : profileProvider.loadProfile(wallet),
      );
      if (!_routeIsMounted() || !accountIsCurrent()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.profileEditAvatarUploadedSavedToast),
          backgroundColor: colorScheme.primary,
          duration: const Duration(seconds: 2),
        ),
      );
    } on TimeoutException catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('$_debugName: avatar upload timed out: $e');
        debugPrint('$stackTrace');
      }
      if (!accountIsCurrent()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.profileEditAvatarUploadTimeoutToast),
          backgroundColor: colorScheme.error,
        ),
      );
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('$_debugName: avatar upload failed: $e');
        debugPrint('$stackTrace');
      }
      if (!accountIsCurrent()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            profileEditAvatarUploadErrorMessage(
              l10n,
              e is ProfileRequestFailure ? e : null,
            ),
          ),
          backgroundColor: colorScheme.error,
        ),
      );
    } finally {
      if (_routeIsMounted()) {
        isUploadingAvatar = false;
        localAvatarBytes = null;
        _notify();
      }
    }
  }

  Future<bool> uploadCoverBytes({
    required Uint8List bytes,
    required String fileName,
    bool Function()? routeIsCurrent,
  }) async {
    final accountScope = AccountCacheScope.capture();
    bool mayContinue() =>
        isAccountCurrent(accountScope) && (routeIsCurrent?.call() ?? true);
    if (!mayContinue()) return false;
    final context = _context();
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final messenger = ScaffoldMessenger.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    localCoverBytes = bytes;
    isUploadingCover = true;
    _notify();
    try {
      final wallet = profileProvider.currentUser?.walletAddress.trim() ?? '';
      if (profileProvider.currentUser == null) {
        if (routeIsCurrent == null && mayContinue()) {
          messenger.showKubusSnackBar(
            SnackBar(
              content: Text(l10n.profileEditNoWalletUploadCoverToast),
              backgroundColor: colorScheme.error,
            ),
          );
        }
        return false;
      }
      if (!mayContinue()) return false;
      final result = await profileProvider.uploadProfileCoverBytes(
        fileBytes: bytes,
        fileName: fileName,
        walletAddress: wallet,
      );
      if (!mayContinue()) return false;
      final uploadedRef = (result['uploadedUrl']?.toString() ??
              result['data']?['relativeUrl']?.toString() ??
              result['data']?['relative_url']?.toString() ??
              result['data']?['url']?.toString() ??
              result['url']?.toString() ??
              '')
          .trim();
      if (uploadedRef.isEmpty) {
        throw Exception('Failed to get uploaded cover ref');
      }
      final persistableCover =
          ProfileMediaRefUtils.toPersistableCoverRef(uploadedRef);
      if (persistableCover == null || persistableCover.isEmpty) {
        throw Exception('Failed to normalize uploaded cover ref');
      }
      if (!mayContinue()) return false;
      final saved = await profileProvider.saveProfile(
        walletAddress: wallet,
        coverImage: persistableCover,
        reloadStats: false,
      );
      if (!mayContinue()) return false;
      if (!saved) {
        throw Exception(profileProvider.error ?? 'Cover save failed');
      }
      if (!mayContinue()) return false;
      coverImageUrl = persistableCover;
      unawaited(
        wallet.isEmpty
            ? profileProvider.loadAuthenticatedProfile().catchError((_) {
                // A background reload cannot undo the saved cover upload.
              })
            : profileProvider.loadProfile(wallet),
      );
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.profileEditCoverUploadedSavedToast),
          backgroundColor: colorScheme.primary,
          duration: const Duration(seconds: 2),
        ),
      );
      return true;
    } on TimeoutException catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('$_debugName: cover upload timed out: $e');
        debugPrint('$stackTrace');
      }
      if (!mayContinue()) return false;
      if (routeIsCurrent == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.profileEditCoverUploadTimeoutToast),
            backgroundColor: colorScheme.error,
          ),
        );
      }
      return false;
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('$_debugName: cover upload failed: $e');
        debugPrint('$stackTrace');
      }
      if (!mayContinue()) return false;
      if (routeIsCurrent == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.profileEditCoverUploadFailedToast),
            backgroundColor: colorScheme.error,
          ),
        );
      }
      return false;
    } finally {
      if (_routeIsMounted()) {
        isUploadingCover = false;
        localCoverBytes = null;
        _notify();
      }
    }
  }

  void showFormNotice(String? message) {
    formNotice = message;
    _notify();
    if (message == null || !_scrollController.hasClients) return;
    if (MediaQuery.of(_context()).disableAnimations) {
      _scrollController.jumpTo(0);
    } else {
      unawaited(
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  Future<void> saveProfile() async {
    if (isSavingProfile || isUploading) return;
    final accountEpoch = AccountIdentity.accountEpoch;
    final currentAccount = AccountIdentity.accountKey;
    final context = _context();
    final l10n = AppLocalizations.of(context)!;
    if (currentAccount.isEmpty) {
      await const ContextualAuthGate().ensureAuthenticated(
        context,
        actionLabel: l10n.profileEditTitle,
        returnRoute: '/profile',
        sourceScreen: 'profile_edit',
        returnToOrigin: true,
      );
      return;
    }
    if (currentAccount != _accountId) return _closeUnsaved();
    final accountScope = AccountCacheScope.capture();
    bool canContinue() =>
        AccountIdentity.accountEpoch == accountEpoch &&
        isAccountCurrent(accountScope);
    if (!_validateForm()) {
      formNotice = l10n.formFixHighlightedFields;
      _notify();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_routeIsMounted()) _showFirstError();
      });
      return;
    }

    _profileSaveGeneration++;
    isSavingProfile = true;
    formNotice = null;
    _notify();
    try {
      final profileProvider = Provider.of<ProfileProvider>(
        context,
        listen: false,
      );
      final wallet = profileProvider.currentUser?.walletAddress;
      if (wallet == null) throw Exception('No wallet connected');
      if (!canContinue()) return;
      final privacySaved = await profileProvider.updatePreferences(
        privateProfile: privateProfile,
        showActivityStatus: showActivityStatus,
        shareLastVisitedLocation: shareLastVisitedLocation,
        showCollection: showCollection,
        allowMessages: allowMessages,
        rollbackOnFailure: true,
      );
      if (!canContinue()) return;

      final nextUsername = controllers.username.text.trim();
      final nextDisplayName = controllers.displayName.text.trim();
      final nextBio = controllers.bio.text.trim();
      final nextSocial = <String, String>{};
      final twitter = controllers.twitter.text.trim();
      final instagram = controllers.instagram.text.trim();
      final website = ProfileEditFormUtils.normalizeWebsiteForSave(
        controllers.website.text,
      );
      if (twitter != (_initialSocial['twitter'] ?? '').trim()) {
        nextSocial['twitter'] = twitter;
      }
      if (instagram != (_initialSocial['instagram'] ?? '').trim()) {
        nextSocial['instagram'] = instagram;
      }
      if (website !=
          ProfileEditFormUtils.normalizeWebsiteForSave(
            _initialSocial['website'] ?? '',
          )) {
        nextSocial['website'] = website;
      }
      final nextFieldOfWork =
          ProfileEditFormUtils.fieldOfWorkForSave(controllers.specialty.text);
      final nextYearsActive = ProfileEditFormUtils.yearsActiveForSave(
        controllers.yearsActive.text,
        _initialYearsActive,
      );
      if (!canContinue()) return;
      final success = await profileProvider.saveProfile(
        walletAddress: wallet,
        username: nextUsername == _initialUsername ? null : nextUsername,
        displayName:
            nextDisplayName == _initialDisplayName ? null : nextDisplayName,
        bio: nextBio == _initialBio ? null : nextBio,
        social: nextSocial.isEmpty ? null : nextSocial,
        fieldOfWork: ProfileEditFormUtils.sameFieldOfWork(
          nextFieldOfWork,
          _initialFieldOfWork,
        )
            ? null
            : nextFieldOfWork,
        yearsActive:
            nextYearsActive == _initialYearsActive ? null : nextYearsActive,
      );
      if (!canContinue()) return;
      if (success) {
        // Closing now, so the switch shows what the account still holds.
        if (!privacySaved) {
          privateProfile = profileProvider.preferences.isPrivate;
        }
        leaving = true;
        _notify();
        ScaffoldMessenger.of(_context()).showKubusSnackBar(
          SnackBar(
            content: Text(
              privacySaved
                  ? l10n.profileEditProfileUpdatedToast
                  : l10n.profileEditPrivacySaveFailedToast,
            ),
            backgroundColor: Theme.of(_context()).colorScheme.primary,
          ),
        );
        try {
          final profile = profileProvider.currentUser;
          if (profile != null) {
            final updatedUser = ProfileEditPage.updatedUser(profile);
            try {
              EventBus().emitProfileUpdated(updatedUser);
            } catch (_) {
              // Keep the accepted save even if another screen misses refresh.
            }
          }
        } catch (_) {
          // A cache read failure must not block the successful save.
        }
        await _onSaved();
      } else {
        throw Exception(profileProvider.error ?? l10n.commonActionFailedToast);
      }
    } catch (e) {
      if (!canContinue()) return;
      final failure = Provider.of<ProfileProvider>(
        _context(),
        listen: false,
      ).lastSaveFailure;
      final errorText = e.toString().contains('Profile save timed out')
          ? l10n.profileEditSaveTimeoutToast
          : profileEditSaveErrorMessage(l10n, failure);
      if (kDebugMode) {
        debugPrint('$_debugName: profile save failed: $e');
      }
      showFormNotice(errorText);
    } finally {
      if (_routeIsMounted()) {
        isSavingProfile = false;
        _notify();
      }
    }
  }

  bool isAccountCurrent(AccountCacheScope scope) =>
      _routeIsMounted() &&
      AccountIdentity.accountKey == _accountId &&
      scope.isCurrent;

  @visibleForTesting
  void debugSetMediaSyncState({
    bool? isUploadingAvatar,
    bool? isUploadingCover,
  }) {
    this.isUploadingAvatar = isUploadingAvatar ?? this.isUploadingAvatar;
    this.isUploadingCover = isUploadingCover ?? this.isUploadingCover;
    _notify();
  }

  void _detachProvider() {
    final provider = _provider;
    final listener = _profileListener;
    if (provider != null && listener != null) {
      provider.removeListener(listener);
    }
    _profileListener = null;
  }

  void _notify() {
    if (_routeIsMounted()) _onChanged();
  }

  String? _editableAvatarRef(String? value) {
    final avatar = value?.trim();
    if (avatar == null ||
        avatar.isEmpty ||
        ProfileMediaRefUtils.isGeneratedAvatarRef(avatar)) {
      return null;
    }
    return avatar;
  }

  void _showSnack(String message, Color backgroundColor) {
    ScaffoldMessenger.of(_context()).showKubusSnackBar(
      SnackBar(content: Text(message), backgroundColor: backgroundColor),
    );
  }

  List<TextEditingController> get _textControllers => [
        controllers.username,
        controllers.displayName,
        controllers.bio,
        controllers.twitter,
        controllers.instagram,
        controllers.website,
        controllers.specialty,
        controllers.yearsActive,
      ];

  void dispose() {
    _detachProvider();
    _provider = null;
    if (_controllers != null) {
      for (final controller in _textControllers) {
        controller.dispose();
      }
    }
    _controllers = null;
  }
}
