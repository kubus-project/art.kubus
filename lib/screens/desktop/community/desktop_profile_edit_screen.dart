import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';
import 'package:path/path.dart' as path;
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../../providers/app_mode_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../models/user.dart';
import '../../../models/user_profile.dart';
import '../../../services/account_cache_store.dart';
import '../../../services/account_identity.dart';
import '../../../services/contextual_auth_gate.dart';
import '../../../services/event_bus.dart';
import '../../../utils/profile_edit_error_messages.dart';
import '../../../utils/media_url_resolver.dart';
import '../../../utils/profile_edit_form_utils.dart';
import '../../../utils/profile_media_ref_utils.dart';
import '../desktop_shell_scope.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/app_mode_unavailable_state.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:art_kubus/widgets/profile/profile_edit_form_body.dart';
import 'package:art_kubus/widgets/profile/profile_edit_page.dart';
import 'package:art_kubus/widgets/profile/profile_cover_field.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/profile/profile_edit_avatar_preview.dart';
import 'package:art_kubus/screens/community/profile_cover_placement_screen.dart';
import '../../../widgets/common/kubus_account_watch.dart';
import '../../../widgets/common/kubus_stock_icon.dart';

/// Desktop profile edit screen - form layout with card sections
/// Clean organized layout for editing profile information
class ProfileEditScreen extends StatefulWidget implements KubusIslandAware {
  const ProfileEditScreen({super.key, this.isOnboarding = false, this.onSaved});

  final bool isOnboarding;
  final Future<void> Function()? onSaved;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final KubusFormSubmitState _submit = KubusFormSubmitState();
  final ScrollController _scrollController = ScrollController();

  /// Form-level message: validation summary or save failure.
  String? _formNotice;
  late TextEditingController _usernameController;
  late TextEditingController _displayNameController;
  late TextEditingController _bioController;
  late TextEditingController _twitterController;
  late TextEditingController _instagramController;
  late TextEditingController _websiteController;
  late final String _initialUsername;
  late final String _initialDisplayName;
  late final String _initialBio;
  late final Map<String, String> _initialSocial;
  late TextEditingController _specialtyController;
  late TextEditingController _yearsActiveController;
  late final List<String> _initialFieldOfWork;
  late final int? _initialYearsActive;

  String? _avatarUrl;
  String? _coverImageUrl;
  bool _isSavingProfile = false;
  int _profileSaveGeneration = 0;
  bool _isUploadingAvatar = false;
  bool _isUploadingCover = false;
  bool _avatarChanged = false;
  bool _coverChanged = false;
  Uint8List? _localAvatarBytes;
  Uint8List? _localCoverBytes;
  final ImagePicker _picker = ImagePicker();
  VoidCallback? _profileListener;
  ProfileProvider? _profileProvider;

  bool _privateProfile = false;
  bool _showActivityStatus = true;
  bool _shareLastVisitedLocation = false;
  bool _showCollection = true;
  bool _allowMessages = true;
  bool _isArtist = false;
  bool _isInstitution = false;

  /// Whose texts these are; a save after a switch would give them to another.
  late final String _accountId;

  /// The draft as the form opened, to know whether leaving loses anything.
  late final String _openedDraft;

  /// Saved, or the account left: the page may now close without asking.
  bool _leaving = false;

  bool get _isUploading => _isUploadingAvatar || _isUploadingCover;

  List<TextEditingController> get _textControllers => [
        _usernameController,
        _displayNameController,
        _bioController,
        _twitterController,
        _instagramController,
        _websiteController,
        _specialtyController,
        _yearsActiveController,
      ];

  /// What Save would send. Pictures are stored as soon as they are chosen.
  String _draft() => [
        for (final controller in _textControllers) controller.text,
        _privateProfile,
        _showActivityStatus,
        _shareLastVisitedLocation,
        _showCollection,
        _allowMessages,
      ].join('\u0000');

