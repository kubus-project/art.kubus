import 'dart:async';
import 'dart:isolate';
import 'screens/settings_entry_screen.dart';
import 'screens/desktop/desktop_shell_registry.dart';
import 'utils/activity_navigation.dart';
import 'utils/notification_navigation.dart';
import 'utils/day_first_material.dart';
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/app_system_bars.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:logger/logger.dart';
import 'config/config.dart';
import 'services/third_party_licenses.dart';
import 'providers/chat_provider.dart';
import 'providers/glass_capabilities_provider.dart';
import 'providers/app_mode_provider.dart';
import 'providers/profile_provider.dart';
import 'providers/account_security_provider.dart';
import 'providers/account_passkey_provider.dart';
import 'providers/themeprovider.dart';
import 'features/map/session/kubus_map_session_memory.dart';
import 'features/map/shared/map_entry_camera.dart';
import 'providers/tile_providers.dart';
import 'providers/navigation_provider.dart';
import 'providers/artwork_provider.dart';
import 'providers/artwork_drafts_provider.dart';
import 'providers/artwork_ar_config_provider.dart';
import 'providers/promotion_provider.dart';
import 'providers/institution_provider.dart';
import 'providers/wallet_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/recent_activity_provider.dart';
import 'providers/task_provider.dart';
import 'providers/collectibles_provider.dart';
import 'providers/platform_provider.dart';
import 'providers/config_provider.dart';
import 'providers/app_refresh_provider.dart';
import 'providers/cache_provider.dart';
import 'providers/saved_items_provider.dart';
import 'providers/support_center_provider.dart';
import 'providers/community_hub_provider.dart';
import 'providers/home_following_provider.dart';
import 'providers/community_art_discovery_provider.dart';
import 'providers/community_comments_provider.dart';
import 'providers/community_interactions_provider.dart';
import 'providers/community_subject_provider.dart';
import 'providers/presence_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/events_provider.dart';
import 'providers/exhibitions_provider.dart';
import 'providers/collab_provider.dart';
import 'providers/collections_provider.dart';
import 'providers/portfolio_provider.dart';
import 'providers/stats_provider.dart';
import 'providers/analytics_filters_provider.dart';
import 'providers/desktop_dashboard_state_provider.dart';
import 'providers/marker_management_provider.dart';
import 'providers/street_art_claims_provider.dart';
import 'providers/attendance_provider.dart';
import 'providers/account_verification_provider.dart';
import 'providers/attestation_provider.dart';
import 'providers/security_gate_provider.dart';
import 'providers/email_preferences_provider.dart';
import 'providers/auth_deep_link_provider.dart';
import 'providers/deep_link_provider.dart';
import 'providers/public_entity_takeover_provider.dart';
import 'providers/platform_deep_link_listener_provider.dart';
import 'providers/main_tab_provider.dart';
import 'providers/map_deep_link_provider.dart';
import 'providers/walking_navigation_provider.dart';
import 'providers/deferred_onboarding_provider.dart';
import 'providers/pending_action_provider.dart';
import 'providers/kubus_node_provider.dart';
import 'providers/spatial_capture_provider.dart';
import 'providers/spatial_library_provider.dart';
import 'providers/availability_operator_provider.dart';
import 'core/app_initializer.dart';
import 'core/web3_provider_composition.dart';
import 'features/web3/web3_entry_gate.dart';
import 'core/browser_entry_router.dart';
import 'core/browser_history_step.dart';
import 'core/public_entry_navigation.dart';
import 'core/startup_trace.dart';
import 'core/app_navigator.dart';
import 'core/account_route_observer.dart';
import 'core/dialog_cover_observer.dart';
import 'core/shell_routes.dart';
import 'widgets/navigation/kubus_place.dart';
import 'core/shell_entry_screen.dart';
import 'core/url_strategy.dart';
import 'core/deep_link_bootstrap_screen.dart';
import 'core/maplibre_web_registration.dart';
import 'core/app_route_observer.dart';
import 'core/document_title_observer.dart';
import 'core/url_coherence_observer.dart';
import 'screens/auth/sign_in_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/secure_account_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/reset_password_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/onboarding/onboarding_flow_screen.dart';
import 'screens/account_closure_status_screen.dart';
import 'models/account_closure.dart';
import 'screens/art/ar_screen.dart';
import 'screens/desktop/desktop_shell.dart';
import 'screens/spatial/spatial_library_detail_screen.dart';
import 'screens/spatial/spatial_library_screen.dart';
import 'screens/settings/availability_node_operator_screen.dart';
import 'screens/support_center_screen.dart';
import 'screens/home_updates_screen.dart';
import 'screens/moderation/my_reports_screen.dart';
import 'screens/web3/promotions/promotion_checkout_return_screen.dart';
// user_service initialization moved to profile and wallet flows.
import 'services/guest_session_service.dart';
import 'services/account_identity.dart';
import 'services/public_entity_takeover_bridge.dart';
import 'services/push_notification_service.dart';
import 'services/notification_handler.dart';
import 'services/contextual_auth_gate.dart';
import 'services/solana_wallet_service.dart';
import 'services/socket_service.dart';
import 'services/backend_api_service.dart';
import 'services/diagnostics/unhandled_error_reporter.dart';
import 'services/public_fallback_service.dart';
import 'services/telemetry/telemetry_route_observer.dart';
import 'services/telemetry/telemetry_service.dart';
import 'services/webgl_context_helper.dart';

import 'widgets/glass_components.dart';
import 'widgets/security_gate_overlay.dart';
import 'widgets/analytics_consent_prompt.dart';
import 'widgets/kubus_build_error.dart';
import 'widgets/auth/interrupted_introduction_offer.dart';
import 'widgets/auth/pending_action_continuation.dart';
import 'widgets/creator/flat/unsaved_guard.dart';

import 'features/map/navigation/walking_navigation_debug_harness.dart';
import 'screens/debug/walking_route_render_harness_screen.dart';
import 'providers/activation_prompt_provider.dart';
import 'models/onboarding_completion_navigation.dart';
import 'models/pending_action_intent.dart';
import 'widgets/kubus_snackbar.dart';

/// Global unhandled-error router.
///
/// Each global error domain reports here exactly once. Notably
/// `FlutterError.onError` no longer re-dispatches into the guarded zone:
/// doing so turned every framework or plugin error into a second, spurious
/// `Zone` event at `fatal` severity, so ordinary recoverable AR errors
/// surfaced to the user as "Unhandled Zone error".
final UnhandledErrorReporter _unhandledErrors = UnhandledErrorReporter(
  debugSurface: _surfaceUnhandledErrorInDebugUi,
);

