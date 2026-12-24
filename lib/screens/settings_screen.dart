import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/inline_loading.dart';
import '../widgets/empty_state_card.dart';
import '../widgets/achievement/badge_board.dart';
import '../widgets/achievement/badge_cell.dart';
import '../widgets/legal_document_link_action.dart';
import 'moderation/my_reports_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../providers/themeprovider.dart';
import '../providers/config_provider.dart';
import '../providers/glass_capabilities_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/web3provider.dart';
import '../providers/wallet_provider.dart';
import '../utils/wallet_presentation_state.dart';
import '../providers/platform_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/security_gate_provider.dart';
import '../providers/email_preferences_provider.dart';
import '../providers/promotion_provider.dart';
import '../providers/saved_items_provider.dart';
import '../models/email_preferences.dart';
import '../models/user_profile.dart';
import '../models/wallet.dart';
import '../utils/design_tokens.dart';
import '../utils/kubus_color_roles.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../services/device_notification_preference.dart';
import '../services/push_notification_service.dart';
import '../services/security/pin_management.dart';
import '../services/settings_service.dart';
import 'settings_dev_controls.dart';
import '../widgets/common/kubus_account_watch.dart';
import '../widgets/glass_components.dart';
import '../widgets/account_closure_flow.dart';
import '../widgets/wallet_custody_status_panel.dart';
import '../widgets/account_data_export_dialog.dart';
import '../widgets/common/kubus_family_brand.dart';
import 'onboarding/onboarding_flow_screen.dart';
import 'web3/wallet/connectwallet_screen.dart';
import 'community/profile_edit_screen.dart';
import 'auth/forgot_password_screen.dart';
import '../widgets/identity/kubus_identity_avatar.dart';
import '../widgets/debug/settings_developer_section.dart';
import 'support_center_screen.dart';
import 'web3/wallet/wallet_backup_protection_screen.dart';
import '../../config/config.dart';
import '../providers/locale_provider.dart';
import '../utils/wallet_backup_status.dart';
import '../utils/wallet_action_guard.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';

import '../widgets/common/kubus_icon.dart';
import '../widgets/common/kubus_square_title.dart';
import '../widgets/navigation/kubus_island.dart';
import '../utils/kubus_family_tokens.dart';
import '../widgets/disk_cached_artwork_image.dart';
import '../providers/stats_provider.dart';
import '../providers/task_provider.dart';
import 'desktop/desktop_shell_scope.dart';
import 'web3/achievements/achievements_page.dart';
import '../widgets/settings_confirmation.dart';
import 'settings/settings_check.dart';
import '../widgets/creator/flat/creator_fields.dart';

