import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/profile_identity_data.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/public_entity_takeover_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/share/share_types.dart';
import '../../services/account_cache_store.dart';
import '../../services/account_identity.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_package_prefetcher.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/wallet_utils.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/profile/profile_people_list.dart';
import '../../widgets/states/kubus_product_states.dart';
import '../desktop/desktop_shell_scope.dart';

enum ProfilePeopleScreenKind { followers, following }

/// How many people one read asks the server for.
const int profilePeoplePageSize = 50;

typedef ProfilePeoplePageLoader = Future<List<Map<String, dynamic>>> Function(
  int page, {
  required bool force,
});

/// A server-paged list of the people around one profile.
class ProfilePeopleScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const ProfilePeopleScreen({
    super.key,
    required this.walletAddress,
    required this.kind,
    required this.pageLoader,
    this.totalCount,
    this.initialRows,
    this.refreshOnOpen = false,
    this.embedded = false,
    @visibleForTesting this.prefetchPeople = true,
  });

  final String walletAddress;
  final ProfilePeopleScreenKind kind;
  final ProfilePeoplePageLoader pageLoader;
  final int? totalCount;
  final List<Map<String, dynamic>>? initialRows;
  final bool refreshOnOpen;
  final bool embedded;
  final bool prefetchPeople;

  @override
  KubusPlace? get desktopPlace => KubusPlace.community;

  @override
  State<ProfilePeopleScreen> createState() => _ProfilePeopleScreenState();
}

class _ProfilePeopleScreenState extends State<ProfilePeopleScreen> {
  List<Map<String, dynamic>>? _rows;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  Object? _error;
  int? _failedPage;
  int _nextPage = 1;

  /// People read so far whose profile is not public. They have no row, but
  /// they count, so the figure agrees with the profile's own.
  int _notPublicCount = 0;
  final Set<String> _notPublicMoments = <String>{};
  int _requestEpoch = 0;
  CommunityHubProvider? _owner;
  int? _ownerSession;
  AccountCacheScope? _accountScope;
  bool _didResolveOwner = false;

