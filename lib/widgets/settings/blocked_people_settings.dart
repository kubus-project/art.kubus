import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/block_list_service.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/wallet_utils.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_problem_line.dart';
import '../community/community_block_dialog.dart';
import '../inline_loading.dart';
import 'settings_disclosure.dart';

/// Whom this account has blocked, and the way to take a block back once the
/// message with "Undo" is gone. Give it the account as its key.
class BlockedPeopleSettings extends StatefulWidget {
  const BlockedPeopleSettings({super.key});

  @override
  State<BlockedPeopleSettings> createState() => _BlockedPeopleSettingsState();
}

class _BlockedPeopleSettingsState extends State<BlockedPeopleSettings> {
  final BlockListService _service = BlockListService();
  List<BlockedPerson>? _people;
  bool _failed = false;
  bool _expanded = false;

  /// Whose block is being taken back.
  String? _busy;
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    _service.addListener(_changed);
    unawaited(_read());
  }

  @override
  void dispose() {
    _service.removeListener(_changed);
    super.dispose();
  }

  void _changed() => unawaited(_read());

  Future<void> _read() async {
    final read = ++_reads;
    try {
      final people = await _service.readBlockedPeople();
      if (!mounted || read != _reads) return;
      setState(() {
        _people = people;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || read != _reads) return;
      setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() => _failed = false);
    unawaited(_read());
  }

  Future<void> _unblock(BlockedPerson person, String name) async {
    setState(() => _busy = person.reference);
    await unblockCommunityPerson(context,
        name: name, targetId: person.reference);
    if (mounted) setState(() => _busy = null);
  }

  String _name(AppLocalizations l10n, BlockedPerson person) =>
      person.name ??
      (WalletUtils.isAccountUuid(person.reference)
          ? l10n.commonUnnamed
          : WalletUtils.shortAddress(person.reference));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final people = _people;
    return SettingsDisclosure(
      glyph: KubusGlyph.lock,
      title: l10n.settingsBlockedPeopleTitle,
      value: _failed || people == null ? null : '${people.length}',
      open: _expanded,
      onTap: () => setState(() => _expanded = !_expanded),
      children: [
        if (_failed) ...[
          KubusProblemLine(l10n.commonDidNotLoad),
          _link(l10n.commonRetry, _retry),
        ] else if (people == null)
          const Align(
            alignment: Alignment.centerLeft,
            child: InlineLoading(width: 32, height: 32),
          )
        else if (people.isEmpty)
          Text(l10n.settingsBlockedPeopleNone,
              style: KubusFamilyType.of(context).small)
        else
          for (final person in people)
            () {
              final name = _name(l10n, person);
              final since = person.blockedAt?.toLocal();
              return SettingsDisclosureItem(
                key: ValueKey('blocked_${person.reference}'),
                name: name,
                detail: since == null
                    ? null
                    : l10n.settingsBlockedPeopleSince(KubusDateFormat.range(
                        since, null,
                        locale: l10n.localeName)!),
                action: _link(
                  l10n.settingsBlockedPeopleUnblock,
                  _busy == null ? () => _unblock(person, name) : null,
                ),
              );
            }(),
      ],
    );
  }

  Widget _link(String label, VoidCallback? onPressed) => Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: KubusFlatLink(
          label: label,
          padding: EdgeInsets.zero,
          onPressed: onPressed,
        ),
      );
}
