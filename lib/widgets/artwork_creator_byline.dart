import 'dart:async';

import 'package:flutter/material.dart';

import 'package:art_kubus/l10n/app_localizations.dart';

import '../config/config.dart';
import '../models/artwork.dart';
import '../models/user.dart';
import '../services/event_bus.dart';
import '../services/user_service.dart';
import '../utils/profile_handle.dart';
import '../utils/user_identity_display.dart';
import '../utils/wallet_utils.dart';
import '../utils/user_profile_navigation.dart';

/// The names [ArtworkCreatorByline] writes for [artwork], for a surface that
/// has to know their width before it is built.
String artworkCreatorNames(Artwork artwork) {
  var waiting = false;
  final names = _extractCreators(artwork).map((creator) {
    if (creator.hasRecordedLabel) return creator.label;
    final id = creator.userId ?? '';
    final account = _identityOf(UserService.getCachedUser(id) ??
        UserService.getCachedUser(WalletUtils.canonical(id)));
    waiting = waiting || (account == null && id.isNotEmpty);
    return account?.name ?? creator.label;
  }).join(', ');
  // The account's own name is still being read: the name on the record is
  // nearer to it than a shortened address.
  final recorded = artwork.artist.trim();
  return waiting &&
          _isRecordedArtist(recorded) &&
          recorded.length > names.length
      ? recorded
      : names;
}

UserIdentityDisplay? _identityOf(User? user) {
  final name = (user?.name ?? '').trim();
  final username = (user?.username ?? '').trim();
  if (name.isEmpty && username.isEmpty) return null;
  return UserIdentityDisplay(
    name: name.isNotEmpty ? name : username,
    username: username.isNotEmpty ? username : null,
  );
}

class ArtworkCreatorByline extends StatefulWidget {
  final Artwork artwork;
  final TextStyle? style;
  final int? maxLines;
  final bool detail;

  /// Written after the last name, such as the year of the work.
  final String suffix;
  final bool includeByPrefix;
  final bool showUsername;
  final bool linkToProfile;

  const ArtworkCreatorByline({
    super.key,
    required this.artwork,
    this.style,
    this.maxLines = 1,
    this.includeByPrefix = true,
    this.detail = false,
    this.suffix = '',
    this.showUsername = false,
    this.linkToProfile = true,
  });

  @override
  State<ArtworkCreatorByline> createState() => _ArtworkCreatorBylineState();
}

class _ArtworkCreatorBylineState extends State<ArtworkCreatorByline> {
  List<_CreatorRef> _creators = const <_CreatorRef>[];
  final Map<String, UserIdentityDisplay> _resolvedIdentityByUserId =
      <String, UserIdentityDisplay>{};
  StreamSubscription<Map<String, dynamic>>? _profileUpdatedSub;

  @override
  void initState() {
    super.initState();
    _refreshCreators();

    // If the local user updates their profile (displayName/avatar), refresh labels.
    _profileUpdatedSub = EventBus().on('profile_updated').listen((event) {
      if (!mounted) return;
      final payload = event['payload'];
      String? wallet;
      try {
        if (payload is Map) {
          wallet = (payload['walletAddress'] ?? payload['wallet_address'])
              ?.toString();
        } else {
          // UserProfile model is not imported here; best-effort extraction.
          wallet =
              (payload?.walletAddress ?? payload?.wallet_address)?.toString();
        }
      } catch (_) {
        wallet = null;
      }

      final normalized = (wallet ?? '').trim();
      if (normalized.isEmpty) return;
      if (_creators.any(
        (c) => (c.userId ?? '').toLowerCase() == normalized.toLowerCase(),
      )) {
        _resolveCreatorNames(forceRefresh: true);
      }
    });
  }

