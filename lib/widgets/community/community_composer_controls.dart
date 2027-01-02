import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../community/community_composer_media.dart';
import '../../l10n/app_localizations.dart';
import '../../models/community_subject.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_subject_provider.dart';
import '../../providers/community_session.dart';
import '../../utils/community_screen_utils.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_square_button.dart';
import 'community_subject_picker.dart';
import '../creator/flat/creator_fields.dart';

enum CommunityComposerCategorySelectorVariant {
  mobile,
  desktop,
}

class CommunityComposerCategoryOption {
  final String value;
  final String label;

  const CommunityComposerCategoryOption({
    required this.value,
    required this.label,
  });
}

/// A labelled square family field with the composer's code point counter.
class CommunityComposerTextField extends StatelessWidget {
  const CommunityComposerTextField({
    super.key,
    required this.label,
    this.hint = '',
    required this.controller,
    this.onChanged,
    this.enabled = true,
    this.maxLines = 5,
    this.counter,
  });

  final String label;

  /// Left out where it would only repeat the [label].
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final int maxLines;
  final Widget? counter;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CreatorTextBox(
            label: label,
            controller: controller,
            hint: hint,
            enabled: enabled,
            maxLines: maxLines,
            textInputAction: TextInputAction.newline,
            onChanged: onChanged,
          ),
          if (counter != null) counter!,
        ],
      );
}

/// Large text on a narrow screen: a "Remove" beside a name would break the
/// name into pieces, so it stands under it.
bool _stacksRemove(BuildContext context) =>
    MediaQuery.sizeOf(context).width <
    MediaQuery.textScalerOf(context).scale(300);

Widget _withRemove(BuildContext context, List<Widget> subject, Widget remove) =>
    _stacksRemove(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Row(children: subject), remove],
          )
        : Row(children: [...subject, remove]);

/// The subject linked to [draft]: one square picture, its name and kind, and a
/// words-only Remove action. Nothing is drawn while there is none.
class CommunityComposerSubjectControl extends StatelessWidget {
  const CommunityComposerSubjectControl({
    super.key,
    required this.draft,
    this.onRemove,
  });

  final CommunityPostDraft draft;
  final VoidCallback? onRemove;

  static CommunitySubjectPreview? _preview(
    CommunityPostDraft draft,
    CommunitySubjectProvider provider,
  ) {
    final subjectRef = communityDraftSubjectRef(draft);
    return resolveCommunityDraftSubjectPreview(
      draft: draft,
      providerPreview:
          subjectRef == null ? null : provider.previewFor(subjectRef),
    );
  }

  static Future<
      ({
        CommunitySubjectSelection? selection,
        CommunitySubjectProvider provider
      })> pick(
    BuildContext context,
    CommunityPostDraft draft,
    CommunityHubProvider hub,
  ) async {
    final fence = CommunitySessionFence(hub);
    final provider = context.read<CommunitySubjectProvider>();
    final selection = await CommunitySubjectPicker.pick(
      context,
      initialType: draft.subjectType,
      current: _preview(draft, provider),
    );
    return (
      selection: fence.isCurrent ? selection : null,
      provider: provider,
    );
  }

  @override
  Widget build(BuildContext context) {
    final linkStyle = KubusFamilyType.of(context)
        .link
        .copyWith(decoration: TextDecoration.underline);
    final preview = _preview(draft, context.read<CommunitySubjectProvider>());
    if (preview == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final kind = communitySubjectTypeLabel(l10n, preview.ref.normalizedType);
    // Further linked subjects the post carries besides the one drawn.
    final more = draft.subjects.length - 1;
    final picture = MediaUrlResolver.resolveDisplayUrl(preview.imageUrl);
    final noPicture = ColoredBox(
      color: KubusFamilyColors.of(context).offset,
      child: const Center(child: KubusIcon(KubusGlyph.nopicture, size: 24)),
    );

    return _withRemove(
      context,
      [
        SizedBox.square(
          dimension: 48,
          child: ClipRect(
            child: picture == null
                ? noPicture
                : Image.network(picture,
                    fit: BoxFit.cover, errorBuilder: (_, __, ___) => noPicture),
          ),
        ),
        const SizedBox(width: KubusSpace.s13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(preview.title, style: KubusFamilyType.of(context).body),
              Text(more > 0 ? '$kind +$more' : kind,
                  style: KubusFamilyType.of(context).small),
            ],
          ),
        ),
      ],
      TextButton(
        onPressed: onRemove,
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: EdgeInsets.zero,
        ),
        child: Text(l10n.commonRemove, style: linkStyle),
      ),
    );
  }
}

/// A blue, words-first action in the composer's one wrapping add block.
class CommunityComposerAddAction extends StatelessWidget {
  const CommunityComposerAddAction({
    super.key,
    required this.glyph,
    required this.label,
    required this.onPressed,
  });

