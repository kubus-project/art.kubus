# App screens

A short source map for the screens most people reach first. [Features](FEATURES.md) describes what they do.

| Screen | Source |
| --- | --- |
| Map | `lib/screens/map_screen.dart` and `lib/screens/desktop/desktop_map_screen.dart` |
| Artwork | `lib/screens/art/art_detail_screen.dart` and `lib/widgets/artwork_detail/` |
| Home | `lib/screens/home_screen.dart` and `lib/screens/desktop/desktop_home_screen.dart` |
| Community | `lib/screens/community/community_screen.dart` and `lib/screens/desktop/community/desktop_community_screen.dart` |
| Events and exhibitions | `lib/screens/events/event_detail_screen.dart` and `lib/screens/events/exhibition_detail_screen.dart` |
| Saved | `lib/screens/activity/saved_items_screen.dart` |
| Settings | `lib/screens/settings_screen.dart` and `lib/screens/settings/` |
| AR | `lib/screens/art/ar_screen.dart`; the browser explanation is `lib/screens/download_app_screen.dart` |

Phone and desktop screens share providers and services. Some actions depend on account state, role, server response or build features.