  /// Closes without saving anything, past the question about lost text.
  Future<void> _closeUnsaved() async {
    setState(() => _leaving = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    popDesktopShellAware(context);
  }

  @override
  void initState() {
    super.initState();

    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    _profileProvider = profileProvider;
    final profile = profileProvider.currentUser;

    final initialUsername = (profile?.username ?? '').toString().replaceFirst(
          RegExp(r'^@+'),
          '',
        );
    _initialUsername = initialUsername.trim();
    _initialDisplayName = (profile?.displayName ?? '').trim();
    _initialBio = (profile?.bio ?? '').trim();
    _usernameController = TextEditingController(text: initialUsername);
    _displayNameController = TextEditingController(
      text: profile?.displayName ?? '',
    );
    _bioController = TextEditingController(text: profile?.bio ?? '');

    final social = profile?.social ?? <String, String>{};
    _twitterController = TextEditingController(text: social['twitter'] ?? '');
    _instagramController = TextEditingController(
      text: social['instagram'] ?? '',
    );
    _websiteController = TextEditingController(text: social['website'] ?? '');
    _initialSocial = Map<String, String>.unmodifiable(social);
    _avatarUrl = _editableAvatarRef(profile?.avatar);
    _coverImageUrl = MediaUrlResolver.resolve(profile?.coverImage);

    final artistInfo = profile?.artistInfo;
    _initialFieldOfWork = (artistInfo?.specialty ?? const <String>[])
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    _initialYearsActive =
        (artistInfo?.yearsActive ?? 0) > 0 ? artistInfo!.yearsActive : null;
    _specialtyController = TextEditingController(
      text: artistInfo?.specialty.join(', ') ?? '',
    );
    _yearsActiveController = TextEditingController(
      text: ProfileEditFormUtils.yearsActiveText(artistInfo?.yearsActive),
    );

    final prefs = profile?.preferences ?? profileProvider.preferences;
    _privateProfile = prefs.isPrivate;
    _showActivityStatus = prefs.showActivityStatus;
    // A hidden status never shares a place.
    _shareLastVisitedLocation =
        prefs.showActivityStatus && prefs.shareLastVisitedLocation;
    _showCollection = prefs.showCollection;
    _allowMessages = prefs.allowMessages;

    _isArtist = profile?.isArtist ?? false;
    _isInstitution = profile?.isInstitution ?? false;

    // Server-confirmed account verification can also grant these roles.
    try {
      final verification = Provider.of<AccountVerificationProvider>(
        context,
        listen: false,
      );
      if (verification.isArtist) _isArtist = true;
      if (verification.hasInstitutionAccess) _isInstitution = true;
    } catch (_) {}

    _profileListener = () {
      if (!mounted) return;
      _syncMediaFromProvider(profileProvider.currentUser);
    };
    profileProvider.addListener(_profileListener!);
    _accountId = AccountIdentity.accountKey;
    _openedDraft = _draft();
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

  void _syncMediaFromProvider(UserProfile? profile) {
    final nextAvatar = _editableAvatarRef(profile?.avatar);
    final nextCoverDisplay = MediaUrlResolver.resolve(profile?.coverImage);

    setState(() {
      if (!_isUploadingAvatar && !_avatarChanged) {
        _avatarUrl = nextAvatar;
      }

      if (!_isUploadingCover && !_coverChanged) {
        _coverImageUrl = nextCoverDisplay;
      }
    });
  }

  @visibleForTesting
  String? get debugAvatarUrl => _avatarUrl;

  @visibleForTesting
  String? get debugCoverImageUrl => _coverImageUrl;

  @visibleForTesting
  bool get debugIsUploadingAvatar => _isUploadingAvatar;

  @visibleForTesting
  bool get debugIsUploadingCover => _isUploadingCover;

  @visibleForTesting
  bool get debugIsSavingProfile => _isSavingProfile;

  @visibleForTesting
  bool get debugAvatarChanged => _avatarChanged;

  @visibleForTesting
  bool get debugCoverChanged => _coverChanged;

  @visibleForTesting
  bool get debugHasLocalAvatarBytes => _localAvatarBytes != null;

  @visibleForTesting
  bool get debugHasLocalCoverBytes => _localCoverBytes != null;

  @visibleForTesting
  void debugSetMediaSyncState({
    bool? isUploadingAvatar,
    bool? isUploadingCover,
    bool? avatarChanged,
    bool? coverChanged,
  }) {
    setState(() {
      _isUploadingAvatar = isUploadingAvatar ?? _isUploadingAvatar;
      _isUploadingCover = isUploadingCover ?? _isUploadingCover;
      _avatarChanged = avatarChanged ?? _avatarChanged;
      _coverChanged = coverChanged ?? _coverChanged;
    });
  }

  @visibleForTesting
  Future<void> debugUploadAvatarBytesForTesting({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) {
    return _uploadAvatarBytes(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );
  }

  @visibleForTesting
  Future<void> debugUploadCoverBytesForTesting({
    required Uint8List bytes,
    required String fileName,
  }) async {
    await _uploadCoverBytes(bytes: bytes, fileName: fileName);
  }

  @visibleForTesting
  Future<void> debugSaveProfileForTesting() => _saveProfile();

  @override
  void dispose() {
    _scrollController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    _bioController.dispose();
    _twitterController.dispose();
    _instagramController.dispose();
    _websiteController.dispose();
    _specialtyController.dispose();
    _yearsActiveController.dispose();
    if (_profileListener != null) {
      _profileProvider?.removeListener(_profileListener!);
      _profileListener = null;
    }
    _profileProvider = null;
    super.dispose();
  }

  void _onPrivacyChanged(ProfilePrivacyField field, bool value) {
    setState(() {
      switch (field) {
        case ProfilePrivacyField.privateProfile:
          _privateProfile = value;
        case ProfilePrivacyField.showActivityStatus:
          _showActivityStatus = value;
          if (!value) _shareLastVisitedLocation = false;
        case ProfilePrivacyField.shareLastVisitedLocation:
          _shareLastVisitedLocation = value;
        case ProfilePrivacyField.showCollection:
          _showCollection = value;
        case ProfilePrivacyField.allowMessages:
          _allowMessages = value;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final appModeProvider = context.watch<AppModeProvider?>();
    final isIpfsFallbackMode = appModeProvider?.isIpfsFallbackMode ?? false;
    final hasCover = _localCoverBytes != null ||
        (_coverImageUrl != null && _coverImageUrl!.isNotEmpty);
    final hasAvatar = _localAvatarBytes != null ||
        (_avatarUrl != null && _avatarUrl!.isNotEmpty);
    final ImageProvider? coverImage = _localCoverBytes != null
        ? MemoryImage(_localCoverBytes!)
        : (hasCover ? NetworkImage(_coverImageUrl!) : null);

    final page = ProfileEditPage(
      controller: _scrollController,
      isUploading: _isUploading,
      isSaving: _isSavingProfile,
      onBack: () => popDesktopShellAware(context),
      onSave: _saveProfile,
      onCancel: () => popDesktopShellAware(context),
      unavailable: isIpfsFallbackMode
          ? SizedBox(
              height: 377,
              child: AppModeUnavailableState(
                featureLabel: l10n.profileEditTitle,
                title: l10n.stateUnsupportedTitle,
                icon: Icons.person_outline,
              ),
            )
          : null,
      form: Form(
        key: _formKey,
        autovalidateMode: _submit.autovalidateMode,
        child: ProfileEditFormBody(
          isSaving: _isSavingProfile,
          switchKeyPrefix: 'desktop_profile_edit_privacy_',
          formNotice: _formNotice,
          controllers: ProfileEditControllers(
            username: _usernameController,
            displayName: _displayNameController,
            bio: _bioController,
            twitter: _twitterController,
            instagram: _instagramController,
            website: _websiteController,
            specialty: _specialtyController,
            yearsActive: _yearsActiveController,
          ),
          isArtist: _isArtist,
          isInstitution: _isInstitution,
          privacy: ProfilePrivacyDraft(
            privateProfile: _privateProfile,
            showActivityStatus: _showActivityStatus,
            shareLastVisitedLocation: _shareLastVisitedLocation,
            showCollection: _showCollection,
            allowMessages: _allowMessages,
          ),
          onPrivacyChanged: _onPrivacyChanged,
          coverPreview: ProfileEditCoverPreview(
            isBusy: _isUploadingCover,
            image: coverImage,
            emptyField: ProfileCoverField(
              cover: ProfileCover.owner(
                _profileProvider?.currentUser,
                isArtist: _isArtist,
                isInstitution: _isInstitution,
              ),
            ),
          ),
          hasCover: hasCover,
          onPickCover: _pickCoverImage,
          isUploadingCover: _isUploadingCover,
          showCoverFieldWhenEmpty: true,
          avatarBuilder: (diameter) => ProfileEditAvatarPreview(
            profile: _profileProvider?.currentUser,
            isInstitution: _isInstitution,
            isArtist: _isArtist,
            diameter: diameter,
            url: _avatarUrl,
            localBytes: _localAvatarBytes,
          ),
          hasAvatar: hasAvatar,
          onPickAvatar: _pickAvatar,
          isUploadingAvatar: _isUploadingAvatar,
        ),
      ),
    );
    return ListenableBuilder(
      listenable: Listenable.merge(_textControllers),
      builder: (context, child) => CreatorUnsavedGuard(
        dirty: !_leaving && _draft() != _openedDraft,
        // Not once it is leaving, or a finished save could not close the page.
        busy: !_leaving && (_isSavingProfile || _isUploading),
        busyMessage: AppLocalizations.of(context)!.profileEditStillSaving,
        child: child!,
      ),
      child: page,
    );
  }

  Future<void> _handleSaveSuccess() async {
    if (widget.isOnboarding) {
      Navigator.of(context).pushReplacementNamed('/main');
      return;
    }

    final onSaved = widget.onSaved;
    if (onSaved != null) {
      try {
        await onSaved();
      } catch (e) {
        debugPrint(
          'DesktopProfileEditScreen._handleSaveSuccess onSaved failed: $e',
        );
      }
      // The shell asks the page before it closes it: let it rebuild first.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      popDesktopShellAware(context);
      return;
    }

    Navigator.pop(context, true);
  }

  // Helper methods for avatar and cover image
  Future<void> _pickAvatar() async {
    if (_isSavingProfile) return;
    final generation = _profileSaveGeneration;
    final l10n = AppLocalizations.of(context)!;
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );

      if (image != null &&
          mounted &&
          generation == _profileSaveGeneration &&
          !_isSavingProfile) {
        final bytes = await image.readAsBytes();
        if (!mounted ||
            generation != _profileSaveGeneration ||
            _isSavingProfile) {
          return;
        }
        final fileName =
            (image.name.isNotEmpty) ? image.name : path.basename(image.path);
        await _uploadAvatarBytes(
          bytes: bytes,
          fileName: fileName,
          mimeType: image.mimeType,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.profileEditPickImageFailedToast),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _uploadAvatarBytes({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    final accountScope = AccountCacheScope.capture();
    bool accountIsCurrent() =>
        mounted &&
        AccountIdentity.accountKey == _accountId &&
        accountScope.isCurrent;
    if (!mounted || !accountIsCurrent()) return;
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final messenger = ScaffoldMessenger.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    setState(() {
      _localAvatarBytes = bytes;
      _isUploadingAvatar = true;
    });

    var succeeded = false;
    try {
      // Any authenticated session (wallet or email/Google) may upload; the
      // backend derives the owner from the token, so the wallet is optional.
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

      if (!mounted || !accountIsCurrent()) return;

      final uploadedRef = await profileProvider.uploadAvatarBytes(
        fileBytes: bytes,
        fileName: fileName,
        walletAddress: wallet,
        mimeType: mimeType,
      );
      if (!mounted || !accountIsCurrent()) return;

      final persistableAvatar = _toPersistableAvatarRef(uploadedRef);
      if (persistableAvatar == null || persistableAvatar.isEmpty) {
        throw Exception('Failed to get uploaded avatar ref');
      }

      if (!mounted || !accountIsCurrent()) return;
      _avatarChanged = true;

      if (!mounted || !accountIsCurrent()) return;
      final saved = await profileProvider.saveProfile(
        walletAddress: wallet,
        avatar: persistableAvatar,
        reloadStats: false,
      );
      if (!mounted || !accountIsCurrent()) return;
      if (!saved) {
        throw profileProvider.lastSaveFailure ??
            Exception(profileProvider.error ?? 'Avatar save failed');
      }

      succeeded = true;
      if (!mounted) return;
      setState(() {
        _avatarUrl = persistableAvatar;
        _localAvatarBytes = null;
        _avatarChanged = false;
      });

      // Email/Google sessions have no wallet, so reload the authenticated account.
      unawaited(
        wallet.isEmpty
            ? profileProvider.loadAuthenticatedProfile().catchError((_) {})
            : profileProvider.loadProfile(wallet),
      );
      if (kDebugMode) {
        final displayAvatarUrl =
            MediaUrlResolver.resolve(persistableAvatar) ?? persistableAvatar;
        final uri = Uri.tryParse(displayAvatarUrl);
        messenger.showKubusSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Row(
              children: [
                Expanded(
                  child: Text(
                    displayAvatarUrl,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const KubusStockIcon(Icons.copy, size: 20),
                  onPressed: () async {
                    final activeMessenger = ScaffoldMessenger.of(context);
                    await Clipboard.setData(
                      ClipboardData(text: displayAvatarUrl),
                    );
                    if (!mounted) return;
                    activeMessenger.showKubusSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.profileEditAvatarCopiedToClipboardToast,
                        ),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                ),
              ],
            ),
            action: uri != null
                ? SnackBarAction(
                    label: l10n.commonOpen,
                    onPressed: () async {
                      try {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      } catch (_) {}
                    },
                  )
                : null,
          ),
        );
      }

      if (!mounted || !accountIsCurrent()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.profileEditAvatarUploadedSavedToast),
          backgroundColor: colorScheme.primary,
          duration: const Duration(seconds: 2),
        ),
      );
    } on TimeoutException catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('DesktopProfileEditScreen: avatar upload timed out: $e');
        debugPrint('$stackTrace');
      }
      if (!mounted || !accountIsCurrent()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.profileEditAvatarUploadTimeoutToast),
          backgroundColor: colorScheme.error,
        ),
      );
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('DesktopProfileEditScreen: avatar upload failed: $e');
        debugPrint('$stackTrace');
      }
      if (!mounted || !accountIsCurrent()) return;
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

      final debug = profileProvider.lastUploadDebug;
      if (kDebugMode && debug != null) {
        final pretty = const JsonEncoder.withIndent('  ').convert(debug);
        showKubusDialog<void>(
          context: context,
          builder: (context) => KubusAlertDialog(
            size: KubusDialogSize.compact,
            title: Text(l10n.profileEditUploadDebugInfoTitle),
            content: SingleChildScrollView(child: SelectableText(pretty)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.commonClose),
              ),
              FilledButton(
                onPressed: () async {
                  final activeMessenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: pretty));
                  if (!context.mounted) return;
                  closeKubusRoute(context);
                  activeMessenger.showKubusSnackBar(
                    SnackBar(
                      content: Text(l10n.profileEditUploadDebugInfoCopiedToast),
                    ),
                  );
                },
                child: Text(l10n.commonCopy),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingAvatar = false;
          if (!succeeded) {
            _avatarChanged = false;
            _localAvatarBytes = null;
          }
        });
      }
    }
  }

  Future<void> _pickCoverImage() async {
    if (_isSavingProfile) return;
    final generation = _profileSaveGeneration;
    final accountScope = AccountCacheScope.capture();
    bool accountIsCurrent() =>
        mounted &&
        AccountIdentity.accountKey == _accountId &&
        accountScope.isCurrent;
    final l10n = AppLocalizations.of(context)!;
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
      );
      if (!mounted ||
          !accountIsCurrent() ||
          generation != _profileSaveGeneration ||
          _isSavingProfile) {
        return;
      }

      if (image != null) {
        final bytes = await image.readAsBytes();
        if (!mounted ||
            !accountIsCurrent() ||
            generation != _profileSaveGeneration ||
            _isSavingProfile) {
          return;
        }
        final fileName =
            (image.name.isNotEmpty) ? image.name : path.basename(image.path);
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (context) => ProfileCoverPlacementScreen(
              bytes: bytes,
              fileName: fileName,
              portraitBuilder: (size) => ProfileEditAvatarPreview(
                profile: _profileProvider?.currentUser,
                isArtist: _isArtist,
                isInstitution: _isInstitution,
                diameter: size,
                url: _avatarUrl,
                localBytes: _localAvatarBytes,
                margin: 2,
              ),
              portraitHasPhoto: (_localAvatarBytes?.isNotEmpty ?? false) ||
                  (_avatarUrl?.trim().isNotEmpty ?? false),
              onUseCover: (croppedBytes, croppedName, routeIsCurrent) async {
                if (!accountIsCurrent() ||
                    !routeIsCurrent() ||
                    generation != _profileSaveGeneration ||
                    _isSavingProfile) {
                  return false;
                }
                return _uploadCoverBytes(
                  bytes: croppedBytes,
                  fileName: croppedName,
                  routeIsCurrent: routeIsCurrent,
                );
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted || !accountIsCurrent()) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.profileEditPickImageFailedToast),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<bool> _uploadCoverBytes({
    required Uint8List bytes,
    required String fileName,
    bool Function()? routeIsCurrent,
  }) async {
    final accountScope = AccountCacheScope.capture();
    bool mayContinue() =>
        mounted &&
        AccountIdentity.accountKey == _accountId &&
        accountScope.isCurrent &&
        (routeIsCurrent?.call() ?? true);

    if (!mayContinue()) return false;
    final l10n = AppLocalizations.of(context)!;
    final profileProvider = Provider.of<ProfileProvider>(
      context,
      listen: false,
    );
    final messenger = ScaffoldMessenger.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    setState(() {
      _localCoverBytes = bytes;
      _isUploadingCover = true;
    });

    var succeeded = false;
    try {
      // Any signed-in account may change its cover (wallet or email/Google):
      // the backend takes the owner from the session, so the wallet is
      // optional, exactly as for the avatar.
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

      final persistableCover = _toPersistableCoverRef(uploadedRef);
      if (persistableCover == null || persistableCover.isEmpty) {
        throw Exception('Failed to normalize uploaded cover ref');
      }

      if (!mayContinue()) return false;
      _coverChanged = true;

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
      succeeded = true;
      setState(() {
        _coverImageUrl = persistableCover;
        _localCoverBytes = null;
        _coverChanged = false;
      });
      // Email/Google sessions have no wallet: reload the authenticated account.
      unawaited(
        wallet.isEmpty
            ? profileProvider.loadAuthenticatedProfile().catchError((_) {})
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
        debugPrint('DesktopProfileEditScreen: cover upload timed out: $e');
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
        debugPrint('DesktopProfileEditScreen: cover upload failed: $e');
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
      if (mounted) {
        setState(() {
          _isUploadingCover = false;
          if (!succeeded) {
            _coverChanged = false;
            _localCoverBytes = null;
          }
        });
      }
    }
  }

  void _showFormNotice(String? message) {
    setState(() => _formNotice = message);
    if (message != null && _scrollController.hasClients) {
      unawaited(
        _scrollController.animateTo(
          0,
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  Future<void> _saveProfile() async {
    // Both Saves come here; a second press while one runs does nothing.
    // A picture still on its way would land after this save, or after the page
    // closed, where a failure stays silent.
    if (_isSavingProfile || _isUploading) return;
    final accountEpoch = AccountIdentity.accountEpoch;
    final currentAccount = AccountIdentity.accountKey;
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
        mounted &&
        AccountIdentity.accountEpoch == accountEpoch &&
        AccountIdentity.accountKey == _accountId &&
        accountScope.isCurrent;
    if (!_submit.validate(_formKey)) {
      setState(() => _formNotice = l10n.formFixHighlightedFields);
      // After the error texts have taken their room.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ProfileEditPage.showFirstError(_formKey.currentContext);
      });
      return;
    }

    setState(() {
      _profileSaveGeneration++;
      _isSavingProfile = true;
      _formNotice = null;
    });

    try {
      final profileProvider = Provider.of<ProfileProvider>(
        context,
        listen: false,
      );
      final wallet = profileProvider.currentUser?.walletAddress;

      if (wallet == null) {
        throw Exception('No wallet connected');
      }

      if (!mounted || !canContinue()) return;
      final privacySaved = await profileProvider.updatePreferences(
        privateProfile: _privateProfile,
        showActivityStatus: _showActivityStatus,
        shareLastVisitedLocation: _shareLastVisitedLocation,
        showCollection: _showCollection,
        allowMessages: _allowMessages,
        rollbackOnFailure: true,
      );
      if (!mounted || !canContinue()) return;
      if (!privacySaved && mounted) {
        setState(() => _privateProfile = profileProvider.preferences.isPrivate);
      }

      if (!mounted || !canContinue()) return;

      final nextUsername = _usernameController.text.trim();
      final nextDisplayName = _displayNameController.text.trim();
      final nextBio = _bioController.text.trim();
      final nextSocial = <String, String>{};
      final twitter = _twitterController.text.trim();
      final instagram = _instagramController.text.trim();
      final website = ProfileEditFormUtils.normalizeWebsiteForSave(
        _websiteController.text,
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
      final nextFieldOfWork = ProfileEditFormUtils.fieldOfWorkForSave(
        _specialtyController.text,
      );
      final nextYearsActive = ProfileEditFormUtils.yearsActiveForSave(
        _yearsActiveController.text,
        _initialYearsActive,
      );

      if (!mounted || !canContinue()) return;
      final success = await profileProvider.saveProfile(
        walletAddress: wallet,
        username: nextUsername == _initialUsername ? null : nextUsername,
        displayName:
            nextDisplayName == _initialDisplayName ? null : nextDisplayName,
        bio: nextBio == _initialBio ? null : nextBio,
        avatar: _avatarChanged ? _toPersistableAvatarRef(_avatarUrl) : null,
        coverImage:
            _coverChanged ? _toPersistableCoverRef(_coverImageUrl) : null,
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

      if (!mounted || !canContinue()) return;

      if (success) {
        setState(() => _leaving = true);
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(
              privacySaved
                  ? l10n.profileEditProfileUpdatedToast
                  : l10n.profileEditPrivacySaveFailedToast,
            ),
            backgroundColor: Theme.of(context).colorScheme.primary,
          ),
        );

        try {
          final uprof = profileProvider.currentUser;
          if (uprof != null) {
            final User updatedUser = ProfileEditPage.updatedUser(uprof);
            try {
              EventBus().emitProfileUpdated(updatedUser);
            } catch (_) {}
          }
        } catch (_) {}

        await _handleSaveSuccess();
      } else {
        throw Exception(profileProvider.error ?? l10n.commonActionFailedToast);
      }
    } catch (e) {
      if (!mounted || !canContinue()) return;
      final failure = Provider.of<ProfileProvider>(
        context,
        listen: false,
      ).lastSaveFailure;
      final errorText = e.toString().contains('Profile save timed out')
          ? l10n.profileEditSaveTimeoutToast
          : profileEditSaveErrorMessage(l10n, failure);
      if (kDebugMode) {
        debugPrint('DesktopProfileEditScreen: profile save failed: $e');
      }
      // Save failures stay on the form (inline, announced).
      _showFormNotice(errorText);
    } finally {
      if (mounted) {
        setState(() => _isSavingProfile = false);
      }
    }
  }

  // Local helper wrappers to keep the older private helper API used in this
  // screen. These delegate to the shared ProfileMediaRefUtils implementation.
  String? _toPersistableAvatarRef(String? value) =>
      ProfileMediaRefUtils.toPersistableAvatarRef(value);

  String? _toPersistableCoverRef(String? value) =>
      ProfileMediaRefUtils.toPersistableCoverRef(value);
}
