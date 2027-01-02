# Architecture

This document describes the high-level architecture of the art.kubus Flutter application.

The permanent [Design system](DESIGN_SYSTEM.md) owns visual contracts and the
[Roadmap](ROADMAP.md) owns product priorities. Detailed renderer/marker/media
ownership is in [Map system](map-system.md), rather than duplicated in agent entry
points. Source implementations and active security/data contracts must be checked
before changing a boundary; historical diagrams are not deployment proof.

## Identity, routing and system boundaries

Profiles can carry a backend account `userId` and an optional wallet address.
`ProfileProvider` restores account identity independently of the wallet; do not
assume a wallet identifier is the universal account principal. Preserve each API's
actual identifier contract and permission checks. Wallet signing/attribution and
account authentication are distinct. Artwork authorship is distinct from uploader,
contributor/owner and provenance credit.

`ShellRoutes` and the initializer own named app entry and hydrated startup. Existing
Navigator routes and desktop shell-local history own in-app return navigation;
avoid an additional competing stack. Deep-link/refresh entry must hydrate auth and
providers before protected data access. Degraded startup retains public discovery.
Do not trust query parameters as capability or identity inputs. Public URL/renderer
ownership remains in [public entry](APP_NATIVE_PUBLIC_ENTRY.md) and
[SEO contracts](seo-public-pages.md).
On a first search visit the public record stays readable until the visitor acts, with
space reserved for loading feedback. An installed app or an existing app session can
start automatically.

The hosted backend owns PostgreSQL publication/account data and API authorization.
Public mutations use `publicSyncService` according to `ORBITDB_SYNC_MODE`; database
changes update both schema snapshots. IPFS/OrbitDB and optional kubus Node availability
do not make private drafts, messages or account material part of the public archive.
`node.kubus.site` visitor analytics and `kubus-node` fleet telemetry are separate.

## Account closure status

Account settings prepare a status-only capability through `BackendApiService`
before requesting closure. `AuthCredentialStore` stores that receipt separately
from login authority: native storage uses the existing secure-store plugin and
verifies the write; browsers retain it only in memory. A failed receipt write
prevents closure. Closure requests capture the current account session and do
not reauthenticate as a different account while a request is in flight.

The public `/account-closure` screen uses the receipt bearer, never normal login,
to read the server-confirmed state. It is reachable from welcome after logout,
and both settings layouts open it after closure. Users can explicitly copy or
paste their private receipt for browser reload recovery. Receipts never appear
in route URLs or preferences. Completion means managed-system completion;
lawful retention and independent-copy limitations remain visible. Native
secure-store/device and deployed browser behavior require separate acceptance.

## Credentials and private attachments

`AuthCredentialStore` is the one persistence path for sign-in credentials, used by
`BackendApiService`. Native builds keep them in the platform secure store and move
older preference sessions there; new tokens are never copied into
SharedPreferences, and a secure-store error does not fall back to a preference. A
browser keeps the bearer in the memory of the tab and writes no token to web
storage. After a reload the app asks the backend for the session again through an
HttpOnly cookie (`/api/auth/browser-session`,
`lib/services/backend_api_service_browser_session.dart`) where the server offers
it and the sign-in allows it; otherwise the person signs in again. Logout clears
memory at once, writes a non-secret revocation marker and removes the stored keys.

Private message attachments go through `fetchPrivateMessageAttachment`: only the
configured backend origin and the exact attachment path, the bearer in a header,
no redirects, and the bytes are dropped if the session changed during the
download. They never pass through public image proxies or a token in a URL.

## Consent for optional measurement

`OptionalAnalyticsConsent` is the only permission authority. A missing, corrupt,
legacy or unreadable choice grants nothing, and a build flag makes measurement
available but never grants it. A grant counts after it has been stored; a
withdrawal applies immediately. In a browser the app's choice is tied to the
family consent cookie it was made under, and accepting on a website does not grant
app measurement; the app never writes that cookie. Do Not Track and Global Privacy
Control turn optional measurement off.

