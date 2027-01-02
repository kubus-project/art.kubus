# lib/ — Agent Notes (repo-grounded)

Checked against the code on 2026-12-04 (release 0.8.9 in progress).

## Mission
Ship Flutter UI without breaking Kubus design tokens, theme roles, feature flags, provider initialization order, or desktop/mobile parity.

Preflight: read the root `AGENTS.md` and the nearest scoped `AGENTS.md` (`lib/**`) before making changes.

## Branch governance

The root `AGENTS.md` branch, worktree, CI, and release rules are mandatory here.

Work on a topic branch created from the current `origin/dev`.
Do not commit directly to `dev` or `master`.
Ordinary pull requests target `dev`.
Only release and emergency hotfix pull requests target `master`.

## One API host
- There is one production API host. The app takes a single API base URL from configuration (`AppConfig.baseApiUrl`); see the root `AGENTS.md`.
- The second API host and failover between API hosts were removed from the app in release 0.8.9 (owner decision, 4 December 2026); the standby behind that host is being retired on the server. Add no new reference to a standby, peer, fallback host or second API host in code, configuration, tests, build defines or documentation.

## Design tokens & Kubus colors (single source of truth)
- Build family pages from the [Design system](../docs/DESIGN_SYSTEM.md). The component index (`package:art_kubus/widgets/kubus_kit.dart`) also lists older widgets; use the family rules for new screens.
- Never inline `Color(0x...)`, raw `Border.all`/`BorderSide` colors, `BackdropFilter`, raw progress indicators, or `GoogleFonts.*` in widgets — enforced by `packages/kubus_lints`. There are no grandfathered files: `tool/kubus_lint_ratchet.json` is at zero for every rule and CI (`scripts/kubus-lint-ratchet.mjs --check`) fails any increase.
- Contextual colors are fine but must be defined centrally (`KubusColorRoles`, `design_tokens.dart`). Borders go through `KubusBorders.*`.
- Family tokens are in `lib/utils/kubus_family_tokens.dart`. Other token names live in
  `lib/utils/design_tokens.dart`:
	- `KubusColors` (brand palette + semantic colors)
	- `KubusSpacing`, `KubusRadius`, `KubusTypography`, `KubusGradients`, `KubusGlassEffects`, `KubusLayout`, `KubusBorders`
- Semantic role mapping lives in `lib/utils/kubus_color_roles.dart`:
	- “All UI color decisions should go through this extension or AppColorUtils.”
	- Domain models contain no UI colors.
- Color helpers (use instead of ad‑hoc literals):
	- `lib/utils/app_color_utils.dart` (feature colors + marker colors)
	- `lib/utils/category_accent_color.dart` (category accent from the semantic roles)
- New UI follows the [Design system](../docs/DESIGN_SYSTEM.md). Reduced motion must look right: inspect that mode first (a Windows machine with animation effects off reports it in every browser).

## Theme system
- Theme source of truth: `lib/providers/themeprovider.dart`.
	- Uses `KubusColors` + `KubusTypography` and injects `KubusColorRoles` via `ThemeExtension`.
	- Accent colors are constrained in `ThemeProvider.availableAccentColors`.
- Use `KubusFamilyColors.of(context)` and theme roles;
  [Color and themes](../docs/DESIGN_SYSTEM.md#color-and-themes) says where the
  personal accent applies.

## Feature flags & config
- Feature flags live in `lib/config/config.dart` (`AppConfig.isFeatureEnabled(...)`).
- Map style assets are configured via `AppConfig.mapStyleLightAsset`/`mapStyleDarkAsset`.
- The telemetry toggle is `AppConfig.enableAnalytics`. Optional analytics is also gated by the persisted opt-in (`OptionalAnalyticsConsent`, see `lib/providers/AGENTS.md`).

## App init order & providers
- App entry + provider wiring is in `lib/main.dart` (MultiProvider + ProxyProviders).
- Startup sequence and gating is in `lib/core/app_initializer.dart`: `ConfigProvider` first, then the cache, then `WalletProvider` early to restore the cached wallet, then the profile (`main.dart` wires a `ProxyProvider` from Wallet to Profile). Do not reorder this.
- Provider warm‑up is centralized in `lib/services/app_bootstrap_service.dart`.
- Providers must remain idempotent; do not initialize inside widgets.

## Navigation & localization
- Navigation metadata is centralized in `lib/providers/navigation_provider.dart` (`screenDefinitions`).
- App routes + deep link handling live in `lib/main.dart` and `lib/core/app_initializer.dart`.
- Localization delegates + supported locales are wired in `lib/main.dart` via `AppLocalizations`.
- After regenerating localization follow [Coding expectations](../CONTRIBUTING.md#8-coding-expectations).

## Media resolution (never hardcode gateways)
- Use `MediaUrlResolver.resolve(...)` (`lib/utils/media_url_resolver.dart`).
- Use `ArtworkMediaResolver.resolveCover(...)` (`lib/utils/artwork_media_resolver.dart`).
- Use `StorageConfig.resolveUrl(...)` (`lib/services/storage_config.dart`).

## Non‑negotiables
- No widget‑level provider initialization; use `AppInitializer` + `AppBootstrapService`.
- Keep desktop/mobile parity (`lib/screens/**` ↔ `lib/screens/desktop/**`); see [Platform adaptation](../docs/ARCHITECTURE.md#platform-adaptation).
- Avoid `dart:html`; web-only logic must be in `*_web.dart` with conditional imports (`package:web` where a browser API is needed).
- Do not add legacy compatibility branches or duplicate old/new UI flows; this project is pre-launch, so obsolete frontend code should be replaced cleanly.
- If a function is changed in a non-drop-in way, call that out explicitly in the final handoff so affected callers can be reviewed.

## Audit watchlist (keep fixed)
- Web map style URLs and style fallback: follow the [basemap contract](../docs/map-system.md#basemap-provider).
- Reauth/app-lock gates must not trigger before login; only enable auto-lock when PIN/biometric is configured.
- Tutorial overlays (`lib/widgets/tutorial/`) must block pointer gestures on web (no touch-through).
- Avoid overlapping polling/timers; gate refresh loops on visibility/feature flags.

## Spatial system
Read the [Map system](../docs/map-system.md) before touching the map; the root `AGENTS.md` links the canonical engineering contracts. In `lib/`: one map, one `KubusMapController`, one selection owner. Capability comes from `KubusMapCapabilities` (web globe, flat map on Android and iOS), never a second renderer. Marker level of detail is `KubusMarkerLod` and any new marker sync trigger goes through `KubusMarkerRegroupGate`. Constraints that narrow results are `KubusMapConstraint`s. `KubusMapSessionMemory` is in-memory only and is cleared on sign-out.

## Keeping this file true
A change that makes this file wrong (a path, class, flag, command or rule) updates it in the same pull request. At each release it is read against the code once and re-dated.
