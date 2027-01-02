import 'package:flutter/material.dart';

import '../../community/community_interactions.dart';
import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../models/profile_identity_data.dart';
import '../../providers/community_session.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_identity_navigation.dart';
import '../../utils/profile_handle.dart';
import '../../utils/search_suggestions.dart';
import '../../utils/wallet_utils.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_sheet.dart';
import '../common/programme_load_failure.dart';
import '../identity/kubus_identity_avatar.dart';
import '../inline_loading.dart';

/// Who liked a post or a comment.
Future<void> showCommunityLikesSheet({
  required BuildContext context,
  required String title,
  required Future<List<CommunityLikeUser>> Function() loader,
  required String Function(DateTime likedAt) formatTimeAgo,
  required String unnamedUserLabel,
  ValueChanged<ProfileIdentityData>? onOpenProfileIdentity,
  bool allowFabricatedFallback = false,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showKubusSheet<void>(
    context: context,
    title: title,
    builder: (_) => _CommunityPeopleSheetContent(
      loader: () async => [
        for (final user in await loader())
          _CommunityPerson(
            identity: user.profileIdentityData,
            handle: _secondName(
              user.profileIdentityData,
              ProfileHandle.normalize(user.username),
            ),
            at: user.likedAt,
          ),
      ],
      emptyTitle: l10n.postDetailNoLikesTitle,
      emptyDescription: l10n.postDetailNoLikesDescription,
      formatTimeAgo: formatTimeAgo,
      unnamedUserLabel: unnamedUserLabel,
      onOpenProfileIdentity: onOpenProfileIdentity,
      allowFabricatedFallback: allowFabricatedFallback,
    ),
  );
}

/// Who reposted a post, with the words they added.
Future<void> showCommunityRepostsSheet({
  required BuildContext context,
  required Future<List<Map<String, dynamic>>> Function() loader,
  required String Function(DateTime repostedAt) formatTimeAgo,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showKubusSheet<void>(
    context: context,
    title: l10n.communityRepostedByTitle,
    builder: (_) => _CommunityPeopleSheetContent(
      loader: () async => [
        for (final repost in await loader())
          _CommunityPerson.fromRepost(repost, l10n.commonUnnamed),
      ],
      emptyTitle: l10n.communityNoRepostsTitle,
      emptyDescription: l10n.communityNoRepostsDescription,
      formatTimeAgo: formatTimeAgo,
      unnamedUserLabel: l10n.commonUnnamed,
      onOpenProfileIdentity: null,
      allowFabricatedFallback: false,
    ),
  );
}

/// What tells two people of the same name apart: the handle, or the shortened
/// wallet of someone without one, where the app shows wallets at all.
String? _secondName(ProfileIdentityData identity, String? handle) {
  if (handle != null) return handle;
  if (!AppConfig.web3Enabled) return null;
  final wallet = identity.walletSeed.trim();
  return WalletUtils.looksLikeWallet(wallet) ? maskWallet(wallet) : null;
}

class _CommunityPerson {
  const _CommunityPerson({
    required this.identity,
    required this.handle,
    this.words,
    this.at,
  });

  factory _CommunityPerson.fromRepost(
    Map<String, dynamic> repost,
    String unnamedUserLabel,
  ) {
    final user = repost['user'];
    final identity = communityRepostIdentityDataFromPayload(
      user is Map ? Map<String, dynamic>.from(user) : null,
      fallbackLabel: unnamedUserLabel,
    );
    final words = repost['repostComment']?.toString().trim() ?? '';
    return _CommunityPerson(
      identity: identity,
      handle: _secondName(identity, identity.handle),
      words: words.isEmpty ? null : words,
      at: DateTime.tryParse(repost['createdAt']?.toString() ?? ''),
    );
  }

  final ProfileIdentityData identity;
  final String? handle;
  final String? words;
  final DateTime? at;
}

class _CommunityPeopleSheetContent extends StatefulWidget {
  const _CommunityPeopleSheetContent({
    required this.loader,
    required this.emptyTitle,
    required this.emptyDescription,
    required this.formatTimeAgo,
    required this.unnamedUserLabel,
    required this.onOpenProfileIdentity,
    required this.allowFabricatedFallback,
  });

  final Future<List<_CommunityPerson>> Function() loader;
  final String emptyTitle;
  final String emptyDescription;
  final String Function(DateTime at) formatTimeAgo;
  final String unnamedUserLabel;
  final ValueChanged<ProfileIdentityData>? onOpenProfileIdentity;
  final bool allowFabricatedFallback;

  @override
  State<_CommunityPeopleSheetContent> createState() =>
      _CommunityPeopleSheetContentState();
}

class _CommunityPeopleSheetContentState
    extends State<_CommunityPeopleSheetContent> {
  late Future<List<_CommunityPerson>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loader();
  }

  void _retry() {
    setState(() {
      _future = widget.loader();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final media = MediaQuery.of(context);
    final availableHeight = (media.size.height - media.viewInsets.bottom)
        .clamp(0.0, media.size.height)
        .toDouble();
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);

    // As tall as the people in it; a long list scrolls inside.
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: availableHeight * 0.6),
      child: FutureBuilder<List<_CommunityPerson>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              heightFactor: 3,
              child: InlineLoading(
                width: KubusSpace.s34,
                height: KubusSpace.s34,
              ),
            );
          }

          if (snapshot.hasError) {
            if (snapshot.error is CommunitySessionChanged) {
              return const CloseSheetOnSessionChange();
            }
            return Align(
              alignment: Alignment.topLeft,
              heightFactor: 1,
              child: ProgrammeLoadFailure(
                message: l10n.stateReadFailedTitle,
                onRetry: _retry,
              ),
            );
          }

          final people = snapshot.data ?? const <_CommunityPerson>[];
          if (people.isEmpty) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.emptyTitle, style: type.rowTitle),
                const SizedBox(height: KubusSpace.s8),
                Text(
                  widget.emptyDescription,
                  style: type.body.copyWith(color: colors.secondary),
                ),
              ],
            );
          }

          return ListView.separated(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            itemCount: people.length,
            separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
            itemBuilder: (context, index) {
              final person = people[index];
              final identity = person.identity;
              final handle = person.handle;
              final words = person.words;
              final at = person.at;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: KubusSpace.s55,
                leading: KubusIdentityAvatar(
                  wallet: identity.walletSeed,
                  subjectId: identity.userId,
                  avatarUrl: identity.avatarUrl,
                  isArtist: identity.isArtist,
                  isInstitution: identity.isInstitution,
                  isVerified: identity.isVerified,
                  radius: 22,
                  enableProfileNavigation: false,
                  fetchMissingAvatar: false,
                  allowFabricatedFallback: widget.allowFabricatedFallback,
                ),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KubusFamilyBrandText(
                      identity.label.isNotEmpty
                          ? identity.label
                          : widget.unnamedUserLabel,
                      style: type.rowTitle.copyWith(color: colors.ink),
                    ),
                    if (handle != null)
                      Text(
                        handle,
                        style: type.small.copyWith(color: colors.secondary),
                      ),
                    if (words != null)
                      KubusFamilyBrandText(
                        words,
                        style: type.small.copyWith(color: colors.ink),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (at != null)
                      Text(
                        widget.formatTimeAgo(at),
                        style: type.small.copyWith(color: colors.secondary),
                      ),
                  ],
                ),
                onTap: () {
                  if (widget.onOpenProfileIdentity != null) {
                    widget.onOpenProfileIdentity!(identity);
                  } else {
                    openProfileIdentity(context, identity);
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// Closes the sheet it sits in when its load was cancelled by a sign-out or
/// an account switch: the list belonged to the previous session, so there is
/// nothing true left to show, and a blank sheet would look broken.
class CloseSheetOnSessionChange extends StatefulWidget {
  const CloseSheetOnSessionChange({super.key});

  @override
  State<CloseSheetOnSessionChange> createState() =>
      _CloseSheetOnSessionChangeState();
}

class _CloseSheetOnSessionChangeState extends State<CloseSheetOnSessionChange> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isCurrent) return;
      Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
