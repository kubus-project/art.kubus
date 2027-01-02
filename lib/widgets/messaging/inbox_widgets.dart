import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/kubus_date_format.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_empty_state.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../inline_loading.dart';

/// The room a selected row's ground takes beside its column.
const double _selectionBleed = KubusSpace.s8;

/// When the last message came, short enough to stand beside a name: the hour
/// today, the day in the last six days, the day and month this year, else the
/// date with its year. [now] is for tests.
String inboxTime(BuildContext context, DateTime at, {DateTime? now}) {
  final local = at.toLocal();
  final today = now ?? DateTime.now();
  final language = Localizations.localeOf(context).toLanguageTag();
  final days = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(local.year, local.month, local.day))
      .inDays;
  if (days == 0) return KubusDateFormat.clock(context, local);
  if (days > 0 && days < 7) return DateFormat.E(language).format(local);
  return (local.year == today.year
          ? KubusDateFormat.dMMM(language)
          : KubusDateFormat.dMMMy(language))
      .format(local);
}

/// The count of unread messages and the one way to a new one, under the high
/// end of the title.
class InboxHeadActions extends StatelessWidget {
  const InboxHeadActions({
    super.key,
    required this.unread,
    required this.onNewMessage,
  });

  final int unread;

  /// Null while a new conversation is being started.
  final VoidCallback? onNewMessage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    // As wide as it needs to be, so the title can set it against its high end;
    // large text puts the count over the plus instead of breaking a word.
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: KubusSpace.s8,
      children: [
        if (unread > 0)
          Text(
            l10n.messagesUnreadCount(unread),
            key: const Key('inbox_count'),
            textAlign: TextAlign.end,
            style: type.smallStrong.copyWith(color: colors.secondary),
          ),
        // The drawing of the plus stands on the content edge; its target
        // reaches past it.
        Transform.translate(
          offset: const Offset(12, 0),
          child: IconButton(
            key: const Key('inbox_new'),
            tooltip: l10n.desktopCommunityNewMessageTitle,
            constraints: const BoxConstraints.tightFor(
              width: 48,
              height: 48,
            ),
            style: IconButton.styleFrom(
              shape: const RoundedRectangleBorder(),
            ),
            onPressed: onNewMessage,
            icon: KubusIcon(
              KubusGlyph.add,
              size: 24,
              color: onNewMessage == null ? colors.secondary : colors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

/// One conversation: picture, name and time on one baseline, the last message,
/// and the unread square. The whole row is one target.
class InboxRow extends StatelessWidget {
  const InboxRow({
    super.key,
    required this.id,
    required this.picture,
    required this.name,
    required this.preview,
    required this.time,
    required this.unreadCount,
    required this.onTap,
    required this.showRule,
    this.status,
    this.selected = false,
  });

  final String id;
  final Widget picture;

  /// The conversation's name, or the squares standing in while it loads.
  final Widget name;
  final String preview;
  final String? time;
  final int unreadCount;
  final VoidCallback onTap;

  /// The hairline between this row and the one above it.
  final bool showRule;

  /// The presence line of the other person, when there is something to say.
  final Widget? status;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final roles = KubusColorRoles.of(context);
    final unread = unreadCount > 0;
    final title = DefaultTextStyle(
      style: type.rowTitle.copyWith(
        fontWeight: unread ? FontWeight.w800 : FontWeight.w700,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      child: name,
    );
    final stamp = time == null
        ? null
        : Text(
            time!,
            key: Key('inbox_time_$id'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: unread ? type.smallStrong : type.small,
          );
    final row = Container(
      constraints: const BoxConstraints(minHeight: 77),
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
      decoration: showRule
          ? BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: roles.rule,
                  width: KubusSizes.hairline,
                ),
              ),
            )
          : null,
      child: Row(
        children: [
          SizedBox.square(dimension: 55, child: picture),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Large text leaves no room beside the name: the time goes
                // under it instead of pushing it away.
                if (MediaQuery.textScalerOf(context).scale(17) > 21) ...[
                  title,
                  if (stamp != null) stamp,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(child: title),
                      if (stamp != null) ...[
                        const SizedBox(width: KubusSpace.s13),
                        stamp,
                      ],
                    ],
                  ),
                if (status != null) IgnorePointer(child: status),
                if (preview.isNotEmpty || unread)
                  Row(
                    children: [
                      Expanded(
                        child: KubusFamilyBrandText(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: unread
                              ? type.small.copyWith(
                                  color: colors.ink,
                                  fontWeight: FontWeight.w700,
                                )
                              : type.small,
                        ),
                      ),
                      if (unread) ...[
                        const SizedBox(width: KubusSpace.s13),
                        SizedBox.square(
                          key: Key('inbox_unread_$id'),
                          dimension: KubusSpace.s8,
                          child: ColoredBox(color: colors.active),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      key: Key('inbox_row_$id'),
      container: true,
      button: true,
      selected: selected,
      value: unread ? l10n.messagesUnreadCount(unreadCount) : null,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (selected)
            Positioned(
              left: -_selectionBleed,
              right: -_selectionBleed,
              top: 0,
              bottom: 0,
              child: ColoredBox(color: colors.panel),
            ),
          // Hover and press keep the selection's margin around the words.
          KubusTintBleed(
            extent: _selectionBleed,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                focusColor: roles.focus.withValues(alpha: 0.16),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: _selectionBleed),
                  child: row,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The inbox with nothing in it, said once. A guest is asked to sign in: the
/// app cannot know whether messages wait for them.
class InboxEmpty extends StatelessWidget {
  const InboxEmpty({super.key, required this.onAction, this.guest = false});

  final VoidCallback? onAction;
  final bool guest;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusEmptyState(
      message: guest
          ? l10n.messagesGuestDescription
          : l10n.messagesEmptyNoConversationsDescription,
      actionLabel:
          guest ? l10n.commonSignIn : l10n.desktopCommunityNewMessageTitle,
      onAction: onAction,
    );
  }
}

/// The list did not arrive: one line when rows are still shown, a little more
/// when there is nothing else.
class InboxNotice extends StatelessWidget {
  const InboxNotice({
    super.key,
    required this.offline,
    required this.overRows,
    required this.onRetry,
  });

  final bool offline;
  final bool overRows;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    // No answer at all: whether this device or the server is away is not
    // known, so the sentence is true for both.
    final title = offline ? l10n.stateNetworkTitle : l10n.messagesLoadFailed;
    final retry = _InboxTextAction(label: l10n.commonRetry, onPressed: onRetry);
    if (overRows) {
      // Side by side; at large text Retry goes under the words instead of
      // breaking them apart.
      return Padding(
        padding: const EdgeInsets.only(bottom: KubusSpace.s8),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: KubusSpace.s13,
            children: [
              KubusFamilyBrandText(title, style: type.smallStrong),
              retry,
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusFamilyBrandText(title, style: type.heading),
        if (offline) ...[
          const SizedBox(height: KubusSpace.s13),
          Text(l10n.stateNetworkDescription, style: type.body),
        ],
        const SizedBox(height: KubusSpace.s21),
        retry,
      ],
    );
  }
}

/// The first read of the list.
class InboxLoading extends StatelessWidget {
  const InboxLoading({super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: InlineLoading.square(
          size: KubusSpace.s34,
          tileSize: 5,
          color: KubusFamilyColors.of(context).active,
          semanticLabel: AppLocalizations.of(context)!.commonLoading,
        ),
      );
}

class _InboxTextAction extends StatelessWidget {
  const _InboxTextAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: EdgeInsets.zero,
        alignment: Alignment.centerLeft,
        shape: const RoundedRectangleBorder(),
        foregroundColor: colors.active,
      ),
      // On the words: a textStyle here would drop the theme's underline (R64).
      child: Text(label,
          style: KubusFamilyType.of(context).control.copyWith(
              color: onPressed == null ? colors.secondary : colors.active)),
    );
  }
}