  final KubusGlyph glyph;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        child: TextButton.icon(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: EdgeInsets.zero,
            alignment: AlignmentDirectional.centerStart,
          ),
          icon: KubusIcon(
            glyph,
            size: 20,
            color: KubusFamilyColors.of(context).active,
          ),
          label: Text(
            label,
            style: KubusFamilyType.of(context)
                .link
                .copyWith(decoration: TextDecoration.underline),
          ),
        ),
      );
}

/// Add photos or add video: unavailable while the media is being sent and once
/// the post holds all it can.
class CommunityComposerMediaAddAction extends StatelessWidget {
  const CommunityComposerMediaAddAction({
    super.key,
    required this.controller,
    required this.glyph,
    required this.label,
    required this.onPressed,
  });

  final CommunityComposerMediaController controller;
  final KubusGlyph glyph;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => CommunityComposerAddAction(
          glyph: glyph,
          label: label,
          onPressed:
              controller.isLocked || controller.isFull ? null : onPressed,
        ),
      );
}

/// Keeps every attachment action in one block below the post field.
class CommunityComposerAddActions extends StatelessWidget {
  const CommunityComposerAddActions({
    super.key,
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: KubusSpace.s13,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      );
}

/// The selected place row. The action that opens the picker lives in the
/// composer's shared add block.
class CommunityComposerLocationControl extends StatelessWidget {
  const CommunityComposerLocationControl({
    super.key,
    required this.removeLabel,
    required this.onRemove,
    this.locationName,
  });

  final String removeLabel;
  final VoidCallback? onRemove;
  final String? locationName;

  @override
  Widget build(BuildContext context) {
    final name = locationName;
    if (name == null || name.trim().isEmpty) return const SizedBox.shrink();
    final linkStyle = KubusFamilyType.of(context)
        .link
        .copyWith(decoration: TextDecoration.underline);
    return _withRemove(
      context,
      [
        const KubusIcon(KubusGlyph.locate, size: 24),
        const SizedBox(width: KubusSpace.s13),
        Expanded(child: Text(name, style: KubusFamilyType.of(context).body)),
      ],
      TextButton(
        onPressed: onRemove,
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
        ),
        child: Text(removeLabel, style: linkStyle),
      ),
    );
  }
}

class CommunityComposerGroupTarget extends StatelessWidget {
  const CommunityComposerGroupTarget({
    super.key,
    required this.label,
    required this.removeLabel,
    required this.onSelect,
    this.groupName,
    this.onRemove,
  });

  final String label;
  final String removeLabel;
  final VoidCallback onSelect;
  final String? groupName;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final linkStyle = KubusFamilyType.of(context)
        .link
        .copyWith(decoration: TextDecoration.underline);
    final name = groupName;
    if (name == null) {
      // The glyph takes its own line before a word would have to break.
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: onSelect,
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: EdgeInsets.zero,
          ),
          child: Wrap(
            spacing: KubusSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              KubusIcon(
                KubusGlyph.community,
                size: 20,
                color: KubusFamilyColors.of(context).active,
              ),
              Text(label, style: linkStyle),
            ],
          ),
        ),
      );
    }

    return Wrap(
      spacing: KubusSpace.s13,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const KubusIcon(KubusGlyph.community, size: 24),
        Text(name, style: KubusFamilyType.of(context).body),
        TextButton(
          onPressed: onRemove,
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
          ),
          child: Text(removeLabel, style: linkStyle),
        ),
      ],
    );
  }
}

class CommunityComposerSubmitAction extends StatelessWidget {
  const CommunityComposerSubmitAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.width,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final button = KubusSquareButton(
      key: const ValueKey<String>('community_composer_submit'),
      label: label,
      onPressed: onPressed,
      isLoading: isLoading,
    );
    final width = this.width;
    if (width == null) return SizedBox(width: double.infinity, child: button);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SizedBox(width: width, child: button),
    );
  }
}

List<CommunityComposerCategoryOption> buildCommunityComposerCategoryOptions({
  required AppLocalizations l10n,
  required CommunityComposerCategoryLabelVariant variant,
}) {
  return communityComposerCategorySpecs
      .map(
        (spec) => CommunityComposerCategoryOption(
          value: spec.value,
          label: communityComposerCategoryLabel(
            l10n,
            spec.key,
            variant: variant,
          ),
        ),
      )
      .toList(growable: false);
}

class CommunityComposerCategorySelector extends StatelessWidget {
  const CommunityComposerCategorySelector({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.variant,
    required this.onSelected,
  });

  final List<CommunityComposerCategoryOption> options;
  final String selectedValue;
  final CommunityComposerCategorySelectorVariant variant;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return CreatorChoice<String>(
      label: AppLocalizations.of(context)!.communityComposerKindLabel,
      options: [for (final option in options) (option.value, option.label)],
      selected: selectedValue,
      onSelected: onSelected,
      style: CreatorChoiceStyle.markerLayer,
      wide: variant == CommunityComposerCategorySelectorVariant.desktop,
    );
  }
}
