import 'dart:async';

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/artwork_drafts_provider.dart';
import '../services/backend_api_service.dart';
import '../utils/kubus_family_tokens.dart';
import 'collaboration_invite_suggestions.dart';
import 'common/kubus_icon.dart';
import 'common/kubus_problem_line.dart';
import 'creator/flat/creator_fields.dart';
import 'creator/flat/creator_list_row.dart';
import 'identity/kubus_identity_avatar.dart';
import '../utils/collab_role.dart';

class DraftCollaborationInvitePanel extends StatefulWidget {
  const DraftCollaborationInvitePanel({
    super.key,
    required this.draftId,
    required this.invites,
    this.enabled = true,
  });

  final String draftId;
  final List<DraftCollaborationInvite> invites;
  final bool enabled;

  @override
  State<DraftCollaborationInvitePanel> createState() =>
      _DraftCollaborationInvitePanelState();
}

class _DraftCollaborationInvitePanelState
    extends State<DraftCollaborationInvitePanel> {
  final BackendApiService _api = BackendApiService();
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  int _requestSeq = 0;
  bool _loadingSuggestions = false;
  String _role = 'editor';

  /// Null when the search did not load.
  List<InviteSuggestion>? _suggestions = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    final query = raw.trim().replaceFirst(RegExp(r'^@+'), '');
    if (query.length < 2) return _dropSuggestions();
    final seq = ++_requestSeq;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      setState(() => _loadingSuggestions = true);
      final found = await inviteSuggestions(_api, query);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _suggestions = found;
        _loadingSuggestions = false;
      });
    });
  }

  /// Takes the suggestions away, and the answer that is still out with them.
  void _dropSuggestions() {
    _debounce?.cancel();
    _requestSeq++;
    setState(() {
      _suggestions = const [];
      _loadingSuggestions = false;
    });
  }

  void _addInvite({InviteSuggestion? suggestion}) {
    final raw = (suggestion?.username ?? _controller.text)
        .trim()
        .replaceFirst(RegExp(r'^@+'), '');
    if (raw.isEmpty) return;
    if (raw.length >= 32 && !raw.contains('@')) return;

    context.read<ArtworkDraftsProvider>().addDraftCollaborationInvite(
          draftId: widget.draftId,
          invite: DraftCollaborationInvite(
            invitedIdentifier: raw,
            displayName: suggestion?.displayName,
            username: suggestion?.username,
            avatarUrl: suggestion?.avatarUrl,
            role: _role,
          ),
        );
    _controller.clear();
    _role = 'editor';
    _dropSuggestions();
  }

  static const List<String> _roles = [
    'viewer',
    'curator',
    'editor',
    'publisher',
    'admin',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final drafts = context.read<ArtworkDraftsProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.collabPanelInviteHint, style: type.small),
        const SizedBox(height: KubusSpace.s13),
        CreatorTextBox(
          label: l10n.collabPanelUsernameOrEmailHint,
          controller: _controller,
          enabled: widget.enabled,
          onChanged: (value) {
            setState(() {});
            _onQueryChanged(value);
          },
        ),
        if (_loadingSuggestions)
          const Padding(
            padding: EdgeInsets.only(top: KubusSpace.s8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox.square(
                dimension: 18,
                child: InlineLoading(tileSize: 4),
              ),
            ),
          ),
        if (_suggestions == null)
          Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s8),
            child: KubusProblemLine(l10n.commonDidNotLoad),
          ),
        for (final suggestion in _suggestions ?? const <InviteSuggestion>[])
          CreatorListRow(
            title: suggestion.displayName ?? '@${suggestion.username}',
            meta: '@${suggestion.username}',
            thumb: KubusIdentityAvatar(
              avatarUrl: suggestion.avatarUrl,
              wallet: suggestion.username,
              subjectId: suggestion.accountId,
              radius: 27,
              allowFabricatedFallback: true,
              enableProfileNavigation: false,
            ),
            onTap: widget.enabled
                ? () => _addInvite(suggestion: suggestion)
                : null,
          ),
        const SizedBox(height: KubusSpace.s13),
        CreatorChoice<String>(
          label: l10n.collabRoleLabel,
          options: [
            for (final role in _roles) (role, collabRoleLabel(l10n, role)),
          ],
          selected: _role,
          onSelected:
              widget.enabled ? (value) => setState(() => _role = value) : null,
        ),
        const SizedBox(height: KubusSpace.s13),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CreatorButton(
            label: l10n.commonAdd,
            icon: KubusGlyph.add,
            filled: false,
            onPressed: widget.enabled && _controller.text.trim().isNotEmpty
                ? () => _addInvite()
                : null,
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        if (widget.invites.isEmpty)
          Text(l10n.collabPanelNoCollaborators, style: type.small),
        for (final invite in widget.invites) _inviteRow(invite, l10n, drafts),
      ],
    );
  }

  Widget _inviteRow(
    DraftCollaborationInvite invite,
    AppLocalizations l10n,
    ArtworkDraftsProvider drafts,
  ) {
    final title =
        (invite.displayName ?? invite.username ?? invite.invitedIdentifier)
            .trim();
    return CreatorListRow(
      title: title.isEmpty ? invite.invitedIdentifier : title,
      meta: invite.username == null
          ? invite.invitedIdentifier
          : '@${invite.username}',
      thumb: KubusIdentityAvatar(
        avatarUrl: invite.avatarUrl,
        wallet: invite.username ?? invite.invitedIdentifier,
        radius: 27,
        allowFabricatedFallback: true,
        enableProfileNavigation: false,
      ),
      trailing: [
        PopupMenuButton<String>(
          tooltip: l10n.collabRoleLabel,
          enabled: widget.enabled,
          initialValue: invite.role,
          onSelected: (value) => drafts.updateDraftCollaborationInviteRole(
            draftId: widget.draftId,
            invitedIdentifier: invite.invitedIdentifier,
            role: value,
          ),
          itemBuilder: (context) => [
            for (final role in _roles)
              PopupMenuItem(
                  value: role, child: Text(collabRoleLabel(l10n, role))),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Center(
              widthFactor: 1,
              child: Text(
                collabRoleLabel(l10n, invite.role),
                style: KubusFamilyType.of(context).link,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.commonRemove,
          onPressed: widget.enabled
              ? () => drafts.removeDraftCollaborationInvite(
                    draftId: widget.draftId,
                    invitedIdentifier: invite.invitedIdentifier,
                  )
              : null,
          icon: const KubusIcon(KubusGlyph.close),
        ),
      ],
    );
  }
}
