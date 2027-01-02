import 'package:flutter/material.dart';
import '../desktop_shell_scope.dart';
import 'package:art_kubus/widgets/profile/profile_edit_view.dart';
import 'package:art_kubus/widgets/profile/profile_cover_field.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';

/// Desktop profile edit screen - form layout with card sections
/// Clean organized layout for editing profile information
class ProfileEditScreen extends StatelessWidget implements KubusIslandAware {
  const ProfileEditScreen({super.key, this.onSaved});

  final Future<void> Function()? onSaved;

  @override
  Widget build(BuildContext context) => ProfileEditView(
        exit: popDesktopShellAware,
        showCancel: true,
        onSaved: _handleSaveSuccess,
        switchKeyPrefix: 'desktop_profile_edit_privacy_',
        debugName: 'DesktopProfileEditScreen',
        emptyCoverBuilder: (editor) => ProfileCoverField(
          cover: ProfileCover.owner(
            editor.profileProvider?.currentUser,
            isArtist: editor.isArtist,
            isInstitution: editor.isInstitution,
          ),
        ),
      );

  Future<void> _handleSaveSuccess(BuildContext context) async {
    final onSaved = this.onSaved;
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
      if (!context.mounted) return;
      popDesktopShellAware(context);
      return;
    }

    Navigator.pop(context, true);
  }
}
