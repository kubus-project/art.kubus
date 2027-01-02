import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/protected_action_requirements.dart';
import '../models/pending_action_intent.dart';
import '../models/user_persona.dart';
import '../config/config.dart';
import '../providers/config_provider.dart';
import '../providers/app_mode_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/pending_action_provider.dart';
import '../providers/artwork_provider.dart';
import '../providers/saved_items_provider.dart';
import '../providers/wallet_provider.dart';
import '../providers/cache_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/deep_link_provider.dart';
import '../providers/auth_deep_link_provider.dart';
import '../providers/deferred_onboarding_provider.dart';
import '../services/backend_api_service.dart';
import '../l10n/app_localizations.dart';
import '../services/app_bootstrap_service.dart';
import '../services/auth_onboarding_service.dart';
import '../services/onboarding_state_service.dart';
import '../services/auth_gating_service.dart';
import '../services/guest_session_service.dart';
import '../services/telemetry/telemetry_service.dart';
import '../services/auth/auth_deep_link_parser.dart';
import '../services/share/share_deep_link_parser.dart';
import '../screens/onboarding/onboarding_flow_screen.dart';
import '../screens/desktop/desktop_shell.dart';
import '../screens/settings_entry_screen.dart';
import '../features/map/shared/map_entry_camera.dart';
import '../widgets/kubus_snackbar.dart';
import '../widgets/app_loading.dart';
import 'app_navigator.dart' show AppStartupGate, appNavigatorKey;
import 'app_initializer_helper.dart';
import 'startup_trace.dart';
import 'deep_link_startup_routing.dart';
import '../main_app.dart';
import 'shell_entry_screen.dart';
import 'shell_routes.dart';

/// A public deep link stays public for everyone, but only a brand-new anonymous
/// user is persisted as a guest; a returning local account with a lapsed server
/// session is not (mirrors `resolveColdStartEntry`'s `!hasLocalAccount`).
@visibleForTesting
bool shouldActivateGuestForPublicEntry({
  required bool hasValidSession,
  required bool hasLocalAccount,
  required DeepLinkAccessPolicy accessPolicy,
}) =>
    !hasValidSession &&
    !hasLocalAccount &&
    accessPolicy == DeepLinkAccessPolicy.publicRead;

@visibleForTesting
ColdStartEntry resolveDegradedPublicDiscoveryEntry({
  required String? preferredShellRoute,
  required bool hasLocalAccount,
}) {
  final normalized = ShellRoutes.resolvePreferredShellRoute(
    preferredShellRoute,
  );
  return resolveColdStartEntry(
    preferredShellRoute: normalized,
    hasValidSession: false,
    hasLocalAccount: hasLocalAccount,
  );
}

/// Releases an email-waiting action only after the current account's server
/// security status confirms its email. Unknown status leaves the action waiting.
@visibleForTesting
Future<void> resumeWaitingPendingActionAfterEmailVerification(
  PendingActionProvider pendingActionProvider, {
  required Future<Map<String, dynamic>> Function() readStatus,
}) async {
  if (pendingActionProvider.pending?.status !=
          PendingActionStatus.waitingForEmail ||
      !pendingActionProvider.isForSignedInAccount) {
    return;
  }

  final backendApi = BackendApiService();
  final sessionAtStart = backendApi.pendingAuthAccountKey;
  final epochAtStart = backendApi.authSessionEpoch;
  final status = await readStatus();
  if (AuthOnboardingService.emailConfirmedSignal(status) != true) return;

  final sameSession = backendApi.authSessionEpoch == epochAtStart &&
      (sessionAtStart.isEmpty ||
          backendApi.isSessionOfAccount(sessionAtStart)) &&
      pendingActionProvider.isForSignedInAccount;
  if (!sameSession) return;
  await pendingActionProvider.emailConfirmationArrived();
}

class AppInitializer extends StatefulWidget {
  const AppInitializer({
    super.key,
    this.preferredShellRoute,
    this.initialUri,
    this.explicitOnboarding = false,
  });

  final String? preferredShellRoute;
  final Uri? initialUri;
  final bool explicitOnboarding;

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  String? initializationError;
  Completer<void>? _initCompleter;
  Timer? _startupWatchdog;
  bool _didNavigate = false;

  String get _onboardingRouteName => onboardingStartupRouteName(
        explicit: widget.explicitOnboarding,
        initialUri: widget.initialUri,
      );

