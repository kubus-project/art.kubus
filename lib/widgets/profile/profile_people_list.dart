import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/profile_identity_data.dart';
import '../../providers/community_hub_provider.dart';
import '../../services/account_cache_store.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../services/user_service.dart';
import '../../utils/creator_display_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/wallet_utils.dart';
import '../identity/kubus_identity_avatar.dart';
import '../common/kubus_glyph.dart';
import '../home/home_parts.dart';
import '../inline_loading.dart';
import '../kubus_snackbar.dart';
import '../states/kubus_product_states.dart';

/// One row of a followers/following list.
@immutable
class ProfilePersonEntry {
  const ProfilePersonEntry({
    required this.wallet,
    required this.primary,
    this.secondary,
    this.avatarUrl,
    this.isVerified = false,
    this.isArtist = false,
    this.isInstitution = false,
    this.username,
    this.payload,
  });

  final String wallet;
  final String primary;

  /// The handle, when the account has one.
  final String? secondary;
  final String? avatarUrl;
  final bool isVerified;

  /// Roles the payload or cached profile states; both can hold at once.
  /// False is "not stated", never inferred.
  final bool isArtist;
  final bool isInstitution;
  final String? username;
  final Map<String, dynamic>? payload;

  /// The wallet a row names, or null for an account without one.
  static String? walletFromPayload(Map<String, dynamic> row) {
    final value = row['walletAddress'] ?? row['wallet_address'] ?? row['id'];
    final wallet = value?.toString().trim() ?? '';
    return wallet.isEmpty ? null : WalletUtils.canonical(wallet);
  }

  /// What tells two rows apart: the wallet, else the handle, else the name.
  /// Null when the server names nobody, which is how a profile that is not
  /// public arrives.
  static String? identityKeyFromPayload(Map<String, dynamic> row) {
    final wallet = walletFromPayload(row);
    if (wallet != null) return wallet;
    for (final field in ['username', 'displayName', 'display_name']) {
      final value = row[field]?.toString().trim() ?? '';
      if (value.isNotEmpty) return '$field:$value';
    }
    return null;
  }

  factory ProfilePersonEntry.fromPayload(
    Map<String, dynamic> row,
    AppLocalizations l10n,
  ) {
    String? stringOrNull(dynamic value) {
      if (value == null) return null;
      final text = value.toString().trim();
      return text.isEmpty ? null : text;
    }

    bool statedBool(dynamic value) {
      if (value is bool) return value;
      if (value is num) return value != 0;
      final text = value?.toString().trim().toLowerCase();
      return text == 'true' || text == '1' || text == 'yes';
    }

    final rawUsername = stringOrNull(row['username']) ?? '';
    final username = rawUsername.startsWith('@')
        ? rawUsername.substring(1).trim()
        : rawUsername;
    final wallet = stringOrNull(
          row['walletAddress'] ?? row['wallet_address'] ?? row['id'],
        ) ??
        '';
    final cachedUser =
        wallet.isNotEmpty ? UserService.getCachedUser(wallet) : null;
    final displayName = stringOrNull(
          row['displayName'] ?? row['display_name'] ?? row['name'],
        ) ??
        cachedUser?.name;
    final avatarUrl = stringOrNull(
          row['profileImageUrl'] ??
              row['avatar'] ??
              row['avatarUrl'] ??
              row['avatar_url'],
        ) ??
        cachedUser?.profileImageUrl;
    final resolvedUsername =
        username.isNotEmpty ? username : (cachedUser?.username ?? '').trim();
    final formatted = CreatorDisplayFormat.format(
      fallbackLabel: l10n.commonUnknownArtist,
      displayName: displayName,
      username: resolvedUsername,
      wallet: wallet,
    );
    return ProfilePersonEntry(
      wallet: wallet,
      primary: formatted.primary,
      secondary: formatted.secondary,
      avatarUrl: avatarUrl,
      username: resolvedUsername.isEmpty ? null : resolvedUsername,
      isVerified: statedBool(row['isVerified'] ?? row['is_verified']) ||
          (cachedUser?.isVerified ?? false),
      isArtist: statedBool(row['isArtist'] ?? row['is_artist']) ||
          (cachedUser?.isArtist ?? false),
      isInstitution:
          statedBool(row['isInstitution'] ?? row['is_institution']) ||
              (cachedUser?.isInstitution ?? false),
      payload: Map<String, dynamic>.unmodifiable(row),
    );
  }
}

