import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../config/config.dart';
import '../core/app_navigator.dart' show AppStartupGate, appNavigatorKey;
import '../core/mobile_shell_registry.dart';
import '../core/place_navigation.dart';
import '../core/startup_trace.dart';
import '../features/map/shared/map_entry_camera.dart';
import '../features/web3/web3_entry_gate.dart';
import '../services/auth/auth_deep_link_parser.dart';
import '../services/share/share_deep_link_parser.dart';
import '../utils/map_navigation.dart';
import '../utils/share_deep_link_navigation.dart';
import '../widgets/navigation/kubus_place.dart';
import '../screens/desktop/desktop_shell_registry.dart';
import '../services/external_wallet_signer_service.dart';
import '../services/guest_session_service.dart';
import 'auth_deep_link_provider.dart';
import 'deep_link_provider.dart';
import 'wallet_provider.dart';

/// Listens for incoming platform deep links (Android App Links / custom schemes)
/// and forwards them into the existing share-deep-link flow.
///
/// - On cold start: seeds [DeepLinkProvider] so [AppInitializer] can open it.
/// - While running: navigates immediately using [appNavigatorKey] when possible.
class PlatformDeepLinkListenerProvider extends ChangeNotifier {
  final AppLinks _appLinks = AppLinks();

  DeepLinkProvider? _deepLinkProvider;
  AuthDeepLinkProvider? _authDeepLinkProvider;
  WalletProvider? _walletProvider;
  StreamSubscription<Uri>? _sub;
  bool _initialized = false;
  String? _lastHandledSignature;
  DateTime? _lastHandledAt;

  void bindProviders({
    required DeepLinkProvider deepLinkProvider,
    required AuthDeepLinkProvider authDeepLinkProvider,
    WalletProvider? walletProvider,
  }) {
    _deepLinkProvider = deepLinkProvider;
    _authDeepLinkProvider = authDeepLinkProvider;
    _walletProvider = walletProvider;
    _ensureInitialized();
  }

  void _ensureInitialized() {
    if (_initialized) return;
    _initialized = true;

    // Web deep links are handled via the Navigator initial route.
    if (kIsWeb) return;

    // Cold start link.
    unawaited(_seedInitialLink());

    // Runtime links.
    _sub = _appLinks.uriLinkStream.listen(
      (uri) {
        _handleUri(uri);
      },
      onError: (Object err, StackTrace st) {
        if (kDebugMode) {
          debugPrint(
              'PlatformDeepLinkListenerProvider: uriLinkStream error: $err');
        }
      },
    );
  }