  @override
  void didUpdateWidget(covariant ArtworkCreatorByline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artwork.id != widget.artwork.id ||
        oldWidget.artwork.artist != widget.artwork.artist ||
        oldWidget.artwork.authorProfile != widget.artwork.authorProfile ||
        oldWidget.artwork.metadata != widget.artwork.metadata) {
      _refreshCreators();
    }
  }

  @override
  void dispose() {
    _profileUpdatedSub?.cancel();
    super.dispose();
  }

  void _refreshCreators() {
    final next = _extractCreators(widget.artwork);
    _creators = next;
    _resolveCreatorNames(forceRefresh: false);
  }

  Future<void> _resolveCreatorNames({required bool forceRefresh}) async {
    final ids = _creators
        .map((c) => (c.userId ?? '').trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (ids.isEmpty) return;

    final futures = ids.map((id) async {
      try {
        final User? user = await UserService.getUserById(
          id,
          forceRefresh: forceRefresh,
          includeAchievements: false,
        );
        final identity = _identityOf(user);
        if (identity != null) _resolvedIdentityByUserId[id] = identity;
      } catch (_) {
        // A failed profile read leaves the other creator lookups independent.
      }
    });

    await Future.wait(futures);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final baseStyle = widget.style ?? DefaultTextStyle.of(context).style;
    final colorScheme = Theme.of(context).colorScheme;

    final creators = _creators;
    if (creators.isEmpty) {
      final artist = widget.artwork.artist.trim();
      final safeArtist = _isRecordedArtist(artist)
          ? artist
          : ((widget.detail
                  ? l10n?.workArtistUnknown
                  : l10n?.commonUnknownArtist) ??
              'Unknown artist');
      return Text(
        '$safeArtist${widget.suffix}',
        style: baseStyle,
        maxLines: widget.maxLines,
        overflow:
            widget.maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
      );
    }

    String prefix = '';
    String suffix = '';
    if (widget.includeByPrefix) {
      // Keep localization order by splitting on a sentinel placeholder.
      // Example: EN "by {artist}" -> ["by ", ""]
      // Some locales might place the placeholder elsewhere.
      final marker = '\u{FFFF}';
      final template =
          (l10n != null) ? l10n.commonByArtist(marker) : 'by $marker';
      final parts = template.split(marker);
      prefix = parts.isNotEmpty ? parts.first : '';
      suffix = parts.length > 1 ? parts.sublist(1).join(marker) : '';
    }

    final linkStyle = baseStyle.copyWith(
      color: widget.detail ? colorScheme.onSurface : colorScheme.primary,
      decoration:
          widget.linkToProfile ? TextDecoration.underline : TextDecoration.none,
      decorationColor:
          widget.detail ? colorScheme.onSurface : colorScheme.primary,
    );

    final spans = <InlineSpan>[];
    if (prefix.isNotEmpty) {
      spans.add(TextSpan(text: prefix, style: baseStyle));
    }

    for (var i = 0; i < creators.length; i++) {
      final creator = creators[i];
      if (i > 0) {
        spans.add(TextSpan(text: ', ', style: baseStyle));
      }

      final userId = creator.userId;
      final resolved = (userId != null && userId.isNotEmpty)
          ? _resolvedIdentityByUserId[userId]
          : null;
      // A platform profile must never replace a recorded authorship label.
      final primaryLabel = (creator.hasRecordedLabel
              ? creator.label
              : (resolved?.name ?? creator.label))
          .trim();
      final handle = widget.showUsername
          ? ProfileHandle.secondary(resolved?.username ?? creator.username,
              label: primaryLabel)
          : null;
      final combinedLabel = l10n != null && primaryLabel == 'Unknown artist'
          ? (widget.detail ? l10n.workArtistUnknown : l10n.commonUnknownArtist)
          : handle == null
              ? primaryLabel
              : '$primaryLabel $handle';

      if (userId != null && userId.isNotEmpty && widget.linkToProfile) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Semantics(
              container: true,
              button: true,
              label: combinedLabel,
              excludeSemantics: true,
              onTap: () => UserProfileNavigation.open(
                context,
                userId: userId,
                username: creator.username,
              ),
              child: InkWell(
                onTap: () => UserProfileNavigation.open(
                  context,
                  userId: userId,
                  username: creator.username,
                ),
                child: Text(combinedLabel, style: linkStyle),
              ),
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: combinedLabel, style: baseStyle));
      }
    }

    if (suffix.isNotEmpty) {
      spans.add(TextSpan(text: suffix, style: baseStyle));
    }
    if (widget.suffix.isNotEmpty) {
      spans.add(TextSpan(text: widget.suffix, style: baseStyle));
    }

    return RichText(
      textScaler: widget.detail
          ? MediaQuery.textScalerOf(context)
          : TextScaler.noScaling,
      maxLines: widget.maxLines,
      overflow:
          widget.maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
      text: TextSpan(style: baseStyle, children: spans),
    );
  }
}

