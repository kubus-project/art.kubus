import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/app_mode_provider.dart';
import '../../providers/profile_provider.dart';
import '../../screens/community/profile_cover_placement_screen.dart';
import '../app_mode_unavailable_state.dart';
import '../creator/flat/unsaved_guard.dart';
import '../forms/kubus_form.dart';
import 'profile_edit_avatar_preview.dart';
import 'profile_edit_controller.dart';
import 'profile_edit_form_body.dart';
import 'profile_edit_page.dart';

/// The profile editor both shells open; they say how it closes and what
/// follows a save.
class ProfileEditView extends StatefulWidget {
  const ProfileEditView({
    super.key,
    required this.exit,
    required this.onSaved,
    required this.switchKeyPrefix,
    required this.debugName,
    this.showCancel = false,
    this.emptyCoverBuilder,
  });

  /// Leaves the editor the way its shell does.
  final void Function(BuildContext context) exit;
  final Future<void> Function(BuildContext context) onSaved;
  final String switchKeyPrefix;
  final String debugName;
  final bool showCancel;
  final Widget Function(ProfileEditController editor)? emptyCoverBuilder;

  @override
  State<ProfileEditView> createState() => _ProfileEditViewState();
}

class _ProfileEditViewState extends State<ProfileEditView> {
  final _formKey = GlobalKey<FormState>();
  final KubusFormSubmitState _submit = KubusFormSubmitState();
  final ScrollController _scrollController = ScrollController();
  late final ProfileEditController _editor;

  @override
  void initState() {
    super.initState();
    _editor = ProfileEditController(
      routeIsMounted: () => mounted,
      context: () => context,
      scrollController: _scrollController,
      validateForm: () => _submit.validate(_formKey),
      showFirstError: () =>
          ProfileEditPage.showFirstError(_formKey.currentContext),
      closeUnsaved: _closeUnsaved,
      onSaved: () => widget.onSaved(context),
      onChanged: () {
        if (mounted) setState(() {});
      },
      debugName: widget.debugName,
    )..bind(Provider.of<ProfileProvider>(context, listen: false));
  }

  @visibleForTesting
  ProfileEditController get debugControllerForTesting => _editor;

  /// Closes without saving anything, past the question about lost text.
  Future<void> _closeUnsaved() async {
    setState(() => _editor.leaving = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    widget.exit(context);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _editor.dispose();
    super.dispose();
  }

  Future<void> _pickCoverImage() async {
    final editor = _editor;
    final selection = await editor.pickCover();
    if (!mounted ||
        selection == null ||
        !editor.selectionIsCurrent(selection)) {
      return;
    }
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (context) => ProfileCoverPlacementScreen(
            bytes: selection.bytes,
            fileName: selection.fileName,
            portraitBuilder: (size) => ProfileEditAvatarPreview(
              profile: editor.profileProvider?.currentUser,
              isArtist: editor.isArtist,
              isInstitution: editor.isInstitution,
              diameter: size,
              url: editor.avatarUrl,
              localBytes: editor.localAvatarBytes,
              margin: 2,
            ),
            portraitHasPhoto: (editor.localAvatarBytes?.isNotEmpty ?? false) ||
                (editor.avatarUrl?.trim().isNotEmpty ?? false),
            onUseCover: (croppedBytes, croppedName, routeIsCurrent) async {
              if (!editor.selectionIsCurrent(selection) || !routeIsCurrent()) {
                return false;
              }
              return editor.uploadCoverBytes(
                bytes: croppedBytes,
                fileName: croppedName,
                routeIsCurrent: routeIsCurrent,
              );
            },
          ),
        ),
      );
    } catch (_) {
      if (editor.isAccountCurrent(selection.accountScope)) {
        editor.showPickerFailure();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editor = _editor;
    final l10n = AppLocalizations.of(context)!;
    final isIpfsFallbackMode =
        context.watch<AppModeProvider?>()?.isIpfsFallbackMode ?? false;
    final hasCover = editor.localCoverBytes != null ||
        (editor.coverImageUrl != null && editor.coverImageUrl!.isNotEmpty);
    final hasAvatar = editor.localAvatarBytes != null ||
        (editor.avatarUrl != null && editor.avatarUrl!.isNotEmpty);
    final ImageProvider? coverImage = editor.localCoverBytes != null
        ? MemoryImage(editor.localCoverBytes!)
        : (hasCover ? NetworkImage(editor.coverImageUrl!) : null);

    final page = ProfileEditPage(
      controller: _scrollController,
      isUploading: editor.isUploading,
      isSaving: editor.isSavingProfile,
      onBack: () => widget.exit(context),
      onCancel: widget.showCancel ? () => widget.exit(context) : null,
      onSave: editor.saveProfile,
      unavailable: isIpfsFallbackMode
          ? SizedBox(
              height: 377,
              child: AppModeUnavailableState(
                title: l10n.stateUnsupportedTitle,
              ),
            )
          : null,
      form: Form(
        key: _formKey,
        autovalidateMode: _submit.autovalidateMode,
        child: ProfileEditFormBody(
          isSaving: editor.isSavingProfile,
          switchKeyPrefix: widget.switchKeyPrefix,
          formNotice: editor.formNotice,
          controllers: editor.controllers,
          isArtist: editor.isArtist,
          isInstitution: editor.isInstitution,
          privacy: editor.privacy,
          onPrivacyChanged: editor.privacyChanged,
          coverPreview: ProfileEditCoverPreview(
            isBusy: editor.isUploadingCover,
            image: coverImage,
            emptyField: widget.emptyCoverBuilder?.call(editor),
          ),
          hasCover: hasCover,
          onPickCover: _pickCoverImage,
          isUploadingCover: editor.isUploadingCover,
          showCoverFieldWhenEmpty: widget.emptyCoverBuilder != null,
          avatarBuilder: (diameter) => ProfileEditAvatarPreview(
            profile: editor.profileProvider?.currentUser,
            isInstitution: editor.isInstitution,
            isArtist: editor.isArtist,
            diameter: diameter,
            url: editor.avatarUrl,
            localBytes: editor.localAvatarBytes,
          ),
          hasAvatar: hasAvatar,
          onPickAvatar: editor.pickAvatar,
          isUploadingAvatar: editor.isUploadingAvatar,
        ),
      ),
    );
    return ListenableBuilder(
      listenable: editor.textControllersListenable,
      builder: (context, child) => CreatorUnsavedGuard(
        dirty: !editor.leaving && editor.draft() != editor.openedDraft,
        // Not once it is leaving, or a finished save could not close the page.
        busy: !editor.leaving && (editor.isSavingProfile || editor.isUploading),
        busyMessage: l10n.profileEditStillSaving,
        child: child!,
      ),
      child: page,
    );
  }
}
