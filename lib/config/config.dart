import 'package:flutter/foundation.dart' as foundation;

import 'app_destination.dart';
export 'app_destination.dart';

/// Production-ready configuration for art.kubus app
/// Manages feature flags, debug settings, and environment configuration
class AppConfig {
  // ===========================================
  // ENVIRONMENT CONFIGURATION
  // ===========================================

  /// Current environment mode
  static const bool isProduction = bool.fromEnvironment('dart.vm.product');
  static const bool isProfile = bool.fromEnvironment('dart.vm.profile');
  static const bool isDevelopment = !isProduction && !isProfile;

  // ===========================================
  // FEATURE FLAGS
  // ===========================================

  /// Use real blockchain connections by default
  static const bool useRealBlockchain = web3Enabled;

  /// Community features
  static const bool enableLiking = true;
  static const bool enableCommenting = true;
  static const bool enableSharing = true;

  /// Multi-media Community posts: ordered sets of up to ten images and videos,
  /// the swipeable carousel and 2200-character captions. Release builds default
  /// to off until backend PR #79 is live. Staging and emergency rollback use
  /// --dart-define=COMMUNITY_MULTI_MEDIA_ENABLED=true|false, not a source edit.
  /// When off, composers accept one attachment and posts show their first item.
  static const bool enableCommunityMultiMedia = bool.fromEnvironment(
    'COMMUNITY_MULTI_MEDIA_ENABLED',
    defaultValue: !isProduction,
  );

  /// Muted autoplay of Community videos in the feed: a clip that is clearly on
  /// screen starts silently, and the viewer's first tap brings sound. It is on
  /// in every build and exists as a kill switch only, set with
  /// --dart-define=COMMUNITY_VIDEO_AUTOPLAY_ENABLED=false. Reduced motion always
  /// turns it off, whatever this says.
  static const bool enableCommunityVideoAutoplay = bool.fromEnvironment(
    'COMMUNITY_VIDEO_AUTOPLAY_ENABLED',
    defaultValue: true,
  );

  /// Still posters for Community videos: a clip picked in the composer gets a
  /// captured poster and that poster is uploaded with the post. Off means no
  /// thumbnail decoding and no poster upload at selection or publish; posters
  /// that are already stored keep displaying. Kill switch only, set with
  /// --dart-define=COMMUNITY_VIDEO_POSTERS_ENABLED=false.
  static const bool enableCommunityVideoPosters = bool.fromEnvironment(
    'COMMUNITY_VIDEO_POSTERS_ENABLED',
    defaultValue: true,
  );
  static const bool enableSeoPublicPages = bool.fromEnvironment(
    'SEO_PUBLIC_PAGES_ENABLED',
    defaultValue: true,
  );
  static const bool enablePublicFlutterTakeover = bool.fromEnvironment(
    'PUBLIC_FLUTTER_TAKEOVER_ENABLED',
    defaultValue: true,
  );
  static const bool enableReporting = true;

  /// Support Center requests, conversations and the contact form. They need
  /// backend 0.8.2 (migration 105); public CI builds pass
  /// SUPPORT_TICKETS_ENABLED from the repository variable
  /// KUBUS_SUPPORT_TICKETS_ENABLED and stay off until it is true. Local builds
  /// and tests default on. Off shows the FAQ and a notice, with no ticket calls.
  static const bool enableSupportTickets = bool.fromEnvironment(
    'SUPPORT_TICKETS_ENABLED',
    defaultValue: true,
  );

  /// Meta browser pixel. Off by default: no third-party script is added to the
  /// page unless a deployment both enables this and supplies a pixel id.
  /// See `docs/engineering/meta-measurement.md`.
  static const bool enableMetaPixel = bool.fromEnvironment(
    'META_PIXEL_ENABLED',
    defaultValue: false,
  );
  static const String metaPixelId = String.fromEnvironment(
    'META_PIXEL_ID',
    defaultValue: '',
  );