part 'settings/settings_layout.dart';
part 'settings/settings_catalog.dart';
part 'settings/settings_preferences.dart';
part 'settings_screen_parts/settings_screen_p1.dart';
part 'settings_screen_parts/settings_screen_p2.dart';
part 'settings_screen_parts/settings_screen_p3.dart';
part 'settings_screen_parts/settings_screen_p4.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen(
      {super.key, this.desktop = false, this.embeddedInShell = false});
  final bool desktop;
  final bool embeddedInShell;

  @visibleForTesting
  static bool showsInfrastructureGroup({
    required bool hasAccountContext,
    required bool devControls,
    required bool wallet,
    required bool availabilityNodes,
  }) =>
      hasAccountContext && (devControls || wallet || availabilityNodes);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  void _applyState(VoidCallback fn) => setState(fn);
  final _scroll = ScrollController();
  final _anchors = <String, GlobalKey>{};
  String? _selected;
  LocalHistoryEntry? _history;
  final _keys = FocusNode(debugLabel: 'Settings', skipTraversal: true);
  VoidCallback? _leaveShellBack;
  bool _loaded = false;
  bool _verified = false;
  bool _emailUnverified = false;
  bool _statusKnown = false;
  int _generation = 0;
  String? _account;
  String? _resolvingFor;
  final _pending = <String>{};
  final _failed = <String, Object>{};
  bool get _changing => BackendApiService().hasPendingAccountSwitch;
  AppLocalizations get l => AppLocalizations.of(context)!;
  KubusFamilyColors get colors => KubusFamilyColors.of(context);
  KubusFamilyType get type => KubusFamilyType.of(context);
  // Security settings state
  String _autoLockTime = '5 minutes';
  bool _requirePin = false;
  bool _biometricAuth = false;
  bool _useBiometricsOnUnlock = true;
  bool _hasPin = false;
  bool _biometricsSupported = false;

  // Account settings state
  bool? _pushNotifications;
  bool _pushNotificationsUpdating = false;

  /// Accounts the device's earlier private choice is settled for; null when
  /// there is no such choice.
  Set<String>? _legacyPrivateChoiceResolvedFor;
  bool get _legacyPrivateProfileChoice =>
      _legacyPrivateChoiceResolvedFor
          ?.contains(BackendApiService().authAccountKey) ==
      false;

  void _markLegacyPrivateChoiceResolved(String accountKey) => _applyState(() {
        _legacyPrivateChoiceResolvedFor = <String>{
          ...?_legacyPrivateChoiceResolvedFor,
          accountKey,
        };
        _failed.remove('account:privacyLegacy');
      });

  // App settings state
  bool _skipOnboardingForReturningUsers = true;

  // Wallet settings state
  WalletBackupStatusSnapshot _walletBackupStatus =
      const WalletBackupStatusSnapshot.pending();
  final WalletBackupStatusTracker _walletBackupTracker =
      WalletBackupStatusTracker();

  // Profile interaction settings
  bool _secureAccountHasEmail = false;
  bool _secureAccountHasPassword = false;
  String? _secureAccountEmail;

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_identityChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !AppConfig.web3Enabled) return;
      final promotions = context.read<PromotionProvider?>();
      if (promotions != null) unawaited(promotions.loadConfig(force: true));
    });
  }

  final _accountDialogs = <Route<dynamic>>{};
  bool _stillCurrent(int generation) =>
      mounted && !_changing && generation == _generation;

  Future<T?> _accountDialog<T>(
      {required BuildContext context,
      required WidgetBuilder builder,
      bool barrierDismissible = true}) async {
    final generation = _generation;
    Route<dynamic>? route;
    try {
      return await showKubusDialog<T>(
          context: context,
          useBackdropFilterOverride: false,
          barrierDismissible: barrierDismissible,
          builder: (ctx) {
            route = ModalRoute.of(ctx);
            if (route != null) _accountDialogs.add(route!);
            if (!_stillCurrent(generation)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (route?.isActive == true) {
                  route?.navigator?.removeRoute(route!);
                }
              });
              return const SizedBox.shrink();
            }
            return builder(ctx);
          });
    } finally {
      _accountDialogs.remove(route);
    }
  }

  void _identityChanged() {
    if (!mounted) return;
    setState(() => _bind(notified: true));
  }

  // AccountIdentity also fires at the start of a credential write. A
  // ProfileProvider rebuild can arrive first on a restored session.
  void _bind({bool notified = false}) {
    final id = BackendApiService().authAccountKey;
    if (!_changing && _account == id) return;
    if (_account != null) {
      _generation++;
      _account = null;
      _pending.removeWhere((k) => k.startsWith('account:'));
      _failed.removeWhere((k, v) => k.startsWith('account:'));
      _emailUnverified = _verified = _statusKnown = _loaded = _hasPin = false;
      _secureAccountHasEmail = _secureAccountHasPassword = false;
      _secureAccountEmail = _resolvingFor = null;
      final dialogs = _accountDialogs.toList();
      final entry = _history;
      final closePage = entry != null &&
          const {
            'privacy',
            'security',
            'notifications',
            'exit',
            'profile',
            'wallet'
          }.contains(_selected);
      if (closePage) _selected = null;
      void dismiss() {
        for (final route in dialogs) {
          if (route.isActive) route.navigator?.removeRoute(route);
        }
        if (mounted && closePage && entry == _history) entry.remove();
      }

      if (notified) {
        dismiss();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) => dismiss());
      }
    }
    if (_changing) return;
    _account = id;
    unawaited(_loadAllSettings(++_generation));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.watch<WalletProvider>();
    context.watch<ProfileProvider>();
    _bind();
    _syncWalletBackupStatus();
    if (widget.embeddedInShell && _leaveShellBack == null) {
      final shell = DesktopShellScope.of(context);
      final target = shell?.currentScreenIdentity;
      if (shell != null && target != null) {
        // The rail's Back goes up one step before it leaves Settings.
        shell.setBackHandlerFor(target, () {
          final entry = _history;
          entry?.remove();
          return entry != null;
        });
        _leaveShellBack = () => shell.setBackHandlerFor(target, null);
      }
    }
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_identityChanged);
    _leaveShellBack?.call();
    _dropStep();
    _scroll.dispose();
    _keys.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _page(_catalog());
}