void _surfaceUnhandledErrorInDebugUi(UnhandledErrorReport report) {
  if (!kDebugMode) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = appNavigatorKey.currentContext;
    if (context == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showKubusSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        content: Text(
          'Unhandled ${report.source.wireName} error: '
          '${report.error.runtimeType}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  });
}

SemanticsHandle? _webSemanticsHandle;
RawReceivePort? _isolateErrorPort;
const bool _enableWebSemantics = bool.fromEnvironment(
  'KUBUS_ENABLE_WEB_SEMANTICS',
  defaultValue: false,
);

void main() {
  // Freeze the launch URL before anything else can navigate.
  //
  // `Uri.base` follows the live browser location on web, so the campaign query
  // string survives only until the first route change. A direct ad landing on
  // `/register?utm_*` resolves straight to the screen without ever building
  // `AppInitializer`, so nothing used to persist its attribution at all. Taking
  // the snapshot synchronously here — before `runApp` and before any `await` —
  // makes capture independent of routing and of when it is read.
  if (kIsWeb) {
    PublicEntryNavigation.instance.captureStartupBrowserRoute(Uri.base);
  }
  GuestSessionService.snapshotLaunchUrl();
  GuestSessionService.expectPlatformInitialLinkResolution();

  // We'll initialize the bindings inside the runZonedGuarded callback so the
  // WidgetsBinding is created in the same zone as the rest of the app and
  // prevents 'Zone mismatch' warnings when the zone-global error handler
  // or other zone-specific configuration is used.

  // Silence debugPrint in release unless explicitly enabled. This avoids
  // unintended runtime type issues from debug-only logging in production.
  const bool allowReleasePrint = bool.fromEnvironment(
    'ERROR_STACK_LOG',
    defaultValue: false,
  );
  if (!kDebugMode && !allowReleasePrint) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  // Fallback UI for build-time errors so UI doesn't crash with a null-check exception
  ErrorWidget.builder = (FlutterErrorDetails details) {
    try {
      _unhandledErrors.report(
        details.exception,
        details.stack ?? StackTrace.current,
        source: UnhandledErrorSource.errorWidget,
        details: details,
      );
    } catch (_) {
      // Never crash the fallback builder.
    }
    return const KubusBuildError();
  };

  runZonedGuarded<Future<void>>(
    () async {
      StartupTrace.mark('main start');
      var logger = Logger();

      try {
        // Initialize Flutter bindings in the guarded zone.
        WidgetsFlutterBinding.ensureInitialized();
        unawaited(
          AccountIdentity.waitForPendingCleanup().catchError((Object _) {}),
        );
        await initializeDateFormatting();
        StartupTrace.mark('binding ready');
        // Third-party notices for the bundled spatial viewer go on the in-app
        // licence page; the text is read only when that page is opened.
        registerSpatialViewerLicenses();
        registerAndroidArLicenses();
        if (kIsWeb && _enableWebSemantics) {
          // Opt in only for dedicated automation runs. Leaving semantics forced
          // on in production can place a Flutter overlay above DOM-backed
          // platform views such as the Google Sign-In web button.
          _webSemanticsHandle ??= WidgetsBinding.instance.ensureSemantics();
        }

        // Canonical share URLs (e.g. https://app.kubus.site/m/<id>) rely on
        // path-based routing on Flutter web. Without this, Flutter defaults to a
        // hash-based strategy and a direct visit to /m/<id> is treated as
        // route '/' (Home).
        configureUrlStrategy();

        // Web hardening: ensure MapLibre's web implementation is registered.
        // Without this, some release deployments can end up using the
        // method-channel implementation and throw "TargetPlatform.windows...".
        ensureMapLibreWebRegistration();

        // Web hardening: listen for WebGL context loss events from JavaScript
        // and disable BackdropFilter effects to prevent CanvasKit crashes.
        initWebGLContextHelper();

        // Now forward Flutter framework errors to this zone so the runZonedGuarded
        // error handler receives them.
        FlutterError.onError = (FlutterErrorDetails details) {
          try {
            FlutterError.presentError(details);
          } catch (e) {
            debugPrint('FlutterError.presentError failed: $e');
          }
          try {
            // Report in the FlutterError domain only. Forwarding to
            // Zone.current.handleUncaughtError() here would re-enter the
            // runZonedGuarded handler below and report the same incident a
            // second time as a fatal 'Zone' error.
            _unhandledErrors.report(
              details.exception,
              details.stack ?? StackTrace.current,
              source: UnhandledErrorSource.flutterError,
              details: details,
            );
          } catch (e, st) {
            debugPrint('main.dart: failed to report FlutterError: $e\n$st');
          }
        };

        PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
          _unhandledErrors.report(
            error,
            stack,
            source: UnhandledErrorSource.platformDispatcher,
          );
          return true;
        };

        // Capture errors from background isolates (best-effort). This helps when
        // plugins or compute()-style tasks throw outside the UI isolate.
        if (!kIsWeb) {
          try {
            _isolateErrorPort?.close();
            _isolateErrorPort = RawReceivePort((dynamic pair) {
              try {
                // Isolate errors arrive as [error, stackString].
                if (pair is List && pair.length >= 2) {
                  final Object err = pair[0] is Object
                      ? pair[0] as Object
                      : Exception(pair[0].toString());
                  final StackTrace st = StackTrace.fromString(
                    pair[1].toString(),
                  );
                  _unhandledErrors.report(
                    err,
                    st,
                    source: UnhandledErrorSource.isolate,
                  );
                  return;
                }
                final Object err =
                    pair is Object ? pair : Exception(pair.toString());
                _unhandledErrors.report(
                  err,
                  StackTrace.current,
                  source: UnhandledErrorSource.isolate,
                );
              } catch (_) {
                // Ignore listener failures.
              }
            });

            Isolate.current.addErrorListener(_isolateErrorPort!.sendPort);
          } catch (_) {
            // Some platforms/runtimes may not support isolate error listeners.
          }
        }
        // Camera initialization moved to AR screen to avoid early permission requests
      } catch (e) {
        logger.e('App initialization failed: $e');
      }

      // Run app immediately and show splash while initializing the cached user store
      StartupTrace.mark('runApp');
      // Before runApp: it must be offered the browser Back before the Navigator.
      PublicEntryNavigation.install();
      runApp(const AppLauncher());
    },
    (error, stack) {
      try {
        // Reached only by errors that genuinely escaped the guarded zone,
        // e.g. an unobserved Future from a fire-and-forget platform call.
        _unhandledErrors.report(
          error,
          stack,
          source: UnhandledErrorSource.zone,
        );
      } catch (e) {
        debugPrint('Error while handling zone error: $e');
      }
    },
  );
}

class AppLauncher extends StatefulWidget {
  const AppLauncher({super.key});

  @override
  State<AppLauncher> createState() => _AppLauncherState();
}

class _AppLauncherState extends State<AppLauncher> {
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      StartupTrace.mark('first frame');
    });
    _bootstrap();
  }

  void _bootstrap() {
    // Never block the entire app on push notification initialization. On web this
    // can be delayed by service worker/permission constraints; on mobile it may
    // involve platform channels. The app should always reach AppInitializer.
    if (mounted) {
      setState(() => _initialized = true);
    }
    unawaited(_initPushNotifications());
  }

  Future<void> _initPushNotifications() async {
    const initTimeout = Duration(seconds: 6);
    try {
      // Initialise the notification infrastructure only. Startup never asks
      // for the notification permission: a first-time visitor has not yet seen
      // anything that notifications would be about. The permission follows
      // intent: the settings toggle, or the onboarding permissions step a
      // visitor opts into. (`initialize` reads the current status; it does not
      // prompt, and on iOS the plugin's own alert/badge/sound requests are off.)
      await PushNotificationService().initialize().timeout(initTimeout);
      AppConfig.debugPrint('AppLauncher: PushNotificationService initialized.');
    } on TimeoutException catch (e) {
      AppConfig.debugPrint(
        'AppLauncher: PushNotificationService init timed out after ${initTimeout.inSeconds}s: $e',
      );
    } catch (e, st) {
      AppConfig.debugPrint(
        'AppLauncher: PushNotificationService init failed: $e\n$st',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Create ThemeProvider once at the top of the widget tree so theme and
    // accent state stays stable across splash + main UI.
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        // Remembers the map's camera, search, filters and selection across
        // a phone/wide layout swap (see KubusMapSessionMemory).
        Provider<KubusMapSessionMemory>(
          create: (_) => KubusMapSessionMemory(),
          dispose: (_, memory) => memory.dispose(),
        ),
        // The launch language is resolved here, not only in AppInitializer:
        // /sign-in and /register resolve straight to their screens and never
        // build AppInitializer, so they used to ignore the saved language and
        // `?lang=` and always rendered English.
        ChangeNotifierProvider<LocaleProvider>(
          create: (_) => LocaleProvider()
            ..initialize(
              overrideLanguageCode: LocaleProvider.localeCodeFromUri(
                _launchUriForLocale(),
              ),
            ),
        ),
        ChangeNotifierProvider<GlassCapabilitiesProvider>(
          create: (_) => GlassCapabilitiesProvider(),
        ),
        ChangeNotifierProvider<SupportCenterProvider>(
          create: (_) => SupportCenterProvider(),
        ),
      ],
      child: Consumer2<ThemeProvider, LocaleProvider>(
        builder: (context, themeProvider, localeProvider, _) {
          if (!_initialized) {
            if (kIsWeb) {
              // The web Router owns appNavigatorKey once the app mounts, so
              // the splash must not be a second Navigator with that key.
              return Theme(
                data: themeProvider.getCurrentBrightness() == Brightness.dark
                    ? themeProvider.darkTheme
                    : themeProvider.lightTheme,
                child: const Directionality(
                  textDirection: TextDirection.ltr,
                  child: KubusProductBackground(
                    child: AppLoading(),
                  ),
                ),
              );
            }
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              navigatorKey: appNavigatorKey,
              locale: localeProvider.locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: kubusLocalizationsDelegates,
              onGenerateTitle: (context) =>
                  publicEntityDocumentTitle() ??
                  localizedDocumentTitle(Localizations.localeOf(context)),
              theme: themeProvider.lightTheme,
              darkTheme: themeProvider.darkTheme,
              themeMode: themeProvider.themeMode,
              builder: (context, child) {
                // Safety net: if any route uses transparency and forgets to
                // paint its own backdrop, we'd otherwise see the host page's
                // HTML background.
                return AppSystemBars(
                  child: KubusProductBackground(
                    child: child ?? const SizedBox.shrink(),
                  ),
                );
              },
              home: const Scaffold(
                backgroundColor: Colors.transparent,
                body: AppLoading(),
              ),
            );
          }

          final web3Composition = Web3ProviderComposition(
            enabled: AppConfig.web3Enabled,
          );
          return MultiProvider(
            providers: [
              ...web3Composition.foundationProviders,
              // Main mobile shell tab state (also used by deep-link flows).
              ChangeNotifierProvider(create: (context) => MainTabProvider()),
              // Marker deep links open inside the already-mounted MapScreen.
              ChangeNotifierProvider(
                create: (context) => MapDeepLinkProvider(),
              ),
              ChangeNotifierProvider(
                create: (context) => WalkingNavigationProvider(),
              ),
              // Session-scoped onboarding deferral for deep-link cold starts.
              ChangeNotifierProvider(
                create: (context) => DeferredOnboardingProvider(),
              ),
              ChangeNotifierProvider(
                create: (context) => PublicEntityTakeoverProvider(),
              ),
              ChangeNotifierProvider(create: (context) => AppRefreshProvider()),
              ChangeNotifierProvider(
                create: (_) {
                  final provider = ConfigProvider();
                  unawaited(provider.initialize());
                  return provider;
                },
              ),
              ChangeNotifierProvider(create: (context) => KubusNodeProvider()),
              ChangeNotifierProxyProvider<KubusNodeProvider,
                  SpatialLibraryProvider>(
                create: (_) => SpatialLibraryProvider(),
                update: (_, node, library) {
                  final value = library ?? SpatialLibraryProvider();
                  value.bindNode(node);
                  return value;
                },
              ),
              ChangeNotifierProxyProvider<SpatialLibraryProvider,
                  SpatialCaptureProvider>(
                create: (_) => SpatialCaptureProvider(),
                update: (_, library, capture) {
                  final value = capture ?? SpatialCaptureProvider();
                  value.bindLibraryStore(
                    library.store,
                    onChanged: library.reload,
                  );
                  return value;
                },
              ),
              ChangeNotifierProvider(
                create: (context) => AvailabilityOperatorProvider(),
              ),
              ChangeNotifierProvider<AppModeProvider>(
                lazy: false,
                create: (context) => AppModeProvider(),
              ),
              ProxyProvider<ConfigProvider, TelemetryService>(
                create: (_) => TelemetryService(),
                update: (context, configProvider, telemetry) {
                  final service = telemetry ?? TelemetryService();
                  service.setAnalyticsPreferenceEnabled(
                    configProvider.enableAnalytics,
                  );
                  return service;
                },
              ),
              ChangeNotifierProvider(create: (context) => PlatformProvider()),
              ChangeNotifierProvider(
                create: (context) => WalletProvider(
                  solanaWalletService: web3Composition.enabled
                      ? context.read<SolanaWalletService>()
                      : null,
                ),
              ),
              ChangeNotifierProxyProvider<WalletProvider, ProfileProvider>(
                create: (context) => ProfileProvider(),
                update: (context, walletProvider, profileProvider) {
                  final provider = profileProvider ?? ProfileProvider();
                  provider.bindWalletProvider(walletProvider);
                  context.read<SpatialLibraryProvider>()
                    ..bindProfile(provider)
                    ..bindSigner(walletProvider);
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider<ProfileProvider,
                  AccountSecurityProvider>(
                create: (_) =>
                    AccountSecurityProvider(api: BackendApiService()),
                update: (context, profileProvider, accountSecurityProvider) {
                  final api = BackendApiService();
                  final provider = accountSecurityProvider ??
                      AccountSecurityProvider(api: api);
                  final accountId = profileProvider.currentUser?.accountId;
                  provider.bindAccount(
                    accountId: accountId,
                    isSignedIn: profileProvider.isSignedIn,
                    hasAccountToken: profileProvider.isSignedIn &&
                        api.hasAuthSession &&
                        !api.hasPendingAccountSwitch &&
                        accountId != null &&
                        api.authAccountKey == accountId,
                    sessionEpoch: api.authSessionEpoch,
                  );
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider<ProfileProvider,
                  AccountPasskeyProvider>(
                create: (_) => AccountPasskeyProvider(api: BackendApiService()),
                update: (context, profileProvider, accountPasskeyProvider) {
                  final api = BackendApiService();
                  final provider = accountPasskeyProvider ??
                      AccountPasskeyProvider(api: api);
                  final accountId = profileProvider.currentUser?.accountId;
                  provider.bindAccount(
                    accountId: accountId,
                    isSignedIn: profileProvider.isSignedIn,
                    hasAccountToken: profileProvider.isSignedIn &&
                        api.hasAuthSession &&
                        !api.hasPendingAccountSwitch &&
                        accountId != null &&
                        api.authAccountKey == accountId,
                    sessionEpoch: api.authSessionEpoch,
                  );
                  return provider;
                },
              ),
              // Remembers the identity-dependent action a guest attempted, so
              // it can be offered back to them after they create an account.
              ChangeNotifierProxyProvider<ProfileProvider,
                  PendingActionProvider>(
                create: (context) => PendingActionProvider(),
                update: (context, profileProvider, pendingActions) =>
                    (pendingActions ?? PendingActionProvider())
                      ..bindIdentityOwner(profileProvider),
              ),
              // Non-blocking "create a free account" prompt, armed only after
              // a visitor has shown real interest.
              ChangeNotifierProxyProvider<ProfileProvider,
                  ActivationPromptProvider>(
                create: (context) => ActivationPromptProvider(),
                update: (context, profileProvider, activationPrompt) =>
                    (activationPrompt ?? ActivationPromptProvider())
                      ..bindIdentityOwner(profileProvider),
              ),
              ChangeNotifierProxyProvider2<AppRefreshProvider, ConfigProvider,
                  StatsProvider>(
                create: (context) => StatsProvider(),
                update: (
                  context,
                  appRefreshProvider,
                  configProvider,
                  statsProvider,
                ) {
                  final provider = statsProvider ?? StatsProvider();
                  provider.bindToRefresh(appRefreshProvider);
                  provider.bindConfigProvider(configProvider);
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider2<AppRefreshProvider, ProfileProvider,
                  PresenceProvider>(
                create: (context) => PresenceProvider(),
                update: (
                  context,
                  appRefreshProvider,
                  profileProvider,
                  presenceProvider,
                ) {
                  final provider = presenceProvider ?? PresenceProvider();
                  provider.bindToRefresh(appRefreshProvider);
                  provider.bindProfileProvider(profileProvider);
                  return provider;
                },
              ),
              ChangeNotifierProvider(create: (context) => SavedItemsProvider()),
              ChangeNotifierProxyProvider<AppRefreshProvider,
                  HomeFollowingProvider>(
                create: (context) => HomeFollowingProvider(),
                update: (_, refresh, existing) =>
                    (existing ?? HomeFollowingProvider())
                      ..bindToRefresh(refresh),
              ),
              ChangeNotifierProvider(
                create: (context) => CommunitySubjectProvider(),
              ),
              ChangeNotifierProxyProvider<AppRefreshProvider,
                  NotificationProvider>(
                create: (context) => NotificationProvider(),
                update: (context, appRefreshProvider, notificationProvider) {
                  final provider =
                      notificationProvider ?? NotificationProvider();
                  provider.bindToRefresh(appRefreshProvider);
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider3<NotificationProvider,
                  ProfileProvider, LocaleProvider, RecentActivityProvider>(
                create: (context) => RecentActivityProvider(),
                update: (context, notificationProvider, profileProvider,
                    localeProvider, recentActivityProvider) {
                  final provider =
                      recentActivityProvider ?? RecentActivityProvider();
                  provider.bindNotificationProvider(notificationProvider);
                  provider.bindProfileProvider(profileProvider);
                  provider.setLanguageCode(localeProvider.languageCode);
                  if (!provider.initialized && !provider.isLoading) {
                    unawaited(provider.initialize());
                  }
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                create: (context) => DesktopDashboardStateProvider(),
              ),
              ChangeNotifierProvider(
                create: (context) => AnalyticsFiltersProvider(),
              ),
              ChangeNotifierProvider(create: (context) => NavigationProvider()),
              ChangeNotifierProvider(create: (context) => TaskProvider()),
              ChangeNotifierProvider(create: (context) => CacheProvider()),
              ChangeNotifierProxyProvider2<CommunitySubjectProvider,
                  WalletProvider, CommunityHubProvider>(
                create: (context) => CommunityHubProvider(),
                update: (context, subjectProvider, wallet, hubProvider) {
                  final provider = hubProvider ?? CommunityHubProvider();
                  provider.bindSubjectProvider(subjectProvider);
                  provider.bindWalletProvider(wallet);
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider<WalletProvider,
                  CommunityInteractionsProvider>(
                create: (context) => CommunityInteractionsProvider(),
                update: (context, walletProvider, interactionsProvider) {
                  final provider =
                      interactionsProvider ?? CommunityInteractionsProvider();
                  provider.bindWalletProvider(walletProvider);
                  provider.bindSavedItemsProvider(
                      context.read<SavedItemsProvider>());
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                  create: (context) => CommunityArtDiscoveryProvider(
                      interactions:
                          context.read<CommunityInteractionsProvider>())
                    ..bindWalletProvider(context.read<WalletProvider>())),
              ChangeNotifierProxyProvider2<ProfileProvider, WalletProvider,
                  CommunityCommentsProvider>(
                create: (context) => CommunityCommentsProvider(),
                update: (
                  context,
                  profileProvider,
                  walletProvider,
                  commentsProvider,
                ) {
                  final provider =
                      commentsProvider ?? CommunityCommentsProvider();
                  provider.bindWalletProvider(walletProvider);
                  provider.bindProfileProvider(profileProvider);
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                lazy: false,
                create: (context) => DeepLinkProvider(),
              ),
              ChangeNotifierProvider(
                lazy: false,
                create: (context) => AuthDeepLinkProvider(),
              ),
              ChangeNotifierProxyProvider3<
                  DeepLinkProvider,
                  AuthDeepLinkProvider,
                  WalletProvider,
                  PlatformDeepLinkListenerProvider>(
                lazy: false,
                create: (context) => PlatformDeepLinkListenerProvider(),
                update: (
                  context,
                  deepLinkProvider,
                  authDeepLinkProvider,
                  walletProvider,
                  listenerProvider,
                ) {
                  final provider =
                      listenerProvider ?? PlatformDeepLinkListenerProvider();
                  provider.bindProviders(
                    deepLinkProvider: deepLinkProvider,
                    authDeepLinkProvider: authDeepLinkProvider,
                    walletProvider: walletProvider,
                  );
                  return provider;
                },
              ),
              ChangeNotifierProvider(create: (context) => EventsProvider()),
              ChangeNotifierProvider(
                create: (context) => ExhibitionsProvider(),
              ),
              ChangeNotifierProxyProvider2<AppRefreshProvider, ProfileProvider,
                  CollabProvider>(
                create: (context) => CollabProvider(),
                update: (
                  context,
                  appRefreshProvider,
                  profileProvider,
                  collabProvider,
                ) {
                  final provider = collabProvider ?? CollabProvider();
                  provider.bindToRefresh(appRefreshProvider);
                  provider.bindProfileProvider(profileProvider);
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                create: (context) => CollectionsProvider(),
              ),
              ChangeNotifierProxyProvider2<SavedItemsProvider,
                  AccountSecurityProvider, ArtworkProvider>(
                create: (context) => ArtworkProvider(),
                update: (context, savedItemsProvider, accountSecurityProvider,
                    artworkProvider) {
                  final provider = artworkProvider ?? ArtworkProvider();
                  provider.bindSavedItemsProvider(savedItemsProvider);
                  provider.bindAccountSecurity(accountSecurityProvider);
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                create: (context) => ArtworkDraftsProvider(),
              ),
              ChangeNotifierProvider(
                create: (context) => ArtworkArConfigProvider(),
              ),
              ChangeNotifierProvider(create: (context) => PromotionProvider()),
              ChangeNotifierProxyProvider2<ArtworkProvider, AppRefreshProvider,
                  PortfolioProvider>(
                create: (context) => PortfolioProvider(),
                update: (
                  context,
                  artworkProvider,
                  appRefreshProvider,
                  portfolioProvider,
                ) {
                  final provider = portfolioProvider ?? PortfolioProvider();
                  provider.bindArtworkProvider(artworkProvider);
                  provider.bindAppRefreshProvider(appRefreshProvider);
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider<ArtworkProvider,
                  CollectiblesProvider>(
                create: (context) => CollectiblesProvider(),
                update: (context, artworkProvider, collectiblesProvider) {
                  final provider =
                      collectiblesProvider ?? CollectiblesProvider();
                  provider.bindArtworkProvider(artworkProvider);
                  return provider;
                },
              ),
              ...web3Composition.walletDependentProviders,
              ChangeNotifierProvider<InstitutionProvider>(
                create: (context) => InstitutionProvider(),
              ),
              ChangeNotifierProxyProvider2<ProfileProvider, WalletProvider,
                  AttendanceProvider>(
                create: (context) => AttendanceProvider(),
                update: (
                  context,
                  profileProvider,
                  walletProvider,
                  attendanceProvider,
                ) {
                  final provider = attendanceProvider ?? AttendanceProvider();
                  provider.bindAuthContext(
                    identityOwner: profileProvider,
                    walletAddress: walletProvider.currentWalletAddress,
                  );
                  return provider;
                },
              ),
              // What the signed-in ACCOUNT may do (artist standing, institution
              // memberships), read from the server. Bound to the account id, so a
              // sign-out or account switch clears it before anything else reads it.
              ChangeNotifierProxyProvider2<ProfileProvider, WalletProvider,
                  AccountVerificationProvider>(
                lazy: false,
                create: (context) => AccountVerificationProvider(),
                update: (
                  context,
                  profileProvider,
                  walletProvider,
                  verificationProvider,
                ) {
                  final provider =
                      verificationProvider ?? AccountVerificationProvider();
                  provider.bindAccount(
                    accountId: profileProvider.currentUser?.accountId,
                    isSignedIn: profileProvider.isSignedIn,
                    isArriving: profileProvider.isAccountArriving,
                    readAccountAgain: profileProvider.isAccountUnread
                        ? profileProvider.readAccountAgain
                        : null,
                  );
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider2<ProfileProvider, WalletProvider,
                  AttestationProvider>(
                create: (context) => AttestationProvider(),
                update: (
                  context,
                  profileProvider,
                  walletProvider,
                  attestationProvider,
                ) {
                  final provider = attestationProvider ?? AttestationProvider();
                  provider.bindAuthContext(
                    identityOwner: profileProvider,
                    walletAddress: walletProvider.currentWalletAddress,
                  );
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider3<AppRefreshProvider, ProfileProvider,
                  WalletProvider, ChatProvider>(
                create: (context) => ChatProvider(),
                update: (
                  context,
                  appRefreshProvider,
                  profileProvider,
                  walletProvider,
                  chatProvider,
                ) {
                  final provider = chatProvider ?? ChatProvider();
                  provider.bindToRefresh(appRefreshProvider);
                  // Who is signed in comes from the owner, through profileProvider.
                  provider.bindAuthContext(
                    profileProvider: profileProvider,
                    walletAddress: walletProvider.currentWalletAddress,
                  );
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider3<ProfileProvider, WalletProvider,
                  NotificationProvider, SecurityGateProvider>(
                lazy: false,
                create: (context) => SecurityGateProvider(),
                update: (
                  context,
                  profileProvider,
                  walletProvider,
                  notificationProvider,
                  securityGateProvider,
                ) {
                  final provider =
                      securityGateProvider ?? SecurityGateProvider();
                  provider.bindDependencies(
                    profileProvider: profileProvider,
                    walletProvider: walletProvider,
                    notificationProvider: notificationProvider,
                    savedItemsProvider: context.read<SavedItemsProvider>(),
                  );
                  BackendApiService().bindAuthCoordinator(provider);
                  unawaited(provider.initialize());
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider<ProfileProvider,
                  EmailPreferencesProvider>(
                create: (context) => EmailPreferencesProvider(),
                update: (context, profileProvider, emailPreferencesProvider) {
                  final provider =
                      emailPreferencesProvider ?? EmailPreferencesProvider();
                  final backend = BackendApiService();
                  provider.bindSession(
                    hasSession: profileProvider.isSignedIn,
                    accountKey: backend.authAccountKey,
                  );
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider2<ProfileProvider, WalletProvider,
                  MarkerManagementProvider>(
                create: (context) => MarkerManagementProvider(),
                update: (
                  context,
                  profileProvider,
                  walletProvider,
                  markerManagementProvider,
                ) {
                  final provider =
                      markerManagementProvider ?? MarkerManagementProvider();
                  // A wallet is signing state, not identity: the wallet provider's.
                  provider.bindWallet(walletProvider.currentWalletAddress);
                  if (!provider.initialized && !provider.isLoading) {
                    unawaited(provider.initialize());
                  }
                  return provider;
                },
              ),
              ChangeNotifierProxyProvider2<ProfileProvider, WalletProvider,
                  StreetArtClaimsProvider>(
                create: (context) => StreetArtClaimsProvider(),
                update:
                    (context, profileProvider, walletProvider, claimsProvider) {
                  final provider = claimsProvider ?? StreetArtClaimsProvider();
                  // A wallet is signing state, not identity: the wallet provider's.
                  provider.bindWallet(walletProvider.currentWalletAddress);
                  if (!provider.initialized) {
                    unawaited(provider.initialize());
                  }
                  return provider;
                },
              ),
              Provider<TileProviders>(
                create: (context) =>
                    TileProviders(context.read<ThemeProvider>()),
                dispose: (context, value) => value.dispose(),
              ),
            ],
            child: const ArtKubus(),
          );
        },
      ),
    );
  }
}

/// Whether the app is in the foreground for background work (polling, presence,
/// notifications, the security departure). Only `resumed` is foreground: web and
/// desktop can deliver `hidden` without a following `paused`, and `inactive` and
/// `detached` are not foreground either.
bool isAppForegroundState(AppLifecycleState state) =>
    state == AppLifecycleState.resumed;

class ArtKubus extends StatefulWidget {
  static Route<dynamic> buildRoute(RouteSettings settings) =>
      _ArtKubusState._buildAppRoute(settings);
  const ArtKubus({super.key});

  @visibleForTesting
  static Route<dynamic> buildRouteForTesting(RouteSettings settings) =>
      _ArtKubusState._buildAppRoute(settings);

  @override
  State<ArtKubus> createState() => _ArtKubusState();
}

class _ArtKubusState extends State<ArtKubus> with WidgetsBindingObserver {
  final TelemetryRouteObserver _telemetryObserver = TelemetryRouteObserver();
  late final UrlCoherenceObserver _urlCoherenceObserver = UrlCoherenceObserver(
    report: _reportVisibleBrowserUrl,
    reportBack: _reportVisibleBrowserBack,
    reportShellForward: _reportVisibleBrowserShellUrl,
    reportShellBack: _reportVisibleBrowserShellBack,
    reportReplace: _reportVisibleBrowserReplace,
    reportSteps: _reportBrowserSteps,
  );
  // The shared instance is what entity screens register their titles with.
  late final DocumentTitleObserver _documentTitleObserver = (() {
    final observer = DocumentTitleObserver.shared;
    // Retain the server's semantic title only for the page that takes over the
    // exact canonical URL; every later route resolves its own title.
    final retained = kIsWeb ? publicEntityDocumentTitle() : null;
    observer.retainedTitle = retained;
    observer.retainedPath = retained == null ? null : Uri.base.path;
    return observer;
  })();

  // The stored state lets a reloaded page keep its entry's history position.
  late final BrowserEntryRoute _webInitialRoute = BrowserEntryRoute.fromUri(
    _webStartupUri(),
    historyState: currentBrowserHistoryState(),
  );
  final BrowserHistoryMirror _webHistory = BrowserHistoryMirror();
  late final StartupBrowserRouteInformationProvider
      _webRouteInformationProvider = StartupBrowserRouteInformationProvider(
    _webInitialRoute,
    history: _webHistory,
    pageState: () => PublicEntryNavigation.instance.shellPlaceState,
  );
  final DialogCoverObserver _dialogCover = DialogCoverObserver();
  final AccountRouteObserver _accountRouteObserver = AccountRouteObserver();
  late final BrowserEntryRouterDelegate _webRouterDelegate =
      BrowserEntryRouterDelegate(
    navigatorKey: appNavigatorKey,
    initialConfiguration: _webInitialRoute,
    onGenerateInitialRoutes: _generateInitialRoutes,
    onGenerateRoute: ArtKubus.buildRoute,
    observers: <NavigatorObserver>[
      _telemetryObserver,
      appRouteObserver,
      _urlCoherenceObserver,
      _documentTitleObserver,
      _dialogCover,
      _accountRouteObserver,
    ],
    restoreRoute: _restoreBrowserRoute,
    confirmLeave: CreatorUnsavedGuard.confirmLeave,
    history: _webHistory,
    stepBrowserBack: stepBrowserHistoryBack,
    steps: _urlCoherenceObserver,
    mayAddSteps: () => _visitorTouched,
  );

  Uri _webStartupUri() {
    final startupRoute = PublicEntryNavigation.instance.startupBrowserRoute;
    return startupRoute == null ? Uri.base : Uri.parse(startupRoute);
  }

  /// Set by the first touch, click or key; see [_noteVisitorTouch].
  bool _visitorTouched = false;

  void _noteVisitorPointer(PointerEvent event) {
    if (event is PointerDownEvent) _noteVisitorTouch();
  }

  bool _noteVisitorKey(KeyEvent _) {
    _noteVisitorTouch();
    return false;
  }

  void _noteVisitorTouch() {
    if (_visitorTouched) return;
    _visitorTouched = true;
    _urlCoherenceObserver.refresh();
  }

  void _reportBrowserSteps(String? address, int count) {
    if (!kIsWeb || _webRouterDelegate.isRestoringRoute) return;
    _webRouterDelegate.reportSteps(address, count);
  }

  void _reportVisibleBrowserUrl(String url) {
    if (!kIsWeb) return;
    final router = _webRouterDelegate;
    if (router.isRestoringRoute) return;
    final uri = Uri.tryParse(url);
    if (uri != null) router.reportVisibleUri(uri);
  }

  void _reportVisibleBrowserShellUrl(String url) {
    if (!kIsWeb) return;
    final router = _webRouterDelegate;
    if (router.isRestoringRoute) return;
    final uri = Uri.tryParse(url);
    if (uri != null) router.reportVisibleUri(uri, desktopShell: true);
  }

  void _reportVisibleBrowserShellBack(String url) {
    if (!kIsWeb) return;
    final router = _webRouterDelegate;
    if (router.isRestoringRoute) return;
    final uri = Uri.tryParse(url);
    if (uri != null) router.reportVisibleBack(uri, desktopShell: true);
  }

  void _reportVisibleBrowserBack(String url) {
    if (!kIsWeb) return;
    final router = _webRouterDelegate;
    if (router.isRestoringRoute) return;
    final uri = Uri.tryParse(url);
    if (uri != null) router.reportVisibleBack(uri);
  }

  void _reportVisibleBrowserReplace(String url) {
    if (!kIsWeb) return;
    final router = _webRouterDelegate;
    if (router.isRestoringRoute) return;
    final uri = Uri.tryParse(url);
    if (uri != null) router.reportVisibleUri(uri, replace: true);
  }

  void _restoreBrowserRoute(
    BrowserEntryRoute configuration,
    NavigatorState navigator,
  ) {
    // The page on screen may show this address itself; then it stays.
    if (PublicEntryNavigation.instance
        .restorePageAddress(configuration.visibleUri)) {
      return;
    }
    // A place with an address of its own (the wallet) opens in the shell that
    // still stands, not as a page without one.
    final place = configuration.place;
    final openPlace = PublicEntryNavigation.instance.openShellPlace;
    if (place != null &&
        openPlace != null &&
        configuration.desktopShell &&
        !navigator.canPop() &&
        KubusPlace.values.any((known) =>
            known.name == place &&
            known.route == configuration.visibleUri.path)) {
      openPlace(place);
      return;
    }
    // A shell built again opens the place this entry was written on.
    PublicEntryNavigation.instance.rememberReloadedPlace(
        configuration.entityType == null ? configuration.placeState : null);
    final route = _buildAppRoute(
      RouteSettings(name: configuration.visibleUri.toString()),
    );
    navigator.pushAndRemoveUntil(route, (_) => false);
  }

  static Map<String, WidgetBuilder> get _namedRoutes => {
        ...ShellRoutes.builders,
        notificationUpdatesRoutePath: (context) => const HomeUpdatesScreen(),
        SettingsEntryScreen.route: (context) => const SettingsEntryScreen(),
        SettingsEntryScreen.securityRoute: (context) =>
            const SettingsEntryScreen(page: 'security'),
        '/ar': (context) => const ARScreen(),
        MyReportsScreen.route: (context) => const MyReportsScreen(),
        // A localSpatialId argument opens straight to that capture, so the
        // "Saved" flow lands on the record it just created rather than on a
        // list the user then has to search.
        '/spatial-library': (context) {
          final arguments = ModalRoute.of(context)?.settings.arguments;
          final localSpatialId =
              arguments is String && arguments.trim().isNotEmpty
                  ? arguments.trim()
                  : null;
          return localSpatialId == null
              ? const SpatialLibraryScreen()
              : SpatialLibraryDetailScreen(localSpatialId: localSpatialId);
        },
        // The operator-token workflow is advanced setup, not the node's front
        // door. It keeps its own route rather than being what "kubus Node"
        // opens onto.
        if (AppConfig.web3Enabled)
          '/settings/availability-node/advanced': (context) =>
              const AvailabilityNodeOperatorScreen(),
        // Post-auth return target for Support Center continuations. Arguments are
        // string-only and identify the section and request, never the draft.
        '/account-closure': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          return AccountClosureStatusScreen(
            operation: args is AccountClosureStatusRoute ? args : null,
          );
        },
        '/support': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          final map = args is Map ? args : const <Object?, Object?>{};
          final section =
              SupportSection.values.asNameMap()[map['section']?.toString()] ??
                  SupportSection.faq;
          final ticketId = (map['ticketId'] ?? '').toString().trim();
          return SupportCenterScreen(
            initialSection: section,
            resumeInterrupted: true,
            resumeTicketId: ticketId.isEmpty ? null : ticketId,
          );
        },
        '/sign-in': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          if (args is Map) {
            final requestedRedirect = args['redirectRoute']?.toString();
            final redirectArguments = args['redirectArguments'];
            final email = args['email']?.toString();
            final returnToOrigin = args['returnToOrigin'] == true;
            final savedRequirements = ProtectedActionRequirements.fromStorage(
              args['requirements']?.toString(),
            );
            final requiresWalletSetup = args['requiresWalletSetup'] == true;
            if (!Web3EntryGate.canResumeAuth(
              requestedRedirect,
              requiresWallet: requiresWalletSetup ||
                  savedRequirements?.requiresWallet == true,
            )) {
              return SignInScreen(
                initialEmail: email,
                returnToOrigin: returnToOrigin,
              );
            }
            return SignInScreen(
              redirectRoute: requestedRedirect,
              redirectArguments: redirectArguments,
              initialEmail: email,
              requiresWalletSetup: requiresWalletSetup,
              requirements:
                  savedRequirements ?? ProtectedActionRequirements.accountOnly,
              returnToOrigin: returnToOrigin,
            );
          }
          return const SignInScreen();
        },
        '/register': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          if (args is Map) {
            // Never hand an unvalidated route to the post-auth redirect.
            final requested = args['redirectRoute']?.toString();
            return RegisterScreen(
              redirectRoute: PendingActionIntent.isSafeInternalRoute(requested)
                  ? requested
                  : null,
              redirectArguments: args['redirectArguments'],
              signInBelow: args['signInBelow'] == true,
            );
          }
          // Nothing waits and no page stands below that chose the form: a new
          // account starts at the introduction's first page.
          return OnboardingFlowScreen(
            forceDesktop: DesktopBreakpoints.isDesktop(context),
            initialStepId: 'welcome',
            requirements: ProtectedActionRequirements.accountOnly,
            completionNavigation: OnboardingCompletionNavigation.returnToOrigin,
          );
        },
        '/onboarding': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          if (args is Map) {
            final requestedCompletion = args['completionRoute']?.toString();
            final requirements = ProtectedActionRequirements.fromStorage(
                  args['requirements']?.toString(),
                ) ??
                (AppConfig.web3Enabled
                    ? null
                    : ProtectedActionRequirements.accountOnly);
            final requiresWalletSetup = args['requiresWalletSetup'] == true;
            final preferredAuthMethod = PreferredAuthMethod.fromStorage(
              args['preferredAuthMethod']?.toString(),
            );
            if (!Web3EntryGate.canResumeAuth(
              requestedCompletion,
              requiresWallet: requiresWalletSetup ||
                  requirements?.requiresWallet == true ||
                  preferredAuthMethod == PreferredAuthMethod.wallet,
            )) {
              return const AppInitializer(
                  preferredShellRoute: ShellRoutes.main);
            }
            return OnboardingFlowScreen(
              forceDesktop: DesktopBreakpoints.isDesktop(context),
              initialStepId: args['initialStepId']?.toString(),
              completionRoute: PendingActionIntent.isSafeInternalRoute(
                requestedCompletion,
              )
                  ? requestedCompletion
                  : null,
              completionArguments: PendingActionIntent.sanitizeReturnArguments(
                args['completionArguments'],
              ),
              requiresWalletSetup: requiresWalletSetup,
              requirements: requirements,
              preferredAuthMethod: preferredAuthMethod,
              makesAccount: args['makesAccount'] == true,
              completionNavigation: OnboardingCompletionNavigation.fromStorage(
                args['completionNavigation']?.toString(),
              ),
            );
          }
          // A typed or refreshed URL is an explicit request. Initialize
          // first so an interrupted account journey can still be resumed.
          return AppInitializer(
            explicitOnboarding: true,
            initialUri: Uri.tryParse(
              ModalRoute.of(context)?.settings.name ?? '/onboarding',
            ),
          );
        },
        '/secure-account': (context) => const SecureAccountScreen(),
        '/verify-email': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          String? token;
          String? email;
          var mailNotSent = false;
          if (args is Map) {
            mailNotSent = args['mailNotSent'] == true;
            token = args['token']?.toString();
            email = args['email']?.toString();
          }
          return VerifyEmailScreen(
            email: email?.trim().isNotEmpty == true ? email!.trim() : null,
            token: token?.trim().isNotEmpty == true ? token!.trim() : null,
            mailNotSent: mailNotSent,
          );
        },
        '/verify-email/success': (context) {
          return const SignInScreen();
        },
        '/forgot-password': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          String? email;
          if (args is Map) {
            email = args['email']?.toString();
          }
          return ForgotPasswordScreen(initialEmail: email);
        },
        '/reset-password': (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          String? token;
          if (args is Map) {
            token = args['token']?.toString();
          }
          return ResetPasswordScreen(token: token);
        },
        '/promotions': (context) {
          return const PromotionCheckoutReturnScreen();
        },
      };

  static Route<dynamic> _buildAppRoute(
    RouteSettings settings, {
    ResolvedDestination? resolved,
  }) {
    final name = (settings.name ?? '').trim();
    if (name.isEmpty) {
      return MaterialPageRoute(
        builder: (_) => const AppInitializer(),
        settings: settings,
      );
    }

    final destination =
        resolved ?? AppDestination.resolve(name, arguments: settings.arguments);
    final uri = destination.uri;
    if (!AppConfig.allowsDestination(destination)) {
      return MaterialPageRoute(
        builder: (_) => const AppInitializer(),
        settings: const RouteSettings(name: '/'),
      );
    }

    final failClosedDestination = Web3EntryGate.failClosedDestination(name);
    if (failClosedDestination != null) {
      return MaterialPageRoute<void>(
        builder: (_) =>
            const AppInitializer(preferredShellRoute: ShellRoutes.main),
        settings: RouteSettings(name: failClosedDestination),
      );
    }

    final mapCamera = MapEntryCamera.fromUri(uri);
    if (mapCamera != null) {
      return MaterialPageRoute<void>(
        builder: (_) => ShellEntryScreen.map(initialMapCamera: mapCamera),
        settings: settings,
      );
    }

    if (uri.path == '/verify-email') {
      final token = (uri.queryParameters['token'] ?? '').trim();
      if (token.isNotEmpty) {
        return MaterialPageRoute(
          builder: (_) => VerifyEmailScreen(
            token: token,
          ),
          settings: RouteSettings(
            name: '/verify-email',
            arguments: {'token': token},
          ),
        );
      }
    }

    if (uri.path == '/verify-email/success') {
      // The URL cannot prove which address the server confirmed.
      return MaterialPageRoute(
        builder: (_) => const SignInScreen(),
        settings: const RouteSettings(name: '/sign-in'),
      );
    }

    if (uri.path == '/reset-password') {
      final token = (uri.queryParameters['token'] ?? '').trim();
      if (token.isNotEmpty) {
        return MaterialPageRoute(
          builder: (_) => ResetPasswordScreen(token: token),
          settings: RouteSettings(
            name: '/reset-password',
            arguments: {'token': token},
          ),
        );
      }
    }

    // Debug-only deterministic walking-route rendering harness. `isEnabled` is
    // false whenever asserts are stripped, so release builds never expose it.
    if (uri.path == WalkingNavigationDebugHarness.routeName &&
        WalkingNavigationDebugHarness.isEnabled) {
      return MaterialPageRoute(
        builder: (_) => WalkingRouteRenderHarnessScreen(
          useLiveRoutingSource: uri.queryParameters['live'] == '1',
          simulateWalk: uri.queryParameters['simulateWalk'] == '1',
        ),
        settings: RouteSettings(name: WalkingNavigationDebugHarness.routeName),
      );
    }

    if (uri.path == '/promotions') {
      // Payment status must come from the server, not URL parameters.
      return MaterialPageRoute(
        builder: (_) => const PromotionCheckoutReturnScreen(),
        settings: const RouteSettings(name: '/promotions'),
      );
    }

    final target = destination.target;
    if (target != null) {
      return MaterialPageRoute(
        builder: (_) => DeepLinkBootstrapScreen(
          target: target,
          initialUri: uri,
        ),
        settings: settings,
      );
    }

    // The return from sign-in names the section and the request in its
    // arguments, and only the named route gives an interrupted text back.
    final routeLookupUri = ShellRoutes.routeLookupUri(uri);
    final resumesSupport = destination.kind == AppDestination.help &&
        settings.arguments is Map &&
        _namedRoutes.containsKey(routeLookupUri.path);
    if (destination.kind != AppDestination.ordinary && !resumesSupport) {
      return MaterialPageRoute(
        builder: (context) =>
            ActivityNavigation.screenFor(context, destination)!,
        settings: settings,
      );
    }
    final namedRouteBuilder = _namedRoutes[routeLookupUri.path];
    if (namedRouteBuilder != null) {
      return MaterialPageRoute(builder: namedRouteBuilder, settings: settings);
    }

    // Fall back to the main initializer for unknown named routes
    // (e.g. browser refresh on /foo).
    return MaterialPageRoute(
      builder: (_) => const AppInitializer(),
      settings: settings,
    );
  }

  List<Route<dynamic>> _generateInitialRoutes(String initialRoute) {
    var normalized = initialRoute.trim().isEmpty ? '/' : initialRoute.trim();
    var uri = Uri.tryParse(normalized) ?? Uri(path: normalized);
    var destination = AppDestination.resolve(uri);
    final isPublicDeepLink =
        AppConfig.allowsDestination(destination) && destination.target != null;
    final startupBrowserRoute =
        PublicEntryNavigation.instance.takeStartupBrowserRouteFor(uri.path);
    if (isPublicDeepLink && startupBrowserRoute != null) {
      normalized = startupBrowserRoute;
      uri = Uri.parse(startupBrowserRoute);
      destination = AppDestination.resolve(uri);
    }

    // Mobile cold start. `main()` has no launch URL to freeze on Android/iOS,
    // and a deep link to `/register?utm_*` resolves straight to its screen
    // without ever building `AppInitializer` — so this is the only point
    // common to every cold entry where the platform's initial route is still
    // visible before dispatch. On web the snapshot is already frozen by
    // `main()` and this is a no-op, which is what keeps attribution
    // first-touch.
    //
    // Query-bearing entries freeze immediately. A bare native non-root route
    // is held as a candidate until Android/iOS resolves its initial link, so a
    // richer link delivered moments later can still claim first touch.
    if (uri.queryParameters.isNotEmpty) {
      GuestSessionService.snapshotLaunchUrl(override: uri);
      _startEntryAttributionBootstrap();
    } else if (!kIsWeb &&
        uri.path != '/' &&
        GuestSessionService.normalizeEntryRoute(uri.path) != null) {
      // Keep a bare non-root landing as a fallback until the native link probe
      // resolves; a richer initial link must get first touch.
      _bareInitialEntryUri ??= uri;
      _startEntryAttributionBootstrap();
    }

    // Direct shell URLs still need AppInitializer so auth/session restoration,
    // provider hydration, and warm-up run before the shell renders.
    if (ShellRoutes.shouldWrapInitialUri(uri)) {
      // A notification click that cold-loads Updates or a conversation opens
      // it once initialization is done (and, for a guest, behind sign-in).
      ShellRoutes.scheduleColdShellRoute(uri, _dispatchColdShellRoute);
      return <Route<dynamic>>[
        MaterialPageRoute(
          builder: (_) => AppInitializer(
              preferredShellRoute: ShellRoutes.shellRouteOf(uri),
              initialUri: uri),
          settings: RouteSettings(name: normalized),
        ),
      ];
    }

    return <Route<dynamic>>[
      _buildAppRoute(
          RouteSettings(
            name: normalized,
          ),
          resolved: destination),
    ];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_noteVisitorPointer);
      HardwareKeyboard.instance.addHandler(_noteVisitorKey);
      if (_webInitialRoute.entityType == null) {
        PublicEntryNavigation.instance.rememberReloadedPlace(
            unwrapEngineHistoryState(currentBrowserHistoryState()));
      }
    }
    _initNotificationRouting();
    // Android/iOS supply the launch URI during initial-route dispatch, after
    // initState. Waiting until the first frame for a bare launch gives that
    // dispatch a chance to freeze an attributed URI before this future is
    // cached, while still recording app_entry for ordinary `/` launches.
    if (GuestSessionService.hasLaunchSnapshot) {
      _startEntryAttributionBootstrap();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startEntryAttributionBootstrap();
      });
    }
  }

  /// A link that reaches the running app is opened by
  /// [PlatformDeepLinkListenerProvider]. Flutter would open the same address
  /// once more, with a whole second shell under it: two maps, two cameras.
  /// The address the app was started with still comes as its initial route.
  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async =>
      !kIsWeb;

  Future<void>? _entryAttributionBootstrap;
  Uri? _bareInitialEntryUri;

  void _startEntryAttributionBootstrap() {
    // A bare launch still represents an app entry. The post-frame fallback in
    // initState keeps it in the denominator without racing the initial-route
    // callback that supplies attributed Android/iOS deep links.
    if (_entryAttributionBootstrap != null) {
      // A mobile initial URI can be delivered after the bare-launch fallback
      // has already run. Capture and refresh again without emitting a second
      // app_entry event; GuestSessionService keeps this first-touch safe.
      unawaited(_refreshEntryAttribution());
      return;
    }
    _entryAttributionBootstrap = _bootstrapEntryAttribution();
  }

  /// Persist campaign attribution and open the funnel, on every entry route.
  ///
  /// Runs here rather than in `AppInitializer` because a direct ad landing on
  /// `/register` resolves straight to its screen and never builds
  /// `AppInitializer` at all — so its attribution was previously never written
  /// to storage and was lost on the first reload. `snapshotLaunchUrl` has
  /// already frozen the launch URL (or the native initial route after link
  /// resolution), so the values are the landing ones after later navigation.
  Future<void> _bootstrapEntryAttribution() async {
    await GuestSessionService.runEntryBootstrap(
      refresh: _refreshEntryAttribution,
      countEntry: () => TelemetryService().trackAppEntry(),
    );
  }

  Future<void> _refreshEntryAttribution() async {
    try {
      await GuestSessionService.captureLaunchAttribution(
        bareEntryUri: _bareInitialEntryUri,
      );
    } catch (_) {
      // Attribution must never block startup.
    }
    final telemetry = TelemetryService();
    await telemetry.ensureInitialized();
    // The capture above may have landed after the attribution snapshot was
    // taken during initialisation, so re-read it before the first event.
    await telemetry.refreshEntryAttribution();
  }

  void _initNotificationRouting() {
    final handler = NotificationHandler();
    // A notification tap can fire while `AppInitializer` is still hydrating
    // providers and deciding the deterministic cold-start route (this can take
    // several seconds). Deferring behind `AppStartupGate` stops that navigation
    // from racing AppInitializer's own route push and landing the visitor on
    // an unrelated screen — see `AppStartupGate` for the full rationale.
    handler.onNavigate = (destination) {
      AppStartupGate.runWhenReady(
          () => _dispatchNotificationRoute(destination));
    };
    handler.initialize();
  }

  /// The shell was pushed a moment ago and has not built yet: on a desktop
  /// width, wait for it so the destination opens inside the shell.
  void _dispatchColdShellRoute(ResolvedDestination destination) {
    DesktopShellRegistry.instance.runWhenRegistered(
      () => _dispatchNotificationRoute(destination),
      expectsShell: () {
        final context = appNavigatorKey.currentContext;
        return context != null && DesktopBreakpoints.isDesktop(context);
      },
    );
  }

  void _dispatchNotificationRoute(ResolvedDestination destination) {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;
    if (destination.uri.path == notificationUpdatesRoutePath) {
      final context =
          DesktopShellRegistry.instance.context ?? navigator.overlay?.context;
      if (context != null &&
          NotificationNavigation.dispatch(context, destination)) {
        return;
      }
      navigator.push(_buildAppRoute(
        RouteSettings(name: notificationUpdatesRoutePath),
      ));
      return;
    }
    if (destination.kind == AppDestination.messages) {
      unawaited(_dispatchMessageNotificationRoute(navigator, destination));
      return;
    }
    if (destination.uri.path == MyReportsScreen.route) {
      final shell = DesktopShellRegistry.instance.context;
      final scope = shell == null ? null : DesktopShellScope.of(shell);
      if (scope != null) {
        scope.pushScreen(const MyReportsScreen());
        return;
      }
    }
    if (destination.kind == AppDestination.ordinary) {
      navigator.push(_buildAppRoute(
          RouteSettings(name: destination.uri.toString()),
          resolved: destination));
      return;
    }
    final context =
        DesktopShellRegistry.instance.context ?? navigator.overlay?.context;
    if (context != null) {
      unawaited(ActivityNavigation.openDestination(context, destination));
    }
  }

  /// A direct-message alert opens its conversation behind the sign-in gate
  /// (a guest is asked to sign in first), as before the Updates change.
  Future<void> _dispatchMessageNotificationRoute(
    NavigatorState navigator,
    ResolvedDestination destination,
  ) async {
    final context = navigator.context;
    final safeConversationId = destination.id;
    final arguments = <String, String>{
      if (safeConversationId != null) 'conversationId': safeConversationId,
    };

    final l10n = AppLocalizations.of(context);
    final allowed = await const ContextualAuthGate().ensureAuthenticated(
      context,
      requirements: ProtectedActionRequirements.accountOnly,
      actionLabel: (l10n?.messagesTitle ?? 'messages').toLowerCase(),
      body: l10n?.messagesGuestDescription,
      returnRoute: '/messages',
      returnArguments: arguments,
      sourceScreen: 'notification_direct_message',
    );
    if (!allowed || !context.mounted || !navigator.mounted) return;
    final shellContext = DesktopShellRegistry.instance.context;
    if (shellContext != null) {
      await ActivityNavigation.openDestination(shellContext, destination);
      return;
    }
    await navigator.push(_buildAppRoute(
        RouteSettings(name: '/messages', arguments: arguments),
        resolved: destination));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _urlCoherenceObserver.dispose();
    _accountRouteObserver.dispose();
    if (kIsWeb) {
      GestureBinding.instance.pointerRouter
          .removeGlobalRoute(_noteVisitorPointer);
      HardwareKeyboard.instance.removeHandler(_noteVisitorKey);
    }
    if (kIsWeb) {
      _webRouteInformationProvider.dispose();
      _webRouterDelegate.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    TelemetryService().onAppLifecycleChanged(state);
    final ctx = context;
    if (!mounted) return;
    final securityGate = Provider.of<SecurityGateProvider>(ctx, listen: false);
    final refreshProvider = Provider.of<AppRefreshProvider>(ctx, listen: false);
    final chatProvider = Provider.of<ChatProvider>(ctx, listen: false);
    final presenceProvider = Provider.of<PresenceProvider>(ctx, listen: false);
    final notificationProvider = Provider.of<NotificationProvider>(
      ctx,
      listen: false,
    );
    final collabProvider = Provider.of<CollabProvider>(ctx, listen: false);
    final isForeground = isAppForegroundState(state);
    refreshProvider.setAppForeground(isForeground);
    chatProvider.handleAppForegroundChanged(isForeground);
    notificationProvider.handleAppForegroundChanged(isForeground);
    presenceProvider.handleAppForegroundChanged(isForeground);
    collabProvider.handleAppForegroundChanged(isForeground);
    PublicFallbackService().setAppForeground(isForeground);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive) {
      securityGate.onAppLifecycleChanged(state);
    } else if (state == AppLifecycleState.resumed) {
      securityGate.onAppLifecycleChanged(state);
      // Refresh core surfaces after returning to foreground (no manual reload needed).
      refreshProvider.triggerForegroundRefresh();
      unawaited(presenceProvider.onAppResumed());
      unawaited(Provider.of<AccountSecurityProvider?>(ctx, listen: false)
          ?.refreshOnResume());
      unawaited(() async {
        try {
          await BackendApiService().restoreExistingSession(allowRefresh: false);
        } catch (_) {}
        await SocketService().connect();
      }());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<ThemeProvider, LocaleProvider>(
      builder: (context, themeProvider, localeProvider, child) {
        Widget app;
        final navigatorObservers = <NavigatorObserver>[
          _telemetryObserver,
          appRouteObserver,
          _urlCoherenceObserver,
          _documentTitleObserver,
          _dialogCover,
          _accountRouteObserver,
        ];
        Widget buildApp(BuildContext context, Widget? child) {
          // Report the resolved UI locale so the funnel can compare the
          // English and Slovenian experiences.
          TelemetryService().setLocale(
            Localizations.localeOf(context).languageCode,
          );
          return ValueListenableBuilder<String?>(
            valueListenable: _documentTitleObserver.title,
            builder: (context, documentTitle, shell) => Title(
              title: documentTitle ??
                  localizedDocumentTitle(Localizations.localeOf(context)),
              color: Theme.of(context).primaryColor,
              // A browser does not say which clock the visitor prefers, so
              // every hour and every time picker is 24 hours there (R51.6).
              child: kIsWeb
                  ? MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(alwaysUse24HourFormat: true),
                      child: shell!,
                    )
                  : shell!,
            ),
            child: AppSystemBars(
              child: KubusProductBackground(
                child: SecurityGateOverlay(
                  routes: _dialogCover,
                  // The optional analytics choice, asked once on every route
                  // and platform until it is recorded; below the security gate.
                  child: AnalyticsConsentHost(
                    cover: _dialogCover.covered,
                    entryPage: _dialogCover.entryPage,
                    // Mounted above the navigator so a restored pending action
                    // can be confirmed on whichever entity the visitor was
                    // returned to, on mobile and desktop alike.
                    child: PendingActionContinuationHost(
                      navigatorKey: appNavigatorKey,
                      child: InterruptedIntroductionHost(
                        navigatorKey: appNavigatorKey,
                        routeObserver: _dialogCover,
                        child: child ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        if (kIsWeb) {
          app = MaterialApp.router(
            title: 'art.kubus',
            debugShowCheckedModeBanner: false,
            routeInformationProvider: _webRouteInformationProvider,
            routeInformationParser: const BrowserEntryRouteInformationParser(),
            routerDelegate: _webRouterDelegate,
            locale: localeProvider.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: kubusLocalizationsDelegates,
            onGenerateTitle: (context) =>
                _documentTitleObserver.title.value ??
                publicEntityDocumentTitle() ??
                localizedDocumentTitle(Localizations.localeOf(context)),
            theme: themeProvider.lightTheme,
            darkTheme: themeProvider.darkTheme,
            themeMode: themeProvider.themeMode,
            builder: buildApp,
          );
        } else {
          app = MaterialApp(
            title: 'art.kubus',
            debugShowCheckedModeBanner: false,
            navigatorKey: appNavigatorKey,
            navigatorObservers: navigatorObservers,
            locale: localeProvider.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: kubusLocalizationsDelegates,
            onGenerateTitle: (context) =>
                _documentTitleObserver.title.value ??
                publicEntityDocumentTitle() ??
                localizedDocumentTitle(Localizations.localeOf(context)),
            theme: themeProvider.lightTheme,
            darkTheme: themeProvider.darkTheme,
            themeMode: themeProvider.themeMode,
            builder: buildApp,
            onGenerateInitialRoutes: _generateInitialRoutes,
            onGenerateRoute: ArtKubus.buildRoute,
          );
        }
        return app;
      },
    );
  }
}

/// The URL the app was launched with: the address bar on web, the platform
/// route elsewhere. Used only to resolve the launch language.
Uri? _launchUriForLocale() {
  if (kIsWeb) return Uri.base;
  return Uri.tryParse(
    WidgetsBinding.instance.platformDispatcher.defaultRouteName,
  );
}
