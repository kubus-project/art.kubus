import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/profile/profile_edit_view.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';

class ProfileEditScreen extends StatelessWidget implements KubusIslandAware {
  const ProfileEditScreen({super.key});

  Future<void> _finishSave(BuildContext context) async {
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => ProfileEditView(
        exit: Navigator.maybePop,
        onSaved: _finishSave,
        switchKeyPrefix: 'profile_edit_privacy_',
        debugName: 'ProfileEditScreen',
      );
}