  /// Web3 and Marketplace features
  /// Store builds pass `--dart-define=KUBUS_WEB3_ENABLED=false`.
  static const bool web3Enabled = bool.fromEnvironment(
    'KUBUS_WEB3_ENABLED',
    defaultValue: true,
  );
  static const bool enableWeb3 = web3Enabled;
  static const bool enableMarketplace = web3Enabled;
  static const bool enableNFTMinting = web3Enabled;
  static const bool enableEvents = true;
  static const bool enableExhibitions = true;
  static const bool enableCollections = web3Enabled;
  static const bool enableInstitutions = true;
  static const bool enableDAO = web3Enabled;
  static const bool enableDaoOnchainTreasury = web3Enabled;
  static const bool enableWalletConnect = web3Enabled;
  static const bool enableEmailAuth = true;
  static const bool enableGoogleAuth = true;
  static const bool enablePasskeySignIn = true;

  /// Web: enable Google One Tap prompt (GIS) when available.
  static const bool enableGoogleOneTapWeb = false;
  static const bool enableMultiAuthEntry = true;
  static const bool enforceWalletOnboarding =
      false; // Don't force wallet during onboarding - let users set it up when needed
  static const bool enableWalletBackupOnboarding = web3Enabled;
  static const bool enableEncryptedWalletBackup = web3Enabled;
  static const bool enableWalletBackupPasskeyWeb = web3Enabled;
  static const bool enableWalletSettlements = web3Enabled;
  static const bool enableAvailabilityNodes = true;

  /// Token swaps remain off until separately implemented and accepted.
  static const bool _tokenSwapAvailable = false;
  static const bool enableTokenSwap = web3Enabled && _tokenSwapAvailable;

  /// AR and Camera features
  static const bool enableARViewer = true;
  static const bool enableCameraCapture = true;
  static const bool enableLocationServices = true;

  /// Social features
  static const bool enableUserProfiles = true;
  static const bool enableFollowing = true;
  static const bool enableMessaging = true; // Future feature
  static const bool enablePresence = true;
  static const bool enablePresenceLastVisitedLocation = true;
  static const bool enableAttendance = true;

  /// Web: proxy external images via backend to avoid CORS failures in CanvasKit.
  ///
  /// This should generally stay enabled for web builds; the backend still enforces
  /// SSRF protections + byte limits.
  static const bool enableExternalImageProxy = true;

  // Auth UX: re-prompt login when backend token expires.
  static const bool enableRePromptLoginOnExpiry = true;

  /// Map: optional isometric-like perspective on the map canvas.
  ///
  /// Pitched mode renders stable screen-space pedestals beneath the canonical
  /// clustered marker badges; it does not generate per-zoom world geometry.
  static const bool enableMapIsometricView = true;

  /// Web product map: seasonal one-shot holiday snow decoration.
  ///
  /// Deployments can disable it with
  /// `--dart-define=MAP_HOLIDAY_SNOW_ENABLED=false`.
  static const bool enableMapHolidaySnow = bool.fromEnvironment(
    'MAP_HOLIDAY_SNOW_ENABLED',
    defaultValue: true,
  );

  /// Map: render the basemap as a globe where the renderer supports it.
  ///
  /// Only the web renderer (MapLibre GL JS 5.x) can draw a globe today; native
  /// renderers keep the flat Mercator map with the same camera framing, marker
  /// levels and constraints (see `KubusMapCapabilities`). Disable to force the
  /// flat map everywhere.
  static const bool enableMapGlobe = bool.fromEnvironment(
    'MAP_GLOBE_ENABLED',
    defaultValue: true,
  );

  /// Preview: calculate pedestrian routes on device from bounded OSM graph
  /// data and render them in the existing art.kubus MapLibre map.
  static const bool enableMapWalkingNavigation = bool.fromEnvironment(
    'MAP_WALKING_NAVIGATION_ENABLED',
    defaultValue: true,
  );

  /// Optional EXTERNAL OpenStreetMap graph endpoints, comma-separated, tried only after the first-party
  /// `/api/walking-graph` endpoint. **Empty by default**: the app never sends a user's route area to a third-party Overpass
  /// server on its own. The backend is the single place that decides whether an external provider may be used
  /// (`WALKING_GRAPH_ALLOW_PUBLIC_FALLBACK`); setting this at build time is an explicit operator decision.
  static const String walkingGraphEndpoints = String.fromEnvironment(
    'OVERPASS_WALKING_ENDPOINTS',
    defaultValue: '',
  );

  /// Map: allow public/street art marker type submissions.
  static const bool enableStreetArtMarkers = true;

