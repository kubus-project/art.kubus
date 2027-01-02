# Getting Started with art.kubus

This guide walks you through setting up and running the art.kubus app.

## Prerequisites

### Required
- **Flutter 3.44.2**, the version pinned in [.fvmrc](../.fvmrc) ([installation guide](https://docs.flutter.dev/get-started/install))
- **Git** for version control
- **Node.js 22** for the locale guard and developer scripts

### Platform-Specific

#### Android Development
- Android Studio with Android SDK
- Android device or emulator (API 24+)
- ARCore-supported device for AR features

#### iOS Development
- Xcode 15+ (macOS only)
- iOS device (iOS 14+) or Simulator
- ARKit-supported device for AR features

#### Web Development
- Modern browser (Chrome, Firefox, Safari, Edge)
- AR features redirect to mobile app download

#### Desktop Development
- Platform-specific build tools:
  - Windows: Visual Studio 2019+ with C++ workload
  - macOS: Xcode command line tools
  - Linux: GTK 3.0+ development libraries

## Installation

### 1. Clone the Repository

```bash
git clone https://github.com/kubus-project/art.kubus.git
cd art.kubus
git switch -c fix/my-change origin/dev
```

### 2. Install Dependencies

```bash
flutter pub get
```

### 3. Configuration (client)

The Flutter client is configured primarily through **compile-time environment defines** (`--dart-define`) and the defaults in the repo.

Key sources of truth:

- `lib/config/config.dart` (`AppConfig`) — feature flags, API base URL, map style assets
- `lib/config/api_keys.dart` (`ApiKeys`) — non-secret client IDs / integration keys (injected via `--dart-define`)
- `lib/services/storage_config.dart` — IPFS/HTTP URL resolution rules (do not hardcode gateways in UI)

Most local development works with defaults. Maintainers with access to a local or staging backend can set `BACKEND_BASE_URL` (see below).

## Running the App

### Development Mode

For public works in a browser, open the [hosted map](https://app.kubus.site/). Local Chrome requests for artwork can be blocked by the public API.

For a native run with the public API, connect a phone or start an Android emulator:

```bash
flutter run
```

You can launch the web client locally with `flutter run -d chrome`, but requests from localhost may be rejected.

### Point the client at a backend

By default, the client uses the public API base URL from `AppConfig`.

Maintainers with access to a local or staging server can override the API base URL at build/run time:

```bash
flutter run --dart-define=BACKEND_BASE_URL=http://localhost:3000
```

Optional related defines (see `lib/config/config.dart`):

- `PUBLIC_SNAPSHOT_REGISTRY_URL`

### List Available Devices

```bash
flutter devices
```

### Hot Reload

While running in debug mode:
- Press `r` in terminal for hot reload
- Press `R` for hot restart (full rebuild)

## Building for Production

### Web

```bash
flutter build web

# With custom base href
flutter build web --base-href=/

# Release build with the CanvasKit files served from your own host
flutter build web --release --base-href=/ --no-web-resources-cdn
```

## Backend

The API server is private and is not included in this repository. Client contributors can leave the `backend/` submodule uninitialized. The app uses the public API by default. The map style test reads bundled files and runs without the server.

## Google Sign-In (optional)

Google Sign-In has **two configuration surfaces**:

- **Client build-time** (`--dart-define`) IDs (see `lib/config/api_keys.dart`):
  - `KUBUS_GOOGLE_WEB_CLIENT_ID`
  - `KUBUS_GOOGLE_CLIENT_ID`
  - `KUBUS_GOOGLE_IOS_CLIENT_ID`
- **Backend runtime** env vars (audience validation for ID tokens):
  - `GOOGLE_CLIENT_IDS` (and/or `GOOGLE_CLIENT_ID`, `GOOGLE_WEB_CLIENT_ID`, `GOOGLE_IOS_CLIENT_ID`)

For the backend’s exact validation contract and failure modes, reference:

- `backend/README.md#google-auth-client-id-contract`

### Android

```bash
# APK
flutter build apk --release

# App Bundle (for Play Store)
flutter build appbundle --release
```

### iOS

```bash
flutter build ios --release
```

### Desktop

```bash
flutter build windows --release
flutter build macos --release
flutter build linux --release
```

## First Launch

The app opens on the map. You do not need an account to look at works, galleries and museums.

- **Location** is asked for when you tap the locate button.
- **Camera** is asked for when you open AR.
- **An account** is asked for when you do something that needs one, for example following an artist or adding a work.

## Project Structure

```
lib/
├── config/          # App configuration
├── core/            # Core utilities and initialization
├── l10n/            # Localization (ARB files)
├── models/          # Data models
├── providers/       # State management (ChangeNotifier)
├── screens/         # UI screens
│   ├── desktop/     # Desktop-specific layouts
│   └── ...          # Mobile layouts
├── services/        # Business logic and API clients
├── utils/           # Helper utilities
└── widgets/         # Reusable UI components
```

## Troubleshooting

### Common Issues

**Flutter not found**
```bash
# Verify Flutter installation
flutter doctor
```

**Dependency issues**
```bash
flutter clean
flutter pub get
```

**Web build fails with CSP errors**
See the web deployment helper script for self-hosting Flutter web resources.

**AR features not working**
- Ensure device supports ARCore (Android) or ARKit (iOS)
- Grant camera permissions
- AR is not available on web/desktop

### Getting Help

- Check existing issues in the repository
- Review the feature flags in `AppConfig`
- Run `flutter analyze` to catch code issues

## Next Steps

- [App Screens](SCREENS.md) — Learn about all available screens
- [Features](FEATURES.md) — Deep dive into features
- [Architecture](ARCHITECTURE.md) — Understand the codebase structure
