# lib/providers/ — Agent Notes (repo-grounded)

Checked against the code on 2026-12-04 (release 0.8.9 in progress).

## Mission
Own state in `ChangeNotifier` providers, and keep app initialization stable and idempotent.

Preflight: read the root `AGENTS.md` and the nearest scoped `AGENTS.md` (`lib/**`) before making changes.

## Branch governance

The root `AGENTS.md` branch, worktree, CI, and release rules are mandatory here.

Work on a topic branch created from the current `origin/dev`.
Do not commit directly to `dev` or `master`.
Ordinary pull requests target `dev`.
Only release and emergency hotfix pull requests target `master`.

## Initialization order (source of truth)
- Providers are wired in `lib/main.dart` (MultiProvider + ProxyProviders; Wallet feeds Profile through a `ProxyProvider`).
- Startup sequence is in `lib/core/app_initializer.dart`: `ConfigProvider` first, then the cache, then `WalletProvider` early to restore the cached wallet, then the profile.
- Warm‑up preloading is in `lib/services/app_bootstrap_service.dart`.

## Refresh & binding patterns
- App-wide refresh uses `AppRefreshProvider` (`lib/providers/app_refresh_provider.dart`).
- Bind methods should be idempotent and guard repeated binding:
	- Example: `PresenceProvider.bindToRefresh(...)` and `bindProfileProvider(...)` in `lib/providers/presence_provider.dart`.

## Feature flags inside providers
- Providers must respect `AppConfig.isFeatureEnabled(...)` (see `lib/config/config.dart`) and backend gates before starting work or polling.
- Example: `PresenceProvider` gates prefetch/heartbeat/visit logging behind `presence` and `presenceLastVisitedLocation` flags.

## Polling discipline
- When timers are required, keep them bounded and cancellable, and stop them when the feature, session or visible screen no longer needs them.
- Example: `PresenceProvider` uses `_heartbeatInterval` and a computed auto-refresh interval, and cancels timers when feature flags or session state disable presence.

## Account, consent and sign-out
- Account state is independent of wallet presence: wallet-only state is not a signed-in account (sign-in is token based).
- Optional analytics is an explicit persisted opt-in: `OptionalAnalyticsConsent` is the sole authority and nothing is collected before a grant. The choice is offered once by `AnalyticsConsentHost` (non-modal, `lib/widgets/analytics_consent_prompt.dart`) and stays changeable in Settings. Do not add a second consent path.
- Preserve persisted user choices and clear account-scoped state on sign-out (`SettingsService` clears session keys, profile privacy mirrors, the pending action and map session memory; onboarding state and device preferences stay).

## Audit watchlist (providers)
- Avoid overlapping timers across providers; gate refresh loops on visibility/feature flags.
- Keep refresh bindings idempotent to prevent duplicate listeners or polling.

## Do not initialize in widgets
- Providers must not be initialized from widgets; use `AppInitializer` + `AppBootstrapService` only.

## Keeping this file true
A change that makes this file wrong (a path, class, flag, command or rule) updates it in the same pull request. At each release it is read against the code once and re-dated.
