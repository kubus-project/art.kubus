import 'package:flutter/widgets.dart';

import '../config/config.dart';
import '../features/web3/web3_entry_gate.dart';
import '../main_app.dart';
import '../screens/activity/advanced_analytics_screen.dart';
import '../screens/moderation/my_reports_screen.dart';
import '../screens/settings_entry_screen.dart';
import '../screens/desktop/desktop_shell.dart';
import 'creator_layout_hold.dart';
import '../features/map/shared/map_entry_camera.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';
import 'app_navigator.dart' show AppStartupGate;
import 'shell_entry_screen.dart';

/// Canonical shell entry routes.
///
/// This file exists to keep the "shell routes" contract defined in exactly one
/// place, so `main.dart` and `AppInitializer` don't duplicate allowlists.
///
/// Notes:
/// - Adding a new shell entry URL should happen here.
/// - Keep this limited to shell entry points (not every app route).
class ShellRoutes {
  ShellRoutes._();

  static const String main = '/main';
  static const String map = '/map';
  static const String community = '/community';
  static const String analytics = '/analytics';

  /// Routes that should go through [AppInitializer] on cold start so providers
  /// hydrate before the shell renders.
  static const Set<String> initializerWrapped = <String>{
    main,
    map,
    community,
    analytics,
  };

  /// Pages without a record or a place of their own. Opened by address they
  /// wait for the session too, or a signed-in person is a guest from there on.
  static const Set<String> _coldPages = <String>{
    MyReportsScreen.route,
    '/ar',
    '/spatial-library',
    '/settings/availability-node/advanced',
  };

  /// A utility destination that must wait for session restoration on a cold
  /// browser load, then open through the same shell stack as a menu tap.
  /// `/en/support` is the same page as `/support`.
  static ResolvedDestination? coldShellDestination(Uri address) {
    final uri = routeLookupUri(address);
    if (uri.path == notificationUpdatesRoutePath) {
      return AppDestination.resolve(notificationUpdatesRoutePath);
    }
    final destination = AppDestination.resolve(uri);
    if (_coldPages.contains(uri.path)) {
      return Web3EntryGate.failClosedDestination(uri.path) == null
          ? destination
          : null;
    }
    if (destination.kind == AppDestination.preparedScan) {
      return (destination.id?.length ?? 0) <= 128 ? destination : null;
    }
    if (const {
      '/wallet/backup',
      '/connect-wallet',
      '/import-wallet',
    }.contains(uri.path)) {
      return AppConfig.allowsDestination(destination) ? destination : null;
    }
    // Only the page itself: `/rewards` and `/staking` are older names whose
    // own route answers them.
    if (uri.path == '/wallet') {
      return AppConfig.allowsDestination(destination) ? destination : null;
    }
    if (uri.path != '/messages' && !uri.path.startsWith('/messages/')) {
      return AppConfig.allowsDestination(destination) &&
              const {
                AppDestination.saved,
                AppDestination.achievement,
                AppDestination.invites,
                AppDestination.help,
                AppDestination.marketplace,
                AppDestination.governance,
                AppDestination.node,
              }.contains(destination.kind)
          ? destination
          : null;
    }
    if (destination.kind != AppDestination.messages ||
        !AppConfig.allowsDestination(destination) ||
        (destination.id?.length ?? 0) > 128) {
      return null;
    }
    return destination;
  }

  /// Opens [dispatch] with the cold shell destination of [uri], once
  /// [AppInitializer] has finished its routing decision and only when that
  /// decision was a shell: a person it sent to onboarding, sign-in or wallet
  /// setup finishes that step first, with nothing pushed over it. Returns
  /// whether [uri] is such a cold entry.
  static bool scheduleColdShellRoute(
    Uri uri,
    void Function(ResolvedDestination destination) dispatch,
  ) {
    final destination = coldShellDestination(uri);
    if (destination == null) return false;
    AppStartupGate.runWhenReady(() {
      if (AppStartupGate.enteredShell) dispatch(destination);
    });
    return true;
  }

  static bool shouldWrapInitialUri(Uri uri) {
    if (coldShellDestination(uri) != null) return true;
    // Mails link here; the session must be restored before Settings opens.
    if (SettingsEntryScreen.routeFor(routeLookupUri(uri)) != null) return true;
    // Analytics is a cold entry only after AppInitializer has hydrated the
    // existing provider tree. Query values are deliberately inert here.
    if (shellRouteOf(uri) == analytics) return true;
    if (!initializerWrapped.contains(uri.path) &&
        _localizedShellRoute(uri) == null) {
      return false;
    }
    // Map camera parameters are a public launch target, not incidental query
    // state. Keep the complete URI through initialization so the shell can
    // seed the existing map screen with this camera.
    if (MapEntryCamera.fromUri(uri) != null) return true;
    return uri.queryParameters.keys.every(_isBenignLaunchParameter);
  }

