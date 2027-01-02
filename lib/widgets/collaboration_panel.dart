import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/collab_member.dart';
import '../models/profile_identity_data.dart';
import '../models/user.dart';
import '../providers/collab_provider.dart';
import '../providers/profile_provider.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/user_service.dart';
import '../utils/creator_display_format.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/wallet_utils.dart';
import '../utils/user_profile_navigation.dart';
import 'common/kubus_account_watch.dart';
import 'common/kubus_dropdown.dart';
import 'common/kubus_icon.dart';
import 'creator/flat/creator_fields.dart';
import 'creator/flat/creator_list_row.dart';
import 'identity/kubus_identity_avatar.dart';
import 'glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

class CollaborationPanel extends StatefulWidget {
  final String entityType;
  final String entityId;

  /// Current user's collaboration role for this entity, if known (e.g. event.myRole).
  /// Used to gate role-management controls.
  final String? myRole;

  /// Inside a section that already names it (a creator management rail):
  /// no card and no own title, only the refresh control and the content.
  final bool embedded;
  final void Function(Route<dynamic>?)? onOwnedRouteOpened;
  final VoidCallback? onSuccessfulEmpty;

  const CollaborationPanel({
    super.key,
    required this.entityType,
    required this.entityId,
    this.myRole,
    this.embedded = false,
    this.onOwnedRouteOpened,
    this.onSuccessfulEmpty,
  });

  @override
  State<CollaborationPanel> createState() => _CollaborationPanelState();
}

class _CollaborationPanelState extends State<CollaborationPanel> {
  final BackendApiService _api = BackendApiService();
  final TextEditingController _inviteController = TextEditingController();

  Timer? _debounce;
  Timer? _memberProfileResolveDebounce;
  bool _memberProfileResolutionQueued = false;
  String _lastResolvedWalletsSignature = '';
  List<String> _pendingResolveWallets = const <String>[];
  bool _pendingResolveForceRefresh = false;
  int _pendingResolveReadGeneration = 0;
  int _requestSeq = 0;
  int _memberReadSeq = 0;
  String _memberReadAccountKey = '';
  bool _membersLoading = true;
  bool _membersReadSettled = false;
  bool _membersReadSucceeded = false;
  bool _membersLoadFailed = false;
  bool _membersReadRefused = false;
  bool _reportedSuccessfulEmpty = false;

  bool _loadingSuggestions = false;
  List<_ProfileSuggestion> _suggestions = <_ProfileSuggestion>[];

  String _inviteRole = 'viewer';

  final Map<String, User> _resolvedUsersByWallet = <String, User>{};
  bool _memberProfileResolutionInFlight = false;