  Future<void> _seedInitialLink() async {
    try {
      final uri = await _appLinks.getInitialLink();
      await _handleInitialLink(uri);
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
            'PlatformDeepLinkListenerProvider: getInitialLink failed: $e');
      }
    } finally {
      GuestSessionService.completePlatformInitialLinkResolution();
    }
  }

  @visibleForTesting
  Future<void> handleInitialLinkForTesting(Uri? uri) => _handleInitialLink(uri);

  @visibleForTesting
  void setWalletProviderForTesting(WalletProvider? walletProvider) {
    _walletProvider = walletProvider;
  }

  @visibleForTesting
  void setAuthDeepLinkProviderForTesting(AuthDeepLinkProvider? provider) {
    _authDeepLinkProvider = provider;
  }

  @visibleForTesting
  void processUriForTesting(
    Uri uri, {
    bool allowImmediateNavigation = false,
  }) =>
      _processUri(uri, allowImmediateNavigation: allowImmediateNavigation);

  Future<void> _handleInitialLink(Uri? uri) async {
    if (uri == null) return;
    GuestSessionService.snapshotLaunchUrl(override: uri, isLaunchLink: true);
    await GuestSessionService.captureFromLaunchUrl();
    if (AppStartupGate.isReady) {
      _handleUri(uri);
      return;
    }
    _processUri(uri, allowImmediateNavigation: false);
    final auth = _authDeepLinkProvider?.pending;
    final share = _deepLinkProvider?.pending;
    final parsedAuth = const AuthDeepLinkParser().parse(uri);
    final parsedShare = const ShareDeepLinkParser().parse(uri);
    final ownsAuth = auth != null &&
        parsedAuth != null &&
        auth.signature() == parsedAuth.signature();
    final ownsShare = share != null &&
        parsedShare != null &&
        const ShareDeepLinkCodec()
                .canonicalPathForTarget(share, includeProofTokens: false) ==
            const ShareDeepLinkCodec()
                .canonicalPathForTarget(parsedShare, includeProofTokens: false);
    if (!ownsAuth && !ownsShare) return;
    AppStartupGate.runWhenReadyIfOwned(
      stillOwns: () => ownsAuth
          ? identical(_authDeepLinkProvider?.pending, auth)
          : identical(_deepLinkProvider?.pending, share),
      action: () {
        if (ownsAuth) {
          _authDeepLinkProvider?.consumePending();
        } else {
          _deepLinkProvider?.consumePending();
        }
        // This is the same receipt being transferred from seed to navigation.
        _lastHandledSignature = null;
        _processUri(uri, allowImmediateNavigation: true);
      },
    );
  }

  /// Live (post-cold-start) link events can arrive while `AppInitializer` is
  /// still deciding the deterministic cold-start route. Deferring immediate
  /// navigation behind `AppStartupGate` until that decision lands prevents a
  /// live event from racing it and winning non-deterministically — the same
  /// class of race `AppStartupGate` closes for notification taps. Cold-start
  /// seeding (`allowImmediateNavigation: false`) never navigates directly, so
  /// it does not need to wait.
  void _handleUri(Uri uri, {bool allowImmediateNavigation = true}) {
    if (allowImmediateNavigation) {
      AppStartupGate.runWhenReady(
        () => _processUri(uri, allowImmediateNavigation: true),
      );
      return;
    }
    _processUri(uri, allowImmediateNavigation: false);
  }

  void _processUri(Uri uri, {required bool allowImmediateNavigation}) {
    StartupTrace.publicEntry(
        allowImmediateNavigation
            ? 'platform_runtime_received'
            : 'platform_initial_received',
        uri: uri);
    final raw = uri.toString().trim();
    if (raw.isEmpty) return;

    final isWalletReturn = Web3EntryGate.enabled
        ? ExternalWalletSignerService.instance.isWalletReturnUri(uri)
        : uri.scheme.toLowerCase() ==
                ExternalWalletSignerService.callbackScheme &&
            (uri.host.isEmpty ||
                uri.host.toLowerCase() ==
                    ExternalWalletSignerService.callbackHost);
    if (isWalletReturn) {
      if (Web3EntryGate.enabled) {
        unawaited(_walletProvider?.dispatchExternalWalletReturn(uri));
      }
      return;
    }

    AuthDeepLinkTarget? authTarget;
    try {
      authTarget = const AuthDeepLinkParser().parse(uri);
    } catch (_) {
      authTarget = null;
    }

    if (authTarget != null) {
      final signature = 'auth:${authTarget.signature()}';
      final now = DateTime.now();
      final lastAt = _lastHandledAt;
      if (_lastHandledSignature == signature &&
          lastAt != null &&
          now.difference(lastAt) < const Duration(seconds: 2)) {
        return;
      }
      _lastHandledSignature = signature;
      _lastHandledAt = now;

      final navigator = appNavigatorKey.currentState;
      final desktopShellContext = DesktopShellRegistry.instance.context;
      final mobileShellContext = MobileShellRegistry.instance.context;
      final canNavigateNow = allowImmediateNavigation &&
          (desktopShellContext != null ||
              mobileShellContext != null ||
              (navigator != null && navigator.mounted));

      if (canNavigateNow) {
        final ctx =
            desktopShellContext ?? mobileShellContext ?? navigator!.context;
        switch (authTarget.type) {
          case AuthDeepLinkType.signIn:
            Navigator.of(ctx).pushNamed('/sign-in');
            break;
          case AuthDeepLinkType.register:
            Navigator.of(ctx).pushNamed('/register');
            break;
          case AuthDeepLinkType.verifyEmail:
            Navigator.of(ctx).pushNamed(
              '/verify-email',
              arguments: authTarget.routeArguments,
            );
            break;
          case AuthDeepLinkType.resetPassword:
            Navigator.of(ctx).pushNamed(
              '/reset-password',
              arguments: {'token': authTarget.token},
            );
            break;
        }
        return;
      }

      _authDeepLinkProvider?.setPending(authTarget);
      return;
    }

    ShareDeepLinkTarget? target;
    try {
      target = const ShareDeepLinkParser().parse(uri);
    } catch (_) {
      target = null;
    }

    if (target == null) {
      if (allowImmediateNavigation && !_openMap(uri)) _openOther(uri);
      return;
    }
    StartupTrace.publicEntry('parsed', uri: uri, entityType: target.type.name);

    // De-dupe repeats (Android may dispatch the same URI more than once; and
    // some link sources trigger both initial+stream events).
    final signature = const ShareDeepLinkCodec()
        .canonicalPathForTarget(target, includeProofTokens: false);
    final now = DateTime.now();
    final lastAt = _lastHandledAt;
    if (_lastHandledSignature == signature &&
        lastAt != null &&
        now.difference(lastAt) < const Duration(seconds: 2)) {
      return;
    }
    _lastHandledSignature = signature;
    _lastHandledAt = now;

    final deepLinkProvider = _deepLinkProvider;

    final navigator = appNavigatorKey.currentState;
    final desktopShellContext = DesktopShellRegistry.instance.context;
    final mobileShellContext = MobileShellRegistry.instance.context;
    final canNavigateNow = allowImmediateNavigation &&
        (desktopShellContext != null ||
            mobileShellContext != null ||
            (navigator != null && navigator.mounted));

    if (canNavigateNow) {
      // Navigate immediately if the app is already running.
      final ctx =
          desktopShellContext ?? mobileShellContext ?? navigator!.context;
      unawaited(ShareDeepLinkNavigation.open(ctx, target, fromOutside: true));
      return;
    }

    // Otherwise, seed for AppInitializer to consume (cold start / early startup).
    deepLinkProvider?.setPending(target);
  }

  /// The map's own address, with or without a place in it. At a cold start the
  /// shell reads it from the initial route.
  bool _openMap(Uri uri) {
    if (!MapEntryCamera.isMapPath(uri.path)) return false;
    final context = DesktopShellRegistry.instance.context ??
        MobileShellRegistry.instance.context ??
        appNavigatorKey.currentContext;
    if (context == null) return true;
    final camera = MapEntryCamera.fromUri(uri);
    if (camera == null) {
      unawaited(openPlaceOnPhone(context, KubusPlace.map));
    } else {
      MapNavigation.open(context, center: camera.center, zoom: camera.zoom);
    }
    return true;
  }

  /// Every other address of ours, an invitation or a Node for instance, goes
  /// to the app's own routes, as a typed address does. The bare address is the
  /// app that is already open.
  void _openOther(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host != Uri.parse(AppConfig.appBaseUrl).host ||
        uri.path.replaceAll('/', '').isEmpty) {
      return;
    }
    final now = DateTime.now();
    final lastAt = _lastHandledAt;
    if (_lastHandledSignature == '$uri' &&
        lastAt != null &&
        now.difference(lastAt) < const Duration(seconds: 2)) {
      return;
    }
    _lastHandledSignature = '$uri';
    _lastHandledAt = now;
    unawaited(appNavigatorKey.currentState?.pushNamed(
      Uri(path: uri.path, query: uri.hasQuery ? uri.query : null).toString(),
    ));
  }

  @override
  void dispose() {
    try {
      _sub?.cancel();
    } catch (_) {}
    _sub = null;
    super.dispose();
  }
}