When optional measurement is available and no choice is recorded, a non-modal prompt
offers Accept and Decline equally. The page stays usable, and Settings keeps the choice
editable.

No optional event is built without permission. The stored queue is bound to the
account and the consent receipt, keeps at most 500 events for 24 hours, and is
discarded on withdrawal or account change. Permission is checked again before
each send. Security and operational logging is a separate path.

## Deployment and public fallback invariants

The production client uses the Oracle API at `https://api.kubus.site` as its sole
backend origin. When that API is unavailable, the app may serve eligible public data
from the DNSLink/IPFS snapshot in read-only mode; writes remain unavailable or queued
for replay to the same API. The stable snapshot pointer
`ipns://public.kubus.site/public-index.json` is DNSLink-backed: the writable backend
updates `_dnslink.public.kubus.site`, and gateways resolve it through
`/ipns/public.kubus.site/...`. Do not reintroduce retired `cloudflare-ipfs.com` URLs.

`GET /health/ready` is process/container health; `GET /health/writable` is writable-role
health. The recorded Oracle HTTPS boundary uses reverse-proxy Cloudflare Origin CA.
HA images bake PostgreSQL and nginx config; the `artkubus-nginx-ssl` volume holds the
Oracle secret. Preserve these constraints unless a separately reviewed deployment
change updates the actual infrastructure. Never print secrets or infer server health
from frontend CI.

## Retained fallback and hardening constraints

Preserve `CollectiblesProvider`/`CollectiblesStorage` local galleries and marketplace
data, institution/event provider storage and `BlockListService` local state. Cached
fallbacks are not proof that every media asset works offline. Shared storage/provider
ownership avoids a second persistence path.

Keep map web-style asset normalization and production fallback, tutorial pointer
blocking, pre-login reauth/app-lock suppression, and configured PIN/biometric gates.
Polling/timers are visibility/feature-gated. Backend hardening concerns retained from
the agent audit include consistent marker ownership identifiers, shared TTL auth
challenges for multi-instance deployment, OrbitDB write schema/size/rate limits,
safe upload identifiers/static retrieval and alerting on repeated invalid socket joins
or challenge bursts. These are a watchlist to revalidate against source and the
[security policy](../SECURITY.md), not claims that every fix has shipped.

---

## Overview

art.kubus is a cross-platform Flutter application with:

- **Mobile** (Android/iOS) — AR on supported devices with camera access
- **Desktop** (Windows/macOS/Linux) — Adapted layouts
- **Web** — Browser-based; the AR destination shows `DownloadAppScreen` with release and return actions

The app follows a **provider-first** architecture with clear separation between UI, state management, and business logic.

This document covers the inside of the client.

---

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                         UI Layer                            │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────┐  │
│  │   Screens   │  │   Widgets   │  │  Desktop Screens    │  │
│  │ (mobile)    │  │ (shared)    │  │  (desktop layouts)  │  │
│  └──────┬──────┘  └──────┬──────┘  └──────────┬──────────┘  │
└─────────┼────────────────┼─────────────────────┼────────────┘
          │                │                     │
          ▼                ▼                     ▼
┌─────────────────────────────────────────────────────────────┐
│                    State Management                         │
│  ┌─────────────────────────────────────────────────────┐    │
│  │               Providers (ChangeNotifier)            │    │
│  │  ProfileProvider, MapDeepLinkProvider, etc.         │    │
│  └────────────────────────┬────────────────────────────┘    │
└───────────────────────────┼─────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                    Business Logic                           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐   │
│  │   Services   │  │   Helpers    │  │     Utilities    │   │
│  │ (API, AR,    │  │ (resolution, │  │  (formatting,    │   │
│  │  storage)    │  │  media)      │  │   colors)        │   │
│  └──────┬───────┘  └──────────────┘  └──────────────────┘   │
└─────────┼───────────────────────────────────────────────────┘
          │
          ▼
