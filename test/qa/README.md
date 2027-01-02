# Authenticated profile visual QA

Deterministic screenshot matrices for the profile surfaces. The suite renders
the **real** screens/widgets (not mocks or loading skeletons) and writes
inspectable PNGs plus a machine-readable `report.json`.

```powershell
puro flutter test test/qa/profile_visual_matrix_test.dart   # -> output/qa/profile-visual-matrix/
```

The suite wipes and rewrites its output directory on every run, so a partial
(`--plain-name`) run produces a partial matrix. Always run it unfiltered when
producing evidence for review.

## Why this is not an authentication bypass

Authenticated state is reached exclusively through APIs that already exist for
production use:

| Surface | Seam |
| --- | --- |
| mobile/desktop public profile page | `UserProfileScreen(initialCriticalPackage:, initialExtendedPackageFuture:)` |
| mobile/desktop owner profile | `ProfileProvider.setCurrentUser(...)` |

No authentication check is disabled, no debug flag is introduced, and nothing in
`lib/` is aware that a QA run is happening. Every fixture lives in
`test/support/profile_fixtures.dart`.

## Determinism

* Frozen `fetchedAt` timestamp — no wall-clock text.
* No randomness and no network dependency for the rendered content.
* `report.json` records the commit SHA, the branch, whether the working tree was
  dirty, the Flutter root and the font families that were registered, so a stale
  capture set cannot be mistaken for a fresh one.
* `pumpProfileSurface` fails the test on any render error other than the
  documented pre-existing ones listed in `test/support/profile_screen_harness.dart`.

## Fonts

`flutter test` ships no real text font. `test/support/qa_font_loader.dart` loads
the app's own checked-in faces (Sofia Sans, Space Mono, kubus squares),
`MaterialIcons` and the Material Symbols subset, so text, wrapping and overflow
are those of the app. Only the map attribution's face is stood in for by the
Flutter SDK's Roboto.