/// PRODUCT v5 followers / following list.
///
/// Rows lead with identity (avatar, name, verified mark), then role context
/// when it is known, then the handle. For a signed-in viewer each row has a
/// Follow / Following toggle whose state comes from the viewer's real
/// following set (one `GET /following/<viewer>`), never assumed. No stats,
/// no wallet data, no cards.
class ProfilePeopleList extends StatefulWidget {
  const ProfilePeopleList({
    super.key,
    required this.entries,
    required this.onOpen,
    required this.emptyTitle,
    required this.emptyDescription,
    this.isLoading = false,
    this.error,
    this.onRetry,
    this.viewerWallet,
    this.viewerFollowingLoader,
    this.viewerFollowMutation,
    this.showGuestFollowAction = false,
    this.onGuestFollow,
    this.contextualReturnRoute,
    this.shrinkWrap = false,
  });

  final List<ProfilePersonEntry>? entries;
  final ValueChanged<ProfilePersonEntry> onOpen;
  final String emptyTitle;
  final String emptyDescription;
  final bool isLoading;
  final Object? error;
  final VoidCallback? onRetry;

  /// The signed-in viewer's wallet; their own row never shows a toggle.
  final String? viewerWallet;

  /// Test seam: returns the viewer's followed wallets, or null when there is
  /// no signed-in viewer or the set is unavailable. Defaults to
  /// [UserService.getKnownFollowingUsers].
  final Future<Set<String>?> Function()? viewerFollowingLoader;

  /// Test seam for a follow mutation that can be held across an account reset.
  final Future<UserFollowMutationResult> Function(
    ProfilePersonEntry entry,
    bool shouldFollow,
  )? viewerFollowMutation;

  /// A guest gets a Follow action that opens contextual sign-in, not a toggle.
  final bool showGuestFollowAction;
  final ValueChanged<ProfilePersonEntry>? onGuestFollow;
  final String? contextualReturnRoute;

  /// The page owns scrolling when true; the row list then measures into its
  /// parent scroll view.
  final bool shrinkWrap;

  @override
  State<ProfilePeopleList> createState() => _ProfilePeopleListState();
}