  @override
  void initState() {
    super.initState();
    _rows = _copyRows(widget.initialRows);
    _isLoading = _rows == null || _rows!.isEmpty;
    AccountIdentity.addListener(_identityChanged);
    AccountIdentity.addSessionStartListener(_identityChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadFirst(force: widget.refreshOnOpen));
    });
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
    _owner?.removeListener(_ownerChanged);
    _owner = owner;
    _ownerSession = owner?.session;
    _accountScope = AccountCacheScope.capture();
    _didResolveOwner = true;
    owner?.addListener(_ownerChanged);
  }

  @override
  void didUpdateWidget(covariant ProfilePeopleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (WalletUtils.canonical(oldWidget.walletAddress) ==
            WalletUtils.canonical(widget.walletAddress) &&
        oldWidget.kind == widget.kind) {
      return;
    }
    _resetForAccount();
  }

  @override
  void dispose() {
    _owner?.removeListener(_ownerChanged);
    AccountIdentity.removeListener(_identityChanged);
    AccountIdentity.removeSessionStartListener(_identityChanged);
    _requestEpoch++;
    super.dispose();
  }

  static List<Map<String, dynamic>>? _copyRows(
    List<Map<String, dynamic>>? rows,
  ) =>
      rows?.map((row) => Map<String, dynamic>.from(row)).toList();

  void _identityChanged() {
    if (!mounted || _owner != null) return;
    final nextScope = AccountCacheScope.capture();
    final previous = _accountScope;
    if (previous != null &&
        previous.account == nextScope.account &&
        previous.generation == nextScope.generation) {
      return;
    }
    _accountScope = nextScope;
    _resetForAccount();
  }

  void _ownerChanged() {
    final owner = _owner;
    if (!mounted || owner == null || owner.session == _ownerSession) return;
    _ownerSession = owner.session;
    _accountScope = AccountCacheScope.capture();
    _resetForAccount();
  }

  void _resetForAccount() {
    _requestEpoch++;
    setState(() {
      _rows = null;
      _isLoading = true;
      _isLoadingMore = false;
      _hasMore = true;
      _error = null;
      _failedPage = null;
      _nextPage = 1;
      _notPublicCount = 0;
    });
    unawaited(_loadFirst(force: true));
  }

  _ProfilePeopleRequestFence _captureFence() => _ProfilePeopleRequestFence(
        owner: _owner,
        ownerSession: _ownerSession,
        accountScope: AccountCacheScope.capture(),
      );

  bool _isCurrent(int request, _ProfilePeopleRequestFence fence) =>
      mounted &&
      request == _requestEpoch &&
      fence.accountScope.isCurrent &&
      (fence.owner == null || fence.owner!.session == fence.ownerSession);

  Future<void> _loadFirst({required bool force}) async {
    final request = ++_requestEpoch;
    final fence = _captureFence();
    setState(() {
      _isLoading = _rows == null || _rows!.isEmpty;
      _isLoadingMore = false;
      _error = null;
      _failedPage = null;
    });
    try {
      final page = await widget.pageLoader(1, force: force);
      if (!_isCurrent(request, fence)) return;
      _notPublicMoments.clear();
      final merged = _merge(const [], page);
      setState(() {
        _rows = merged.rows;
        _notPublicCount = merged.notPublic;
        _isLoading = false;
        _error = null;
        _failedPage = null;
        _nextPage = 2;
        _hasMore = page.length >= profilePeoplePageSize;
      });
      if (widget.prefetchPeople) _prefetchVisible(merged.rows);
    } catch (error) {
      if (!_isCurrent(request, fence)) return;
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        _error = error;
        _failedPage = 1;
      });
    }
  }

  Future<void> _loadNext({int? retryPage}) async {
    if (_isLoadingMore || _isLoading) return;
    final pageNumber = retryPage ?? _nextPage;
    if (pageNumber != _nextPage && pageNumber != _failedPage) return;
    final previousRows = _rows ?? const <Map<String, dynamic>>[];
    final request = ++_requestEpoch;
    final fence = _captureFence();
    setState(() {
      _isLoadingMore = true;
      _error = null;
      _failedPage = null;
    });
    try {
      final page =
          await widget.pageLoader(pageNumber, force: retryPage != null);
      if (!_isCurrent(request, fence)) return;
      final merged = _merge(previousRows, page);
      setState(() {
        _rows = merged.rows;
        _notPublicCount += merged.notPublic;
        _isLoadingMore = false;
        _error = null;
        _failedPage = null;
        _nextPage = pageNumber + 1;
        _hasMore = page.length >= profilePeoplePageSize;
      });
      if (widget.prefetchPeople) _prefetchVisible(page);
    } catch (error) {
      if (!_isCurrent(request, fence)) return;
      setState(() {
        _isLoadingMore = false;
        _error = error;
        _failedPage = pageNumber;
      });
    }
  }

  /// Adds a page to the rows already read. Somebody who starts or stops
  /// following between two reads moves the server's pages by one, so a person
  /// named twice stands once. A person without a public profile arrives without
  /// any name and is only counted. The moment of the follow is all that tells
  /// such a row from another, so one already met on an earlier page is not
  /// counted again; within one page no row comes twice.
  ({List<Map<String, dynamic>> rows, int notPublic}) _merge(
    List<Map<String, dynamic>> existing,
    List<Map<String, dynamic>> page,
  ) {
    final seen = <String>{
      for (final row in existing)
        if (ProfilePersonEntry.identityKeyFromPayload(row) case final key?) key,
    };
    final rows = <Map<String, dynamic>>[...existing];
    var notPublic = 0;
    final moments = <String>[];
    for (final row in page) {
      final key = ProfilePersonEntry.identityKeyFromPayload(row);
      if (key == null) {
        final moment = row['followedAt']?.toString() ?? '';
        if (_notPublicMoments.contains(moment)) continue;
        if (moment.isNotEmpty) moments.add(moment);
        notPublic++;
      } else if (seen.add(key)) {
        rows.add(Map<String, dynamic>.from(row));
      }
    }
    _notPublicMoments.addAll(moments);
    return (rows: rows, notPublic: notPublic);
  }

  void _prefetchVisible(List<Map<String, dynamic>> rows) {
    for (final row in rows.take(10)) {
      final wallet = ProfilePersonEntry.walletFromPayload(row);
      if (wallet != null) ProfilePackagePrefetcher.prefetchVisible(wallet);
    }
  }

  Future<void> _retry() async {
    if (_failedPage == 1) {
      await _loadFirst(force: true);
      return;
    }
    final page = _failedPage;
    if (page != null) await _loadNext(retryPage: page);
  }

  void _openPerson(ProfilePersonEntry entry) {
    final payload = entry.payload;
    if (payload == null) return;
    final identity = ProfileIdentityData.fromIdentityPayload(
      {'author': payload},
      fallbackLabel: entry.primary,
    );
    openProfileIdentity(context, identity);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = context.watch<ProfileProvider>();
    final following = widget.kind == ProfilePeopleScreenKind.following;
    final viewerWallet = profile.currentUser?.walletAddress;
    // "Following" names the reader's own list; another person's list says that
    // this person follows. The hints speak to the owner alone.
    final own = WalletUtils.equals(viewerWallet, widget.walletAddress);
    final title = following
        ? own
            ? l10n.userProfileFollowingStatLabel
            : l10n.profileViewedFollowingCountLabel
        : l10n.userProfileFollowersStatLabel;
    final rows = _rows;
    final entries =
        rows?.map((row) => ProfilePersonEntry.fromPayload(row, l10n)).toList();
    // Once the whole list is read its own length is the newer figure.
    final complete = _error == null && _nextPage > 1 && !_hasMore;
    final count =
        complete ? (rows?.length ?? 0) + _notPublicCount : widget.totalCount;
    final failure = _error != null && rows != null && rows.isNotEmpty;
    final wide = MediaQuery.sizeOf(context).width >= KubusGrid.desktopFrom;

    return KubusPage(
      title: title,
      place: KubusPlace.community,
      embedded: widget.embedded,
      shellMenu: widget.embedded,
      underHighEnd: count == null || count == 0
          ? null
          : Text(
              count.toString(),
              style: KubusFamilyType.of(context).numeral,
              textAlign: TextAlign.end,
            ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(
              left: wide ? KubusSpace.s21 : 0,
              right: wide ? KubusSpace.s21 : 0,
              bottom: KubusSpace.s34,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (failure && _failedPage == 1) ...[
                  _readFailure(l10n),
                  const SizedBox(height: KubusSpace.s34),
                ],
                ProfilePeopleList(
                  entries: entries,
                  isLoading: _isLoading,
                  error: _error,
                  onRetry: _retry,
                  emptyTitle: following
                      ? l10n.userProfileNoFollowingTitle
                      : l10n.userProfileNoFollowersTitle,
                  emptyDescription: !own
                      ? ''
                      : following
                          ? l10n.userProfileNoFollowingDescription
                          : l10n.userProfileNoFollowersDescription,
                  viewerWallet: viewerWallet,
                  showGuestFollowAction: !profile.isSignedIn,
                  contextualReturnRoute:
                      PublicEntityTakeoverProvider.returnRouteOr(
                    context,
                    ShareEntityType.profile,
                    widget.walletAddress,
                    '/u/${Uri.encodeComponent(widget.walletAddress)}',
                  ),
                  shrinkWrap: true,
                  onOpen: _openPerson,
                ),
                if (failure && _failedPage != 1) ...[
                  const SizedBox(height: KubusSpace.s34),
                  _readFailure(l10n),
                ],
                if (complete && _notPublicCount > 0) ...[
                  const SizedBox(height: KubusSpace.s34),
                  Text(
                    l10n.profilePeopleNotPublic(_notPublicCount),
                    style: KubusFamilyType.of(context).small,
                  ),
                ],
                if (_isLoadingMore) ...[
                  const SizedBox(height: KubusSpace.s34),
                  const KubusSectionLoading(rows: 2, rowHeight: 64),
                ],
                if (!_isLoading &&
                    !_isLoadingMore &&
                    _error == null &&
                    _nextPage > 1 &&
                    _hasMore) ...[
                  const SizedBox(height: KubusSpace.s34),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: HomeLink(
                      l10n.savedItemsLoadMoreButton,
                      () => unawaited(_loadNext()),
                      start: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _readFailure(AppLocalizations l10n) => Semantics(
        liveRegion: true,
        child: HomeMessage(l10n.commonDidNotLoad, retry: _retry),
      );
}

class _ProfilePeopleRequestFence {
  const _ProfilePeopleRequestFence({
    required this.owner,
    required this.ownerSession,
    required this.accountScope,
  });

  final CommunityHubProvider? owner;
  final int? ownerSession;
  final AccountCacheScope accountScope;
}
