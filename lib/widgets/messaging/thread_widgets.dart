import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_focus_ring.dart';
import '../common/kubus_icon.dart';
import 'message_grouping.dart';
import '../../utils/kubus_date_format.dart';

/// The parts of a conversation: day, bubble, quote, reactions and the options
/// of one message. Own messages are ink, or carry the accent chosen in
/// Settings faintly; the other person's stand on the neutral panel.

/// The thread's column: the other side's margin and the widest a bubble gets.
abstract final class ThreadMetrics {
  static const double phoneBubble = 268;
  static const double wideBubble = 440;
  static const double wideColumn = 900;
  static const double otherSide = 80;
  static const double target = 44;

  static double bubbleWidth(double column, {required bool wide}) {
    final most = wide ? wideBubble : phoneBubble;
    final room = column - otherSide;
    return room < most ? room : most;
  }
}

/// The square field of the message forms: a 2 px ink edge, 48 px high.
InputDecoration messageFieldDecoration(BuildContext context, {String? hint}) {
  final colors = KubusFamilyColors.of(context);
  final edge = OutlineInputBorder(
    borderRadius: BorderRadius.zero,
    borderSide: BorderSide(color: colors.ink, width: 2),
  );
  return InputDecoration(
    isDense: true,
    hintText: hint,
    constraints: const BoxConstraints(minHeight: 48),
    contentPadding:
        const EdgeInsets.symmetric(horizontal: KubusSpace.s13, vertical: 11.5),
    filled: false,
    border: edge,
    enabledBorder: edge,
    focusedBorder: edge.copyWith(
      borderSide: BorderSide(color: colors.active, width: 2),
    ),
  );
}

/// "Today", "Yesterday", or the date the messages under it were written on.
String threadDayLabel(BuildContext context, DateTime at, {DateTime? now}) {
  final l10n = AppLocalizations.of(context)!;
  final local = at.toLocal();
  final today = now ?? DateTime.now();
  final days = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(local.year, local.month, local.day))
      .inDays;
  if (days == 0) return l10n.homeBoardToday;
  if (days == 1) return l10n.messagesDayYesterday;
  final language = Localizations.localeOf(context).toLanguageTag();
  return local.year == today.year
      ? KubusDateFormat.dMMMM(language).format(local)
      : KubusDateFormat.dMMMMy(language).format(local);
}

class ThreadDayLabel extends StatelessWidget {
  const ThreadDayLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Center(
        child: Semantics(
          header: true,
          child: Text(label,
              style: type.smallStrong.copyWith(color: colors.secondary)),
        ),
      ),
    );
  }
}

/// A square bubble that hugs its words, up to [width]. Its text and quote take
/// the ground colour when it is mine.
class ThreadBubble extends StatelessWidget {
  const ThreadBubble({
    super.key,
    required this.width,
    required this.child,
    this.ownFill,
  });

  final double width;
  final Widget child;

  /// The fill of the person's own message. Null for everyone else's, which
  /// stands on the neutral panel.
  final Color? ownFill;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(maxWidth: width),
        padding: const EdgeInsets.all(KubusSpace.s13),
        decoration: BoxDecoration(
          color: ownFill ?? KubusFamilyColors.of(context).panel,
        ),
        child: child,
      );
}

/// The message a reply answers, inside the reply's bubble.
class ThreadQuote extends StatelessWidget {
  const ThreadQuote({
    super.key,
    required this.name,
    required this.text,
    required this.color,
  });

  final String name;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: KubusSpace.s8),
      padding: const EdgeInsets.only(left: KubusSpace.s8),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.smallStrong.copyWith(color: color)),
          Text(text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: type.small.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// One emoji and its count: a square 44 px target, ink when I am among them.
/// [arrived] marks a reaction that came while the thread was open: it pops
/// once with a small overshoot, and not at all with reduced motion.
class ThreadReaction extends StatelessWidget {
  const ThreadReaction({
    super.key,
    required this.emoji,
    required this.count,
    required this.mine,
    required this.arrived,
    required this.onTap,
  });

  final String emoji;
  final int count;
  final bool mine;
  final bool arrived;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final rule = KubusColorRoles.of(context).rule;
    final pop = arrived && !messagingReduceMotion(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: pop ? 0.6 : 1, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      // The family's ring, outside the edge: an ink fill hides the InkWell's.
      child: KubusFocusRing(
        borderRadius: BorderRadius.zero,
        child: Semantics(
          button: true,
          selected: mine,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(
                minWidth: ThreadMetrics.target,
                minHeight: ThreadMetrics.target,
              ),
              padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
              decoration: BoxDecoration(
                color: mine ? colors.ink : null,
                border: Border.all(
                  color: mine ? colors.ink : rule,
                  width: KubusSizes.hairline,
                ),
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  '$emoji $count',
                  style: type.small
                      .copyWith(color: mine ? colors.ground : colors.ink),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The reactions, the reply and the copy of one message, on a long press. A
/// null action is not offered.
class ThreadMessageOptions extends StatelessWidget {
  const ThreadMessageOptions({
    super.key,
    required this.onReaction,
    required this.onReply,
    required this.onCopy,
    this.onDelete,
  });

  final ValueChanged<String>? onReaction;
  final VoidCallback? onReply;
  final VoidCallback onCopy;
  final VoidCallback? onDelete;

  static const emojis = <String>[
    '\u{1F44D}',
    '❤️',
    '\u{1F602}',
    '\u{1F62E}',
    '\u{1F622}',
    '\u{1F621}',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final rule = KubusColorRoles.of(context).rule;

    Widget row(KubusGlyph glyph, String label, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: KubusSpace.s55),
            padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: rule, width: KubusSizes.hairline),
              ),
            ),
            child: Row(
              children: [
                KubusIcon(glyph, color: colors.ink),
                const SizedBox(width: KubusSpace.s13),
                Expanded(child: Text(label, style: type.control)),
              ],
            ),
          ),
        );

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onReaction != null)
              Padding(
                padding: const EdgeInsets.all(KubusSpace.s13),
                child: Wrap(
                  spacing: KubusSpace.s8,
                  runSpacing: KubusSpace.s8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final emoji in emojis)
                      Semantics(
                        button: true,
                        child: InkWell(
                          onTap: () => onReaction!(emoji),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: KubusSpace.s55,
                              minHeight: KubusSpace.s55,
                            ),
                            child: Center(
                              widthFactor: 1,
                              heightFactor: 1,
                              child: Text(emoji,
                                  style: const TextStyle(fontSize: 34)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (onReply != null)
              row(KubusGlyph.reply, l10n.commonReply, onReply!),
            row(KubusGlyph.copy, l10n.commonCopy, onCopy),
            if (onDelete != null)
              row(KubusGlyph.trash, l10n.commonDelete, onDelete!),
          ],
        ),
      ),
    );
  }
}