  /// Whether this build can save a map place or claim one. The server takes
  /// marker writes and claims from wallet-signed sessions only, and a store
  /// build has no signer, so those controls are not drawn there.
  static const bool markerWritesEnabled = web3Enabled;

  /// Claims: allow verified artist ownership-claim workflow UI/APIs.
  static const bool enableStreetArtClaims = true;

  /// Web map performance: preserve the WebGL drawing buffer.
  ///
  /// This can improve stability in some environments (historically Firefox),
  /// but can significantly hurt performance. Keep it **off by default** and
  /// enable only when diagnosing WebGL context issues.
  static const bool enableMapWebPreserveDrawingBuffer = bool.fromEnvironment(
    'MAP_WEB_PRESERVE_DRAWING_BUFFER',
    defaultValue: false,
  );

  /// Web map chrome: use a centralized DOM backdrop host to blur MapLibre
  /// behind Flutter map glass surfaces. Foreground Flutter content remains
  /// outside the CSS blur layer.
  static const bool enableMapCssBlurHost = bool.fromEnvironment(
    'MAP_CSS_BLUR_HOST',
    defaultValue: true,
  );

  /// Mobile map chrome: use the native (iOS) backdrop blur host to blur the
  /// MapLibre `UiKitView` beneath registered map-glass regions.
  ///
  /// **Off by default** until the native `UIVisualEffectView`-backed host is
  /// gated by a runtime handshake with the platform side (see
  /// [KubusMapNativeBackdropHost]): a build without the native handler falls
  /// back to the enriched tint sheen. Android does not use this — it blurs via
  /// Flutter [BackdropFilter] over the Virtual-Display map texture. iOS hosts
  /// Liquid Glass (`UIGlassEffect`) on iOS 26+, `UIVisualEffectView` below.
  static const bool enableMapNativeBlurHost = bool.fromEnvironment(
    'MAP_NATIVE_BLUR_HOST',
    defaultValue: true,
  );

  /// MapLibre map style assets (theme-specific).
  ///
  /// Keep these configurable via build-time defines so production can switch
  /// styles without code changes:
  /// `--dart-define=MAP_STYLE_LIGHT_ASSET=assets/map_styles/kubus_light.json`
  static const String mapStyleLightAsset = String.fromEnvironment(
    'MAP_STYLE_LIGHT_ASSET',
    defaultValue: 'assets/map_styles/kubus_light.json',
  );
  static const String mapStyleDarkAsset = String.fromEnvironment(
    'MAP_STYLE_DARK_ASSET',
    defaultValue: 'assets/map_styles/kubus_dark.json',
  );

  /// Collaboration (events/exhibitions)
  static const bool enableCollabInvites = true;
  static const bool enableCollabInviteNotifications = true;

  /// Season 0 beta program
  static const bool enableSeason0 = web3Enabled;

  /// Labs section (advanced Web3 surfaces: marketplace/minting/DAO terminology)
  static const bool enableLabs = web3Enabled;

  /// Analytics and tracking
  static const bool enableAnalytics = bool.fromEnvironment(
    'ANALYTICS_APP_ENABLED',
    // Public release configuration supplies this explicitly. The fallback
    // retains the historical safe behavior for developer and test builds that
    // do not run the public-build preparation step.
    defaultValue: isProduction,
  );

  /// Deployment-level kill switch for guest activation prompts.
  static const bool enableActivationPrompt = bool.fromEnvironment(
    'KUBUS_ENABLE_ACTIVATION_PROMPT',
    defaultValue: true,
  );
  static const bool enableCrashReporting = isProduction;
  static const bool enablePerformanceMonitoring = isProduction;

  // ===========================================
  // DEBUG AND DEVELOPMENT SETTINGS
  // ===========================================

  /// Debug prints and logging
  static const bool enableDebugPrints = isDevelopment;
  static const bool enableVerboseLogging = isDevelopment;
  static const bool enableNetworkLogging = isDevelopment;

  /// Debug-only endpoint access
  ///
  /// NOTE: /api/profiles/issue-token is API-key/admin gated on the backend.
  /// Production clients should not rely on it.
  static const bool enableDebugIssueToken = isDevelopment;

  /// Development helpers
  static const bool showPerformanceOverlay = false;
  static const bool showDebugBanner = isDevelopment;
  static const bool enableInspector = isDevelopment;