class _CreatorRef {
  final String label;
  final bool hasRecordedLabel;
  final String? userId;
  final String? username;

  const _CreatorRef({
    required this.label,
    required this.hasRecordedLabel,
    this.userId,
    this.username,
  });
}

List<_CreatorRef> _extractCreators(Artwork artwork) {
  final creators = <_CreatorRef>[];
  final bylineLabels = _extractCreatorBylineLabels(artwork.metadata);

  void add({String? userId, String? label, String? username}) {
    final safeLabel = (label ?? '').trim();
    final safeUserId = (userId ?? '').trim();
    if (safeLabel.isEmpty && safeUserId.isEmpty) return;

    final display = (safeLabel.isNotEmpty &&
            !WalletUtils.looksLikeWallet(safeLabel))
        ? safeLabel
        : (_compactWallet(
              WalletUtils.looksLikeWallet(safeUserId) ? safeUserId : safeLabel,
            ) ??
            'Unknown artist');

    creators.add(
      _CreatorRef(
        label: display,
        hasRecordedLabel: _isRecordedArtist(safeLabel),
        userId: safeUserId.isEmpty ? null : safeUserId,
        username: (username ?? '').trim().isEmpty ? null : username?.trim(),
      ),
    );
  }

  final meta = artwork.metadata;

  // Try rich creator lists first.
  dynamic raw = meta?['artists'] ?? meta?['creators'];

  if (raw is List) {
    for (final entry in raw) {
      if (entry is String) {
        final s = entry.trim();
        add(
          userId: WalletUtils.looksLikeWallet(s) ? s : null,
          label: WalletUtils.looksLikeWallet(s) ? null : s,
        );
      } else if (entry is Map) {
        final map = entry.cast<dynamic, dynamic>();
        final userId = map['userId'] ??
            map['user_id'] ??
            map['id'] ??
            map['walletAddress'] ??
            map['wallet_address'] ??
            map['wallet'] ??
            map['publicActorId'] ??
            map['public_actor_id'];
        final label = map['displayName'] ??
            map['display_name'] ??
            map['username'] ??
            map['artistName'] ??
            map['artist_name'] ??
            map['name'];
        final username = map['username'];
        add(
          userId: userId?.toString(),
          label: label?.toString(),
          username: username?.toString(),
        );
      }
    }
  }

  // Try a list of wallet addresses.
  final rawWallets = meta?['creatorWallets'] ?? meta?['creatorWalletAddresses'];
  if (creators.isEmpty && rawWallets is List) {
    for (final entry in rawWallets) {
      add(userId: entry?.toString(), label: null);
    }
  }

  // Generic wallet/creator ownership identifies the contributor, not the
  // cultural author. Link only an explicitly recorded artist identity.
  if (creators.isEmpty) {
    // A single explicit attribution (authorProfile or a metadata artist id)
    // may identify the recorded artist only when there is at most one
    // recorded credit. With several byline labels, one profile would be
    // attached to the first label by position, without an individual
    // association, so the credits stay text only. Per-artist links come
    // from the `artists`/`creators` lists above, where each entry carries
    // its own identity.
    final singleCredit = bylineLabels.length <= 1;
    final explicitAuthor = singleCredit ? artwork.authorProfile : null;
    final artistProfile = singleCredit
        ? (explicitAuthor?.profileId ??
                meta?['artistUserId'] ??
                meta?['artist_user_id'] ??
                meta?['artistWallet'] ??
                meta?['artistWalletAddress'])
            ?.toString()
        : null;

    final rawArtistName = meta?['artistName'] ?? meta?['artist_name'];
    final artistName = rawArtistName?.toString().trim();
    final labelCandidate = artwork.artist.trim().isNotEmpty
        ? artwork.artist.trim()
        : (artistName != null && artistName.isNotEmpty ? artistName : '');
    final label = _isRecordedArtist(labelCandidate) ? labelCandidate : '';

    add(
      userId: artistProfile,
      label: label,
      username: explicitAuthor?.username,
    );
  }

  if (bylineLabels.isNotEmpty) {
    final relabeledCreators = <_CreatorRef>[];
    for (var i = 0; i < creators.length; i++) {
      final creator = creators[i];
      if (i >= bylineLabels.length) {
        relabeledCreators.add(creator);
        continue;
      }

      final bylineLabel = _normalizeBylineLabel(bylineLabels[i]);
      relabeledCreators.add(
        _CreatorRef(
          label: bylineLabel ?? creator.label,
          hasRecordedLabel: bylineLabel == null
              ? creator.hasRecordedLabel
              : _isRecordedArtist(bylineLabels[i]),
          userId: creator.userId,
          username: creator.username,
        ),
      );
    }

    for (var i = creators.length; i < bylineLabels.length; i++) {
      _addBylineLabel(relabeledCreators, bylineLabels[i]);
    }
    return relabeledCreators;
  }

  return creators;
}

