import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/app_animations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../glass_components.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_dropdown.dart';
import '../common/kubus_icon.dart';
import '../common/subject_options_sheet.dart';
import '../forms/kubus_form.dart';
import '../common/kubus_cached_image.dart';

/// Shared building blocks for all creator / editor / manager screens.
///
/// Every creator screen should use these widgets to ensure visual consistency
/// across Artwork Creator, Exhibition Creator, Event Creator, Collection
/// Creator, Marker Editor, and their respective managers.

// ---------------------------------------------------------------------------
// CreatorSection
// ---------------------------------------------------------------------------

/// A labelled glass panel that groups related form fields.
///
/// ```dart
/// CreatorSection(
///   title: 'Basics',
///   children: [
///     TextFormField(...),
///     CreatorFieldSpacing(),
///     TextFormField(...),
///   ],
/// )
/// ```
class CreatorSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const CreatorSection({
    super.key,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: KubusSpacing.xs,
            bottom: KubusSpacing.sm,
          ),
          child: Text(
            title,
            style: KubusTextStyles.detailSectionTitle.copyWith(
              color: scheme.onSurface,
            ),
          ),
        ),
        LiquidGlassPanel(
          padding: const EdgeInsets.all(KubusSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// CreatorFieldSpacing
// ---------------------------------------------------------------------------

/// Standard vertical spacing between form fields inside a [CreatorSection].
class CreatorFieldSpacing extends StatelessWidget {
  const CreatorFieldSpacing({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(height: KubusSpacing.md);
}

// ---------------------------------------------------------------------------
// CreatorTextField
// ---------------------------------------------------------------------------

/// A unified text field with an above-label, consistent border radius,
/// fill color, and focus highlight. Wraps [TextFormField] without
/// replacing any controllers or validation logic.
class CreatorTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final int? minLines;
  final int maxLines;
  final int? maxLength;
  final EdgeInsets scrollPadding;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  const CreatorTextField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.scrollPadding = const EdgeInsets.all(20.0),
    this.validator,
    this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    return KubusFieldFrame(
      label: label,
      enabled: enabled,
      child: TextFormField(
        controller: controller,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.newline,
        scrollPadding: scrollPadding,
        validator: validator,
        onChanged: onChanged,
        enabled: enabled,
        style: kubusFieldTextStyle(context, enabled: enabled),
        cursorColor: roles.focus,
        decoration: kubusFieldDecoration(
          context,
          hintText: hint,
          enabled: enabled,
        ),
      ),
    );
  }
}

class CreatorDescriptionTextField extends StatelessWidget {
  static const int maxDescriptionLength = 10000;

  final TextEditingController? controller;
  final String label;
  final String? hint;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final int? maxLength;

  const CreatorDescriptionTextField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.validator,
    this.onChanged,
    this.enabled = true,
    this.maxLength = maxDescriptionLength,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;
    return CreatorTextField(
      controller: controller,
      label: label,
      hint: hint,
      minLines: 4,
      maxLines: isDesktop ? 14 : 10,
      maxLength: maxLength,
      scrollPadding: const EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: 120,
      ),
      validator: validator,
      onChanged: onChanged,
      enabled: enabled,
    );
  }
}

/// Icon button trigger that opens the canonical subject-options sheet.
class CreatorSubjectActionsButton extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<SubjectOptionsAction> actions;
  final String? tooltip;

  const CreatorSubjectActionsButton({
    super.key,
    required this.title,
    required this.actions,
    this.subtitle,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      tooltip: tooltip ?? l10n.commonActions,
      icon: const KubusIcon(KubusGlyph.more),
      onPressed: () => showSubjectOptionsSheet(
        context: context,
        title: title,
        subtitle: subtitle,
        actions: actions,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CreatorDropdown
// ---------------------------------------------------------------------------

/// A unified dropdown with above-label and the same glass-consistent styling
/// as [CreatorTextField].
class CreatorDropdown<T> extends StatefulWidget {
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  const CreatorDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  State<CreatorDropdown<T>> createState() => _CreatorDropdownState<T>();
}

class _CreatorDropdownState<T> extends State<CreatorDropdown<T>> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final animationTheme = context.animationTheme;
    final enabled = widget.enabled;
    final showFocus = _focused && enabled;

    return KubusFieldFrame(
      label: widget.label,
      enabled: enabled,
      child: Focus(
        skipTraversal: true,
        onFocusChange: (value) {
          if (_focused != value) setState(() => _focused = value);
        },
        child: AnimatedContainer(
          duration: animationTheme.short,
          curve: animationTheme.defaultCurve,
          padding: const EdgeInsets.symmetric(
            horizontal: KubusSpacing.sm + KubusSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: enabled ? roles.surface : roles.ground,
            borderRadius: BorderRadius.circular(KubusRadius.control),
            border: Border.all(
              color: showFocus
                  ? roles.focus
                  : (enabled ? roles.rule : roles.rule.withValues(alpha: 0.5)),
              width: showFocus ? 2 : 1,
            ),
          ),
          child: KubusDropdown<T>(
            value: widget.value,
            focusColor: Colors.transparent,
            style: kubusFieldTextStyle(context, enabled: enabled),
            items: widget.items,
            onChanged: enabled ? widget.onChanged : null,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CreatorSwitchTile
// ---------------------------------------------------------------------------

/// A toggle tile with title, optional subtitle and consistent styling.
class CreatorSwitchTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const CreatorSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    this.onChanged,
  });

  // PRODUCT v5 switches use the family active role. The row is flat (no
  // tinted tile).
  @override
  Widget build(BuildContext context) {
    return KubusFormSwitchRow(
      title: title,
      description: subtitle,
      value: value,
      onChanged: onChanged,
    );
  }
}

// ---------------------------------------------------------------------------
// CreatorCoverImagePicker
// ---------------------------------------------------------------------------

/// A cover-image upload section with pick / remove buttons and preview.
///
/// The caller owns the bytes + file name state and provides callbacks.
class CreatorCoverImagePicker extends StatelessWidget {
  final Uint8List? imageBytes;

  /// Existing remote image shown when no new bytes have been picked yet
  /// (e.g. editing an entity whose cover/icon is already uploaded).
  final String? imageUrl;
  final String uploadLabel;
  final String changeLabel;
  final String removeTooltip;
  final VoidCallback onPick;
  final VoidCallback? onRemove;
  final bool enabled;

  const CreatorCoverImagePicker({
    super.key,
    required this.imageBytes,
    this.imageUrl,
    required this.uploadLabel,
    required this.changeLabel,
    required this.removeTooltip,
    required this.onPick,
    this.onRemove,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final hasImage =
        imageBytes != null || (imageUrl?.trim().isNotEmpty ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasImage) ...[
          SizedBox(
            height: 144,
            width: double.infinity,
            child: ColoredBox(
              color: colors.offset,
              child: imageBytes != null
                  ? Image.memory(
                      imageBytes!,
                      fit: BoxFit.cover,
                    )
                  : KubusCachedImage(
                      imageUrl: imageUrl,
                      placeholderBuilder: (_) => Center(
                        child: KubusIcon(
                          KubusGlyph.nopicture,
                          color: colors.secondary,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: KubusSpace.s8),
        ],
        // Words to press, under the picture they act on.
        Wrap(
          spacing: KubusSpace.s13,
          children: [
            KubusFlatLink(
              onPressed: enabled ? onPick : null,
              label: hasImage ? changeLabel : uploadLabel,
            ),
            if (hasImage)
              KubusFlatLink(
                onPressed: enabled ? onRemove : null,
                label: removeTooltip,
              ),
          ],
        ),
      ],
    );
  }
}