  // ===========================================
  // USER EXPERIENCE SETTINGS
  // ===========================================

  /// Welcome and onboarding
  static const bool showWelcomeScreen = true;
  static const bool skipOnboardingForReturningUsers = true;
  static const bool skipWeb3OnboardingForReturningUsers = true;
  static const bool forceWalletOnboarding =
      true; // Prompt wallet for non-explore features
  static const bool enableGuestMode = true; // Allow explore without wallet

  /// Audio and haptics
  static const bool enableSoundEffects = true;
  static const bool enableHapticFeedback = true;
  static const bool enableBackgroundMusic = false;

  /// Animations and transitions
  static const bool enableAnimations = true;
  static const bool enablePageTransitions = true;
  static const bool reduceMotion = false; // Accessibility setting

  // ===========================================
  // NETWORK AND API CONFIGURATION
  // ===========================================

  /// API endpoints
  static const String baseApiUrl = String.fromEnvironment(
    'BACKEND_BASE_URL',
    defaultValue:
        isDevelopment ? 'https://api.kubus.site' : 'https://api.kubus.site',
  );

  /// Mutable public snapshot registry pointer resolved through DNSLink/IPNS.
  static const String publicSnapshotRegistryUrl = String.fromEnvironment(
    'PUBLIC_SNAPSHOT_REGISTRY_URL',
    defaultValue: 'ipns://public.kubus.site/public-index.json',
  );

  /// Consecutive primary-backend failures required before the app enters
  /// IPFS-backed public snapshot mode.
  static const int backendOutageFailureThreshold = int.fromEnvironment(
    'BACKEND_OUTAGE_FAILURE_THRESHOLD',
    defaultValue: 3,
  );

  /// Consecutive successful primary checks required before the
  /// app exits IPFS fallback mode.
  static const int backendRecoverySuccessThreshold = int.fromEnvironment(
    'BACKEND_RECOVERY_SUCCESS_THRESHOLD',
    defaultValue: 2,
  );

  /// Health probe cadence for backend mode detection.
  static const Duration backendModeHealthCheckInterval = Duration(
    milliseconds: int.fromEnvironment(
      'BACKEND_MODE_HEALTH_CHECK_INTERVAL_MS',
      defaultValue: 15000,
    ),
  );

  /// Canonical app base URL used for share links (web + deep links).
  ///
  /// Example: https://app.kubus.site
  static const String appBaseUrl = String.fromEnvironment(
    'APP_BASE_URL',
    defaultValue: 'https://app.kubus.site',
  );

  /// Public, crawlable documents used by copy-link, social-share and QR flows.
  static const String publicPagesBaseUrl = String.fromEnvironment(
    'SEO_PUBLIC_BASE_URL',
    defaultValue: 'https://app.kubus.site',
  );

  /// IPFS configuration (future integration)
  static const bool enableIPFS = false; // Future feature

  /// Blockchain networks
  static const String defaultNetwork =
      web3Enabled ? (isDevelopment ? 'goerli' : 'mainnet') : '';
  static const Map<String, String> rpcUrls = web3Enabled
      ? <String, String>{
          'mainnet': 'https://mainnet.infura.io/v3/',
          'goerli': 'https://goerli.infura.io/v3/',
          'polygon': 'https://polygon-rpc.com/',
        }
      : <String, String>{};

  // ===========================================
  // CONTENT AND MEDIA SETTINGS
  // ===========================================

  /// Image and media limits
  static const int maxImageSizeMB = 10;
  static const int maxVideoSizeMB = 50;
  static const int maxAudioSizeMB = 20;
  static const List<String> supportedImageFormats = [
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
  ];
  static const List<String> supportedVideoFormats = [
    'mp4',
    'mov',
    'avi',
    'webm',
  ];
  static const List<String> supportedAudioFormats = [
    'mp3',
    'wav',
    'aac',
    'ogg',
  ];

  /// AR model limits
  static const int maxModelSizeMB = 25;
  static const List<String> supportedModelFormats = [
    'glb',
    'gltf',
    'obj',
    'fbx',
  ];

  // ===========================================
  // CACHE AND STORAGE SETTINGS
  // ===========================================

  /// Cache configuration
  static const int imageCacheMaxSizeMB = 100;
  static const int modelCacheMaxSizeMB = 500;
  static const Duration cacheExpiration = Duration(days: 7);

