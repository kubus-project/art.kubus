import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_identity_data.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:art_kubus/utils/creator_display_format.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/utils/search_suggestions.dart';
import 'package:flutter/material.dart';

import '../common/kubus_family_brand.dart';
import '../common/kubus_inputs_while_busy.dart';
import '../common/programme_load_failure.dart';
import '../creator/flat/creator_fields.dart';
import '../identity/kubus_identity_avatar.dart';
import '../inline_loading.dart';
import '../common/kubus_problem_line.dart';

class ShareMessageSheet extends StatefulWidget {
  const ShareMessageSheet({
    super.key,
    required this.target,
    required this.initialMessage,
    required this.onSend,
  });

  final ShareTarget target;
  final String initialMessage;
  final Future<void> Function(
      {required String recipientName,
      required String recipientWallet,
      required String message}) onSend;

  @override
  State<ShareMessageSheet> createState() => _ShareMessageSheetState();
}

class _ShareMessageSheetState extends State<ShareMessageSheet> {
  late final TextEditingController _searchController;
  late final TextEditingController _messageController;
  Timer? _debounce;
  int _searchGeneration = 0;

  bool _isSearching = false;
  bool _searchFailed = false;
  bool _isSending = false;
  String? _sendError;
  Map<String, dynamic>? _sendingProfile;
  List<Map<String, dynamic>> _searchResults = const [];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _messageController = TextEditingController(text: widget.initialMessage);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final generation = ++_searchGeneration;
    final query = value.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = const [];
        _isSearching = false;
        _searchFailed = false;
      });
      return;
    }

    setState(() {
      _searchResults = const [];
      _isSearching = true;
      _searchFailed = false;
    });
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_search(query, generation: generation)),
    );
  }

  Future<void> _search(String query, {required int generation}) async {
    final q = query.trim();
    if (q.isEmpty) {
      if (mounted && generation == _searchGeneration) {
        setState(() {
          _searchResults = const [];
          _isSearching = false;
          _searchFailed = false;
        });
      }
      return;
    }

    try {
      final response = await BackendApiService()
          .search(query: q, type: 'profiles', limit: 20);
      if (!mounted || generation != _searchGeneration) return;

      final results = response['results'];
      if (response['success'] != true || results is! Map) {
        _finishFailedSearch(generation);
        return;
      }
      final profiles = results['profiles'];
      if (profiles is! List) {
        _finishFailedSearch(generation);
        return;
      }

      final list = <Map<String, dynamic>>[];
      for (final profile in profiles) {
        if (profile is Map<String, dynamic>) list.add(profile);
      }
      setState(() {
        _searchResults = list;
        _isSearching = false;
        _searchFailed = false;
      });
    } catch (_) {
      _finishFailedSearch(generation);
    }
  }

  void _finishFailedSearch(int generation) {
    if (!mounted || generation != _searchGeneration) return;
    setState(() {
      _searchResults = const [];
      _isSearching = false;
      _searchFailed = true;
    });
  }

  void _retrySearch() {
    final generation = ++_searchGeneration;
    setState(() {
      _isSearching = true;
      _searchFailed = false;
    });
    unawaited(_search(_searchController.text, generation: generation));
  }

  Future<void> _sendTo(Map<String, dynamic> profile, String name) async {
    if (_isSending) return;

    final identity = _profileIdentity(profile);
    final walletAddr = identity.walletAddr;
    final username = identity.username;
    final recipientWallet =
        (walletAddr?.isNotEmpty == true ? walletAddr! : username).trim();
    if (recipientWallet.isEmpty) return;

    setState(() {
      _isSending = true;
      _sendingProfile = profile;
      _sendError = null;
    });
    try {
      final message = _messageController.text.trim().isEmpty
          ? widget.initialMessage
          : _messageController.text.trim();
      await widget.onSend(
        recipientName: name,
        recipientWallet: recipientWallet,
        message: message,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _sendError = error is BackendApiRequestException &&
                error.apiCode == 'RECIPIENT_UNAVAILABLE'
            ? l10n.messagingRecipientUnavailableToast
            : l10n.shareMessageFailedToast;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
          _sendingProfile = null;
        });
      }
    }
  }

  Widget _profileRow(
    BuildContext context,
    AppLocalizations l10n,
    Map<String, dynamic> profile,
  ) {
    final identity = _profileIdentity(profile);
    final walletAddr = identity.walletAddr;
    final username = identity.username;
    final displayName =
        (profile['displayName'] ?? profile['display_name'])?.toString().trim();
    final avatar = (profile['avatar'] ?? profile['avatar_url'])?.toString();
    final statedRoles = ProfileIdentityRoles.fromProfileMap(profile);
    final formatted = CreatorDisplayFormat.format(
      fallbackLabel: l10n.commonUnknown,
      displayName: displayName,
      username: username,
      wallet: walletAddr,
    );
    // Two people may carry the same name: without a handle the shortened
    // wallet tells them apart, where the app shows wallets at all.
    final secondary = formatted.secondary ??
        (AppConfig.web3Enabled &&
                username.isEmpty &&
                walletAddr != null &&
                walletAddr.isNotEmpty
            ? maskWallet(walletAddr)
            : null);
    final isSending = identical(profile, _sendingProfile);
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);

    return ListTile(
      enabled: !_isSending,
      contentPadding: EdgeInsets.zero,
      minTileHeight: KubusSpace.s55,
      leading: KubusIdentityAvatar(
        wallet: (walletAddr != null && walletAddr.isNotEmpty)
            ? walletAddr
            : username,
        subjectId: ProfileIdentityData.accountIdOf(profile),
        avatarUrl: avatar,
        isArtist: statedRoles.isArtist,
        isInstitution: statedRoles.isInstitution,
        isVerified: statedRoles.isVerified,
        radius: 22,
        allowFabricatedFallback: false,
        // The whole row sends; the portrait does not lead away from it.
        enableProfileNavigation: false,
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          KubusFamilyBrandText(
            formatted.primary,
            style: type.rowTitle.copyWith(color: colors.ink),
          ),
          if (secondary != null)
            Text(
              secondary,
              style: type.small.copyWith(color: colors.secondary),
            ),
          if (isSending)
            Text(
              l10n.supportFormSending,
              style: type.small.copyWith(color: colors.secondary),
            ),
        ],
      ),
      onTap: _isSending ? null : () => _sendTo(profile, formatted.primary),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final media = MediaQuery.of(context);
    final availableHeight = (media.size.height - media.viewInsets.bottom)
        .clamp(0.0, media.size.height)
        .toDouble();
    final sheetHeight = availableHeight * 0.75;
    final type = KubusFamilyType.of(context);

    return PopScope(
      canPop: !_isSending,
      // The sheet scrolls the whole form, so nothing is cut off with large
      // letters or an open keyboard; the least height keeps it from jumping
      // while answers come and go.
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: sheetHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CreatorTextBox(
              label: l10n.shareMessageSearchHint,
              controller: _searchController,
              enabled: !_isSending,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
            ),
            const SizedBox(height: KubusSpace.s13),
            KubusInputsWhileBusy(
              busy: _isSending,
              child: CreatorTextBox(
                label: l10n.shareMessageNoteHint,
                controller: _messageController,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                maxLines: 3,
              ),
            ),
            if (_sendError != null) ...[
              const SizedBox(height: KubusSpace.s13),
              KubusProblemLine(_sendError!),
            ],
            const SizedBox(height: KubusSpace.s13),
            if (_isSearching)
              const Center(
                child: InlineLoading(
                  width: KubusSpace.s34,
                  height: KubusSpace.s34,
                ),
              )
            else if (_searchController.text.trim().isNotEmpty)
              if (_searchFailed)
                ProgrammeLoadFailure(
                  message: l10n.stateReadFailedTitle,
                  onRetry: _retrySearch,
                )
              else if (_searchResults.isEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.postDetailNoProfilesFoundTitle,
                      style: type.rowTitle,
                    ),
                    const SizedBox(height: KubusSpace.s8),
                    Text(
                      l10n.postDetailNoProfilesFoundDescription,
                      style: type.body.copyWith(
                        color: KubusFamilyColors.of(context).secondary,
                      ),
                    ),
                  ],
                )
              else
                for (final profile in _searchResults)
                  _profileRow(context, l10n, profile),
          ],
        ),
      ),
    );
  }

  ({String? walletAddr, String username}) _profileIdentity(
    Map<String, dynamic> profile,
  ) {
    final walletAddr = (profile['wallet_address'] ??
            profile['walletAddress'] ??
            profile['wallet'] ??
            profile['walletAddr'] ??
            profile['id'])
        ?.toString()
        .trim();
    final rawUsername = (profile['username'] ?? '').toString().trim();
    final username = rawUsername.startsWith('@')
        ? rawUsername.substring(1).trim()
        : rawUsername;
    return (walletAddr: walletAddr, username: username);
  }
}