class _ProfilePeopleListState extends State<ProfilePeopleList> {
  Set<String>? _viewerFollowing;
  final Set<String> _pending = <String>{};
  CommunityHubProvider? _owner;
  AccountCacheScope? _accountScope;
  int? _session;
  bool _didResolveOwner = false;

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_identityChanged);
    AccountIdentity.addSessionStartListener(_identityChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CommunityHubProvider? owner;
    try {
      owner = context.read<CommunityHubProvider>();
    } on ProviderNotFoundException {
      owner = null;
    }
    if (_didResolveOwner && identical(_owner, owner)) return;
    _didResolveOwner = true;
    _owner?.removeListener(_ownerChanged);
    _owner = owner;
    _accountScope = AccountCacheScope.capture();
    _session = owner?.session ?? _accountScope!.generation;
    _viewerFollowing = null;
    _pending.clear();
    owner?.addListener(_ownerChanged);
    _loadViewerFollowing();
  }

  void _identityChanged() {
    if (!mounted || _owner != null) return;
    final nextScope = AccountCacheScope.capture();
    final previousScope = _accountScope;
    if (previousScope != null &&
        previousScope.account == nextScope.account &&
        previousScope.generation == nextScope.generation) {
      return;
    }
    _accountScope = nextScope;
    _session = nextScope.generation;
    _resetFollowingForNewSession();
  }

  void _ownerChanged() {
    final owner = _owner;
    if (!mounted || owner == null || _session == owner.session) return;
    _session = owner.session;
    _accountScope = AccountCacheScope.capture();
    _resetFollowingForNewSession();
  }

  void _resetFollowingForNewSession() {
    setState(() {
      _viewerFollowing = null;
      _pending.clear();
    });
    unawaited(_loadViewerFollowing());
  }

  Future<void> _loadViewerFollowing() async {
    final fence = _ProfilePeopleListFence(_owner);
    final loader = widget.viewerFollowingLoader ?? _defaultViewerFollowing;
    try {
      final set = await loader();
      if (!mounted || !fence.isCurrent) return;
      setState(() => _viewerFollowing = set);
    } catch (_) {
      if (!mounted || !fence.isCurrent) return;
      // Without a trustworthy follow set the rows show no toggle.
    }
  }

  static Future<Set<String>?> _defaultViewerFollowing() async {
    // Credential fact gating a network read; not identity display.
    if (!BackendApiService().hasAuthSession) return null;
    // Null (no toggles) when the follow set is unavailable, never an empty
    // set that would render "Follow" on accounts the viewer already follows.
    final wallets = await UserService.getKnownFollowingUsers();
    return wallets?.map(WalletUtils.canonical).toSet();
  }

  Future<void> _toggle(ProfilePersonEntry entry, bool follow) async {
    final key = WalletUtils.canonical(entry.wallet);
    final fence = _ProfilePeopleListFence(_owner);
    final actionKey = '${fence.generation}:$key';
    if (key.isEmpty || _pending.contains(actionKey)) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _pending.add(actionKey));
    try {
      final result = await (widget.viewerFollowMutation?.call(entry, follow) ??
          UserService.setFollowState(
            entry.wallet,
            shouldFollow: follow,
            displayName: entry.primary,
            username: entry.username,
            avatarUrl: entry.avatarUrl,
          ));
      if (!mounted || !fence.isCurrent) return;
      setState(() {
        final next = {...?_viewerFollowing};
        result.isFollowing ? next.add(key) : next.remove(key);
        _viewerFollowing = next;
      });
    } catch (_) {
      if (!mounted || !fence.isCurrent) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.userProfileFollowUpdateFailedToast)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (mounted && fence.isCurrent) {
        setState(() => _pending.remove(actionKey));
      }
    }
  }

  Future<void> _followAfterAuthentication(ProfilePersonEntry entry) async {
    final l10n = AppLocalizations.of(context)!;
    final target = entry.wallet.trim();
    if (target.isEmpty) return;
    final authenticated = await const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.commonFollow.toLowerCase(),
      returnRoute:
          widget.contextualReturnRoute ?? '/u/${Uri.encodeComponent(target)}',
      actionType: PendingActionType.follow,
      targetType: PendingActionTargetType.user,
      targetId: target,
      targetLabel: entry.primary,
      sourceScreen: 'profile_people',
    );
    if (!authenticated || !mounted) return;
    await _toggle(entry, true);
  }

  void _handleGuestFollow(ProfilePersonEntry entry) {
    final handler = widget.onGuestFollow;
    if (handler != null) {
      handler(entry);
      return;
    }
    unawaited(_followAfterAuthentication(entry));
  }

  @override
  void dispose() {
    _owner?.removeListener(_ownerChanged);
    AccountIdentity.removeListener(_identityChanged);
    AccountIdentity.removeSessionStartListener(_identityChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ProfilePeopleList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (WalletUtils.canonical(oldWidget.viewerWallet ?? '') ==
        WalletUtils.canonical(widget.viewerWallet ?? '')) {
      return;
    }
    _viewerFollowing = null;
    _pending.clear();
    unawaited(_loadViewerFollowing());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading && (widget.entries?.isEmpty ?? true)) {
      return const KubusSectionLoading(rows: 5, rowHeight: 64);
    }
    if (widget.error != null && (widget.entries?.isEmpty ?? true)) {
      return Semantics(
        liveRegion: true,
        child: HomeMessage(
          AppLocalizations.of(context)!.commonDidNotLoad,
          retry: widget.onRetry,
        ),
      );
    }
    final entries = widget.entries ?? const <ProfilePersonEntry>[];
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          vertical: KubusSpace.s34,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.emptyTitle,
              style: KubusFamilyType.of(context).subheading,
            ),
            if (widget.emptyDescription.isNotEmpty) ...[
              const SizedBox(height: KubusSpace.s13),
              Text(
                widget.emptyDescription,
                style: KubusFamilyType.of(context).body,
              ),
            ],
          ],
        ),
      );
    }

    final session = _session ?? AccountCacheStore.generation;
    final viewerWallet = WalletUtils.canonical(widget.viewerWallet ?? '');
    return ListView.builder(
      shrinkWrap: widget.shrinkWrap,
      physics: widget.shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.zero,
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final key = WalletUtils.canonical(entry.wallet);
        final following = _viewerFollowing;
        final showToggle =
            following != null && key.isNotEmpty && key != viewerWallet;
        final showGuestAction = widget.showGuestFollowAction &&
            viewerWallet.isEmpty &&
            key.isNotEmpty;
        return ProfilePersonRow(
          entry: entry,
          onOpen: key.isEmpty ? null : () => widget.onOpen(entry),
          isFollowing: showToggle ? following.contains(key) : null,
          isBusy: _pending.contains('$session:$key'),
          onToggleFollow: showToggle ? (v) => _toggle(entry, v) : null,
          onGuestFollow:
              showGuestAction ? () => _handleGuestFollow(entry) : null,
          bottomGap: index + 1 == entries.length ? 0 : KubusSpace.s13,
        );
      },
    );
  }
}

