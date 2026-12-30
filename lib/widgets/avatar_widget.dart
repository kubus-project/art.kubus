import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/config.dart';
import '../models/user.dart';
import '../models/user_presence.dart';
import '../providers/presence_provider.dart';
import '../services/event_bus.dart';
import '../services/user_service.dart';
import '../utils/media_url_resolver.dart';
import '../utils/profile_package_prefetcher.dart';
import '../utils/user_profile_navigation.dart';
import '../utils/wallet_utils.dart';
import '../utils/kubus_family_tokens.dart';
import 'profile/profile_portrait_photo_visibility.dart';
import 'identity/default_portrait.dart';

class AvatarWidget extends StatefulWidget {
  static const double defaultCornerRadiusFactor = 0;

  static double shapeRadiusFor({
    required double radius,
    double cornerRadiusFactor = defaultCornerRadiusFactor,
  }) {
    return radius * 2 * cornerRadiusFactor;
  }

  final String? avatarUrl;
  final String wallet;
  final List<String> walletAliases;

  /// Display identity only. Navigation, presence and cache lookups keep using
  /// the original account identifiers.
  final String? subjectId;
  final bool? isInstitution;
  final String? displayName;
  final double radius;
  final double? margin;
  final double borderWidth;
  final Color? borderColor;
  final double cornerRadiusFactor;
  final bool isLoading;
  final bool allowFabricatedFallback;
  final bool fetchMissingAvatar;
  final bool enableProfileNavigation;
  final String? heroTag;
  final bool showStatusIndicator;
  final bool? isOnline;
  final Color? statusColor;

  /// Called when this avatar resolves a profile or receives an authoritative
  /// profile update. It lets a parent re-read cached identity data without a
  /// second request.
  final ValueChanged<User?>? onProfileResolved;

  /// Announce the name when this portrait is the only identity label.
  final bool speakInitials;

  const AvatarWidget({
    super.key,
    this.avatarUrl,
    required this.wallet,
    this.walletAliases = const <String>[],
    this.displayName,
    this.subjectId,
    this.isInstitution,
    this.radius = 18,
    this.margin,
    this.borderWidth = 0,
    this.borderColor,
    this.cornerRadiusFactor = defaultCornerRadiusFactor,
    this.isLoading = false,
    this.allowFabricatedFallback = false,
    this.fetchMissingAvatar = true,
    this.enableProfileNavigation = true,
    this.heroTag,
    this.showStatusIndicator = true,
    this.isOnline,
    this.statusColor,
    this.onProfileResolved,
    this.speakInitials = true,
  });

  @override
  State<AvatarWidget> createState() => _AvatarWidgetState();
}