void _addBylineLabel(List<_CreatorRef> creators, String label) {
  final safeLabel = _normalizeBylineLabel(label);
  if (safeLabel == null) return;
  creators.add(
    _CreatorRef(label: safeLabel, hasRecordedLabel: _isRecordedArtist(label)),
  );
}

String? _normalizeBylineLabel(String label) {
  final clean = label.trim();
  if (clean.isEmpty) return null;
  if (!WalletUtils.looksLikeWallet(clean)) return clean;
  return _compactWallet(clean) ?? 'Unknown artist';
}

bool _isRecordedArtist(String label) =>
    label.trim().isNotEmpty &&
    !WalletUtils.looksLikeWallet(label) &&
    !{'unknown', 'unknown artist'}.contains(label.trim().toLowerCase());

List<String> _extractCreatorBylineLabels(Map<String, dynamic>? meta) {
  if (meta == null || meta.isEmpty) return const <String>[];
  final raw = meta['artist_name_byline'] ??
      meta['artistNameByline'] ??
      meta['artist_byline'] ??
      meta['artistByline'];
  if (raw == null) return const <String>[];

  if (raw is List) {
    return raw
        .map((entry) => entry.toString().trim())
        .where((entry) => entry.isNotEmpty)
        .toList(growable: false);
  }

  final byline = raw.toString().trim();
  if (byline.isEmpty) return const <String>[];
  if (!byline.contains(',') &&
      !byline.contains(';') &&
      !byline.contains('/') &&
      !byline.contains('|')) {
    return <String>[byline];
  }

  return byline
      .split(RegExp(r'\s*[,;/|]\s*'))
      .map((entry) => entry.trim())
      .where((entry) => entry.isNotEmpty)
      .toList(growable: false);
}

String? _compactWallet(String? wallet) {
  if (!AppConfig.web3Enabled) return null;
  final normalized = (wallet ?? '').trim();
  if (normalized.isEmpty) return null;
  if (!WalletUtils.looksLikeWallet(normalized)) return null;
  if (normalized.length <= 10) return '${normalized.substring(0, 4)}...';
  return '${normalized.substring(0, 6)}...${normalized.substring(normalized.length - 4)}';
}
