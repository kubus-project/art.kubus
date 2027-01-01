import 'dart:async';

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/profile_identity_data.dart';
import '../providers/artwork_drafts_provider.dart';
import '../services/backend_api_service.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_icon.dart';
import 'creator/flat/creator_fields.dart';
import 'creator/flat/creator_list_row.dart';
import 'identity/kubus_identity_avatar.dart';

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
  List<_DraftInviteSuggestion> _suggestions = const <_DraftInviteSuggestion>[];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onQueryChanged(String raw) async {
    _debounce?.cancel();
    final query = raw.trim().replaceFirst(RegExp(r'^@+'), '');
    if (query.length < 2) {
      if (!mounted) return;
      setState(() {
        _suggestions = const <_DraftInviteSuggestion>[];
        _loadingSuggestions = false;
      });
      return;
    }

    final seq = ++_requestSeq;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (!mounted) return;
      setState(() => _loadingSuggestions = true);
      try {
        final suggestions =
            await _api.getSearchSuggestions(query: query, limit: 8);
        if (!mounted || seq != _requestSeq) return;
        final profiles = suggestions
            .where((s) {
              final type = (s['type'] ?? '').toString().toLowerCase();
              return type.isEmpty || type == 'profile' || type == 'profiles';
            })
            .map((s) {
              final username = (s['username'] ?? s['text'] ?? s['label'] ?? '')
                  .toString()
                  .trim();
              if (username.isEmpty) return null;
              final displayName = (s['displayName'] ??
                      s['display_name'] ??
                      s['subtitle'] ??
                      s['secondaryText'] ??
                      s['secondary_text'] ??
                      '')
                  .toString()
                  .trim();
              final avatarUrl = (s['avatarUrl'] ??
                      s['avatar_url'] ??
                      s['imageUrl'] ??
                      s['image_url'] ??
                      s['icon'] ??
                      '')
                  .toString()
                  .trim();
              return _DraftInviteSuggestion(
                username: username,
                accountId: ProfileIdentityData.accountIdOf(s),
                displayName: displayName.isEmpty ? null : displayName,
                avatarUrl: avatarUrl.isEmpty ? null : avatarUrl,
              );
            })
            .whereType<_DraftInviteSuggestion>()
            .toList(growable: false);
        setState(() {
          _suggestions = profiles;
          _loadingSuggestions = false;
        });
      } catch (_) {
        if (!mounted || seq != _requestSeq) return;
        setState(() {
          _suggestions = const <_DraftInviteSuggestion>[];
          _loadingSuggestions = false;
        });
      }
    });
  }

  void _addInvite({_DraftInviteSuggestion? suggestion}) {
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
    setState(() {
      _controller.clear();
      _suggestions = const <_DraftInviteSuggestion>[];
      _role = 'editor';
    });
  }

  List<(String, String)> _roles(AppLocalizations l10n) => [
        ('viewer', l10n.collabRoleViewer),
        ('curator', l10n.collabRoleCurator),
        ('editor', l10n.collabRoleEditor),
        ('publisher', l10n.collabRolePublisher),
        ('admin', l10n.collabRoleAdmin),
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
            unawaited(_onQueryChanged(value));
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
        for (final suggestion in _suggestions)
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
          options: _roles(l10n),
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
            for (final (value, label) in _roles(l10n))
              PopupMenuItem(value: value, child: Text(label)),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Center(
              widthFactor: 1,
              child: Text(
                _roles(l10n)
                    .firstWhere(
                      (role) => role.$1 == invite.role,
                      orElse: () => (invite.role, invite.role),
                    )
                    .$2,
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

class _DraftInviteSuggestion {
  const _DraftInviteSuggestion({
    required this.username,
    this.accountId,
    this.displayName,
    this.avatarUrl,
  });

  final String username;
  final String? accountId;
  final String? displayName;
  final String? avatarUrl;
}
