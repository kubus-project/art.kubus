import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/conversation.dart';
import '../../providers/chat_provider.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../common/kubus_icon.dart';

/// A conversation that matches a search, and the words that matched.
class InboxSearchHit {
  const InboxSearchHit(this.conversation, this.preview, this.score);

  final Conversation conversation;
  final String preview;
  final double score;
}

/// The conversations that match [query] by name, member, wallet, latest
/// message or a message already read on this device, the best match first.
List<InboxSearchHit> searchConversations(
  List<Conversation> conversations,
  ChatProvider chat,
  String query,
) {
  final variants = _variants(query);
  if (variants.isEmpty) return const [];
  final hits = <InboxSearchHit>[];
  for (final conversation in conversations) {
    final hit = _match(conversation, chat, variants);
    if (hit != null) hits.add(hit);
  }
  DateTime at(InboxSearchHit hit) =>
      hit.conversation.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
  hits.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : at(b).compareTo(at(a));
  });
  return hits;
}

List<String> _variants(String query) {
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) return const [];
  return <String>{
    normalized,
    normalized.replaceAll(RegExp(r'\s+'), ' '),
    for (final token in normalized.split(RegExp(r'\s+'))) ...[
      token,
      if (token.startsWith('@') && token.length > 1) token.substring(1),
    ],
  }.where((value) => value.isNotEmpty).toList();
}

/// The text around the first match in [source], or null.
String? _snippet(String? source, List<String> variants) {
  final value = source?.trim();
  if (value == null || value.isEmpty) return null;
  final lower = value.toLowerCase();
  for (final variant in variants) {
    final index = lower.indexOf(variant);
    if (index == -1) continue;
    const radius = 18;
    final start = index - radius < 0 ? 0 : index - radius;
    final end = index + variant.length + radius > value.length
        ? value.length
        : index + variant.length + radius;
    final text = value.substring(start, end).trim();
    return '${start > 0 ? '…' : ''}$text${end < value.length ? '…' : ''}';
  }
  return null;
}

InboxSearchHit? _match(
  Conversation conversation,
  ChatProvider chat,
  List<String> variants,
) {
  String? best;
  var bestScore = 0.0;
  void register(double score, String? preview) {
    if (preview == null || preview.isEmpty || score <= bestScore) return;
    bestScore = score;
    best = preview;
  }

  final preloaded =
      chat.getPreloadedProfileMapsForConversation(conversation.id);
  final names = <String>{
    for (final profile in conversation.memberProfiles)
      profile.displayName ?? '',
    conversation.counterpartProfile?.displayName ?? '',
    if (preloaded['names'] case final Map<dynamic, dynamic> map)
      ...map.values.whereType<String>(),
  };
  final wallets = <String>{
    for (final profile in conversation.memberProfiles) profile.wallet,
    conversation.counterpartProfile?.wallet ?? '',
    ...conversation.memberWallets,
    if (preloaded['members'] case final List<dynamic> members)
      ...members.map((entry) => entry.toString()),
    if (preloaded['names'] case final Map<dynamic, dynamic> map)
      ...map.keys.whereType<String>(),
  };

  // A title or name that is only an address is neither matched nor shown.
  bool address(String text) => WalletUtils.isAddressText(text, wallets);
  final title = conversation.title ?? conversation.rawTitle ?? '';
  if (!address(title)) register(4, _snippet(title, variants));
  for (final name in names) {
    if (!address(name)) register(3.2, _snippet(name, variants));
  }
  for (final wallet in wallets) {
    final value = WalletUtils.normalize(wallet);
    if (value.isEmpty) continue;
    if (variants.any(value.toLowerCase().contains)) {
      // Never the whole address on the screen.
      // No address on the screen: the row keeps its last words.
      register(2.8, conversation.lastMessage ?? '');
    }
  }
  register(2.6, _snippet(conversation.lastMessage, variants));
  for (final message in chat.messages[conversation.id] ?? const []) {
    final snippet = _snippet(message.message, variants);
    if (snippet == null) continue;
    final sender = (message.senderDisplayName ?? message.senderUsername ?? '')
        .toString()
        .trim();
    register(
        2.4, sender.isEmpty || address(sender) ? snippet : '$sender: $snippet');
    break;
  }

  final preview = best;
  return preview == null
      ? null
      : InboxSearchHit(conversation, preview, bestScore);
}

/// The search field over the list: ink on the ground, one hairline under it.
class InboxSearchField extends StatelessWidget {
  const InboxSearchField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final roles = KubusColorRoles.of(context);
    final rule = UnderlineInputBorder(
      borderSide: BorderSide(color: roles.rule, width: KubusSizes.hairline),
    );
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        key: const Key('inbox_search'),
        controller: controller,
        textInputAction: TextInputAction.search,
        style: type.body.copyWith(color: colors.ink),
        cursorColor: colors.active,
        decoration: InputDecoration(
          hintText: l10n.desktopCommunitySearchMessagesHint,
          hintStyle: type.body.copyWith(color: colors.secondary),
          filled: false,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(right: KubusSpace.s13),
            child: KubusIcon(KubusGlyph.search, color: colors.secondary),
          ),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 24, minHeight: 24),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: l10n.commonClear,
                  constraints:
                      const BoxConstraints.tightFor(width: 44, height: 44),
                  style: IconButton.styleFrom(
                    shape: const RoundedRectangleBorder(),
                  ),
                  onPressed: controller.clear,
                  icon: KubusIcon(KubusGlyph.close, color: colors.ink),
                ),
          suffixIconConstraints:
              const BoxConstraints(minWidth: 44, minHeight: 44),
          border: rule,
          enabledBorder: rule,
          focusedBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: roles.focus, width: 2),
          ),
        ),
      ),
    );
  }
}