  /// Local storage
  static const int maxLocalStorageMB = 1000;
  static const bool enableOfflineMode = true;

  // ===========================================
  // SECURITY AND PRIVACY SETTINGS
  // ===========================================

  /// Security features
  static const bool enableBiometricAuth = true;
  static const bool enableEncryption = true;
  static const bool enableSecureStorage = true;

  /// Privacy settings
  static const bool enableLocationPrivacy = true;
  static const bool enableDataMinimization = true;
  static const bool enableAnonymousMode = false; // Future feature

  // ===========================================
  // PERFORMANCE SETTINGS
  // ===========================================

  /// Rendering and graphics
  static const int maxConcurrentDownloads = 3;
  static const int imageCompressionQuality = 85;
  static const bool enableImageOptimization = true;

  /// Client-side upload compression. This runs before multipart upload bytes
  /// leave the user's device; the backend stores only the resulting file.
  static const bool enableClientUploadCompression = bool.fromEnvironment(
    'CLIENT_UPLOAD_COMPRESSION',
    defaultValue: true,
  );
  static const int clientUploadImageCompressionMinBytes = int.fromEnvironment(
    'CLIENT_UPLOAD_IMAGE_COMPRESSION_MIN_BYTES',
    defaultValue: 256 * 1024,
  );
  static const int clientUploadVideoCompressionMinBytes = int.fromEnvironment(
    'CLIENT_UPLOAD_VIDEO_COMPRESSION_MIN_BYTES',
    defaultValue: 2 * 1024 * 1024,
  );
  static const int clientUploadModelCompressionMinBytes = int.fromEnvironment(
    'CLIENT_UPLOAD_MODEL_COMPRESSION_MIN_BYTES',
    defaultValue: 512 * 1024,
  );
  static const int clientUploadImageMaxDimension = int.fromEnvironment(
    'CLIENT_UPLOAD_IMAGE_MAX_DIMENSION',
    defaultValue: 1920,
  );
  static const int clientUploadModelTextureMaxDimension = int.fromEnvironment(
    'CLIENT_UPLOAD_MODEL_TEXTURE_MAX_DIMENSION',
    defaultValue: 2048,
  );
  static const int clientUploadImageCompressionQuality = int.fromEnvironment(
    'CLIENT_UPLOAD_IMAGE_COMPRESSION_QUALITY',
    defaultValue: 85,
  );
  static const int clientUploadModelTextureCompressionQuality =
      int.fromEnvironment(
    'CLIENT_UPLOAD_MODEL_TEXTURE_COMPRESSION_QUALITY',
    defaultValue: 82,
  );
  static const int clientUploadVideoFrameRate = int.fromEnvironment(
    'CLIENT_UPLOAD_VIDEO_FRAME_RATE',
    defaultValue: 30,
  );

  /// Memory management
  static const int maxCachedImages = 50;
  static const int maxCachedModels = 10;
  static const Duration memoryCleanupInterval = Duration(minutes: 5);

  // ===========================================
  // BUSINESS LOGIC SETTINGS
  // ===========================================

  /// Marketplace
  static const double platformFeePercentage = 2.5;
  static const double minPriceSOL = 0.001;
  static const double maxPriceSOL = 1000.0;

  /// Rewards and gamification
  static const int dailyLoginReward = 10;
  static const int artworkUploadReward = 50;
  static const int artworkDiscoveryReward = 5;
  static const double kub8PerAttendanceReward = 0.5;

  // ===========================================
  // UI/UX CONFIGURATION
  // ===========================================

  /// Animation durations
  static const Duration shortAnimationDuration = Duration(milliseconds: 200);
  static const Duration mediumAnimationDuration = Duration(milliseconds: 400);
  static const Duration longAnimationDuration = Duration(milliseconds: 600);

  /// Loading and retry settings
  static const Duration requestTimeout = Duration(seconds: 30);
  static const Duration uploadRequestTimeout = Duration(seconds: 90);
  static const Duration profileSaveTimeout = Duration(seconds: 45);
  static const int maxRetryAttempts = 3;
  static const Duration retryDelay = Duration(seconds: 2);

  // ===========================================
  // HELPER METHODS
  // ===========================================

