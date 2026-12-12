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
- Use family colors and theme roles. Selection always uses family blue.
- Build family screens on `KubusPage` with `KubusSquareTitle` and `KubusIcon`.
  Leave the island clearance to the frame or use `KubusIslandMetrics`.
- Use tokens from `lib/utils/design_tokens.dart` (`KubusSpacing`, `KubusRadius`, `KubusLayout`, `KubusTypography`).
- Use semantic roles from `lib/utils/kubus_color_roles.dart` and `AppColorUtils` for markers/feature accents.
- New UI follows the family design: brand names in lower case, the word `kubus` always bold italic, and no eyebrow labels, pills, mono captions, gradients or glass (existing map glass is reused, not extended). Reduced motion must look right: inspect that mode first.
- Screens compose shared providers, services, models and widgets; they do not own duplicate domain state. Accounts work without a wallet; wallet-scoped actions may require one.

## Media resolution
- Use `ArtworkMediaResolver.resolveCover(...)` and `MediaUrlResolver.resolve(...)` (see `lib/utils/*_resolver.dart`).

## Map UX rules (from `lib/screens/map_screen.dart`)
- Isometric view is gated by `AppConfig.isFeatureEnabled('mapIsometricView')` and walking navigation by `'mapWalkingNavigation'`.
- Avoid caching context-backed loaders: “Do not cache a BuildContext-backed loader as a field/getter.”
- Never prompt for location permission or services on first entry or from a timer tick; prompt only on an explicit user action (location controls, walking navigation).
- Marker colors must use `AppColorUtils.markerSubjectColor(...)` + `KubusColorRoles`.

## AR UX rules (from `lib/screens/art/ar_screen.dart`)
- AR is platform‑gated; on web the screen redirects to `DownloadAppScreen`.
- Keep AR chrome transparent so the root ground colour (`KubusProductBackground`) can paint; the AR view itself stays opaque.

## Async safety
- After any `await`, guard `if (!mounted) return;` (see `MapScreen` and `ARScreen`). Dispose listeners, controllers and timers.

## Audit watchlist (screens)
- Tutorial overlays must block pointer gestures on web (no touch-through to map).
- Map web style URL handling must avoid double `assets/` prefix and use production-safe fallback styles (`MapStyleService`; the demo-tile fallback is debug-only, never on web).

## Spatial system
Both map screens use the shared spatial layer (`KubusMapController`, `MapLayersManager`, one selection owner); read `docs/map-system.md` and the root `AGENTS.md` before changing either. A map target (deep link, search result) is one deliberate camera move: switch follow-me off first (`_yieldFollowToDeliberateCamera`), because every compass heading update re-aims the camera while following and cancels the move. Selection stays single-owner; do not add map state to the screen.

## Keeping this file true
A change that makes this file wrong (a path, class, flag, command or rule) updates it in the same pull request. At each release it is read against the code once and re-dated.