┌─────────────────────────────────────────────────────────────┐
│                    Data Layer                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐   │
│  │    Models    │  │  Storage     │  │   Backend API    │   │
│  │ (Artwork,    │  │ (local       │  │   (REST/WS)      │   │
│  │  User, etc.) │  │  persistence)│  │                  │   │
│  └──────────────┘  └──────────────┘  └──────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

---

## Project Structure

```
lib/
├── config/              # App configuration and feature flags
│   └── config.dart      # Central configuration (AppConfig)
│
├── core/                # Core initialization
│   └── app_initializer.dart  # Boot sequence
│
├── l10n/                # Localization
│   ├── app_en.arb       # English strings
│   └── app_sl.arb       # Slovenian strings
│
├── models/              # Data models
│   ├── artwork.dart
│   ├── user.dart
│   ├── art_marker.dart
│   └── ...
│
├── providers/           # State management
│   ├── profile_provider.dart
│   ├── wallet_provider.dart
│   ├── map_deep_link_provider.dart
│   └── ...
│
├── screens/             # UI screens
│   ├── home_screen.dart
│   ├── map_screen.dart
│   ├── desktop/         # Desktop-specific layouts
│   ├── community/       # Community screens
│   ├── web3/            # Web3 screens
│   └── ...
│
├── services/            # Business logic
│   ├── backend_api_service.dart  # HTTP client
│   ├── ar_service.dart           # AR features
│   ├── solana_wallet_service.dart # Blockchain
│   └── ...
│
├── utils/               # Utilities
│   ├── media_url_resolver.dart
│   ├── category_accent_color.dart
│   └── ...
│
├── widgets/             # Reusable components
│   ├── avatar_widget.dart
│   ├── empty_state_card.dart
│   └── ...
│
└── main.dart            # Entry point
```

---

## Boot Sequence

`main.dart` creates the providers. `AppInitializer` loads the session, initializes the
core providers and resolves the entry before choosing a route:

- A public deep link is preserved and opens its record.
- A link that needs an account opens sign-in.
- Anonymous visits default to public discovery.
- `OnboardingFlowScreen` opens for explicit entry or a required account step.

`AppBootstrapService` warms providers and cached data without holding back the first
screen.

### Key Files

- `lib/main.dart` — Provider tree creation
- `lib/core/app_initializer.dart` — Boot logic and routing
- `lib/services/app_bootstrap_service.dart` — Data warmup

---

## State Management

The app uses **Provider** with `ChangeNotifier` for state management.

### Provider Rules

1. **Creation in main.dart** — All providers are created in the MultiProvider
2. **Idempotent initialization** — `initialize()` is safe to call multiple times
3. **No widget-level init** — Providers are never initialized in `initState` or constructors
4. **Cross-provider bindings** — Use `ChangeNotifierProxyProvider` for dependencies

### Example Provider Pattern

Reuse the existing provider pattern rather than copy a schematic initializer.
Repeated binding to the same dependency is a no-op; replacing a dependency removes
the old listener before adding the new one. Dispose owned listeners/resources.
Initialization must handle in-flight calls and failures according to the provider's
actual retry contract, rather than permanently marking a failed load initialized.

### Core Providers

| Provider | Purpose |
|----------|---------|
| `ProfileProvider` | Current user profile and preferences |
| `WalletProvider` | Wallet state and balance |
| `Web3Provider` | Wallet identity, transaction capability, balance and network; `AppConfig.allowsDestination` decides destination visibility |
| `KubusMapController` | Map camera, selection and renderer lifecycle (controller, not a provider) |
| `MapDeepLinkProvider` | Queues map targets for the map controller |
| `CommunityHubProvider` | Social feed and posts |
| `ChatProvider` | Messaging |
| `NotificationProvider` | Push and in-app notifications |
| `ThemeProvider` | App theming |
| `ConfigProvider` | Runtime configuration |
| `PresenceProvider` | User online status |
| `StatsProvider` | Analytics data |

---

## Networking

### HTTP Client

Requests to the hosted app API go through `BackendApiService`:

