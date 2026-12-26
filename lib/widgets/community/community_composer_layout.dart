import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/app_animations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../glass_components.dart';
import '../kubus_button.dart';

/// Uses the post composer's existing question when text would be discarded.
Future<bool> confirmCommunityComposerLeave(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final discard = await showKubusDialog<bool>(
    context: context,
    builder: (context) => KubusAlertDialog(
      size: KubusDialogSize.compact,
      title: Text(l10n.communityComposerDiscardDraft),
      actions: [
        KubusButton(
          onPressed: () => Navigator.of(context).pop(false),
          label: l10n.commonCancel,
          variant: KubusButtonVariant.quiet,
        ),
        const SizedBox(width: KubusSpacing.sm),
        KubusButton(
          onPressed: () => Navigator.of(context).pop(true),
          label: l10n.commonContinue,
        ),
      ],
    ),
  );
  return discard == true;
}

class CommunityComposerHandle extends StatelessWidget {
  const CommunityComposerHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 5,
      margin: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

class CommunityComposerHeaderBar extends StatelessWidget {
  const CommunityComposerHeaderBar({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(24, 0, 24, 12),
    this.borderColor,
    this.titleStyle,
  });

  final Widget title;
  final Widget? leading;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = borderColor ?? scheme.outline.withValues(alpha: 0.1);

    return Container(
      padding: padding,
      decoration: borderColor == null
          ? null
          : BoxDecoration(
              border: Border(
                bottom: BorderSide(color: dividerColor),
              ),
            ),
      // A long title or large text puts the action on its own line.
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) leading!,
                if (leading != null) const SizedBox(width: 8),
                Flexible(
                  child: DefaultTextStyle(
                    // The family's letters; a bare TextStyle would fall
                    // back to the platform's.
                    style: titleStyle ?? KubusFamilyType.of(context).heading,
                    child: title,
                  ),
                ),
              ],
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class CommunityComposerSurface extends StatelessWidget {
  const CommunityComposerSurface({
    super.key,
    required this.header,
    required this.body,
    this.footer,
    this.showHandle = false,
    this.width,
    this.maxHeight,
    this.bodyPadding = const EdgeInsets.fromLTRB(24, 0, 24, 0),
    this.footerPadding = const EdgeInsets.fromLTRB(24, 0, 24, 24),
    this.backgroundColor,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(KubusRadius.xl),
    ),
    this.border,
    this.boxShadow,
    this.bodyScrolls = true,
  });

  final Widget header;
  final Widget body;
  final Widget? footer;
  final bool showHandle;
  final double? width;
  final double? maxHeight;
  final EdgeInsetsGeometry bodyPadding;
  final EdgeInsetsGeometry footerPadding;
  final Color? backgroundColor;
  final BorderRadiusGeometry borderRadius;
  final BoxBorder? border;
  final List<BoxShadow>? boxShadow;
  final bool bodyScrolls;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final decoration = BoxDecoration(
      color: backgroundColor ?? scheme.surface,
      borderRadius: borderRadius,
      border: border,
      boxShadow: boxShadow,
    );

    final bodyContent = bodyScrolls
        ? Expanded(
            child: SingleChildScrollView(
              padding: bodyPadding,
              child: body,
            ),
          )
        : Padding(
            padding: bodyPadding,
            child: body,
          );

    return Container(
      width: width,
      constraints:
          maxHeight == null ? null : BoxConstraints(maxHeight: maxHeight!),
      decoration: decoration,
      child: Column(
        mainAxisSize: bodyScrolls ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (showHandle) const CommunityComposerHandle(),
          header,
          bodyContent,
          if (footer != null)
            Padding(
              padding: footerPadding,
              child: footer!,
            ),
        ],
      ),
    );
  }
}

class CommunityComposerLocationSection extends StatelessWidget {
  const CommunityComposerLocationSection({
    super.key,
    required this.isAttached,
    required this.emptyChild,
    required this.attachedChild,
    required this.sectionKey,
    this.animationDuration,
  });

  final bool isAttached;
  final Widget emptyChild;
  final Widget attachedChild;
  final String sectionKey;
  final Duration? animationDuration;

  @override
  Widget build(BuildContext context) {
    final animationTheme = context.animationTheme;
    final effectiveDuration = animationDuration ?? animationTheme.medium;

    return AnimatedSwitcher(
      duration: effectiveDuration,
      switchInCurve: animationTheme.defaultCurve,
      switchOutCurve: animationTheme.fadeCurve,
      transitionBuilder: (child, animation) {
        final slideTween = Tween<Offset>(
          begin: const Offset(0, 0.05),
          end: Offset.zero,
        );
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: animationTheme.fadeCurve,
          ),
          child: SlideTransition(
            position: animation.drive(
              slideTween.chain(
                CurveTween(curve: animationTheme.defaultCurve),
              ),
            ),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey(sectionKey),
        child: isAttached ? attachedChild : emptyChild,
      ),
    );
  }
}

/// The ordered form body used wherever a post can be written. Hosts provide
/// their supported controls, while field order, spacing, failure and submit
/// placement stay the same.
class CommunityComposerFormBody extends StatelessWidget {
  const CommunityComposerFormBody({
    super.key,
    required this.textField,
    required this.action,
    this.category,
    this.target,
    this.metadata,
    this.attachments,
    this.media,
    this.afterText,
    this.failure,
    this.sectionSpacing = KubusSpace.s21,
  });

  final Widget textField;
  final Widget action;
  final Widget? category;
  final Widget? target;
  final Widget? metadata;
  final Widget? attachments;
  final Widget? media;
  final Widget? afterText;
  final Widget? failure;
  final double sectionSpacing;

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[];
    void add(Widget? section) {
      if (section != null) sections.add(section);
    }

    add(target);
    add(textField);
    // The tray brings its own gap, so an empty one leaves none behind.
    final media = this.media;
    add(media == null
        ? attachments
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [if (attachments != null) attachments!, media],
          ));
    add(afterText);
    add(category);
    add(metadata);
    add(failure);
    add(action);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < sections.length; index++) ...[
          if (index > 0) SizedBox(height: sectionSpacing),
          sections[index],
        ],
      ],
    );
  }
}