  static bool allowsDestination(Object address, {bool? web3}) {
    final destination = AppDestination.resolve(address);
    return !destination.requiresWeb3 || (web3 ?? isFeatureEnabled('web3'));
  }

  /// Check if feature is enabled
  static bool isFeatureEnabled(String feature) {
    switch (feature) {
      case 'liking':
        return enableLiking;
      case 'commenting':
        return enableCommenting;
      case 'sharing':
        return enableSharing;
      case 'seoPublicPages':
        return enableSeoPublicPages;
      case 'publicFlutterTakeover':
        return enablePublicFlutterTakeover;
      case 'messaging':
        return enableMessaging;
      case 'web3':
        return enableWeb3;
      case 'dao':
        return enableDAO;
      case 'daoOnchainTreasury':
        return enableDaoOnchainTreasury;
      case 'walletConnect':
        return enableWalletConnect;
      case 'emailAuth':
        return enableEmailAuth;
      case 'googleAuth':
        return enableGoogleAuth;
      case 'passkeySignIn':
        return enablePasskeySignIn;
      case 'googleOneTapWeb':
        return enableGoogleOneTapWeb;
      case 'multiAuth':
        return enableMultiAuthEntry;
      case 'walletBackupOnboarding':
        return enableWalletBackupOnboarding &&
            allowsDestination(AppDestination.wallet);
      case 'encryptedWalletBackup':
        return enableEncryptedWalletBackup;
      case 'walletBackupPasskeyWeb':
        return enableWalletBackupPasskeyWeb;
      case 'walletSettlements':
        return enableWalletSettlements;
      case 'availabilityNodes':
        return enableAvailabilityNodes;
      case 'tokenSwap':
        return enableTokenSwap;
      case 'marketplace':
        return enableMarketplace;
      case 'nftMinting':
        return enableNFTMinting;
      case 'events':
        return enableEvents;
      case 'exhibitions':
        return enableExhibitions;
      case 'collections':
        return enableCollections;
      case 'institutions':
        return enableInstitutions;
      case 'ar':
        return enableARViewer;
      case 'analytics':
        return enableAnalytics;
      case 'activationPrompt':
        return enableActivationPrompt;
      case 'metaPixel':
        return enableMetaPixel && metaPixelId.trim().isNotEmpty;
      case 'supportTickets':
        return enableSupportTickets;
      case 'debug':
        return enableDebugPrints;
      case 'debugIssueToken':
        return enableDebugIssueToken;
      case 'sounds':
        return enableSoundEffects;
      case 'haptics':
        return enableHapticFeedback;
      case 'animations':
        return enableAnimations;
      case 'ipfs':
        return enableIPFS;
      case 'collabInvites':
        return enableCollabInvites;
      case 'communityMultiMedia':
        return enableCommunityMultiMedia;
      case 'communityVideoAutoplay':
        return enableCommunityVideoAutoplay;
      case 'communityVideoPosters':
        return enableCommunityVideoPosters;
      case 'collabInviteNotifications':
        return enableCollabInviteNotifications;
      case 'season0':
        return enableSeason0;
      case 'labs':
        return enableLabs;
      case 'presence':
        return enablePresence;
      case 'presenceLastVisitedLocation':
        return enablePresenceLastVisitedLocation;
      case 'attendance':
        return enableAttendance;
      case 'externalImageProxy':
        return enableExternalImageProxy;
      case 'rePromptLoginOnExpiry':
        return enableRePromptLoginOnExpiry;
      case 'mapIsometricView':
        return enableMapIsometricView;
      case 'mapHolidaySnow':
        return enableMapHolidaySnow;
      case 'mapGlobe':
        return enableMapGlobe;
      case 'mapWalkingNavigation':
        return enableMapWalkingNavigation;
      case 'streetArtMarkers':
        return enableStreetArtMarkers;
      case 'streetArtClaims':
        return enableStreetArtClaims;
      case 'mapWebPreserveDrawingBuffer':
        return enableMapWebPreserveDrawingBuffer;
      case 'mapCssBlurHost':
        return enableMapCssBlurHost;
      case 'mapNativeBlurHost':
        return enableMapNativeBlurHost;
      case 'clientUploadCompression':
        return enableClientUploadCompression;
      default:
        return false;
    }
  }