  @override
  void initState() {
    super.initState();
    _memberReadAccountKey = AccountIdentity.accountKey;
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadMembers());
    });
  }

  @override
  void didUpdateWidget(covariant CollaborationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entityType != widget.entityType ||
        oldWidget.entityId != widget.entityId ||
        oldWidget.myRole != widget.myRole ||
        _memberReadAccountKey != AccountIdentity.accountKey) {
      _resetForReadScope(AccountIdentity.accountKey);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadMembers());
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _memberProfileResolveDebounce?.cancel();
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    _memberReadSeq++;
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    if (!mounted) return;
    final entityType = widget.entityType;
    final entityId = widget.entityId;
    final accountKey = AccountIdentity.accountKey;
    if (accountKey.isEmpty) return;
    _memberReadAccountKey = accountKey;
    final readSeq = ++_memberReadSeq;
    setState(() {
      _membersLoading = true;
      _membersReadRefused = false;
      if (_membersReadSucceeded) _membersLoadFailed = false;
    });
    final collab = context.read<CollabProvider>();
    try {
      final members = await collab.loadCollaborators(
        entityType,
        entityId,
        showLoadingIndicator: false,
      );
      if (!_isCurrentMemberRead(readSeq, entityType, entityId, accountKey)) {
        return;
      }
      setState(() {
        _membersReadSettled = true;
        _membersReadSucceeded = true;
        _membersLoadFailed = false;
        _membersReadRefused = false;
      });
      _queueMemberProfileResolution(
        members,
        forceRefresh: true,
        readGeneration: readSeq,
      );
    } catch (error) {
      if (!_isCurrentMemberRead(readSeq, entityType, entityId, accountKey)) {
        return;
      }
      setState(() {
        _membersReadSettled = true;
        _membersLoadFailed = true;
        _membersReadRefused = error is BackendApiRequestException &&
            const {401, 403, 404}.contains(error.statusCode);
      });
    } finally {
      if (_isCurrentMemberRead(readSeq, entityType, entityId, accountKey)) {
        setState(() => _membersLoading = false);
      }
    }
  }

  bool _isCurrentMemberRead(
    int readSeq,
    String entityType,
    String entityId,
    String accountKey,
  ) =>
      mounted &&
      readSeq == _memberReadSeq &&
      entityType == widget.entityType &&
      entityId == widget.entityId &&
      accountKey == _memberReadAccountKey &&
      accountKey == AccountIdentity.accountKey;

  void _resetForReadScope(String accountKey) {
    _memberReadSeq++;
    _memberReadAccountKey = accountKey;
    _membersLoading = true;
    _membersReadSettled = false;
    _membersReadSucceeded = false;
    _membersLoadFailed = false;
    _membersReadRefused = false;
    _reportedSuccessfulEmpty = false;
    _requestSeq++;
    _debounce?.cancel();
    _memberProfileResolveDebounce?.cancel();
    _lastResolvedWalletsSignature = '';
    _pendingResolveWallets = const <String>[];
    _pendingResolveForceRefresh = false;
    _pendingResolveReadGeneration = 0;
    _suggestions = <_ProfileSuggestion>[];
    _loadingSuggestions = false;
    _inviteController.clear();
    _inviteRole = 'viewer';
    _resolvedUsersByWallet.clear();
  }

  void _handleAccountChanged(BuildContext _, bool __) {
    final accountKey = AccountIdentity.accountKey;
    if (accountKey == _memberReadAccountKey) return;
    _resetForReadScope(accountKey);
    if (!mounted) return;
    setState(() {});
    unawaited(_loadMembers());
  }

  void _handleAccountIdentityChanged() {
    final accountKey = AccountIdentity.accountKey;
    if (accountKey == _memberReadAccountKey) return;
    scheduleMicrotask(() {
      if (!mounted ||
          accountKey != AccountIdentity.accountKey ||
          accountKey == _memberReadAccountKey) {
        return;
      }
      _resetForReadScope(accountKey);
      setState(() {});
      unawaited(_loadMembers());
    });
  }

  void _queueMemberProfileResolution(
    List<CollabMember> members, {
    required bool forceRefresh,
    required int readGeneration,
  }) {
    if (members.isEmpty) return;

    final wallets = members
        .map((m) => WalletUtils.canonical(m.user?.walletAddress ?? m.userId))
        .where((w) => w.isNotEmpty && WalletUtils.looksLikeWallet(w))
        .toSet()
        .toList(growable: false)
      ..sort();

    if (wallets.isEmpty) return;

    final signature = wallets.join('|');
    if (!forceRefresh && signature == _lastResolvedWalletsSignature) {
      return;
    }
    _lastResolvedWalletsSignature = signature;
    _pendingResolveWallets = wallets;
    _pendingResolveForceRefresh = forceRefresh;
    _pendingResolveReadGeneration = readGeneration;

    if (_memberProfileResolutionQueued) return;
    _memberProfileResolutionQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _memberProfileResolutionQueued = false;
      if (!mounted) return;
      final pending = _pendingResolveWallets;
      final pendingForceRefresh = _pendingResolveForceRefresh;
      final pendingGeneration = _pendingResolveReadGeneration;
      _pendingResolveWallets = const <String>[];
      _pendingResolveForceRefresh = false;
      _pendingResolveReadGeneration = 0;
      _scheduleWalletProfileResolution(
        pending,
        forceRefresh: pendingForceRefresh,
        readGeneration: pendingGeneration,
      );
    });
  }

  void _scheduleWalletProfileResolution(
    List<String> wallets, {
    required bool forceRefresh,
    required int readGeneration,
  }) {
    if (wallets.isEmpty) return;
    if (_memberProfileResolutionInFlight) {
      // Avoid dropping updates while a previous resolve call is still in flight.
      // Store the latest requested wallets and retry once the current call settles.
      _pendingResolveWallets = wallets;
      _pendingResolveForceRefresh = _pendingResolveForceRefresh || forceRefresh;
      _pendingResolveReadGeneration = readGeneration;
      return;
    }

    _memberProfileResolveDebounce?.cancel();
    _memberProfileResolveDebounce =
        Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      if (readGeneration != _memberReadSeq) return;
      unawaited(_resolveMemberProfiles(
        wallets,
        forceRefresh: forceRefresh,
        readGeneration: readGeneration,
      ));
    });
  }

  Future<void> _resolveMemberProfiles(
    List<String> wallets, {
    required bool forceRefresh,
    required int readGeneration,
  }) async {
    if (wallets.isEmpty) return;
    if (_memberProfileResolutionInFlight) return;
    _memberProfileResolutionInFlight = true;

    List<String> scheduleWallets = const <String>[];
    bool scheduleForceRefresh = false;
    try {
      final users = await UserService.getUsersByWallets(
        wallets,
        forceRefresh: forceRefresh,
        batchFirstThreshold: 2,
      );
      if (!mounted || readGeneration != _memberReadSeq) return;
      setState(() {
        for (final u in users) {
          final key = WalletUtils.canonical(u.id);
          if (key.isEmpty) continue;
          _resolvedUsersByWallet[key] = u;
        }
      });
    } finally {
      _memberProfileResolutionInFlight = false;

      if (mounted) {
        final pending = _pendingResolveWallets;
        if (pending.isNotEmpty) {
          scheduleWallets = pending;
          scheduleForceRefresh = _pendingResolveForceRefresh;
          final scheduleGeneration = _pendingResolveReadGeneration;
          _pendingResolveWallets = const <String>[];
          _pendingResolveForceRefresh = false;
          _pendingResolveReadGeneration = 0;
          if (scheduleGeneration != _memberReadSeq) {
            scheduleWallets = const <String>[];
          }
        }
      }
    }

    if (!mounted) return;
    if (scheduleWallets.isEmpty) return;
    _scheduleWalletProfileResolution(
      scheduleWallets,
      forceRefresh: scheduleForceRefresh,
      readGeneration: _memberReadSeq,
    );
  }

  (bool, String?) _accountSession() {
    final profile = context.read<ProfileProvider>();
    return (profile.isSignedIn == true, profile.currentUser?.id);
  }

  int? _rank(String? role) {
    final r = (role ?? '').trim().toLowerCase();
    const ranks = <String, int>{
      'viewer': 0,
      'curator': 1,
      'editor': 2,
      'publisher': 3,
      'admin': 4,
      'owner': 5,
      // Some backends use synonyms for the top role.
      'author': 5,
      'creator': 5,
    };
    return ranks[r];
  }

  Widget _failedMembersRead(
    AppLocalizations l10n, {
    required bool retrying,
  }) {
    final style = KubusFamilyType.of(context)
        .small
        .copyWith(fontSize: 15, height: 21 / 15, letterSpacing: 0);
    // Retry stands beside its sentence, and under it only where there is no
    // room for both.
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: KubusSpace.s13,
      children: [
        Text(l10n.stateReadFailedTitle, style: style),
        if (retrying)
          const SizedBox(
            width: KubusSizes.trailingChevron + KubusSpacing.xxs,
            height: KubusSizes.trailingChevron + KubusSpacing.xxs,
            child: InlineLoading(tileSize: 4),
          )
        else
          TextButton(
            onPressed: () => unawaited(_loadMembers()),
            style: TextButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              foregroundColor: KubusFamilyColors.of(context).active,
              minimumSize: const Size(48, 48),
              padding: EdgeInsets.zero,
              textStyle: style.copyWith(
                  fontWeight: FontWeight.w800,
                  decoration: TextDecoration.underline),
            ),
            child: Text(l10n.commonRetry),
          ),
      ],
    );
  }

  String? _resolveMyRole(
    String? explicit,
    List<CollabMember> members,
    String viewerWallet,
  ) {
    final safeExplicit = (explicit ?? '').trim();
    if (safeExplicit.isNotEmpty) return safeExplicit;
    final viewer = WalletUtils.canonical(viewerWallet);
    if (viewer.isEmpty) return null;

    for (final m in members) {
      final wallet = WalletUtils.canonical(m.user?.walletAddress);
      if (wallet.isNotEmpty && WalletUtils.equals(wallet, viewer)) {
        return m.role;
      }
      if (WalletUtils.equals(m.userId, viewer)) {
        return m.role;
      }
    }
    return null;
  }

  bool _canManageMembers(String? myRole) {
    final my = _rank(myRole);
    if (my == null) return false;
    return my >= (_rank('admin') ?? 4);
  }

  bool _canAssignRole(String? myRole, String targetRole) {
    final my = _rank(myRole);
    final target = _rank(targetRole);
    if (my == null || target == null) return false;
    if (targetRole.toLowerCase() == 'owner') return false;
    return my >= target;
  }

  Future<void> _onInviteChanged(String raw) async {
    _debounce?.cancel();
    final query = raw.trim().replaceFirst(RegExp(r'^@+'), '');
    if (query.length < 2) {
      if (mounted) {
        setState(() {
          _suggestions = <_ProfileSuggestion>[];
          _loadingSuggestions = false;
        });
      }
      return;
    }

    final int seq = ++_requestSeq;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (!mounted) return;
      setState(() => _loadingSuggestions = true);

      try {
        // Prefer lightweight autocomplete endpoint; fall back to full profile search.
        final suggestions =
            await _api.getSearchSuggestions(query: query, limit: 10);
        if (!mounted || seq != _requestSeq) return;

        final profiles = <_ProfileSuggestion>[];
        for (final s in suggestions) {
          final type = (s['type'] ?? '').toString().toLowerCase();
          if (type.isNotEmpty && type != 'profile' && type != 'profiles') {
            continue;
          }

          final username =
              (s['username'] ?? s['text'] ?? s['label'] ?? '').toString();
          if (username.isEmpty) continue;
          profiles.add(_ProfileSuggestion(
            username: username,
            accountId: ProfileIdentityData.accountIdOf(s),
            displayName: (s['displayName'] ??
                        s['display_name'] ??
                        s['subtitle'] ??
                        s['secondaryText'] ??
                        s['secondary_text'] ??
                        '')
                    .toString()
                    .trim()
                    .isEmpty
                ? null
                : (s['displayName'] ??
                        s['display_name'] ??
                        s['subtitle'] ??
                        s['secondaryText'] ??
                        s['secondary_text'])
                    .toString(),
            avatarUrl: (s['avatarUrl'] ??
                        s['avatar_url'] ??
                        s['imageUrl'] ??
                        s['image_url'] ??
                        s['icon'] ??
                        '')
                    .toString()
                    .trim()
                    .isEmpty
                ? null
                : (s['avatarUrl'] ??
                        s['avatar_url'] ??
                        s['imageUrl'] ??
                        s['image_url'] ??
                        s['icon'])
                    .toString(),
          ));
        }

        if (profiles.isNotEmpty) {
          setState(() {
            _suggestions = profiles.take(8).toList(growable: false);
            _loadingSuggestions = false;
          });
          return;
        }

        // Fallback: full search endpoint.
        final resp =
            await _api.search(query: query, type: 'profiles', limit: 8);
        if (!mounted || seq != _requestSeq) return;

        final results = <_ProfileSuggestion>[];
        if (resp['success'] == true) {
          final resultsNode = resp['results'];
          final list = (resultsNode is Map<String, dynamic>)
              ? (resultsNode['profiles'] as List<dynamic>? ?? const [])
              : const [];
          for (final item in list) {
            if (item is! Map) continue;
            final m = item.map((k, v) => MapEntry(k.toString(), v));
            final username = (m['username'] ?? '').toString();
            if (username.isEmpty) continue;
            results.add(_ProfileSuggestion(
              username: username,
              accountId: ProfileIdentityData.accountIdOf(m),
              displayName: (m['displayName'] ?? m['display_name'])?.toString(),
              avatarUrl: (m['avatarUrl'] ?? m['avatar_url'] ?? m['avatar'])
                  ?.toString(),
            ));
          }
        }

        setState(() {
          _suggestions = results;
          _loadingSuggestions = false;
        });
      } catch (_) {
        if (!mounted || seq != _requestSeq) return;
        setState(() {
          _suggestions = <_ProfileSuggestion>[];
          _loadingSuggestions = false;
        });
      }
    });
  }

  Future<void> _sendInvite() async {
    final session = _accountSession();
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final collab = context.read<CollabProvider>();

    final profile = context.read<ProfileProvider>();
    if (profile.isSignedIn != true) {
      // Collaboration actions require authentication; this panel should be hidden
      // when signed out, but guard defensively.
      return;
    }
    final members = collab.collaboratorsFor(widget.entityType, widget.entityId);
    final viewerWallet = (profile.currentUser?.walletAddress ?? '').trim();
    final myRole = _resolveMyRole(widget.myRole, members, viewerWallet);
    if (!_canManageMembers(myRole)) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.collabPanelNoInvitePermission),
          backgroundColor: scheme.surface,
        ),
      );
      return;
    }

    final raw = _inviteController.text.trim();
    final identifier = raw.replaceFirst(RegExp(r'^@+'), '').trim();

    if (identifier.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.collabPanelEnterUsernameOrEmail),
          backgroundColor: scheme.surface,
        ),
      );
      return;
    }

    // Enforce the UX rule: username/email only.
    // If it looks like a wallet address, nudge the user to use a username/email.
    final looksLikeWallet =
        identifier.length >= 32 && !identifier.contains('@');
    if (looksLikeWallet) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.collabPanelUseUsernameOrEmail),
          backgroundColor: scheme.surface,
        ),
      );
      return;
    }

    try {
      await collab.inviteCollaborator(
        entityType: widget.entityType,
        entityId: widget.entityId,
        invitedIdentifier: identifier,
        role: _canAssignRole(myRole, _inviteRole) ? _inviteRole : 'viewer',
      );
      if (!mounted || session != _accountSession()) return;
      setState(() {
        _inviteController.clear();
        _suggestions = <_ProfileSuggestion>[];
        _inviteRole = 'viewer';
      });
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(identifier.contains('@')
              ? l10n.collabInviteByAddressSent(1)
              : l10n.collabPanelInviteSent),
          backgroundColor: scheme.surface,
        ),
      );
    } catch (_) {
      if (!mounted || session != _accountSession()) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.collabPanelInviteFailed),
          backgroundColor: scheme.surface,
        ),
      );
    }
  }

  Future<void> _updateMemberRole(CollabMember member, String newRole) async {
    final session = _accountSession();
    final l10n = AppLocalizations.of(context)!;
    final collab = context.read<CollabProvider>();
    final profile = context.read<ProfileProvider>();
    final members = collab.collaboratorsFor(widget.entityType, widget.entityId);
    final viewerWallet = (profile.currentUser?.walletAddress ?? '').trim();
    final myRole = _resolveMyRole(widget.myRole, members, viewerWallet);

    if (!_canManageMembers(myRole)) return;
    if (!_canAssignRole(myRole, newRole)) return;

    final messenger = ScaffoldMessenger.of(context);
    // collab already read above

    try {
      await collab.updateCollaboratorRole(
        entityType: widget.entityType,
        entityId: widget.entityId,
        memberUserId: member.userId,
        role: newRole,
      );
      if (!mounted || session != _accountSession()) return;
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.collabPanelRoleUpdated)));
    } catch (_) {
      if (!mounted || session != _accountSession()) return;
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.collabPanelRoleUpdateFailed)));
    }
  }

  Future<void> _removeMember(CollabMember member) async {
    final session = _accountSession();
    final l10n = AppLocalizations.of(context)!;
    final collab = context.read<CollabProvider>();
    final profile = context.read<ProfileProvider>();
    final members = collab.collaboratorsFor(widget.entityType, widget.entityId);
    final viewerWallet = (profile.currentUser?.walletAddress ?? '').trim();
    final myRole = _resolveMyRole(widget.myRole, members, viewerWallet);
    if (!_canManageMembers(myRole)) return;

    final messenger = ScaffoldMessenger.of(context);
    final displayName = (member.user?.displayName ?? '').trim();
    final username = (member.user?.username ?? '').trim();
    final name = displayName.isNotEmpty ? displayName : username;

    final ok = await showKubusDialog<bool>(
      context: context,
      builder: (ctx) {
        widget.onOwnedRouteOpened?.call(ModalRoute.of(ctx));
        final l10n = AppLocalizations.of(ctx)!;
        return KubusAlertDialog(
          size: KubusDialogSize.compact,
          title: Text(l10n.collabPanelRemoveConfirmTitle),
          content: Text(
            name.isEmpty
                ? l10n.workRemoveUnnamed
                : l10n.collabPanelRemoveConfirmBody(name),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.commonCancel)),
            ElevatedButton(
                style: kubusDestructiveStyle(ctx),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.commonRemove)),
          ],
        );
      },
    );

    if (ok != true || !mounted || session != _accountSession()) return;

    try {
      await collab.removeCollaborator(
        entityType: widget.entityType,
        entityId: widget.entityId,
        memberUserId: member.userId,
      );
      if (!mounted || session != _accountSession()) return;
      messenger
          .showKubusSnackBar(SnackBar(content: Text(l10n.collabPanelRemoved)));
    } catch (_) {
      if (!mounted || session != _accountSession()) return;
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.collabPanelRemoveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget watchAccount(Widget child) => KubusAccountWatch(
          onChanged: _handleAccountChanged,
          child: child,
        );

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final profile = context.watch<ProfileProvider>();
    if (profile.isSignedIn != true) {
      // Hide collaboration UI when the user is not authenticated.
      return watchAccount(const SizedBox.shrink());
    }

    final collab = context.watch<CollabProvider>();
    if (!_membersReadSettled) {
      return watchAccount(const InlineLoading(height: 2));
    }
    final members = collab.collaboratorsFor(widget.entityType, widget.entityId);
    final viewerWallet = (profile.currentUser?.walletAddress ?? '').trim();
    final myRole = _resolveMyRole(widget.myRole, members, viewerWallet);
    final canManageMembers = _canManageMembers(myRole);
    final quiet = !widget.embedded && !canManageMembers;
    if (!_membersReadSucceeded) {
      return watchAccount(quiet && _membersReadRefused
          ? const SizedBox.shrink()
          : _failedMembersRead(l10n, retrying: _membersLoading));
    }
    if (!canManageMembers && members.isEmpty) {
      if (!_reportedSuccessfulEmpty) {
        _reportedSuccessfulEmpty = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onSuccessfulEmpty?.call();
        });
      }
      return watchAccount(const SizedBox.shrink());
    }

    // Keep member identities fresh (e.g. username/displayName changes).
    _queueMemberProfileResolution(
      members,
      forceRefresh: false,
      readGeneration: _memberReadSeq,
    );

    final type = KubusFamilyType.of(context);
    final emptyText = Text(l10n.collabPanelNoCollaborators, style: type.small);
    // Embedded, the enclosing section names the panel, so the refresh
    // control shares a line with the membership status instead of a title.
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: widget.embedded
                  ? (members.isEmpty && !_membersLoadFailed
                      ? emptyText
                      : const SizedBox.shrink())
                  : Text(
                      l10n.collectionSettingsCollaboration,
                      style: type.subheading,
                    ),
            ),
            if (_membersLoading || collab.isLoading)
              SizedBox(
                width: KubusSizes.trailingChevron + KubusSpacing.xxs,
                height: KubusSizes.trailingChevron + KubusSpacing.xxs,
                child: InlineLoading(tileSize: 4, color: scheme.primary),
              )
            else if (!_membersLoadFailed)
              IconButton(
                tooltip: AppLocalizations.of(context)!.commonRefresh,
                // The sign ends where the field under it ends.
                padding: EdgeInsets.zero,
                alignment: AlignmentDirectional.centerEnd,
                onPressed: _loadMembers,
                icon: KubusIcon(
                  KubusGlyph.refresh,
                  color: KubusFamilyColors.of(context).ink,
                ),
              ),
          ],
        ),
        if (_membersReadSucceeded && canManageMembers) ...[
          _buildInviteSection(myRole: myRole),
          const SizedBox(height: KubusSpacing.sm + KubusSpacing.xs),
        ],
        if (members.isEmpty && !_membersLoadFailed)
          widget.embedded
              ? const SizedBox.shrink()
              : Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: KubusSpacing.sm),
                  child: emptyText,
                )
        else
          Column(
            children: members
                .map((m) => _buildMemberRow(
                      m,
                      canManageMembers: canManageMembers,
                      myRole: myRole,
                    ))
                .toList(growable: false),
          ),
        if (_membersLoadFailed) ...[
          const SizedBox(height: KubusSpace.s8),
          _failedMembersRead(l10n, retrying: _membersLoading),
        ],
      ],
    );

    return watchAccount(content);
  }

  Widget _buildInviteSection({required String? myRole}) {
    final l10n = AppLocalizations.of(context)!;
    final canPickRole = _canManageMembers(myRole);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.collabPanelInviteHint,
            style: KubusFamilyType.of(context).small),
        const SizedBox(height: KubusSpace.s13),
        CreatorTextBox(
          label: l10n.collabPanelUsernameOrEmailHint,
          controller: _inviteController,
          suffix: _inviteController.text.isEmpty
              ? null
              : IconButton(
                  tooltip: l10n.commonClear,
                  onPressed: () => setState(() {
                    _inviteController.clear();
                    _suggestions = <_ProfileSuggestion>[];
                  }),
                  icon: const KubusIcon(KubusGlyph.close),
                ),
          onChanged: (v) {
            setState(() {});
            unawaited(_onInviteChanged(v));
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
        for (final s in _suggestions)
          CreatorListRow(
            title: s.displayName ?? '@${s.username}',
            meta: '@${s.username}',
            thumb: KubusIdentityAvatar(
              avatarUrl: s.avatarUrl,
              wallet: s.username.isNotEmpty
                  ? s.username
                  : (s.displayName ?? 'user'),
              subjectId: s.accountId,
              radius: 27,
              allowFabricatedFallback: true,
              enableProfileNavigation: false,
            ),
            onTap: () => setState(() {
              _inviteController.text = s.username;
              _suggestions = <_ProfileSuggestion>[];
            }),
          ),
        if (canPickRole) ...[
          const SizedBox(height: KubusSpace.s13),
          CreatorChoice<String>(
            label: l10n.collabRoleLabel,
            options: [
              for (final role in _assignableRoles) (role, _roleLabel(role)),
            ],
            selected: _inviteRole,
            onSelected: (v) {
              if (!_canAssignRole(myRole, v)) return;
              setState(() => _inviteRole = v);
            },
          ),
        ],
        const SizedBox(height: KubusSpace.s13),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CreatorButton(
            label: l10n.commonSend,
            filled: false,
            onPressed: () => unawaited(_sendInvite()),
          ),
        ),
      ],
    );
  }

  Widget _buildMemberRow(
    CollabMember member, {
    required bool canManageMembers,
    required String? myRole,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final currentRole = member.role.trim().toLowerCase();
    final user = member.user;
    final wallet = WalletUtils.canonical(user?.walletAddress ?? member.userId);
    final resolved = wallet.isNotEmpty ? _resolvedUsersByWallet[wallet] : null;

    final formatted = CreatorDisplayFormat.format(
      fallbackLabel: l10n.workCollaborator,
      displayName: resolved?.name ?? user?.displayName,
      username: resolved?.username ?? user?.username,
      wallet: wallet,
    );

    final title = formatted.primary;
    final subtitle = formatted.secondary;

    final seed = wallet.isNotEmpty
        ? wallet
        : (subtitle ?? title).replaceFirst('@', '').trim();

    final avatarUrl = (resolved?.profileImageUrl ?? '').trim().isNotEmpty
        ? resolved!.profileImageUrl
        : user?.avatarUrl;

    final canOpenProfile = wallet.isNotEmpty;
    final navUserId = wallet.isNotEmpty ? wallet : member.userId;
    final navUsername = subtitle == null
        ? (title.startsWith('@') ? title.substring(1) : null)
        : subtitle.substring(1);

    const roleWidth = 150.0;
    const radius = KubusSizes.sidebarActionIcon - KubusSpacing.xxs;
    const removeSize = kMinInteractiveDimension;

    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s8),
      child: LayoutBuilder(builder: (context, constraints) {
        // Where the controls would leave the name no room, they stand on a
        // line of their own under it.
        final narrow = canManageMembers &&
            (constraints.maxWidth < 380 ||
                constraints.maxWidth -
                        2 * radius -
                        2 * KubusSpace.s13 -
                        roleWidth -
                        removeSize <
                    120);
        // On its own line the role box grows with the text, and gives up the
        // indent under the avatar before a role is cut.
        final boxWidth = narrow
            ? MediaQuery.textScalerOf(context).scale(roleWidth)
            : roleWidth;
        final indent = 2 * radius + KubusSpace.s13 + boxWidth + removeSize <=
                constraints.maxWidth
            ? 2 * radius + KubusSpace.s13
            : 0.0;
        final identity = InkWell(
          onTap: canOpenProfile
              ? () => unawaited(
                    UserProfileNavigation.open(
                      context,
                      userId: navUserId,
                      username: navUsername,
                    ),
                  )
              : null,
          child: Row(
            children: [
              KubusIdentityAvatar(
                avatarUrl: avatarUrl,
                wallet: seed,
                subjectId: member.userId,
                radius: radius,
                allowFabricatedFallback: true,
                enableProfileNavigation: false,
              ),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: type.rowTitle,
                      maxLines: narrow ? 3 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: type.small,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
        final role = !canManageMembers
            ? null
            : SizedBox(
                width: boxWidth,
                child: Semantics(
                  label: l10n.collabRoleLabel,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.ink, width: 2),
                    ),
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
                      child: KubusDropdown<String>(
                        key: ValueKey<String>('memberRole:${member.userId}'),
                        // Closed, the menu keeps to its box and a long role ends
                        // in an ellipsis. Opened, it grows with the text size so
                        // that every role can be read in full.
                        icon: const KubusIcon(KubusGlyph.chevron, size: 18),
                        menuWidth: math.min(
                          MediaQuery.textScalerOf(context).scale(150),
                          MediaQuery.sizeOf(context).width -
                              2 * KubusSpacing.md,
                        ),
                        style: type.body,
                        // A role this list does not offer is named, never
                        // blank.
                        value: _assignableRoles.contains(currentRole)
                            ? currentRole
                            : null,
                        hint: _closedRole(member.role),
                        selectedItemBuilder: (_) => [
                          for (final role in _assignableRoles)
                            _closedRole(role),
                        ],
                        items: [
                          for (final role in _assignableRoles)
                            DropdownMenuItem(
                                value: role, child: Text(_roleLabel(role))),
                        ],
                        onChanged: (v) {
                          if (v == null || v == currentRole) return;
                          unawaited(_updateMemberRole(member, v));
                        },
                      ),
                    ),
                  ),
                ),
              );
        final remove = !canManageMembers
            ? null
            : SizedBox.square(
                dimension: removeSize,
                child: IconButton(
                  tooltip: l10n.commonRemove,
                  onPressed: () => unawaited(_removeMember(member)),
                  icon: KubusIcon(KubusGlyph.close, color: colors.ink),
                ),
              );
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              identity,
              const SizedBox(height: KubusSpace.s8),
              Padding(
                padding: EdgeInsetsDirectional.only(start: indent),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [Flexible(child: role!), remove!],
                ),
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: identity),
            const SizedBox(width: KubusSpace.s13),
            role ?? Text(_roleLabel(member.role), style: type.small),
            if (remove != null) remove,
          ],
        );
      }),
    );
  }

  static const List<String> _assignableRoles = <String>[
    'viewer',
    'curator',
    'editor',
    'publisher',
    'admin',
  ];

  Widget _closedRole(String role) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(_roleLabel(role),
            maxLines: 1, overflow: TextOverflow.ellipsis),
      );

  String _roleLabel(String raw) {
    final l10n = AppLocalizations.of(context)!;
    final r = raw.trim().toLowerCase();
    switch (r) {
      case 'owner':
      case 'author':
      case 'creator':
        return l10n.commonOwner;
      case 'admin':
        return l10n.collabRoleAdmin;
      case 'publisher':
        return l10n.collabRolePublisher;
      case 'editor':
        return l10n.collabRoleEditor;
      case 'curator':
        return l10n.collabRoleCurator;
      case 'viewer':
        return l10n.collabRoleViewer;
      default:
        // Never passed off as a role it is not.
        return raw.trim();
    }
  }
}

@immutable
class _ProfileSuggestion {
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final String? accountId;

  const _ProfileSuggestion({
    required this.username,
    this.accountId,
    this.displayName,
    this.avatarUrl,
  });
}
