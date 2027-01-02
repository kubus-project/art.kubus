import 'package:art_kubus/widgets/glass_components.dart';
import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/mobile_shell_registry.dart';
import '../../config/config.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../../core/shell_entry_screen.dart';
import '../../core/shell_routes.dart';
import '../../providers/main_tab_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../screens/desktop/desktop_shell.dart';
import '../../screens/desktop/web3/desktop_wallet_screen.dart';
import '../../widgets/kubus_snackbar.dart';
import 'home_quick_action_models.dart';
import 'home_quick_action_registry.dart';

typedef HomeSectionFocusHandler = Future<bool> Function(
    HomeSectionFocusTarget section);

class HomeQuickActionExecutor {
  static Future<bool> execute(
    BuildContext context,
    String key, {
    required HomeQuickActionSurface source,
    HomeSectionFocusHandler? focusHomeSection,
  }) async {
    if (!Web3EntryGate.canShowScreenKey(key) ||
        !AppConfig.allowsDestination(key)) {
      return false;
    }
    final definition = HomeQuickActionRegistry.maybeOf(key);
    if (definition == null) {
      _showUnknownAction(context, key);
      return false;
    }

    final target = _targetFor(context, definition, source);
    if (!_passesCapabilities(
      context,
      definition,
      required: <HomeQuickActionCapability>{
        ...definition.capabilities,
        if (target.requiresSignedIn) HomeQuickActionCapability.signedIn,
      },
    )) {
      return false;
    }

    final handled = await _executeTarget(
      context,
      definition,
      target,
      source: source,
      focusHomeSection: focusHomeSection,
    );
    if (!context.mounted) return false;
    if (handled) {
      _trackVisit(context, definition.key);
    }
    return handled;
  }

  static HomeQuickActionTarget _targetFor(
    BuildContext context,
    HomeQuickActionDefinition definition,
    HomeQuickActionSurface source,
  ) {
    switch (source) {
      case HomeQuickActionSurface.mobileHome:
        return definition.mobileTarget;
      case HomeQuickActionSurface.desktopHome:
        return definition.desktopTarget;
      case HomeQuickActionSurface.legacyProvider:
        return DesktopBreakpoints.isDesktop(context)
            ? definition.desktopTarget
            : definition.mobileTarget;
    }
  }

  static Future<bool> _executeTarget(
    BuildContext context,
    HomeQuickActionDefinition definition,
    HomeQuickActionTarget target, {
    required HomeQuickActionSurface source,
    HomeSectionFocusHandler? focusHomeSection,
  }) async {
    switch (target.type) {
      case HomeQuickActionTargetType.mobileTab:
        final index = target.mobileTabIndex;
        if (index == null) return false;
        return _openMobileShellTab(context, index);
      case HomeQuickActionTargetType.desktopShellRoute:
        final route = target.desktopShellRoute;
        if (route == null || route.isEmpty) return false;
        return _openDesktopShellRoute(context, route);
      case HomeQuickActionTargetType.pushScreen:
        return _pushScreenTarget(context, definition, target);
      case HomeQuickActionTargetType.pushDesktopSubscreen:
        return _pushDesktopSubscreenTarget(context, definition, target);
      case HomeQuickActionTargetType.homeSection:
        final section = target.initialSection;
        if (section == null) return false;
        return focusHomeSection?.call(section) ?? _openHome(context, source);
      case HomeQuickActionTargetType.infoDialog:
      case HomeQuickActionTargetType.unsupported:
        _showInfo(context, definition, target);
        return false;
    }
  }

  /// The section lives on Home; from anywhere else the way to it is Home.
  static bool _openHome(BuildContext context, HomeQuickActionSurface source) =>
      source == HomeQuickActionSurface.desktopHome ||
              DesktopBreakpoints.isDesktop(context)
          ? _openDesktopShellRoute(context, '/home')
          : _openMobileShellTab(context, 3);

  static bool _pushScreenTarget(
    BuildContext context,
    HomeQuickActionDefinition definition,
    HomeQuickActionTarget target,
  ) {
    final builder = target.screenBuilder;
    if (builder == null) return false;

    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      // Some destinations (such as achievements) own their page title and
      // back control. Keep them in the shell stack without adding a second bar.
      shellScope.pushScreen(builder(context));
      return true;
    }

