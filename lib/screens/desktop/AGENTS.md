# lib/screens/desktop/ — Agent Notes (repo-grounded)

Checked against the code on 2026-12-04 (release 0.8.9 in progress).

## Mission
Maintain feature parity with mobile screens while adapting layout for desktop. Do not create a second feature or state path.

Preflight: read the root `AGENTS.md` and the nearest scoped `AGENTS.md` (`lib/**`) before making changes.

## Branch governance

The root `AGENTS.md` branch, worktree, CI, and release rules are mandatory here.

Work on a topic branch created from the current `origin/dev`.
Do not commit directly to `dev` or `master`.
Ordinary pull requests target `dev`.
Only release and emergency hotfix pull requests target `master`.

## Parity rules
- Reuse the same providers/services/models as mobile (`lib/screens/**`).
- Match feature flags from `AppConfig.isFeatureEnabled(...)` (see `lib/config/config.dart`).
- Keep permission and authentication behavior consistent across platforms.

## Desktop map specifics (from `lib/screens/desktop/desktop_map_screen.dart`)
- Uses the same `MapMarkerService` and the same `'mapIsometricView'` and `'mapWalkingNavigation'` flags as mobile.
- The desktop nearby list is a local overlay inside the map `Stack`, not a panel in the shell's right "functions" sidebar (the screen only calls `DesktopShellScope.closeFunctionsPanel()` defensively).
- Map contextual surfaces reuse `buildKubusMapGlassSurface` (`lib/widgets/map/kubus_map_glass_surface.dart`); do not add a new glass style.
- Existing desktop surfaces use glass UI tokens (`KubusGlassEffects` in `lib/utils/design_tokens.dart`, for example the home screen) with `KubusSpacing` and `KubusRadius`: keep them where they are, and do not add a new glass surface.
- Travel mode loads the markers inside the visible viewport (`BackendApiService.getArtMarkersInBounds` through `MapMarkerService`), never a huge radius.

## Theme + tokens
- Use `ThemeProvider` + `Theme.of(context).colorScheme`.
- Use tokens from `lib/utils/design_tokens.dart` (spacing, radius, layout) and semantic roles; domain models do not own UI colors.
- New UI follows the family design: brand names in lower case, the word `kubus` always bold italic, and no eyebrow labels, pills, mono captions, gradients or glass. Reduced motion must look right: inspect that mode first.
- Guard widget state after awaits (`if (!mounted) return;`) and dispose listeners and timers.

## Audit watchlist (desktop screens)
- Keep desktop/mobile feature parity for map style fixes and tutorial overlay behavior.

## Spatial system
`desktop_map_screen.dart` mirrors the phone map's spatial behaviour (levels of detail, constraints chips, session memory, selection pinning, follow-me yielding to a map target or search result). Change both together; see the root `AGENTS.md` and `docs/map-system.md`. Both screens stay on the shared map controller and selection owner.

## Keeping this file true
A change that makes this file wrong (a path, class, flag, command or rule) updates it in the same pull request. At each release it is read against the code once and re-dated.
