# lib/screens/ — Agent Notes (repo-grounded)

Checked against the code on 2026-12-04 (release 0.8.9 in progress).

## Mission
Deliver stable, theme-consistent UI with feature flags and safe async handling.

Preflight: read the root `AGENTS.md` and the nearest scoped `AGENTS.md` (`lib/**`) before making changes.

## Branch governance

The root `AGENTS.md` branch, worktree, CI, and release rules are mandatory here.

Work on a topic branch created from the current `origin/dev`.
Do not commit directly to `dev` or `master`.
Ordinary pull requests target `dev`.
Only release and emergency hotfix pull requests target `master`.

## Theme + tokens
- Follow the [Design system](../../docs/DESIGN_SYSTEM.md) for family layout, tick color,
  island clearance and wordmarks.
- Use tokens from `lib/utils/design_tokens.dart` (`KubusSpacing`, `KubusRadius`, `KubusLayout`, `KubusTypography`).
- Use semantic roles from `lib/utils/kubus_color_roles.dart` and `AppColorUtils` for markers/feature accents.
- Reduced motion must look right: inspect that mode first.
- Screens compose shared providers, services, models and widgets; they do not own duplicate domain state. Accounts work without a wallet; wallet-scoped actions may require one.

## Media resolution
- Follow [URL resolution](../../docs/ARCHITECTURE.md#url-resolution).

## Map UX rules (from `lib/screens/map_screen.dart`)
- Isometric view is gated by `AppConfig.isFeatureEnabled('mapIsometricView')` and walking navigation by `'mapWalkingNavigation'`.
- Avoid caching context-backed loaders: “Do not cache a BuildContext-backed loader as a field/getter.”
- Never prompt for location permission or services on first entry or from a timer tick; prompt only on an explicit user action (location controls, walking navigation).
- Marker colors must use `AppColorUtils.markerSubjectColor(...)` + `KubusColorRoles`.

## AR UX rules (from `lib/screens/art/ar_screen.dart`)
- Follow [AR availability](../../docs/ARCHITECTURE.md#overview).
- Use family ground behind `ArScreenChrome` and keep the live view opaque.

## Async safety
- After any `await`, guard `if (!mounted) return;` (see `MapScreen` and `ARScreen`). Dispose listeners, controllers and timers.

## Audit watchlist (screens)
- Tutorial overlays must block pointer gestures on web (no touch-through to map).
- Map web style URL handling and fallback: follow the [basemap contract](../../docs/map-system.md#basemap-provider).

## Spatial system
Both map screens share one spatial layer and one selection owner. Read the root `AGENTS.md` and the [Map system](../../docs/map-system.md#navigation-camera-and-panel-continuity) before changing either, including how a map target takes over from follow mode. Do not add map state to the screen.

## Keeping this file true
A change that makes this file wrong (a path, class, flag, command or rule) updates it in the same pull request. At each release it is read against the code once and re-dated.