  /// Get current environment string
  static String get environmentName {
    // Structure as a simple chain to avoid patterns that sometimes produce
    // "unreachable code after return" warnings in generated debug JS.
    if (isProduction) {
      return 'production';
    }
    if (isProfile) {
      return 'profile';
    }
    return 'development';
  }

  /// Debug print helper
  static void debugPrint(String message) {
    if (enableDebugPrints && foundation.kDebugMode) {
      foundation.debugPrint('[art.kubus Debug] $message');
    }
  }

  /// Verbose logging helper
  static void verboseLog(String category, String message) {
    if (!enableVerboseLogging) return;
    debugPrint('[$category] $message');
  }

  /// Network logging helper
  static void networkLog(
    String method,
    String url, {
    Map<String, dynamic>? data,
  }) {
    if (!enableNetworkLogging) return;
    debugPrint('[$method] $url ${data != null ? '- Data: $data' : ''}');
  }
}

/// App version and build information
class AppInfo {
  static const String appName = 'art.kubus';
  static const String version = String.fromEnvironment(
    'KUBUS_APP_VERSION',
    defaultValue: '0.8.10',
  );
  static const int buildNumber = int.fromEnvironment(
    'KUBUS_BUILD_NUMBER',
    defaultValue: 26123001,
  );
  static const String buildDate = String.fromEnvironment(
    'KUBUS_BUILD_DATE',
    defaultValue: '2026-12-30',
  );

  /// Get full version string
  static String get fullVersion => '$version+$buildNumber';

  /// Get app info string
  static String get appInfo =>
      '$appName v$fullVersion (${AppConfig.environmentName})';
}

/// Constants for shared preferences keys
class PreferenceKeys {
  static const String isFirstLaunch = 'is_first_launch';
  static const String hasSeenWelcome = 'has_seen_welcome';
  static const String hasCompletedOnboarding = 'has_completed_onboarding';
  static const String hasCompletedAuthOnboarding = 'auth_onboarding_completed';
  static const String pendingAuthOnboarding = 'pending_auth_onboarding_v1';
  static const String secureAccountEmail = 'secure_account_email';
  static const String secureAccountEmailVerifiedV1 =
      'secure_account_email_verified_v1';
  static const String secureAccountPromptDismissedV1 =
      'secure_account_prompt_dismissed_v1';
  static const String secureAccountStatusCacheV1 =
      'secure_account_status_cache_v1';
  static const String secureAccountStatusCacheTsV1 =
      'secure_account_status_cache_ts_v1';
  static const String authLastSignInMethodV1 = 'auth_last_sign_in_method_v1';
  static const String browserSessionPendingLogoutV1 =
      'browser_session_pending_logout_v1';

  /// This browser already took part in the session protocol. Never cleared: a
  /// cookie found without it would be taken for a session from before it.
  static const String browserSessionAdoptionStartedV1 =
      'browser_session_adoption_started_v1';
  static const String walletAddress = 'wallet_address';
  static const String walletMnemonicBackedUpV1Prefix =
      'wallet_mnemonic_backed_up_v1';
  static const String walletMnemonicBackupRequiredV1Prefix =
      'wallet_mnemonic_backup_required_v1';

  /// `<wallet>|<account>`: the wallet the link step made on this device and the
  /// account it was made for, until that wallet leaves the device.
  static const String linkWalletMadeForV1 = 'link_wallet_made_for_v1';

  /// User persona UX preference (stored per-wallet by ProfileProvider).
  static const String userPersona = 'user_persona';

  /// Marks that persona onboarding has been completed (stored per-wallet).
  static const String userPersonaOnboardedV1 = 'user_persona_onboarded_v1';
  static const String soundEnabled = 'sound_enabled';
  static const String hapticsEnabled = 'haptics_enabled';
  static const String animationsEnabled = 'animations_enabled';
  static const String isDarkMode = 'is_dark_mode';
  static const String selectedLanguage = 'selected_language';
  static const String lastSync = 'last_sync';
  static const String userProfile = 'user_profile';

  /// Map UX
  static const String mapIsometricViewEnabledV1 =
      'map_isometric_view_enabled_v1';

  /// Interactive map onboarding tutorial (coach marks)
  static const String mapOnboardingMobileSeenV2 =
      'map_onboarding_mobile_seen_v2';
  static const String mapOnboardingDesktopSeenV2 =
      'map_onboarding_desktop_seen_v2';
}
