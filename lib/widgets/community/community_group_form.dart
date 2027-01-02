import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../forms/kubus_form.dart';
import '../kubus_button.dart';

/// Shared group creation fields and actions for phone and desktop surfaces.
class CommunityGroupForm extends StatelessWidget {
  const CommunityGroupForm({
    super.key,
    required this.name,
    required this.description,
    required this.creating,
    required this.isPublic,
    required this.onPublicChanged,
    required this.onSubmit,
  });

  /// The server refuses a shorter group name.
  static const int _minNameLength = 3;

  final TextEditingController name;
  final TextEditingController description;
  final bool creating;
  final bool isPublic;
  final ValueChanged<bool> onPublicChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    Widget field(
        String key, TextEditingController controller, String label, String hint,
        {bool multiline = false}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: type.smallStrong),
          const SizedBox(height: KubusSpace.s8),
          Semantics(
            label: label,
            textField: true,
            child: TextField(
              key: ValueKey(key),
              controller: controller,
              enabled: !creating,
              style: kubusFlatFieldTextStyle(context),
              decoration: kubusFlatFieldDecoration(context, hintText: hint),
              textCapitalization: TextCapitalization.sentences,
              textInputAction:
                  multiline ? TextInputAction.newline : TextInputAction.next,
              minLines: multiline ? 3 : 1,
              maxLines: multiline ? 5 : 1,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        field('community_group_name', name, l10n.communityCreateGroupNameLabel,
            l10n.communityCreateGroupNameHint),
        ListenableBuilder(
          listenable: name,
          builder: (context, _) {
            final length = name.text.trim().length;
            if (length == 0 || length >= _minNameLength) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: KubusSpace.s8),
              child: Text(l10n.communityCreateGroupNameMinLengthError,
                  style: type.small),
            );
          },
        ),
        const SizedBox(height: KubusSpace.s21),
        field(
            'community_group_description',
            description,
            l10n.communityCreateGroupDescriptionLabel,
            l10n.communityCreateGroupDescriptionHint,
            multiline: true),
        const SizedBox(height: KubusSpace.s21),
        KubusFormCheckboxRow(
          title: l10n.communityCreateGroupPublicLabel,
          description: isPublic
              ? l10n.communityCreateGroupPublicHint
              : l10n.communityCreateGroupPrivateHint,
          value: isPublic,
          onChanged: creating ? null : onPublicChanged,
        ),
        const SizedBox(height: KubusSpace.s34),
        ListenableBuilder(
          listenable: name,
          builder: (context, _) => KubusButton(
            form: true,
            onPressed: creating || name.text.trim().length < _minNameLength
                ? null
                : onSubmit,
            label: l10n.communityCreateGroupButton,
            isLoading: creating,
            isFullWidth: true,
          ),
        ),
      ],
    );
  }
}
