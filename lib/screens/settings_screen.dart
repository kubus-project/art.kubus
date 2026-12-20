import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/inline_loading.dart';
import '../widgets/legal_document_link_action.dart';
import 'moderation/my_reports_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../providers/themeprovider.dart';
import '../providers/config_provider.dart';
import '../providers/glass_capabilities_provider.dart';
import '../utils/app_color_utils.dart';
import '../providers/notification_provider.dart';
import '../providers/web3provider.dart';
import '../providers/wallet_provider.dart';
import '../utils/wallet_presentation_state.dart';
import '../providers/platform_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/security_gate_provider.dart';
import '../providers/email_preferences_provider.dart';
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
import '../widgets/glass_components.dart';
import '../widgets/account_closure_flow.dart';
import '../widgets/wallet_custody_status_panel.dart';
import '../widgets/email_verification_status_badge.dart';
import '../widgets/account_data_export_dialog.dart';
import '../widgets/common/kubus_screen_header.dart';
import '../widgets/common/kubus_family_brand.dart';
import '../widgets/detail/shared_section_widgets.dart';
import '../widgets/detail/shared_settings_widgets.dart';
import 'onboarding/onboarding_flow_screen.dart';
import 'web3/wallet/connectwallet_screen.dart';
import 'community/profile_edit_screen.dart';
import 'auth/forgot_password_screen.dart';
import '../widgets/identity/kubus_identity_avatar.dart';
import '../widgets/empty_state_card.dart';
import '../widgets/debug/settings_developer_section.dart';
import 'support_center_screen.dart';
import 'web3/wallet/wallet_backup_protection_screen.dart';
import '../utils/app_animations.dart';
import '../../config/config.dart';
import '../providers/locale_provider.dart';
import '../utils/wallet_backup_status.dart';
import '../utils/wallet_action_guard.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/utils/wallet_reconnect_action.dart';

part 'settings_screen_parts/settings_screen_p1.dart';
part 'settings_screen_parts/settings_screen_p2.dart';
part 'settings_screen_parts/settings_screen_p3.dart';
part 'settings_screen_parts/settings_screen_p4.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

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

class _SettingsScreenState extends State<SettingsScreen>
    with TickerProviderStateMixin {
  /// setState shim for methods extracted into part-file extensions
  /// (State.setState is @protected and not callable from extensions).
  void _applyState(VoidCallback fn) => setState(fn);

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  bool _didAnimateEntrance = false;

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
    final isWidgetTestBinding = WidgetsBinding.instance.runtimeType
        .toString()
        .contains('TestWidgetsFlutterBinding');
    final animationTheme = AppAnimationTheme.defaults;
    _animationController = AnimationController(
      duration: animationTheme.long,
      vsync: this,
    );
    _configureAnimations(animationTheme);
    if (isWidgetTestBinding) {
      _didAnimateEntrance = true;
      _animationController.value = 1.0;
    }
    _loadAllSettings();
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
    final animationTheme = context.animationTheme;
    if (_animationController.duration != animationTheme.long) {
      _animationController.duration = animationTheme.long;
    }
    _configureAnimations(animationTheme);
    if (!_didAnimateEntrance) {
      _didAnimateEntrance = true;
      _animationController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    final walletProvider = context.watch<WalletProvider>();
    final hasWalletAccountContext = walletProvider.hasWalletIdentity;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _animationController,
          builder: (context, child) {
            return FadeTransition(
              opacity: _fadeAnimation,
              child: SlideTransition(
                position: _slideAnimation,
                child: CustomScrollView(
                  slivers: [
                    _buildAppBar(l10n),
                    SliverPadding(
                      padding: const EdgeInsets.all(KubusSpacing.lg),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          if (isSignedIn) ...[
                            _buildSettingsGroupHeading(
                              l10n.settingsGroupAccount,
                            ),
                            _buildUserSection(l10n),
                            const SizedBox(height: 24),
                            _buildProfileSection(l10n),
                            const SizedBox(height: 24),
                            _buildSecuritySection(l10n),
                            const SizedBox(height: 40),
                          ],
                          _buildSettingsGroupHeading(
                            l10n.settingsGroupExperience,
                          ),
                          _buildDeviceNotificationsRow(l10n),
                          _buildThemeSection(l10n),
                          const SizedBox(height: 24),
                          _buildLanguageSection(l10n),
                          const SizedBox(height: 40),
                          // Analytics consent applies with or without an
                          // account, so it is always reachable.
                          _buildPrivacySection(l10n),
                          const SizedBox(height: 40),
                          if (SettingsScreen.showsInfrastructureGroup(
                            hasAccountContext:
                                isSignedIn || hasWalletAccountContext,
                            devControls: SettingsDevControls.visible,
                            wallet: AppConfig.allowsDestination('wallet'),
                            availabilityNodes: AppConfig.isFeatureEnabled(
                              'availabilityNodes',
                            ),
                          )) ...[
                            _buildSettingsGroupHeading(
                              l10n.settingsGroupInfrastructure,
                            ),
                            if (SettingsDevControls.visible) ...[
                              _buildPlatformCapabilitiesSection(l10n),
                              const SizedBox(height: 24),
                            ],
                            if (AppConfig.allowsDestination('wallet'))
                              _buildWalletSection(l10n)
                            else if (AppConfig.isFeatureEnabled(
                              'availabilityNodes',
                            ))
                              _buildSettingsTile(
                                _availabilityNodeNavTitle(context),
                                _availabilityNodeNavSubtitle(context),
                                Icons.dns_outlined,
                                onTap: () => Navigator.of(
                                  context,
                                ).pushNamed('/settings/availability-node'),
                              ),
                            const SizedBox(height: 40),
                          ],
                          _buildAboutSection(l10n),
                          const SizedBox(height: 24),
                          if (isSignedIn) _buildDangerZone(l10n),
                          const SizedBox(height: 40),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