class _AvatarWidgetState extends State<AvatarWidget>
    with SingleTickerProviderStateMixin {
  String? _effectiveUrl;
  bool _photoOnShow = false;
  bool _loading = false;
  late AnimationController _shimmerController;
  String? _currentHeroTag;
  int _setupGeneration = 0;
  StreamSubscription<Map<String, dynamic>>? _profileUpdatedSub;
  String? _presencePrefetchKey;
  DateTime? _presenceLastTouchAt;
  bool _presenceTouchScheduled = false;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000));
    _syncShimmerController();
    _profileUpdatedSub =
        EventBus().on('profile_updated').listen(_handleProfileUpdated);
    _setup();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prefetchPresenceIfNeeded();
    _prefetchProfilePackageIfNeeded();
  }

  Future<void> _setup() async {
    final setupGeneration = ++_setupGeneration;
    _clearPhotoVisibility(setupGeneration);
    final walletId = WalletUtils.normalize(widget.wallet);
    final cacheKey = walletId.isNotEmpty ? walletId : widget.wallet;
    // Never paint a previous account's URL in a reused list row.
    _effectiveUrl = null;
    _setLoading(false);
    // 1. If explicit URL provided, only trust it when it normalizes to a
    // usable HTTP(S) URL (or a backend-relative path that resolves to one).
    // Some API responses historically contained malformed absolute URLs like
    // "https:/api.kubus.site/..." which would otherwise break rendering.
    // The UserService cache is authoritative: a saved avatar wins over a stale
    // payload snapshot, and the payload is used only when the cache has none.
    final aliases = [widget.wallet, ...widget.walletAliases];
    final resolvedUrl = UserService.resolveAvatarUrl(
      wallet: cacheKey,
      payloadUrl: widget.avatarUrl,
      aliases: aliases,
    );
    final normalized = _normalizeAvatar(resolvedUrl);
    if (_isUsableNetworkUrl(normalized)) {
      setState(() {
        _effectiveUrl = normalized;
        _loading = false;
      });
      // An expired cache entry must not stay authoritative forever. Render now
      // and refresh in the background so a changed avatar appears without
      // blocking this frame.
      if (widget.fetchMissingAvatar &&
          walletId.isNotEmpty &&
          UserService.isAvatarCacheExpired(
            wallet: cacheKey,
            aliases: aliases,
          )) {
        unawaited(_refreshExpiredAvatar(setupGeneration, cacheKey));
      }
      return;
    }
    // Fetch an authoritative profile only when this surface requests one.
    // Skip fetch for placeholder/unknown wallets to avoid unnecessary 404s
    final invalidWalletPlaceholders = ['unknown', 'anonymous', 'n/a', 'none'];
    if (walletId.isEmpty ||
        invalidWalletPlaceholders.contains(walletId) ||
        !widget.fetchMissingAvatar) {
      return;
    }
    _setLoading(true);
    try {
      final u = await UserService.getUserById(
        cacheKey,
        includeAchievements: false,
      );
      if (!mounted || setupGeneration != _setupGeneration) return;
      widget.onProfileResolved?.call(u);

      final p = u?.profileImageUrl;
      if (p != null && p.isNotEmpty) {
        setState(() {
          _effectiveUrl = _normalizeAvatar(p);
        });
        _setLoading(false);
        return;
      }

      _setLoading(false);
    } catch (_) {
      if (mounted && setupGeneration == _setupGeneration) _setLoading(false);
    }
  }

  void _clearPhotoVisibility(int setupGeneration) {
    if (!_photoOnShow) return;
    _photoOnShow = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || setupGeneration != _setupGeneration) return;
      ProfilePortraitPhotoVisibility.report(context, false);
    });
  }

  void _reportPhotoVisibility(bool visible, int setupGeneration, String url) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          setupGeneration != _setupGeneration ||
          _effectiveUrl != url ||
          _photoOnShow == visible) {
        return;
      }
      setState(() => _photoOnShow = visible);
      ProfilePortraitPhotoVisibility.report(context, visible);
    });
  }

  /// Background refresh for an expired cache entry. Does not show loading and
  /// does not bump [_setupGeneration], so it cannot cancel an in-flight setup.
  Future<void> _refreshExpiredAvatar(
    int setupGeneration,
    String cacheKey,
  ) async {
    try {
      final u = await UserService.getUserById(
        cacheKey,
        includeAchievements: false,
      );
      if (!mounted || setupGeneration != _setupGeneration || u == null) return;
      widget.onProfileResolved?.call(u);
      final next = _normalizeAvatar(UserService.resolveAvatarUrl(
        wallet: cacheKey,
        payloadUrl: widget.avatarUrl,
        aliases: [widget.wallet, ...widget.walletAliases],
      ));
      if (_isUsableNetworkUrl(next) && next != _effectiveUrl) {
        _clearPhotoVisibility(setupGeneration);
        setState(() => _effectiveUrl = next);
      }
    } catch (_) {
      // Keep the rendered avatar; a failed refresh is not user-facing.
    }
  }

  void _handleProfileUpdated(Map<String, dynamic> event) {
    final payload = event['payload'];
    String? updatedWallet;
    try {
      if (payload is User) {
        updatedWallet = payload.id;
      } else if (payload is Map) {
        updatedWallet = (payload['walletAddress'] ??
                payload['wallet_address'] ??
                payload['id'])
            ?.toString();
      } else {
        final dynamic value = payload;
        updatedWallet =
            (value?.walletAddress ?? value?.wallet_address ?? value?.id)
                ?.toString();
      }
    } catch (_) {
      updatedWallet = null;
    }

    final wallet = (updatedWallet ?? '').trim();
    final matchesIdentity = wallet.isNotEmpty &&
        <String>[widget.wallet, ...widget.walletAliases].any((candidate) {
          final id = candidate.trim();
          return id.isNotEmpty &&
              (id == wallet || WalletUtils.equals(id, wallet));
        });
    if (!matchesIdentity) return;

    final cacheKey = WalletUtils.normalize(wallet);
    final cached = UserService.getCachedUser(cacheKey) ??
        UserService.getCachedUser(wallet) ??
        UserService.getCachedUser(WalletUtils.normalize(widget.wallet));
    if (cached == null || !mounted) return;

    // A profile save can finish while this avatar's earlier lookup is still in
    // flight. Applying the saved cache and advancing the generation prevents
    // that older request from painting its stale URL over the new one.
    _setupGeneration++;
    _clearPhotoVisibility(_setupGeneration);
    final resolved = UserService.resolveAvatarUrl(
      wallet: cacheKey,
      aliases: [widget.wallet, ...widget.walletAliases],
    );
    setState(() {
      _effectiveUrl = _normalizeAvatar(resolved ?? cached.profileImageUrl);
      _loading = false;
    });
    widget.onProfileResolved?.call(cached);
  }

  void _setLoading(bool loading) {
    if (_loading == loading) {
      _syncShimmerController();
      return;
    }
    if (mounted) {
      setState(() => _loading = loading);
    } else {
      _loading = loading;
    }
    _syncShimmerController();
  }

  void _syncShimmerController() {
    final shouldAnimate = _loading || widget.isLoading;
    if (shouldAnimate) {
      if (!_shimmerController.isAnimating) {
        _shimmerController.repeat();
      }
      return;
    }

    if (_shimmerController.isAnimating) {
      _shimmerController.stop();
    }
    if (_shimmerController.value != 0) {
      _shimmerController.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant AvatarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.avatarUrl != widget.avatarUrl ||
        oldWidget.wallet != widget.wallet ||
        !listEquals(oldWidget.walletAliases, widget.walletAliases) ||
        oldWidget.allowFabricatedFallback != widget.allowFabricatedFallback ||
        oldWidget.fetchMissingAvatar != widget.fetchMissingAvatar) {
      _setup();
    }
    if (oldWidget.isLoading != widget.isLoading) {
      _syncShimmerController();
    }
    if (oldWidget.wallet != widget.wallet ||
        oldWidget.showStatusIndicator != widget.showStatusIndicator) {
      _presencePrefetchKey = null;
      _prefetchPresenceIfNeeded();
    }
  }

  @override
  void dispose() {
    _profileUpdatedSub?.cancel();
    try {
      _shimmerController.dispose();
    } catch (_) {}
    super.dispose();
  }

  Widget _portrait(double size) {
    final cached =
        widget.wallet.isEmpty ? null : UserService.getCachedUser(widget.wallet);
    // Older payloads repeat the wallet as the subject. Once we know the
    // linked account, its drawing must match the one on the profile.
    final subject = widget.subjectId?.trim();
    final walletAlias = WalletUtils.looksLikeWallet(subject) &&
        WalletUtils.equals(subject, widget.wallet);
    final id = [
      if (!walletAlias) subject,
      cached?.userId,
      cached?.profileId,
      widget.wallet
    ]
        .whereType<String>()
        .map((value) => value.trim())
        .firstWhere((value) => value.isNotEmpty, orElse: () => 'anonymous');
    final portrait = DefaultPortrait(
      key: const ValueKey('default-portrait'),
      subjectId: id,
      isInstitution: widget.isInstitution ?? cached?.isInstitution ?? false,
      size: size,
      margin: widget.margin,
    );
    final name = widget.displayName?.trim();
    if (!widget.speakInitials || name == null || name.isEmpty) return portrait;
    return Semantics(label: name, image: true, child: portrait);
  }

  @override
  Widget build(BuildContext context) {
    final effective = _effectiveUrl ?? '';
    final useNetwork = _isUsableNetworkUrl(effective);
    final radius = widget.radius;
    final double size = radius * 2;
    final shapeRadius = AvatarWidget.shapeRadiusFor(
      radius: radius,
      cornerRadiusFactor: widget.cornerRadiusFactor,
    );
    final borderRadius = BorderRadius.circular(shapeRadius);

    final colorScheme = Theme.of(context).colorScheme;
    final imageMargin =
        widget.margin == null || widget.margin! <= 0 ? 0.0 : size * (8 / 254);
    Widget content = useNetwork
        ? ClipRRect(
            borderRadius: borderRadius,
            child: ColoredBox(
              color: widget.margin == null
                  ? colorScheme.surface
                  : KubusFamilyColors.of(context).ground,
              child: Padding(
                padding: EdgeInsets.all(imageMargin),
                child: Image.network(
                  effective,
                  width: size - imageMargin * 2,
                  height: size - imageMargin * 2,
                  fit: BoxFit.cover,
                  frameBuilder: (_, child, frame, __) {
                    if (frame == null) {
                      _reportPhotoVisibility(
                          false, _setupGeneration, effective);
                      return _portrait(size);
                    }
                    _reportPhotoVisibility(true, _setupGeneration, effective);
                    return child;
                  },
                  errorBuilder: (context, error, stack) {
                    _reportPhotoVisibility(false, _setupGeneration, effective);
                    return _portrait(size);
                  },
                ),
              ),
            ),
          )
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(borderRadius: borderRadius),
            clipBehavior: Clip.antiAlias,
            child: _portrait(size),
          );

    if (_loading || widget.isLoading) {
      content = ClipRRect(
        borderRadius: borderRadius,
        child: AnimatedBuilder(
          animation: _shimmerController,
          builder: (context, child) {
            return ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (rect) {
                return LinearGradient(
                  colors: [
                    colorScheme.surfaceContainerHighest,
                    colorScheme.surfaceContainerLow,
                    colorScheme.surfaceContainerHighest,
                  ],
                  stops: const [0.1, 0.5, 0.9],
                  begin: Alignment(-1.0 - 2.0 * _shimmerController.value, 0),
                  end: Alignment(1.0 + 2.0 * _shimmerController.value, 0),
                ).createShader(rect);
              },
              child: child,
            );
          },
          child: content,
        ),
      );
    }

    if (widget.borderWidth > 0) {
      final innerRadiusValue =
          (shapeRadius - widget.borderWidth).clamp(0.0, shapeRadius);
      final innerBorderRadius = BorderRadius.circular(innerRadiusValue);
      content = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: Border.all(
            color: widget.borderColor ?? colorScheme.surface,
            width: widget.borderWidth,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(widget.borderWidth),
          child: ClipRRect(
            borderRadius: innerBorderRadius,
            child: SizedBox.expand(
              child: content,
            ),
          ),
        ),
      );
    }

    Widget base = content;
    UserPresenceEntry? presence;
    try {
      presence = context.select<PresenceProvider, UserPresenceEntry?>(
        (provider) => provider.presenceForWallet(widget.wallet),
      );
    } catch (_) {
      presence = null;
    }
    final bool presenceVisible = presence?.visible == true;
    final bool presenceFreshOnline = presence?.isFreshOnline() == true;
    final bool? effectiveOnline = presence == null
        ? widget.isOnline
        : (presenceFreshOnline ? true : false);
    final photoOnShow = ProfilePortraitPhotoVisibility.photoOnShowOf(context);
    final bool shouldShowPresence = AppConfig.isFeatureEnabled('presence') &&
        widget.showStatusIndicator &&
        (photoOnShow == null || photoOnShow) &&
        ((presenceVisible &&
                (presenceFreshOnline || presence?.isOnline == false)) ||
            (presence == null && widget.isOnline == false));

    // Keep presence watch alive on long-lived surfaces.
    // PresenceProvider prunes watched wallets after a short TTL unless they are re-requested.
    _touchPresenceWatchIfNeeded();

    if (shouldShowPresence) {
      final indicatorSize = (radius * 0.36).clamp(8.0, 11.0).toDouble();
      final indicatorColor = widget.statusColor ??
          (effectiveOnline == true
              ? colorScheme.tertiary
              : colorScheme.outlineVariant);
      final indicatorInset = (size * 0.03).clamp(1.0, 2.0).toDouble();
      base = Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          Positioned(
            top: indicatorInset,
            right: indicatorInset,
            child: Container(
              key: const ValueKey('avatar_presence_indicator'),
              width: indicatorSize,
              height: indicatorSize,
              decoration: BoxDecoration(
                color: indicatorColor,
                borderRadius: BorderRadius.circular(
                  indicatorSize * widget.cornerRadiusFactor,
                ),
                border: Border.all(
                  color: widget.borderColor ??
                      Theme.of(context).scaffoldBackgroundColor,
                  width: 1.1,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Wrap content in Hero when a tag is present (temporary or provided)
    final tag = widget.heroTag ?? _currentHeroTag;
    Widget wrapped = base;
    if (tag != null && tag.isNotEmpty) {
      wrapped = Hero(tag: tag, child: base);
    }

    if (widget.enableProfileNavigation) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _prefetchProfilePackageHighIntent(),
        child: GestureDetector(
          onTap: () {
            _prefetchProfilePackageHighIntent();
            // Generate unique hero tag for this navigation
            final newTag =
                'avatar_${WalletUtils.normalize(widget.wallet)}_${DateTime.now().microsecondsSinceEpoch}';
            setState(() {
              _currentHeroTag = newTag;
            });

            UserProfileNavigation.open(
              context,
              userId: widget.wallet,
              heroTag: newTag,
            ).whenComplete(() {
              // clear temporary hero tag after return
              if (mounted) {
                setState(() {
                  _currentHeroTag = null;
                });
              }
            });
          },
          child: wrapped,
        ),
      );
    }

    return wrapped;
  }

  void _prefetchPresenceIfNeeded() {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    if (!widget.showStatusIndicator) return;
    final wallet = widget.wallet.trim();
    if (wallet.isEmpty) return;

    final normalized = WalletUtils.normalize(wallet).toLowerCase();
    const invalid = {'unknown', 'anonymous', 'n/a', 'none'};
    if (normalized.isEmpty || invalid.contains(normalized)) return;

    PresenceProvider? provider;
    try {
      provider = Provider.of<PresenceProvider>(context, listen: false);
    } catch (_) {
      provider = null;
    }
    if (provider == null) return;

    if (_presencePrefetchKey == normalized) return;
    _presencePrefetchKey = normalized;
    _presenceLastTouchAt = DateTime.now();
    provider.prefetch([wallet]);
  }

  void _touchPresenceWatchIfNeeded() {
    if (!AppConfig.isFeatureEnabled('presence')) return;
    if (!widget.showStatusIndicator) return;

    final wallet = widget.wallet.trim();
    if (wallet.isEmpty) {
      return;
    }

    final normalized = WalletUtils.normalize(wallet);
    const invalid = {'unknown', 'anonymous', 'n/a', 'none'};
    if (normalized.isEmpty || invalid.contains(normalized.toLowerCase())) {
      return;
    }
    if (!WalletUtils.looksLikeWallet(normalized)) {
      return;
    }

    // PresenceProvider uses a short watched-wallet TTL (currently 2 minutes).
    // Touch at a safe interval below that to avoid stale indicators.
    final now = DateTime.now();
    final last = _presenceLastTouchAt;
    if (last != null && now.difference(last) < const Duration(seconds: 55)) {
      return;
    }

    if (_presenceTouchScheduled) {
      return;
    }
    _presenceTouchScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _presenceTouchScheduled = false;
      if (!mounted) return;
      PresenceProvider? provider;
      try {
        provider = Provider.of<PresenceProvider>(context, listen: false);
      } catch (_) {
        provider = null;
      }
      if (provider == null) return;
      _presenceLastTouchAt = DateTime.now();
      provider.prefetch([wallet]);
    });
  }

  String? _normalizeAvatar(String? raw) {
    if (raw == null) return null;
    String candidate = raw.trim();
    if (candidate.isEmpty) return null;

    try {
      if (UserService.isPlaceholderAvatarUrl(candidate)) return null;

      final lower = candidate.toLowerCase();
      if (lower.contains('dicebear') &&
          (lower.contains('/svg') ||
              lower.endsWith('.svg') ||
              lower.contains('format=svg'))) {
        candidate = MediaUrlResolver.svgAsPngReference(
          candidate.replaceAll('/svg', '/png'),
        );
      }

      if (candidate.startsWith('//')) {
        candidate = 'https:$candidate';
      }

      // Repair common malformed absolute URL form: "https:/host/path".
      // This can happen when a backend/base url is concatenated incorrectly.
      if (candidate.startsWith('https:/') &&
          !candidate.startsWith('https://')) {
        candidate = candidate.replaceFirst('https:/', 'https://');
      } else if (candidate.startsWith('http:/') &&
          !candidate.startsWith('http://')) {
        candidate = candidate.replaceFirst('http:/', 'http://');
      }
    } catch (_) {
      return candidate;
    }

    return MediaUrlResolver.resolveDisplayUrl(candidate);
  }

  bool _isUsableNetworkUrl(String? candidate) {
    final value = (candidate ?? '').trim();
    if (value.isEmpty) return false;
    if (!(value.startsWith('http://') || value.startsWith('https://'))) {
      return false;
    }
    final uri = Uri.tryParse(value);
    if (uri == null) return false;
    if (!uri.hasScheme) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    if (uri.host.trim().isEmpty) return false;
    return true;
  }

  void _prefetchProfilePackageIfNeeded() {
    if (!widget.enableProfileNavigation) return;
    final wallet = widget.wallet.trim();
    if (wallet.isEmpty) return;
    ProfilePackagePrefetcher.prefetchVisible(wallet);
  }

  void _prefetchProfilePackageHighIntent() {
    if (!widget.enableProfileNavigation) return;
    final wallet = widget.wallet.trim();
    if (wallet.isEmpty) return;
    ProfilePackagePrefetcher.prefetchHighIntent(wallet);
  }
}

/// A square-cornered stand-in for [AvatarWidget] where there is no profile to
/// resolve: group icons, conversation initials and a just-picked image.
///
/// Same box and corner radius as [AvatarWidget] for the same [radius], so a
/// conversation list or header never mixes round and square avatars.
class KubusMonogramAvatar extends StatelessWidget {
  const KubusMonogramAvatar({
    super.key,
    required this.radius,
    this.child,
    this.image,
    this.cornerRadiusFactor = AvatarWidget.defaultCornerRadiusFactor,
  });

  /// Half the edge length, as for [AvatarWidget.radius].
  final double radius;
  final Widget? child;
  final ImageProvider? image;
  final double cornerRadiusFactor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = BorderRadius.circular(
      AvatarWidget.shapeRadiusFor(
        radius: radius,
        cornerRadiusFactor: cornerRadiusFactor,
      ),
    );
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: shape,
        image: image == null
            ? null
            : DecorationImage(image: image!, fit: BoxFit.cover),
      ),
      child: child == null
          ? null
          : DefaultTextStyle.merge(
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: (radius * 0.7).clamp(10.0, 16.0).toDouble(),
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: scheme.onSurfaceVariant),
                child: child!,
              ),
            ),
    );
  }
}