class _ProfilePeopleListFence {
  _ProfilePeopleListFence(this.owner)
      : session = owner?.session,
        accountScope = AccountCacheScope.capture();

  final CommunityHubProvider? owner;
  final int? session;
  final AccountCacheScope accountScope;

  int get generation => session ?? accountScope.generation;

  bool get isCurrent =>
      accountScope.isCurrent && (owner == null || owner!.session == session);
}

/// A flat person row: identity first, role context, handle, follow toggle.
class ProfilePersonRow extends StatelessWidget {
  const ProfilePersonRow({
    super.key,
    required this.entry,
    required this.onOpen,
    this.isFollowing,
    this.isBusy = false,
    this.onToggleFollow,
    this.onGuestFollow,
    this.bottomGap = 0,
  });

  final ProfilePersonEntry entry;
  final VoidCallback? onOpen;

  /// Null hides the toggle (guest viewer, own row, or unknown state).
  final bool? isFollowing;
  final bool isBusy;
  final ValueChanged<bool>? onToggleFollow;
  final VoidCallback? onGuestFollow;
  final double bottomGap;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final type = KubusFamilyType.of(context);
    final hasFollowAction = isFollowing != null || onGuestFollow != null;
    final follow = hasFollowAction
        ? _FollowToggle(
            name: entry.primary,
            isFollowing: isFollowing,
            isBusy: isBusy,
            onChanged: onToggleFollow,
            onGuestPressed: onGuestFollow,
          )
        : null;
    final avatar = KubusIdentityAvatar(
      wallet: entry.wallet,
      subjectId: switch (entry.payload) {
        final row? => ProfileIdentityData.accountIdOf(row),
        null => null,
      },
      avatarUrl: entry.avatarUrl,
      radius: 24,
      enableProfileNavigation: false,
      isArtist: entry.isArtist,
      isInstitution: entry.isInstitution,
      isVerified: entry.isVerified,
    );
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(entry.primary, style: type.rowTitle),
        if (entry.secondary != null) Text(entry.secondary!, style: type.small),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Large text on a phone: portrait, name and action stand under each
        // other, so that no name breaks inside a word.
        final stacked = MediaQuery.textScalerOf(context).scale(17) >= 25.5 &&
            constraints.maxWidth < 420;
        final identityTarget = Semantics(
          button: onOpen != null,
          child: InkWell(
            onTap: onOpen,
            focusColor: roles.focus.withValues(alpha: 0.12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
                child: stacked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          avatar,
                          const SizedBox(height: KubusSpace.s8),
                          names,
                        ],
                      )
                    : Row(
                        children: [
                          avatar,
                          const SizedBox(width: KubusSpace.s13),
                          Expanded(child: names),
                        ],
                      ),
              ),
            ),
          ),
        );
        final row = stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  identityTarget,
                  if (follow != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: follow,
                    ),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: identityTarget),
                  if (follow != null) ...[
                    const SizedBox(width: KubusSpace.s13),
                    follow,
                  ],
                ],
              );
        return Padding(
          padding: EdgeInsets.only(bottom: bottomGap),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: row,
          ),
        );
      },
    );
  }
}

class _FollowToggle extends StatelessWidget {
  const _FollowToggle({
    required this.name,
    required this.isFollowing,
    required this.isBusy,
    required this.onChanged,
    required this.onGuestPressed,
  });

  final String name;
  final bool? isFollowing;
  final bool isBusy;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onGuestPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final guestAction = isFollowing == null;
    final currentFollowing = isFollowing ?? false;
    final enabled =
        !isBusy && (guestAction ? onGuestPressed != null : onChanged != null);
    return Semantics(
      container: true,
      button: true,
      toggled: guestAction ? null : currentFollowing,
      enabled: enabled,
      label: l10n.peopleFollowToggleSemantic(name),
      excludeSemantics: true,
      onTap: !enabled
          ? null
          : guestAction
              ? onGuestPressed
              : () => onChanged!(!currentFollowing),
      child: isBusy
          ? const SizedBox.square(
              dimension: 44,
              child: Center(child: InlineLoading(width: 21, height: 21)),
            )
          : HomeLink(
              currentFollowing ? l10n.commonFollowing : l10n.commonFollow,
              guestAction
                  ? onGuestPressed ?? () {}
                  : () => onChanged?.call(!currentFollowing),
              icon: currentFollowing ? KubusGlyph.check : KubusGlyph.add,
              start: true,
            ),
    );
  }
}