```dart
// In services/providers
final api = BackendApiService();
final artworks = await api.getArtworks();
```

**Never** use `package:http` directly in screens or widgets. A paired Node is a
separate server: `KubusNodeService` talks to it with its own client.

### WebSocket

Real-time features use `SocketService`:

- Presence updates
- Chat messages
- Notifications
- Feed updates

### Backend Integration

- Base URL configured in `AppConfig`
- Auth session loaded through `BackendApiService.ensureAuthLoaded()` and the
  centralized startup/authentication flow; do not assume a wallet connection is a session
- Feature flags gate backend calls

---

## Media & Storage

### URL Resolution

Never hardcode IPFS gateways. Use resolution helpers:

| Use Case | Helper |
|----------|--------|
| General media | `MediaUrlResolver.resolve(url)` |
| Artwork covers | `ArtworkMediaResolver.resolveCover(...)` |
| User avatars | `AvatarWidget` with the authored image and a stable subject ID; see [Profile composition](DESIGN_SYSTEM.md#profile-composition) |
| Low-level | `StorageConfig.resolveUrl(url)` |

### Local Storage

- **SharedPreferences** — User preferences, flags
- **CollectiblesStorage** — internal digital-edition cache
- **InstitutionStorage** — Institution data

---

## Platform Adaptation

Choose the layout from the available space. Share providers, services, data models,
state, permissions and features across widths. Reuse an adaptive screen where possible,
as Home and Settings do. Some destinations have a dedicated desktop layout in
`lib/screens/desktop/`, such as Map.

---

## Feature Flags

Features are gated using `AppConfig`:

```dart
if (AppConfig.isFeatureEnabled('presence')) {
  // Show presence indicator
}
```

### Build-time Flags

```bash
flutter build web --dart-define=ANALYTICS_APP_ENABLED=true
```

### Runtime Flags

Stored in SharedPreferences and `ConfigProvider`.

---

## Localization

The app uses ARB-based localization:

```
lib/l10n/
├── app_en.arb    # English (source)
└── app_sl.arb    # Slovenian
```

### Usage

```dart
import 'package:art_kubus/l10n/app_localizations.dart';

Text(AppLocalizations.of(context)!.commonBack)
```

Follow [Coding expectations](../CONTRIBUTING.md#8-coding-expectations) when adding strings.

---

## Theming

### Theme Provider

`ThemeProvider` manages:
- Light/dark mode
- Accent color customization
- System theme following

Follow [Color and themes](DESIGN_SYSTEM.md#color-and-themes) for family surfaces and
controls. For badge series use `KubusBadgePalette.series`; rarity determines the plinth.

---

## Testing

### Unit Tests

```bash
flutter test
```

### Test Structure

```
test/
├── models/           # Model tests
├── providers/        # Provider tests
├── services/         # Service tests
└── widgets/          # Widget tests
```

---

## Error Handling

### BuildContext Safety

Never use `BuildContext` after `await` without guards:

```dart
// ❌ Bad
await someAsyncOperation();
Navigator.of(context).pop(); // Context may be invalid

// ✅ Good
final navigator = Navigator.of(context);
await someAsyncOperation();
if (!mounted) return;
navigator.pop();
```

### API Errors

Follow the service's actual typed result/exception and fallback contract. Providers
retain usable cached state and expose a localized error/retry state; a failed API
call must not become fake success or erase valid content. Log useful diagnostics
only under the established debug guards. Authorization failures are not permission
to request private data from a public fallback.

---

## Security

### Sensitive Data

- No secrets in code
- API keys in environment
- Wallet mnemonics encrypted locally
- Biometric protection for sensitive actions

### Network

- HTTPS only for API calls
- Token-based authentication
- CSRF protection where applicable

---

## Performance

### Optimization Strategies

- Lazy loading of providers
- Image caching
- Map tile caching
- Debounced API calls
- Pagination for lists

### Memory Management

- Dispose providers properly
- Clear caches on logout
- Limit cached items
