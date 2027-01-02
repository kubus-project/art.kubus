import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../screens/community/user_profile_screen.dart' as mobile;
import '../screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import '../screens/desktop/desktop_shell.dart';
import '../core/public_entry_navigation.dart';
import '../widgets/navigation/kubus_opened_page.dart';
import '../widgets/navigation/kubus_place.dart';
import '../models/profile_package.dart';
import '../core/mobile_shell_registry.dart';
import '../providers/profile_provider.dart';
import '../providers/public_entity_takeover_provider.dart';
import '../services/share/share_types.dart';
import '../screens/desktop/community/desktop_profile_screen.dart'
    as desktop_owner;
import '../services/profile_package_service.dart';
import '../services/public_entity_load_outcome.dart';
import '../utils/home/home_quick_action_executor.dart';
import '../utils/home/home_quick_action_models.dart';

class UserProfileNavigation {
  static String profileReturnRoute(
    BuildContext context, {
    required String requestedId,
    required String resolvedId,
  }) {
    final entityId =
        requestedId.trim().isEmpty ? resolvedId.trim() : requestedId.trim();
    return PublicEntityTakeoverProvider.returnRouteOr(
      context,
      ShareEntityType.profile,
      entityId,
      '/u/${Uri.encodeComponent(entityId)}',
    );
  }

  static Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>?
      _prefetchCriticalProfilePackage(
    String userId, {
    String? username,
  }) {
    final trimmed = userId.trim();
    final normalizedUsername = username?.trim();
    if (trimmed.isEmpty &&
        (normalizedUsername == null || normalizedUsername.isEmpty)) {
      return null;
    }
    try {
      final future = ProfilePackageService.prefetchPublicProfileCriticalOutcome(
        trimmed,
        username: normalizedUsername,
      );
      unawaited(
        future.then((outcome) async {
          final critical = outcome.valueOrNull;
          if (critical == null) return;
          await ProfilePackageService.prefetchPublicProfileExtendedPackage(
            critical.user.id,
            user: critical.user,
          );
        }),
      );
      return future;
    } catch (_) {
      // The detail route can render while this optional prefetch is unavailable.
    }
    return null;
  }

  static Future<void> open(
    BuildContext context, {
    required String userId,
    String? username,
    String? heroTag,
    bool allowOwnerShortcut = true,
    String? routeName,
    Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>?
        initialCriticalPackageFuture,
  }) async {
    final own = allowOwnerShortcut &&
        (isCurrentUser(context, userId) ||
            userId.trim().isEmpty &&
                username != null &&
                isCurrentUsername(context, username));
    if (own) {
      if (!_readsPhonePage(context)) {
        await _openOwnerProfile(context);
        return;
      }
      if (userId.trim().isEmpty) {
        userId = context.read<ProfileProvider>().currentUser?.id ?? userId;
      }
    }

    final criticalFuture = initialCriticalPackageFuture ??
        _prefetchCriticalProfilePackage(userId, username: username);
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= DesktopBreakpoints.medium;

    if (isDesktop) {
      final shellScope = DesktopShellScope.of(context);
      if (shellScope != null) {
        shellScope.pushScreen(
          desktop.UserProfileScreen(
            userId: userId,
            username: username,
            heroTag: heroTag,
            initialCriticalPackageFuture: criticalFuture,
          ),
        );
        return;
      }
    }

    final Widget profileScreen = isDesktop
        ? desktop.UserProfileScreen(
            userId: userId,
            username: username,
            heroTag: heroTag,
            initialCriticalPackageFuture: criticalFuture,
          )
        : mobile.UserProfileScreen(
            userId: userId,
            username: username,
            heroTag: heroTag,
            initialCriticalPackageFuture: criticalFuture,
          );

    final route = MaterialPageRoute<void>(
      settings: routeName == null ? null : RouteSettings(name: routeName),
      builder: (_) => KubusOpenedPage(
        place: KubusPlace.community,
        // A phone's profile stays one when its tablet is turned.
        aware: isDesktop,
        builder: (_) => profileScreen,
      ),
    );
    if (routeName != null) {
      PublicEntryNavigation.instance.trackEntryRoute(route);
    }
    await Navigator.of(context).push(route);
  }

  /// Whether [targetId] is the signed-in account (stable account, wallet or
  /// public actor ID). Public profile screens use it to hide self-follow and
  /// self-message actions when the owner views their own public profile.
  static bool isCurrentUser(BuildContext context, String? targetId) {
    if (targetId == null) return false;
    try {
      return context.read<ProfileProvider>().isCurrentAccount(targetId);
    } catch (_) {
      return false;
    }
  }

  static bool isCurrentUsername(BuildContext context, String username) {
    try {
      String normalize(String value) {
        final trimmed = value.trim();
        return (trimmed.startsWith('@') ? trimmed.substring(1) : trimmed)
            .toLowerCase();
      }

      final current = context.read<ProfileProvider>().currentUser?.username;
      return current != null &&
          normalize(current).isNotEmpty &&
          normalize(current) == normalize(username);
    } catch (_) {
      return false;
    }
  }

  /// Whether a page stands over the phone's places. The Profile place is one
  /// of those: going there would take the page away, and with it what was being
  /// read. The person's page opens over it instead, as anybody else's does.
  static bool _readsPhonePage(BuildContext context) {
    if (DesktopBreakpoints.isDesktop(context)) return false;
    final shell = MobileShellRegistry.instance.context;
    if (shell == null || !shell.mounted) return false;
    return ModalRoute.of(shell)?.isCurrent == false;
  }

  static Future<void> _openOwnerProfile(BuildContext context) async {
    final screenWidth = MediaQuery.of(context).size.width;
    if (screenWidth >= DesktopBreakpoints.medium) {
      final shellScope = DesktopShellScope.of(context);
      if (shellScope != null) {
        shellScope.pushScreen(const desktop_owner.ProfileScreen());
      } else {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const desktop_owner.ProfileScreen(),
          ),
        );
      }
      return;
    }

    await HomeQuickActionExecutor.execute(
      context,
      'profile',
      source: HomeQuickActionSurface.mobileHome,
    );
  }
}