  /// The shell entry [uri] opens: `/en/map` and `/sl/zemljevid` are the map as
  /// much as `/map` is, and start with the same stored session.
  static String shellRouteOf(Uri uri) => _localizedShellRoute(uri) ?? uri.path;

  /// Resolve the client route behind a localized address while retaining its
  /// query and fragment for attribution and post-auth continuation.
  static Uri routeLookupUri(Uri uri) {
    final parts = _localizedPathParts(uri);
    if (parts == null) return uri;
    return uri.replace(path: '/${parts.last}');
  }

  static String? _localizedShellRoute(Uri uri) {
    final parts = _localizedPathParts(uri);
    if (parts == null) return null;
    final destination = AppDestination.resolve(uri);
    if (destination.id != null || destination.target != null) return null;
    // The shell's own word behind either language (`/sl/map`, `/en/main`).
    final plain = '/${parts.last}';
    if (initializerWrapped.contains(plain)) return plain;
    return switch (destination.kind) {
      AppDestination.marker => map,
      AppDestination.post => community,
      _ => null,
    };
  }

  static List<String>? _localizedPathParts(Uri uri) {
    final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (parts.length != 2 || (parts.first != 'en' && parts.first != 'sl')) {
      return null;
    }
    return parts;
  }

  static bool _isBenignLaunchParameter(String rawKey) {
    final key = rawKey.trim().toLowerCase();
    return key.startsWith('utm_') ||
        key == 'mode' ||
        key == 'intent' ||
        key == 'lang' ||
        key == 'locale';
  }

  static bool isInternalShellAlias(String path) {
    final normalized = path.trim();
    return normalized == main || normalized == map || normalized == community;
  }

  static String internalShellEntryForTarget(ShareDeepLinkTarget target) {
    return target.type == ShareEntityType.marker ? map : main;
  }

  /// The app can show a public artwork or institution detail over the mobile
  /// shell. Keep its otherwise-default map tab unmounted until that entry is
  /// dismissed; map and marker entries still need it immediately.
  static bool shouldDeferInitialMapForEntityEntry(
    ShareDeepLinkTarget? target,
  ) =>
      target?.type == ShareEntityType.artwork ||
      target?.type == ShareEntityType.institution;

  /// Whether a phone layout has just crossed into desktop while the exact
  /// public entry still owns the address and its own route is still on top.
  /// The caller rechecks route identity before removing it.
  static bool shouldHandoffPhonePublicEntryToDesktop({
    required bool isWeb,
    required bool wasDesktopLayout,
    required bool isDesktopLayout,
    required String? entryPath,
    required String browserPath,
    required bool entryRouteIsTop,
  }) =>
      isWeb &&
      !wasDesktopLayout &&
      isDesktopLayout &&
      entryPath != null &&
      entryPath == browserPath &&
      entryRouteIsTop;

  /// Resume the default map after an entity detail returns only when tab 0 is
  /// still selected. Other deep-link flows can have moved the shell to Home.
  static bool shouldMountMapAfterEntityEntryReturn({
    required bool wasDeferred,
    required int currentTab,
  }) =>
      wasDeferred && currentTab == 0;

  /// Resolve which shell route the app should land on after initialization.
  static String resolvePreferredShellRoute(String? preferred) {
    final normalized = (preferred ?? '').trim();
    if (normalized == map) return map;
    if (normalized == community) return community;
    return main;
  }

  /// Build redirect arguments for sign-in flows that should return to the shell.
  static Map<String, String>? signInRedirectArguments(String? preferred) {
    final normalized = (preferred ?? '').trim();
    if (normalized == map || normalized == main || normalized == community) {
      return <String, String>{'redirectRoute': normalized};
    }
    return null;
  }

  /// Shell entry route builders.
  static final Map<String, WidgetBuilder> builders = <String, WidgetBuilder>{
    main: (_) => const MainApp(),
    // Internal alias for marker-oriented shell entry. Public marker links keep
    // their canonical `/m/<id>` route identity.
    map: (_) => const ShellEntryScreen.map(),
    community: (_) => const ShellEntryScreen.community(),
    analytics: (_) => const _AnalyticsRouteEntry(),
  };
}

/// A direct analytics URL uses the desktop shell at desktop widths, just like
/// opening Figures from a profile. Phones keep the compact page route.
class _AnalyticsRouteEntry extends StatelessWidget {
  const _AnalyticsRouteEntry();

  @override
  Widget build(BuildContext context) => CreatorLayoutHold(
        builder: (context, wide) {
          final screen = const AdvancedAnalyticsScreen(
            statType: 'views',
            initialContext: AnalyticsExperienceContext.profile,
          );
          if (!wide) return screen;
          return DesktopShell(initialScreen: screen);
        },
      );
}
