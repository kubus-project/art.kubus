import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/app_animations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_scroll_edges.dart';
import '../common/kubus_offset_block.dart';
import '../glass_components.dart';

/// Uses the post composer's existing question when text would be discarded.
Future<bool> confirmCommunityComposerLeave(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final discard = await showKubusDialog<bool>(
    context: context,
    builder: (context) => KubusAlertDialog(
      size: KubusDialogSize.compact,
      title: Text(l10n.communityComposerDiscardDraft),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.creatorKeepEditing),
        ),
        FilledButton(
          style: kubusDestructiveStyle(context),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.artworkCreatorDiscard),
        ),
      ],
    ),
  );
  return discard == true;
}

class CommunityComposerHeaderBar extends StatelessWidget {
  const CommunityComposerHeaderBar({
    super.key,
    required this.title,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(24, 0, 24, 12),
  });

  final Widget title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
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
                Flexible(
                  child: DefaultTextStyle(
                    // The family's letters; a bare TextStyle would fall
                    // back to the platform's.
                    style: KubusFamilyType.of(context).heading,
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
    this.width,
    this.bodyPadding = const EdgeInsets.fromLTRB(24, 0, 24, 0),
    this.footerPadding = const EdgeInsets.fromLTRB(24, 0, 24, 24),
  });

  final Widget header;
  final Widget body;
  final Widget? footer;
  final double? width;
  final EdgeInsetsGeometry bodyPadding;
  final EdgeInsetsGeometry footerPadding;

  @override
  Widget build(BuildContext context) {
    // As tall as what it holds, up to a limit past which the body scrolls.
    return Container(
      width: width,
      constraints: const BoxConstraints(maxHeight: 800),
      child: KubusOffsetBlock(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            Flexible(
              child: KubusScrollEdges(
                child: SingleChildScrollView(
                  padding: bodyPadding,
                  child: body,
                ),
              ),
            ),
            if (footer != null)
              Padding(
                padding: footerPadding,
                child: footer!,
              ),
          ],
        ),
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
    this.action,
    this.category,
    this.target,
    this.metadata,
    this.attachments,
    this.media,
    this.failure,
  });

  final Widget textField;

  /// Null where the surface holds it in its footer.
  final Widget? action;
  final Widget? category;
  final Widget? target;
  final Widget? metadata;
  final Widget? attachments;
  final Widget? media;
  final Widget? failure;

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
    add(category);
    add(metadata);
    add(failure);
    add(action);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < sections.length; index++) ...[
          if (index > 0) const SizedBox(height: KubusSpace.s21),
          sections[index],
        ],
      ],
    );
  }
}
