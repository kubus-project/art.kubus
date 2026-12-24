import 'package:flutter/material.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../screens/settings/settings_check.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';

/// The "I am the creator" checkbox of the artwork create and edit forms.
///
/// With no [profileName] (guest, or a profile without a display name) the box
/// is disabled and says why. Ticking it is the caller's cue to fill the artist
/// field with the profile name and make it read-only.
class AuthoredBySelfToggle extends StatelessWidget {
  const AuthoredBySelfToggle({
    super.key,
    required this.value,
    required this.profileName,
    required this.onChanged,
    this.enabled = true,
    this.flat = false,
  });

  /// The creator's on/off row: words on the field's edge, the square at the
  /// end. The edit form still has its checkbox.
  final bool flat;

  final bool value;
  final String? profileName;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final available = (profileName ?? '').isNotEmpty;
    final interactive = available && enabled;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final helper = available
        ? l10n.artworkAuthoredBySelfHelper
        : l10n.artworkAuthoredBySelfUnavailable;
    if (flat) {
      return SettingsCheck(
        key: const Key('creator_self'),
        title: l10n.artworkAuthoredBySelfLabel,
        help: helper,
        value: value && available,
        onChanged: interactive ? onChanged : null,
      );
    }
    return Semantics(
      container: true,
      checked: value && available,
      enabled: interactive,
      label: l10n.artworkAuthoredBySelfLabel,
      hint: helper,
      excludeSemantics: true,
      onTap: interactive ? () => onChanged(!value) : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: KubusSizes.mediaControlTarget,
        ),
        child: InkWell(
          onTap: interactive ? () => onChanged(!value) : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeFocus(
                child: IgnorePointer(
                  child: Checkbox(
                    shape: const RoundedRectangleBorder(),
                    activeColor: colors.active,
                    checkColor: colors.ground,
                    value: value && available,
                    onChanged: interactive ? (_) {} : null,
                  ),
                ),
              ),
              const SizedBox(width: KubusSpacing.xs),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: KubusSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.artworkAuthoredBySelfLabel,
                        style: type.body,
                      ),
                      const SizedBox(height: KubusSpacing.xxs),
                      Text(
                        helper,
                        style: type.small,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
