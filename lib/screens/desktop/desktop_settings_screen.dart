import 'dart:async';

import 'package:flutter/material.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/legal_document_link_action.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/moderation/my_reports_screen.dart';
import 'package:provider/provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/themeprovider.dart';
import '../../providers/config_provider.dart';
import '../../providers/glass_capabilities_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/stats_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/wallet_presentation_state.dart';
import '../../providers/platform_provider.dart';
import '../../providers/security_gate_provider.dart';
import '../../providers/email_preferences_provider.dart';
import '../../providers/saved_items_provider.dart';
import '../../models/email_preferences.dart';
import '../../models/achievement_progress.dart';
import '../../models/user_profile.dart';
import '../../services/account_identity.dart';
import '../../services/achievement_service.dart' as achievement_svc;
import '../../services/backend_api_service.dart';
import '../../services/device_notification_preference.dart';
import '../../services/push_notification_service.dart';
import '../../services/security/pin_management.dart';
import '../../services/settings_service.dart';
import '../settings_dev_controls.dart';
import '../../widgets/identity/kubus_identity_avatar.dart';
import '../../widgets/common/kubus_stat_card.dart';
import '../../widgets/detail/detail_shell_components.dart';
import '../../widgets/detail/shared_section_widgets.dart';
import '../../widgets/detail/shared_settings_widgets.dart';
import '../../widgets/email_verification_status_badge.dart';
import '../../widgets/account_data_export_dialog.dart';
import '../support_center_screen.dart';
import '../../utils/achievement_ui.dart';
import '../../utils/app_animations.dart';
import 'components/desktop_widgets.dart';
import 'desktop_shell_scope.dart';
import '../web3/wallet/wallet_backup_protection_screen.dart';
import '../web3/achievements/achievements_page.dart';
import '../auth/secure_account_screen.dart';
import '../auth/forgot_password_screen.dart';
import '../onboarding/onboarding_flow_screen.dart';
import '../../../config/config.dart';
import '../../providers/locale_provider.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/common/kubus_screen_header.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/glass_components.dart';
import '../../widgets/account_closure_flow.dart';
import '../../widgets/wallet_custody_status_panel.dart';
import '../../utils/design_tokens.dart';
import '../../utils/wallet_backup_status.dart';
import '../../utils/wallet_action_guard.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';

part 'desktop_settings_screen_parts/desktop_settings_screen_p1.dart';
part 'desktop_settings_screen_parts/desktop_settings_screen_p2.dart';
part 'desktop_settings_screen_parts/desktop_settings_screen_p3.dart';

/// Desktop profile and settings screen
/// Clean dashboard layout with account info and settings
class DesktopSettingsScreen extends StatefulWidget {
  const DesktopSettingsScreen({super.key, this.embeddedInShell = false});

  final bool embeddedInShell;

  @override
  State<DesktopSettingsScreen> createState() => _DesktopSettingsScreenState();
}

class _DesktopSettingsScreenState extends State<DesktopSettingsScreen>
    with TickerProviderStateMixin {
  /// setState shim for methods extracted into part-file extensions
  /// (State.setState is @protected and not callable from extensions).
  void _applyState(VoidCallback fn) => setState(fn);

  late AnimationController _animationController;
  late TabController _tabController;

  int _selectedSettingsIndex = AppConfig.allowsDestination('wallet') ? 0 : 1;

  // Security settings state
  String _autoLockTime = '5 minutes';
  bool _requirePin = false;
  bool _biometricAuth = false;
  bool _biometricsDeclined = false;
  bool _useBiometricsOnUnlock = true;
  bool _hasPin = false;
  bool _biometricsSupported = false;

  // Account settings state
  bool _pushNotifications = true;
  bool _pushNotificationsUpdating = false;
  bool _marketingEmails = false;

  /// Accounts the device's earlier private choice is settled for; null when
  /// there is no such choice.
  Set<String>? _legacyPrivateChoiceResolvedFor;
  bool get _legacyPrivateProfileChoice =>
      _legacyPrivateChoiceResolvedFor
          ?.contains(BackendApiService().authAccountKey) ==
      false;

  void _markLegacyPrivateChoiceResolved(String accountKey) => _applyState(
        () => _legacyPrivateChoiceResolvedFor = <String>{
          ...?_legacyPrivateChoiceResolvedFor,
          accountKey,
        },
      );
  bool _clearingLegacyPrivateProfileChoice = false;

  /// The account whose privacy choice is being saved. A save still under way
  /// when another account signs in never holds that account's switches.
  String? _savingPrivacyAccountKey;
  bool get _isSavingPrivacyPreference =>
      _savingPrivacyAccountKey != null &&
      _savingPrivacyAccountKey == BackendApiService().authAccountKey;

  /// Another account's sign-in is being stored. The pages still show the
  /// account that is leaving, so its switches take no more changes.
  bool get _accountIsChanging => BackendApiService().hasPendingAccountSwitch;

  void _handleAccountIdentityChanged() {
    if (mounted) _applyState(() {});
  }

  // App settings state
  bool _skipOnboardingForReturningUsers = true;

  // Wallet settings state
  bool _autoBackup = true;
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
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _tabController = TabController(length: 11, vsync: this);
    _animationController.forward();
    AccountIdentity.addListener(_handleAccountIdentityChanged);
    _loadSettings();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Subscribes this screen to the wallet and profile providers: a change to
    // any backup input, or a profile sign-in flip, re-resolves the backup row
    // (see _syncWalletBackupStatus).
    context.watch<WalletProvider>();
    context.watch<ProfileProvider>();
    _syncWalletBackupStatus();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_handleAccountIdentityChanged);
    _animationController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final animationTheme = context.animationTheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final isLarge = screenWidth >= 1200;
    final roles = KubusColorRoles.of(context);
    final content = AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: _animationController,
            curve: animationTheme.fadeCurve,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isLarge)
                // Settings is structure, not a map/media overlay: a flat
                // surface with a right hairline, no glass.
                SizedBox(
                  width: 280,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: roles.surface,
                      border: Border(right: KubusBorders.hairlineSide(context)),
                    ),
                    child: _buildSettingsSidebar(themeProvider),
                  ),
                ),
              Expanded(child: _buildMainContent(themeProvider, isLarge)),
            ],
          ),
        );
      },
    );

    final scaffold = Scaffold(
      backgroundColor: Colors.transparent,
      body: content,
    );

    if (widget.embeddedInShell) {
      return scaffold;
    }

    return AnimatedGradientBackground(child: scaffold);
  }
}

class _SettingsItem {
  final String title;
  final IconData icon;
  final int index;

  _SettingsItem(this.title, this.icon, this.index);
}