  void _openExplicitOnboarding(NavigatorState navigator) {
    if (!mounted || _didNavigate) return;
    _didNavigate = true;
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => OnboardingFlowScreen(
          forceDesktop: DesktopBreakpoints.isDesktop(navigator.context),
        ),
        settings: RouteSettings(name: _onboardingRouteName),
      ),
    );
  }

  void _replaceWithShell(NavigatorState navigator, String route) {
    AppStartupGate.markShellEntered();
    final launchUri = widget.initialUri ?? (kIsWeb ? Uri.base : null);
    final mapEntryUri = route == ShellRoutes.map &&
            MapEntryCamera.isMapPath(launchUri?.path ?? '')
        ? launchUri
        : null;
    if (mapEntryUri == null) {
      navigator.pushReplacementNamed(route);
      return;
    }

    final camera = MapEntryCamera.fromUri(mapEntryUri);
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ShellEntryScreen.map(initialMapCamera: camera),
        settings: RouteSettings(name: mapEntryUri.toString()),
      ),
    );
  }

  Future<void> _refreshServerVersion(ConfigProvider configProvider) async {
    final fetched = await BackendApiService().fetchServerVersion(
      timeout: const Duration(seconds: 3),
    );
    final normalized = (fetched ?? '').trim();
    final nextVersion = normalized.isEmpty ? null : normalized;

    await configProvider.setServerVersion(nextVersion);
  }

  ShareDeepLinkTarget? get _pendingShareTarget {
    try {
      return Provider.of<DeepLinkProvider>(context, listen: false).pending;
    } catch (_) {
      return null;
    }
  }

  bool _openPendingPublicTarget(NavigatorState navigator) {
    final pending = _pendingShareTarget;
    if (pending == null) return false;
    final routing = const DeepLinkStartupRouting();
    if (routing.accessPolicyFor(pending) != DeepLinkAccessPolicy.publicRead) {
      return false;
    }
    final decision = routing.decide(
      pending: pending,
      hasValidSession: false,
      initialUri: widget.initialUri,
    );
    if (decision == null) return false;
    final destination = decision.preferredShellRoute == ShellRoutes.map
        ? const ShellEntryScreen.map()
        : const MainApp();
    _didNavigate = true;
    AppStartupGate.markShellEntered();
    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) => destination,
        settings: RouteSettings(
          // Web names the page route after the shell it opens (the canonical
          // URL is owned by the entry claim); native keeps the browser-route
          // name that telemetry has always recorded.
          name:
              kIsWeb ? decision.preferredShellRoute : decision.browserRoutePath,
        ),
      ),
    );
    return true;
  }

  /// Opens public discovery for a visitor with no valid session.
  ///
  /// Both map screens suppress automatic coach marks by reading the guest flag,
  /// so for a visitor with no account it has to be persisted before the shell
  /// mounts. Awaited, not fired off, to keep that ordering, but bounded: this
  /// is also the degraded-startup fallback, a hung preferences plugin is one of
  /// the reasons the watchdog fires, and the same plugin backs guest mode. On
  /// timeout the visitor may see coach marks, which is far better than never
  /// leaving the loading screen.
  Future<void> _openPublicDiscovery(
    NavigatorState navigator, {
    required bool hasLocalAccount,
  }) async {
    final entry = resolveDegradedPublicDiscoveryEntry(
      preferredShellRoute: widget.preferredShellRoute,
      hasLocalAccount: hasLocalAccount,
    );
    if (entry.activateGuestMode) {
      await _safeStep(
        'activate guest mode for public discovery',
        GuestSessionService.activateGuestMode,
        timeout: const Duration(seconds: 2),
      );
    }
    if (!mounted || _didNavigate) return;
    _didNavigate = true;
    _replaceWithShell(navigator, entry.shellRoute);
  }

  void _showBrowserSessionRestoreUnavailable(NavigatorState navigator) {
    final api = BackendApiService();
    final unresolved = api.browserSessionLogoutUnresolved;
    if (!kIsWeb || (!api.browserSessionRestoreUnavailable && !unresolved)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !navigator.mounted) return;
      final context = navigator.context;
      final l10n = AppLocalizations.of(context);
      if (l10n == null) return;
      final profile = context.read<ProfileProvider?>();
      // An unconfirmed sign-out cannot be fixed by signing in: sign-in waits
      // behind the same unconfirmed revocation. Say so, without a sign-in action.
      ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(
        SnackBar(
          content: Text(
            unresolved
                ? l10n.browserSessionLogoutUnresolved
                : l10n.browserSessionRestoreUnavailable,
          ),
          action: unresolved
              ? null
              : SnackBarAction(
                  label: l10n.commonSignIn,
                  onPressed: () => navigator.pushNamed('/sign-in'),
                ),
        ),
        tone: KubusSnackBarTone.warning,
        clearExisting: false,
        // A restore that failed keeps its Sign in action until dealt with, or
        // until the account is signed in.
        persist: !unresolved,
        standing: unresolved || profile == null
            ? null
            : KubusNoticeCondition(
                changes: profile, holds: () => !profile.isSignedIn),
      );
    });
  }

  /// The safe fallback when startup is already degraded (initialisation threw
  /// or the watchdog fired). It must never turn a failure into a new wall: an
  /// anonymous visitor lands in public discovery. The one thing it still
  /// honours is an account journey the visitor genuinely began (a pending
  /// email verification, a pending structured journey, an active registration
  /// or account-link guard), which is read back from preferences, bounded.
  Future<void> _openDegradedEntry(NavigatorState navigator) async {
    if (!widget.explicitOnboarding && _openPendingPublicTarget(navigator)) {
      return;
    }
    final prefs = await _safeStep<SharedPreferences>(
      'SharedPreferences.getInstance (degraded entry)',
      SharedPreferences.getInstance,
      timeout: const Duration(seconds: 2),
    );
    if (!mounted || _didNavigate) return;
    if (prefs != null) {
      final decision = decideDegradedStartup(prefs);
      if (decision.route == StartupRouteType.onboarding) {
        _didNavigate = true;
        navigator.pushReplacement(
          MaterialPageRoute(
            builder: (_) => OnboardingFlowScreen(
              forceDesktop: DesktopBreakpoints.isDesktop(navigator.context),
              initialStepId: decision.onboardingInitialStepId,
              requirements: ProtectedActionRequirements.fromStorage(
                    OnboardingStateService.capabilityScopeSync(prefs),
                  ) ??
                  ProtectedActionRequirements.accountOnly,
            ),
            settings: RouteSettings(name: _onboardingRouteName),
          ),
        );
        return;
      }
    }
    if (widget.explicitOnboarding) {
      _openExplicitOnboarding(navigator);
      return;
    }
    await _openPublicDiscovery(
      navigator,
      hasLocalAccount:
          prefs != null && AuthGatingService.hasLocalAccountSync(prefs: prefs),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeApp());
    });

    // Safety net: never stay on AppLoading forever (e.g. due to a plugin hang on web/desktop).
    _startupWatchdog?.cancel();
    _startupWatchdog = Timer(const Duration(seconds: 20), () {
      unawaited(_handleStartupWatchdogTimeout());
    });
  }

  Future<void> _handleStartupWatchdogTimeout() async {
    if (!mounted || _didNavigate) return;
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;
    try {
      await _openDegradedEntry(navigator);
    } finally {
      AppStartupGate.markReady();
    }
  }

  @override
  void dispose() {
    _startupWatchdog?.cancel();
    _startupWatchdog = null;
    super.dispose();
  }

  Future<T?> _safeStep<T>(
    String label,
    Future<T> Function() step, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      return await step().timeout(timeout);
    } catch (e) {
      AppConfig.debugPrint('AppInitializer: $label failed: $e');
      return null;
    }
  }

  Future<void> _initializeApp() async {
    final existing = _initCompleter;
    if (existing != null) return existing.future;
    final completer = Completer<void>();
    _initCompleter = completer;

    NavigatorState? navigator = appNavigatorKey.currentState;
    try {
      navigator ??= Navigator.of(context);
    } catch (e) {
      AppConfig.debugPrint('AppInitializer: navigator unavailable: $e');
    }
    if (navigator == null) {
      // If the navigator isn't ready yet (rare on web refresh), retry next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_initializeApp());
      });
      if (!completer.isCompleted) completer.complete();
      _initCompleter = null;
      return completer.future;
    }

    try {
      StartupTrace.mark('critical bootstrap start');
      // Load JWT token for backend authentication (do not block indefinitely on startup).
      await _safeStep<void>(
        'loadAuthToken',
        BackendApiService().loadAuthToken,
        timeout: const Duration(seconds: 3),
      );
      StartupTrace.mark('auth token loaded');
      if (!mounted) return;

      final localeProvider = Provider.of<LocaleProvider>(
        context,
        listen: false,
      );
      // Resolve the launch locale from the entry URL BEFORE initialize() so a
      // direct /en or /sl entry (or ?lang=/?locale=) renders in the right
      // language on the first meaningful frame instead of flashing the persisted
      // locale first. On web the launch path (e.g. /en) is not always threaded
      // through widget.initialUri, so fall back to Uri.base, which reflects the
      // browser location at cold start.
      final entryUri = widget.initialUri ?? (kIsWeb ? Uri.base : null);
      // Mobile has no launch URL when `main()` takes its snapshot — a deep link
      // only materialises here as `initialUri`. Offer it now; the call is a
      // no-op when the snapshot was already frozen on web, so first-touch
      // attribution can never be overwritten by a later navigation.
      if (entryUri != null) {
        GuestSessionService.snapshotLaunchUrl(override: entryUri);
      }
      final entryLocale = LocaleProvider.localeCodeFromUri(entryUri);
      await _safeStep<void>(
        'locale.initialize',
        () => localeProvider.initialize(overrideLanguageCode: entryLocale),
        timeout: const Duration(seconds: 4),
      );
      final deepLinkLocale = _pendingShareTarget?.localeCode;
      final launchLocale = widget.initialUri?.queryParameters['lang'] ??
          widget.initialUri?.queryParameters['locale'];
      final requestedLocale = deepLinkLocale ?? launchLocale;
      if (requestedLocale != null &&
          LocaleProvider.supportedLanguageCodes.contains(
            requestedLocale.trim().toLowerCase(),
          )) {
        await _safeStep<void>(
          'locale.applyDeepLink',
          () => localeProvider.setLanguageCode(requestedLocale),
          timeout: const Duration(seconds: 4),
        );
      }
      if (!mounted) return;

      // Initialize ConfigProvider first
      final configProvider = Provider.of<ConfigProvider>(
        context,
        listen: false,
      );
      await _safeStep<void>(
        'config.initialize',
        configProvider.initialize,
        timeout: const Duration(seconds: 6),
      );
      StartupTrace.mark('config ready');
      if (!mounted) return;

      // AppModeProvider.initialize() checks the configured primary's
      // /health/writable endpoint to decide live vs IPFS-fallback mode. The
      // [BOOT] trace showed those probes dominating the critical path
      // (~350ms between "config ready" and "wallet restore start"). The default
      // mode is `live` (no UI degradation banner), warm-up re-runs
      // initialize()/refreshMode() after the shell mounts, and initialize() is
      // de-duped, so this is fallback/decentralized sync that must not block the
      // first paint. Kick it off without awaiting; the mode self-corrects (and
      // notifies listeners) in the background if the backend is actually
      // degraded.
      final appModeProvider = Provider.of<AppModeProvider>(
        context,
        listen: false,
      );
      unawaited(
        _safeStep<void>(
          'app_mode.initialize',
          appModeProvider.initialize,
          timeout: const Duration(seconds: 8),
        ),
      );
      StartupTrace.mark('app_mode init kicked off (deferred)');
      if (!mounted) return;

      unawaited(_refreshServerVersion(configProvider));

      // Ensure cache provider is hydrated before any screen depends on it.
      final cacheProvider = Provider.of<CacheProvider>(context, listen: false);
      await _safeStep<void>(
        'cache.initialize',
        cacheProvider.initialize,
        timeout: const Duration(seconds: 6),
      );
      StartupTrace.mark('cache ready');
      if (!mounted) return;

      // Initialize WalletProvider early to restore cached wallet (safe for fresh starts).
      StartupTrace.mark('wallet restore start');
      final walletProvider = Provider.of<WalletProvider>(
        context,
        listen: false,
      );
      await _safeStep<void>(
        'wallet.initialize',
        walletProvider.initialize,
        timeout: const Duration(seconds: 8),
      );
      await _safeStep<void>(
        'wallet.restoreAccountShell',
        () => walletProvider.restoreAccountShellFromBackend(
          allowRefresh: false,
          // Account identity is enough for routing. The wallet provider
          // has already restored its local state during initialize();
          // don't issue a second blockchain balance/history load here.
          loadWalletData: false,
        ),
        timeout: const Duration(seconds: 8),
      );
      StartupTrace.mark('wallet restore end');
      String? walletAddress = walletProvider.currentWalletAddress;
      walletAddress = walletAddress?.trim().isNotEmpty == true
          ? walletAddress!.trim()
          : null;
      if (!mounted) return;

      // Initialize ProfileProvider and load profile if wallet exists
      final profileProvider = Provider.of<ProfileProvider>(
        context,
        listen: false,
      );
      final pendingBeforeAccountHydration = _pendingShareTarget;
      final signedOutPublicRead = pendingBeforeAccountHydration != null &&
          const DeepLinkStartupRouting().accessPolicyFor(
                pendingBeforeAccountHydration,
              ) ==
              DeepLinkAccessPolicy.publicRead &&
          !BackendApiService().hasAuthSession;
      if (!signedOutPublicRead) {
        await _safeStep<void>(
          'profile.initialize',
          profileProvider.initialize,
          timeout: const Duration(seconds: 8),
        );
      }
      if (!signedOutPublicRead &&
          walletAddress != null &&
          walletAddress.isNotEmpty) {
        // profileProvider.initialize() already performs a backend loadProfile()
        // + stats fetch for the persisted wallet. When that already hydrated the
        // SAME wallet we're routing for, repeating the network load here only
        // duplicates a round-trip on the critical (pre-shell) path without
        // changing the route decision: the only profile fields routing consumes
        // (hasHydratedProfile / nextStructuredOnboardingStepId / userPersona)
        // are identical. Skip the duplicate so the splash clears sooner; the
        // hydrated state and freshness from initialize() are fully preserved.
        // If initialize() did not hydrate (cache miss, different wallet, or
        // failure), fall back to the synchronous load exactly as before.
        final alreadyHydratedForWallet = canSkipRedundantCriticalProfileLoad(
          hasHydratedProfile: profileProvider.hasHydratedProfile,
          hydratedWalletAddress: profileProvider.heldProfile?.walletAddress,
          routeWalletAddress: walletAddress,
          sessionNamesNoWallet: BackendApiService().sessionNamesNoWallet,
        );
        if (alreadyHydratedForWallet) {
          StartupTrace.mark(
            'profile already hydrated by initialize (skip duplicate load)',
          );
        } else {
          StartupTrace.mark('profile load start');
          try {
            await profileProvider
                .loadProfile(walletAddress)
                .timeout(const Duration(seconds: 6));
          } catch (e) {
            AppConfig.debugPrint(
              'AppInitializer: ProfileProvider load failed: $e',
            );
          }
          StartupTrace.mark('profile load end');
        }
      }
      if (!mounted) return;

      // Initialize SavedItemsProvider. Saved items are NOT consumed by the
      // route decision, and warm-up re-initializes this provider after the
      // shell mounts. The [BOOT] trace showed its backend round-trip
      // (/api/saved) sitting on the critical, pre-shell path — so start it here
      // but don't block the shell route on it. Saved-state simply hydrates a
      // moment later (unchanged from the warm-up path), with no routing impact.
      final savedItemsProvider = Provider.of<SavedItemsProvider>(
        context,
        listen: false,
      );
      final savedItemsInitialization = _safeStep<void>(
        'saved_items.initialize',
        () => savedItemsProvider.initialize(syncBackend: !signedOutPublicRead),
        timeout: const Duration(seconds: 6),
      );
      unawaited(savedItemsInitialization);
      if (!mounted) return;

      // ProfileProvider always uses backend data.

      final prefs = await _safeStep<SharedPreferences>(
            'SharedPreferences.getInstance',
            SharedPreferences.getInstance,
            timeout: const Duration(seconds: 5),
          ) ??
          (throw Exception('SharedPreferences unavailable'));

      // An interrupted account journey resumes with the narrow scope it was
      // started for, so recovering it can never widen it into the full
      // structured flow. A journey with no recorded scope is an account-only
      // one: role, profile and wallet are only ever requested by an action.
      final resumeScope = ProtectedActionRequirements.fromStorage(
            OnboardingStateService.capabilityScopeSync(
              prefs,
              accountKey: prefs.getString('user_id'),
            ),
          ) ??
          ProtectedActionRequirements.accountOnly;
      await BackendApiService().loadAuthToken();
      if (kIsWeb) {
        // Web: a reload leaves no bearer in this tab. Restore the browser session
        // before the route is chosen (bounded), so the guest map is not shown first.
        await BackendApiService().restoreBrowserSessionForStart();
      }
      profileProvider.readLateAccount();
      final inMemoryToken = BackendApiService().getAuthToken();
      final sessionStatus = (inMemoryToken != null &&
              inMemoryToken.trim().isNotEmpty &&
              AuthGatingService.isAccessTokenValid(inMemoryToken))
          ? StoredSessionStatus.valid
          : AuthGatingService.evaluateStoredSession(prefs: prefs);
      bool hasValidSession = sessionStatus == StoredSessionStatus.valid;
      if (sessionStatus == StoredSessionStatus.refreshRequired) {
        try {
          hasValidSession = await BackendApiService().restoreExistingSession(
            allowRefresh: false,
          );
        } catch (e) {
          AppConfig.debugPrint(
            'AppInitializer: restoreExistingSession failed: $e',
          );
        }
      }
      if (hasValidSession &&
          walletProvider.hasWalletIdentity &&
          walletProvider.isReadOnlySession) {
        try {
          final managedEligible =
              await walletProvider.isManagedReconnectEligible();
          if (managedEligible) {
            await walletProvider
                .recoverManagedWalletSession(
                  walletAddress: walletAddress,
                  refreshBackendSession: true,
                )
                .timeout(const Duration(seconds: 10));
            walletAddress = walletProvider.currentWalletAddress;
          }
        } catch (e) {
          AppConfig.debugPrint(
            'AppInitializer: managed wallet reconnect failed: $e',
          );
        }
      }

      final legacyDraftScopeKey = hasValidSession
          ? OnboardingStateService.buildAuthOnboardingScopeKey(
              walletAddress: walletAddress,
              userId: (prefs.getString('user_id') ?? '').trim(),
            )
          : null;
      await OnboardingStateService.migrateLegacyIntroductionDrafts(
        prefs: prefs,
        scopeKey: legacyDraftScopeKey,
        signedInEmail:
            hasValidSession ? BackendApiService().getCurrentAuthEmail() : null,
        priorStoredAccountScopeKey:
            hasValidSession ? (prefs.getString('user_id') ?? '').trim() : null,
      );

      PendingActionProvider? pendingActionProvider;
      PendingActionIntent? keptAction;
      if (hasValidSession) {
        if (!mounted) return;
        try {
          pendingActionProvider = Provider.of<PendingActionProvider>(
            context,
            listen: false,
          );
          final artworkProvider = Provider.of<ArtworkProvider>(
            context,
            listen: false,
          );
          keptAction = await pendingActionProvider.restore();
          if (keptAction?.status == PendingActionStatus.waitingForEmail &&
              pendingActionProvider.isForSignedInAccount) {
            await resumeWaitingPendingActionAfterEmailVerification(
              pendingActionProvider,
              readStatus: BackendApiService().getAccountSecurityStatus,
            );
            keptAction = pendingActionProvider.pending;
          }
          if (keptAction?.status == PendingActionStatus.captured &&
              pendingActionProvider.isForSignedInAccount) {
            await savedItemsInitialization;
            if (!mounted) return;
            await pendingActionProvider.confirm(
              artworkProvider: artworkProvider,
              savedItemsProvider: savedItemsProvider,
            );
            keptAction = pendingActionProvider.pending;
          }
        } catch (e) {
          AppConfig.debugPrint(
            'AppInitializer: kept action recovery skipped/failed: $e',
          );
        }
      }
      final hasKeptAction = keptAction != null;
      final hasLocalAccount = AuthGatingService.hasLocalAccountSync(
        prefs: prefs,
      );

      // Campaign attribution (`?mode=guest&intent=discover`, utm_*) is captured
      // for every entry. It no longer decides whether the visitor sees
      // onboarding: guest-first is the default for anyone without a session.
      await GuestSessionService.captureFromLaunchUrl(prefs: prefs);
      final guestEntry = GuestSessionService.isGuestActiveSync(prefs);
      if (guestEntry) {
        unawaited(TelemetryService().trackGuestAppLoaded());
      }
      final pendingVerificationEmailForStartup =
          OnboardingStateService.pendingVerificationEmailSync(
        prefs,
        accountKey:
            hasValidSession ? (prefs.getString('user_id') ?? '').trim() : null,
        signedInEmail: BackendApiService().getCurrentAuthEmail(),
      );
      final startupAuthOnboardingScopeKey =
          OnboardingStateService.buildAuthOnboardingScopeKey(
        walletAddress: hasValidSession ? walletAddress : null,
        userId:
            hasValidSession ? (prefs.getString('user_id') ?? '').trim() : '',
      );
      final hasPendingAuthOnboarding =
          OnboardingStateService.hasPendingAuthOnboardingSync(
                prefs,
                scopeKey: startupAuthOnboardingScopeKey,
              ) ||
              (pendingVerificationEmailForStartup ?? '').isNotEmpty;
      final requiresWalletBackup =
          AppConfig.isFeatureEnabled('walletBackupOnboarding')
              ? await walletProvider.isMnemonicBackupRequired(
                  walletAddress: walletAddress,
                )
              : false;
      final authOnboardingScopeKey =
          OnboardingStateService.buildAuthOnboardingScopeKey(
        walletAddress: hasValidSession ? walletAddress : null,
        // Onboarding-record scope key, not an identity source.
        userId:
            hasValidSession ? (prefs.getString('user_id') ?? '').trim() : '',
      );
      final resumeFullIntroduction =
          OnboardingStateService.isFullIntroductionPendingSync(
        prefs,
        scopeKey: authOnboardingScopeKey,
      );
      final pendingAuthOnboardingResume =
          hasValidSession || resumeFullIntroduction
              ? await AuthOnboardingService.resolveStructuredOnboardingResume(
                  prefs: prefs,
                  hasPendingAuthOnboarding: hasPendingAuthOnboarding,
                  hasAuthenticatedSession: hasValidSession,
                  hasHydratedProfile: profileProvider.hasHydratedProfile,
                  hasUsableProfile: profileProvider.hasUsablePublicProfile,
                  accountUnknown: profileProvider.isAccountUnknown,
                  requiresWalletBackup: requiresWalletBackup,
                  heuristicNextStepId:
                      profileProvider.nextStructuredOnboardingStepId,
                  persona: profileProvider.userPersona?.storageValue,
                  flowScopeKey: authOnboardingScopeKey,
                  requirements: resumeScope,
                  resumeFullIntroduction: resumeFullIntroduction,
                  hasKeptAction: hasKeptAction,
                )
              : const StructuredOnboardingResumeState(
                  requiresStructuredOnboarding: false,
                );
      final pendingAuthOnboardingStepId =
          pendingAuthOnboardingResume.nextStepId;
      Future<void> offerInterruptedIntroduction({
        required String initialStepId,
        required String completionRoute,
        Object? completionArguments,
        required bool offerHasKeptAction,
      }) async {
        if (!mounted || _didNavigate) return;
        DeferredOnboardingProvider? provider;
        try {
          provider = Provider.of<DeferredOnboardingProvider>(
            context,
            listen: false,
          );
        } catch (_) {
          return;
        }
        if (!OnboardingStateService.isFullIntroductionOfferOpenSync(
          prefs,
          scopeKey: authOnboardingScopeKey,
        )) {
          return;
        }
        provider.offerInterruptedIntroduction(
          initialStepId: initialStepId,
          completionRoute: completionRoute,
          completionArguments: completionArguments,
          requirements: resumeScope,
          hasKeptAction: offerHasKeptAction,
          onAnswered: () async {
            try {
              await OnboardingStateService.claimFullIntroductionOfferOnce(
                prefs: prefs,
                scopeKey: authOnboardingScopeKey,
              );
            } catch (_) {
              // Asked once more at the next start: better than never.
            }
          },
        );
      }

      final hasActiveGoogleOnboardingGuard =
          OnboardingStateService.hasActiveGoogleOnboardingRegistrationGuardSync(
        prefs,
      );
      final hasActiveAccountLinkGuard =
          OnboardingStateService.hasActiveAccountLinkGuardSync(prefs);
      // Either guard means an account already exists (or is being created):
      // startup must never fall back to /sign-in while one is active.
      final hasActiveOnboardingGuard =
          hasActiveGoogleOnboardingGuard || hasActiveAccountLinkGuard;

      if (kDebugMode) {
        debugPrint('AppInitializer: flags');
        debugPrint('  hasLocalAccount: $hasLocalAccount');
        debugPrint('  sessionStatus: $sessionStatus');
        debugPrint('  hasPendingAuthOnboarding: $hasPendingAuthOnboarding');
        debugPrint(
          '  pendingAuthOnboardingStepId: ${pendingAuthOnboardingStepId ?? 'none'}',
        );
      }

      if (!mounted) return;

      StartupTrace.mark('route decision ready');

      // Detect desktop layout for responsive onboarding
      final isDesktop = DesktopBreakpoints.isDesktop(context);
      if (kDebugMode) {
        debugPrint('AppInitializer: isDesktop=$isDesktop');
      }

      // Prime all data providers before the main UI renders so users see fresh
      // content without needing manual refreshes on first interaction.
      //
      // IMPORTANT: Do not start warm-up during first-run onboarding. It can
      // trigger expensive polling / socket setup while the user isn't in the
      // shell yet (and increases perceived startup jank).
      final bootstrapper = AppBootstrapService();
      Future<void> startWarmUp({bool deferOptionalFeaturePreloads = false}) =>
          bootstrapper.warmUp(
            context: context,
            walletAddress: walletAddress,
            deferOptionalFeaturePreloads: deferOptionalFeaturePreloads,
          );
      Future<void> maybeStartWarmUp({
        bool publicRead = false,
        bool deferOptionalFeaturePreloads = false,
      }) {
        if (publicRead && !hasValidSession) return Future<void>.value();
        return startWarmUp(
          deferOptionalFeaturePreloads: deferOptionalFeaturePreloads,
        );
      }

      // Initial AppLinks resolution is asynchronous. Decide public/auth entry
      // only after it has had a bounded chance to seed its target. A later
      // result is replayed by the platform listener after startup completes.
      await _safeStep<void>(
        'resolve platform initial link',
        // Bounded in the service (platformInitialLinkWaitLimit).
        GuestSessionService.waitForPlatformInitialLinkResolution,
      );
      if (!mounted || _didNavigate) return;

      final pendingAuthLink = (() {
        try {
          return Provider.of<AuthDeepLinkProvider>(
            context,
            listen: false,
          ).consumePending();
        } catch (_) {
          return null;
        }
      })();
      if (pendingAuthLink != null) {
        if (!mounted) return;
        _didNavigate = true;
        switch (pendingAuthLink.type) {
          case AuthDeepLinkType.signIn:
            navigator.pushReplacementNamed('/sign-in');
            break;
          case AuthDeepLinkType.register:
            navigator.pushReplacementNamed('/register');
            break;
          case AuthDeepLinkType.verifyEmail:
            navigator.pushReplacementNamed(
              '/verify-email',
              arguments: pendingAuthLink.routeArguments,
            );
            break;
          case AuthDeepLinkType.resetPassword:
            navigator.pushReplacementNamed(
              '/reset-password',
              arguments: {'token': pendingAuthLink.token},
            );
            break;
        }
        return;
      }

      // If a share/deep link landed the user on this initializer, route into the
      // shell first. The shell (MainApp/DesktopShell) will consume & open the
      // pending target using an in-shell context so sidebars/tabs remain visible.
      //
      // NOTE: We intentionally do NOT consume the pending target here because
      // AppInitializer's navigator context does not have DesktopShellScope.
      final settingsRoute = SettingsEntryScreen.routeFor(widget.initialUri);
      if (settingsRoute != null && !widget.explicitOnboarding) {
        _didNavigate = true;
        if (!hasValidSession) {
          navigator.pushReplacementNamed('/sign-in',
              arguments: {'redirectRoute': settingsRoute});
          return;
        }
        unawaited(maybeStartWarmUp());
        AppStartupGate.markShellEntered();
        navigator.pushReplacementNamed(settingsRoute);
        return;
      }

      final pendingDeepLink = _pendingShareTarget;
      if (pendingDeepLink != null && !widget.explicitOnboarding) {
        // A public deep link opens its target and stays public: the visitor
        // can go back, change tab, search and open another entity without any
        // onboarding replacing the app. Only an account journey they already
        // started is kept resumable, and only for their next identity-required
        // action.
        if (hasPendingAuthOnboarding || hasActiveOnboardingGuard) {
          try {
            Provider.of<DeferredOnboardingProvider>(
              context,
              listen: false,
            ).enableForProtectedAction(
              initialStepId:
                  (pendingAuthOnboardingStepId ?? '').trim().isNotEmpty
                      ? pendingAuthOnboardingStepId!.trim()
                      : 'account',
              completionRoute: ShellRoutes.resolvePreferredShellRoute(
                widget.preferredShellRoute,
              ),
              requirements: resumeScope,
            );
          } catch (_) {}
        }

        final decision = const DeepLinkStartupRouting().decide(
          pending: pendingDeepLink,
          hasValidSession: hasValidSession,
          initialUri: widget.initialUri,
        );
        if (decision == null) return;
        StartupTrace.publicEntry(
          'startup_decision',
          entityType: pendingDeepLink.type.name,
          accessPolicy: decision.accessPolicy.name,
          hasSession: hasValidSession,
          route:
              decision.requiresSignIn ? '/sign-in' : decision.browserRoutePath,
          caller: 'AppInitializer',
        );

        if (decision.requiresSignIn) {
          if (!mounted) return;
          _didNavigate = true;
          navigator.pushReplacementNamed(
            '/sign-in',
            arguments: decision.signInArguments,
          );
          return;
        }

        if (shouldActivateGuestForPublicEntry(
          hasValidSession: hasValidSession,
          hasLocalAccount: hasLocalAccount,
          accessPolicy: decision.accessPolicy,
        )) {
          await GuestSessionService.activateGuestMode(prefs: prefs);
          unawaited(TelemetryService().refreshEntryAttribution(prefs: prefs));
        }

        // Do not block the deep-link cold-start shell on warm-up. The
        // destination shell consumes the pending target itself and loads its
        // own data; optional list reads wait for a seeded public
        // detail to settle. Account and notification work starts as usual.
        unawaited(
          maybeStartWarmUp(
            publicRead:
                decision.accessPolicy == DeepLinkAccessPolicy.publicRead,
            deferOptionalFeaturePreloads: decision.deferOptionalFeaturePreloads,
          ),
        );
        if (!mounted) return;
        _didNavigate = true;

        final destination = decision.preferredShellRoute == ShellRoutes.map
            ? const ShellEntryScreen.map()
            : const MainApp();
        StartupTrace.publicEntry(
          'shell_route',
          route: decision.preferredShellRoute,
          caller: 'AppInitializer',
        );
        AppStartupGate.markShellEntered();
        navigator.pushReplacement(
          MaterialPageRoute(
            builder: (_) => destination,
            settings: RouteSettings(
              // Web names the page route after the shell it opens (the canonical
              // URL is owned by the entry claim); native keeps the browser-route
              // name that telemetry has always recorded.
              name: kIsWeb
                  ? decision.preferredShellRoute
                  : decision.browserRoutePath,
            ),
          ),
        );
        return;
      }

      // `/map` is a public discovery entry. Signed-out visitors must reach the
      // map before onboarding or sign-in, regardless of first-launch or stale
      // local-account state. The first identity-required action consumes this
      // session-scoped deferral through ContextualAuthGate.
      if (shouldOpenPublicMapBeforeOnboarding(
        preferredShellRoute: widget.preferredShellRoute,
        hasValidSession: hasValidSession,
      )) {
        final deferredOnboarding = Provider.of<DeferredOnboardingProvider>(
          context,
          listen: false,
        );
        await GuestSessionService.activateGuestMode(prefs: prefs);
        // Entry attribution is snapshotted once at telemetry init, so the guest
        // flag set here would otherwise be missing from every later event.
        unawaited(TelemetryService().refreshEntryAttribution(prefs: prefs));
        if (!mounted) return;
        final pendingVerificationEmail = pendingVerificationEmailForStartup;
        final hasPendingVerificationEmail =
            (pendingVerificationEmail ?? '').isNotEmpty;
        // Only arm the onboarding resume when the visitor already started an
        // account and left it incomplete. A visitor with no account in flight
        // gets the contextual activation surface on their first protected
        // action instead — sending them through full onboarding was the reason
        // ad traffic never converted.
        final resumeStep = (pendingAuthOnboardingStepId ?? '').trim().isNotEmpty
            ? pendingAuthOnboardingStepId!.trim()
            : hasPendingAuthOnboarding && hasPendingVerificationEmail
                ? 'verifyEmail'
                : null;
        if (resumeStep != null) {
          deferredOnboarding.enableForProtectedAction(
            initialStepId: resumeStep,
            completionRoute: ShellRoutes.map,
            requirements: resumeScope,
          );
        }
        _didNavigate = true;
        _replaceWithShell(navigator, ShellRoutes.map);
        return;
      }

      if (hasPendingAuthOnboarding) {
        // Use the helper to decide if this is a no-session pending-auth case.
        // The helper returns 'none' for valid-session cases (deferred to resolver below).
        final pendingVerificationEmail = pendingVerificationEmailForStartup;
        final hasPendingVerificationEmail =
            (pendingVerificationEmail ?? '').isNotEmpty;

        if (AppConfig.web3Enabled &&
            hasActiveAccountLinkGuard &&
            hasValidSession) {
          final hydratedProfileWallet =
              (profileProvider.heldProfile?.walletAddress ?? '').trim();
          final hasResolvedWallet = hydratedProfileWallet.isNotEmpty ||
              (walletAddress ?? '').trim().isNotEmpty;
          if (!hasResolvedWallet) {
            if (kDebugMode) {
              debugPrint(
                'AppInitializer: route -> OnboardingFlowScreen (onboarding guard, walletConnect)',
              );
            }
            _didNavigate = true;
            navigator.pushReplacement(
              MaterialPageRoute(
                builder: (context) => OnboardingFlowScreen(
                  forceDesktop: isDesktop,
                  initialStepId: AuthOnboardingService.walletStepId,
                  requiresWalletSetup: true,
                  requirements: ProtectedActionRequirements.wallet,
                ),
                settings: RouteSettings(name: _onboardingRouteName),
              ),
            );
            return;
          }
        }

        final startupDecision = decideStartupRoute(
          hasPendingAuthOnboarding: hasPendingAuthOnboarding,
          hasValidSession: hasValidSession,
          hasPendingVerificationEmailFlag: hasPendingVerificationEmail,
          pendingVerificationEmail: pendingVerificationEmail,
        );

        if (startupDecision.route == StartupRouteType.onboarding) {
          if (resumeFullIntroduction) {
            final shellRoute = ShellRoutes.resolvePreferredShellRoute(
              widget.preferredShellRoute,
            );
            final initialStepId =
                (pendingAuthOnboardingStepId ?? '').trim().isNotEmpty
                    ? pendingAuthOnboardingStepId!.trim()
                    : (startupDecision.onboardingInitialStepId ?? '');
            await offerInterruptedIntroduction(
              initialStepId: initialStepId,
              completionRoute: shellRoute,
              offerHasKeptAction: hasKeptAction,
            );
            if (!mounted || _didNavigate) return;
            unawaited(maybeStartWarmUp(publicRead: true));
            _didNavigate = true;
            _replaceWithShell(navigator, shellRoute);
            return;
          }
          // Pending auth onboarding without valid session -> onboarding
          if (kDebugMode) {
            debugPrint(
              'AppInitializer: route -> OnboardingFlowScreen (pending auth, no session, initialStep=${startupDecision.onboardingInitialStepId})',
            );
          }
          _didNavigate = true;
          navigator.pushReplacement(
            MaterialPageRoute(
              builder: (context) => OnboardingFlowScreen(
                forceDesktop: isDesktop,
                initialStepId: resumeFullIntroduction
                    ? (pendingAuthOnboardingStepId ?? 'welcome')
                    : startupDecision.onboardingInitialStepId,
                requirements: resumeScope,
                isNewAccountJourney: resumeFullIntroduction,
                hasKeptAction: hasKeptAction,
                completionRoute: keptAction?.returnRoute,
                completionArguments: keptAction?.returnArguments,
              ),
              settings: RouteSettings(name: _onboardingRouteName),
            ),
          );
          return;
        }

        // Helper returned 'none', meaning hasValidSession=true.
        // Continue to structured resume logic below.
        if (!pendingAuthOnboardingResume.requiresStructuredOnboarding ||
            pendingAuthOnboardingStepId == null ||
            pendingAuthOnboardingStepId.isEmpty) {
          await OnboardingStateService.clearPendingAuthOnboarding(
            prefs: prefs,
            scopeKey: authOnboardingScopeKey,
          );
        } else {
          if (resumeFullIntroduction) {
            final shellRoute = ShellRoutes.resolvePreferredShellRoute(
              widget.preferredShellRoute,
            );
            await offerInterruptedIntroduction(
              initialStepId: pendingAuthOnboardingStepId,
              completionRoute: keptAction?.returnRoute ?? shellRoute,
              completionArguments: keptAction?.returnArguments,
              offerHasKeptAction: hasKeptAction,
            );
            if (!mounted || _didNavigate) return;
            unawaited(maybeStartWarmUp());
            _didNavigate = true;
            _replaceWithShell(navigator, shellRoute);
            return;
          }
          if (kDebugMode) {
            debugPrint(
              'AppInitializer: route -> OnboardingFlowScreen (pending auth onboarding resume)',
            );
          }
          _didNavigate = true;
          navigator.pushReplacement(
            MaterialPageRoute(
              builder: (context) => OnboardingFlowScreen(
                forceDesktop: isDesktop,
                initialStepId: pendingAuthOnboardingStepId,
                requirements: resumeScope,
                isNewAccountJourney: resumeFullIntroduction,
                hasKeptAction: hasKeptAction,
                completionRoute: keptAction?.returnRoute,
                completionArguments: keptAction?.returnArguments,
              ),
              settings: RouteSettings(name: _onboardingRouteName),
            ),
          );
          return;
        }
      }

      if (hasActiveOnboardingGuard) {
        final hydratedProfileWallet =
            (profileProvider.heldProfile?.walletAddress ?? '').trim();
        final hasResolvedWallet = hydratedProfileWallet.isNotEmpty ||
            (walletAddress ?? '').trim().isNotEmpty;
        final accountLinkNeedsWallet = AppConfig.web3Enabled &&
            hasActiveAccountLinkGuard &&
            !hasResolvedWallet;
        if (!hasValidSession || accountLinkNeedsWallet) {
          final initialStepId =
              hasValidSession ? AuthOnboardingService.walletStepId : 'account';
          if (kDebugMode) {
            debugPrint(
              'AppInitializer: route -> OnboardingFlowScreen (onboarding guard, initialStep=$initialStepId)',
            );
          }
          _didNavigate = true;
          navigator.pushReplacement(
            MaterialPageRoute(
              builder: (context) => OnboardingFlowScreen(
                forceDesktop: isDesktop,
                initialStepId: initialStepId,
                requiresWalletSetup: AppConfig.web3Enabled &&
                    hasActiveAccountLinkGuard &&
                    hasValidSession,
                requirements: AppConfig.web3Enabled &&
                        hasActiveAccountLinkGuard &&
                        hasValidSession
                    ? ProtectedActionRequirements.wallet
                    : resumeScope,
              ),
              settings: RouteSettings(name: _onboardingRouteName),
            ),
          );
          return;
        }

        if (pendingAuthOnboardingResume.requiresStructuredOnboarding &&
            pendingAuthOnboardingStepId != null &&
            pendingAuthOnboardingStepId.isNotEmpty) {
          if (kDebugMode) {
            debugPrint(
              'AppInitializer: route -> OnboardingFlowScreen (Google onboarding guard resume)',
            );
          }
          _didNavigate = true;
          navigator.pushReplacement(
            MaterialPageRoute(
              builder: (context) => OnboardingFlowScreen(
                forceDesktop: isDesktop,
                initialStepId: pendingAuthOnboardingStepId,
                requirements: resumeScope,
                isNewAccountJourney: resumeFullIntroduction,
                hasKeptAction: hasKeptAction,
                completionRoute: keptAction?.returnRoute,
                completionArguments: keptAction?.returnArguments,
              ),
              settings: RouteSettings(name: _onboardingRouteName),
            ),
          );
          return;
        }
      }

      if (widget.explicitOnboarding) {
        _openExplicitOnboarding(navigator);
        return;
      }

      // No explicit intent and no account journey to recover: this is an
      // ordinary entry. Anonymous visitors (and visitors whose server session
      // lapsed) land in public discovery; a signed-in visitor keeps the shell
      // they entered on. Never onboarding, never an alpha notice, never a
      // sign-in wall.
      final entry = resolveColdStartEntry(
        preferredShellRoute: widget.preferredShellRoute,
        hasValidSession: hasValidSession,
        hasLocalAccount: hasLocalAccount,
      );
      if (!hasValidSession) {
        if (entry.activateGuestMode) {
          await GuestSessionService.activateGuestMode(prefs: prefs);
          // Entry attribution is snapshotted once at telemetry init, so the
          // guest flag set here would otherwise be missing from later events.
          unawaited(TelemetryService().refreshEntryAttribution(prefs: prefs));
        }
        if (kDebugMode) {
          debugPrint(
            'AppInitializer: route -> ${entry.shellRoute} (discovery)',
          );
        }
        if (!mounted) return;
        _didNavigate = true;
        _replaceWithShell(navigator, entry.shellRoute);
        _showBrowserSessionRestoreUnavailable(navigator);
        return;
      }

      if (kDebugMode) {
        debugPrint('AppInitializer: route -> ${entry.shellRoute}');
      }
      unawaited(maybeStartWarmUp());
      if (!mounted) return;
      _didNavigate = true;
      _replaceWithShell(navigator, entry.shellRoute);
    } catch (e, st) {
      AppConfig.debugPrint('AppInitializer: initialization failed: $e');
      AppConfig.debugPrint('AppInitializer: init stack: $st');
      if (!mounted) return;
      await _openDegradedEntry(navigator);
    } finally {
      StartupTrace.mark('critical bootstrap end (shell route pushed)');
      _startupWatchdog?.cancel();
      _startupWatchdog = null;
      AppStartupGate.markReady();
      if (!completer.isCompleted) completer.complete();
      _initCompleter = null;
    }

    return completer.future;
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.transparent,
      body: AppLoading(),
    );
  }
}