    final navigator = Navigator.of(context);
    unawaited(
      navigator.push(
        MaterialPageRoute(builder: builder),
      ),
    );
    return true;
  }

  static bool _pushDesktopSubscreenTarget(
    BuildContext context,
    HomeQuickActionDefinition definition,
    HomeQuickActionTarget target,
  ) {
    final builder = target.screenBuilder;
    if (builder == null) return false;

    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.pushSubScreen(
        title: _titleFor(context, definition, target),
        child: builder(context),
      );
      return true;
    }

    final navigator = Navigator.of(context);
    unawaited(
      navigator.push(
        MaterialPageRoute(builder: builder),
      ),
    );
    return true;
  }

  static bool _openDesktopShellRoute(BuildContext context, String route) {
    if (!Web3EntryGate.canOpenRoute(route)) return false;
    final shellScope = DesktopShellScope.of(context);
    if (shellScope != null) {
      shellScope.navigateToRoute(route);
      return true;
    }

    final navigator = Navigator.of(context);
    if (AppConfig.web3Enabled && route == '/wallet') {
      unawaited(
        navigator.push(
          MaterialPageRoute(builder: (_) => const DesktopWalletScreen()),
        ),
      );
      return true;
    }

    unawaited(
      navigator.push(
        MaterialPageRoute(
          builder: (_) => DesktopShell(
            initialIndex: _desktopIndexForRoute(route),
          ),
        ),
      ),
    );
    return true;
  }

  static bool _openMobileShellTab(BuildContext context, int tabIndex) {
    final shellContext = MobileShellRegistry.instance.context;
    if (shellContext != null) {
      try {
        shellContext.read<MainTabProvider>().setIndex(tabIndex);
        return true;
      } catch (_) {
        // A stale registered shell can fall through to the current context.
      }
    }

    try {
      context.read<MainTabProvider>().setIndex(tabIndex);
      return true;
    } catch (_) {
      // The route fallback below handles a missing tab provider.
    }

    final navigator = Navigator.of(context);
    final routeName = _mobileShellRouteNameForTab(tabIndex);
    if (routeName == ShellRoutes.map || routeName == ShellRoutes.community) {
      unawaited(
        navigator.pushNamedAndRemoveUntil(routeName, (route) => false),
      );
      return true;
    }

    unawaited(
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => ShellEntryScreen(
            mobileTabIndex: tabIndex,
            desktopInitialIndex: _desktopIndexForMobileTab(tabIndex),
          ),
          settings: RouteSettings(
            name: routeName,
          ),
        ),
        (route) => false,
      ),
    );
    return true;
  }

  static String _mobileShellRouteNameForTab(int tabIndex) {
    switch (tabIndex) {
      case 0:
        return ShellRoutes.map;
      case 2:
        return ShellRoutes.community;
      default:
        return ShellRoutes.main;
    }
  }

  static int _desktopIndexForMobileTab(int tabIndex) {
    switch (tabIndex) {
      case 0:
        return 1;
      case 2:
        return 2;
      default:
        return 0;
    }
  }

  static int _desktopIndexForRoute(String route) {
    switch (route) {
      case '/explore':
        return 1;
      case '/community':
        return 2;
      case '/artist-studio':
        return 3;
      case '/institution':
        return 4;
      case '/governance':
        return 5;
      case '/marketplace':
        return 6;
      default:
        return 0;
    }
  }

  static bool _passesCapabilities(
    BuildContext context,
    HomeQuickActionDefinition definition, {
    required Set<HomeQuickActionCapability> required,
  }) {
    for (final capability in required) {
      switch (capability) {
        case HomeQuickActionCapability.signedIn:
          bool signedIn;
          try {
            signedIn = context.read<ProfileProvider>().isSignedIn;
          } catch (_) {
            signedIn = false;
          }
          if (!signedIn) {
            _showSnackBar(
              context,
              AppLocalizations.of(context)!.walletActionSignInRequiredToast,
            );
            return false;
          }
          break;
        case HomeQuickActionCapability.walletConnected:
          if (!_hasWallet(context)) {
            _showSnackBar(
              context,
              AppLocalizations.of(context)!
                  .walletActionConnectWalletRequiredToast,
            );
            return false;
          }
          break;
        case HomeQuickActionCapability.arSupportedOnDevice:
          if (!_isArSupportedOnDevice) {
            _showInfo(context, definition, definition.desktopTarget);
            return false;
          }
          break;
      }
    }
    return true;
  }

  static bool _hasWallet(BuildContext context) {
    try {
      return context.read<WalletProvider>().hasWalletIdentity;
    } catch (_) {
      return false;
    }
  }

  static bool get _isArSupportedOnDevice {
    if (kIsWeb) return false;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return true;
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        return false;
    }
  }

  static String _titleFor(
    BuildContext context,
    HomeQuickActionDefinition definition,
    HomeQuickActionTarget target,
  ) {
    final explicit = target.title?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final l10n = AppLocalizations.of(context)!;
    return definition.labelKey.resolve(l10n);
  }

  static void _trackVisit(BuildContext context, String key) {
    try {
      context.read<NavigationProvider>().trackScreenVisit(key);
    } catch (_) {
      // Navigation has already completed if visit tracking fails.
    }
  }

  static void _showUnknownAction(BuildContext context, String key) {
    final l10n = AppLocalizations.of(context)!;
    _showSnackBar(
      context,
      l10n.navigationUnableToNavigateToScreen(key),
    );
  }

  static void _showInfo(
    BuildContext context,
    HomeQuickActionDefinition definition,
    HomeQuickActionTarget target,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final title = target.title?.trim().isNotEmpty == true
        ? target.title!.trim()
        : definition.labelKey.resolve(l10n);
    final message = target.message?.trim().isNotEmpty == true
        ? target.message!.trim()
        : l10n.navigationUnableToNavigateToScreen(
            definition.labelKey.resolve(l10n),
          );

    showKubusDialog<void>(
      context: context,
      builder: (dialogContext) {
        return KubusAlertDialog(
          size: KubusDialogSize.compact,
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.commonGotIt),
            ),
          ],
        );
      },
    );
  }

  static void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showKubusSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
