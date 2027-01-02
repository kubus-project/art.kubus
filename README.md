# art.***kubus***

A map of public art. Find out who made the work you walk past.

[Open Fi de funció](https://app.kubus.site/en/artworks/fa53cf25-60d3-4cc2-9cae-8182b6ed978d) · [Try a map test in Flutter](#try-a-map-test-in-flutter)

<picture>
  <source media="(max-width: 600px)" srcset="docs/screenshots/artwork_mobile.png">
  <img src="docs/screenshots/artwork.png" width="840" alt="The artwork page for Fi de funció by Elisa Capdevila in Barcelona, with the mural photograph, directions and its credit.">
</picture>

Cropped screenshot of Elisa Capdevila’s mural *Fi de funció*. Photograph by Enric, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), via [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:111%20Fi%20de%20funci%C3%B3%2C%20d%27Elisa%20Capdevila%2C%20en%20mem%C3%B2ria%20del%20Teatre%20Talia%2C%20av.%20Paral%C2%B7lel%20102%20%28Barcelona%29.jpg).

## What you can do

- Explore public art, galleries and museums without an account.
- Open a work for its photographs, artist when recorded, and place on the map.
- Find events and exhibitions, then add events to your calendar.
- Follow artists and places, and save works, posts and collections.
- Get directions to a work or place.

[More in Features](docs/FEATURES.md).

<picture>
  <source media="(max-width: 600px)" srcset="docs/screenshots/map_mobile.png">
  <img src="docs/screenshots/map.png" width="840" alt="MapLibre in Flutter shows Ljubljana with isometric markers and the Robba Fountain selected.">
</picture>

## Try a map test in Flutter

MapLibre draws the map in Flutter. Zoom in to see individual places and works as illustrated models. The fountain in Ljubljana’s Mestni trg is a copy. The original is inside the [National Gallery of Slovenia](https://www.ng-slo.si/si/qr/robba-vod).

Cropped map screenshots. The selected Robba Fountain photograph is by Kaktus999, public domain, [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Robbafountain.jpg#Licensing). Other artwork photographs keep their record credits. Map tiles are from [OpenFreeMap](https://openfreemap.org/), © [OpenMapTiles](https://openmaptiles.org/), with data from [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).

How do you keep a road from looking like a river? The [map test](test/map/production_map_styles_test.dart) checks colour rules in both bundled [map styles](assets/map_styles/). It reads the local files and runs without the API.

Use Git, Flutter 3.44.2 and Node.js 22. Start a topic branch from `dev`.

```sh
git clone https://github.com/kubus-project/art.kubus.git
cd art.kubus
git switch -c fix/map-test origin/dev
flutter pub get
flutter gen-l10n
dart format lib/l10n/app_localizations*.dart
node scripts/l10n/locale_guard.mjs --fix
flutter test test/map/production_map_styles_test.dart
```

This repository contains the Flutter client for web, Android and iOS. The API server is private. Leave the `backend/` submodule uninitialised.

For a native run, start an Android emulator or connect a phone, then use `flutter run`. The client uses the public API by default. In a browser on your own computer the API refuses requests for artworks, so for the web version [open the hosted map](https://app.kubus.site/).

## Join in

Pick a [good first issue](https://github.com/kubus-project/art.kubus/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22good%20first%20issue%22) or [ask a question](https://github.com/kubus-project/art.kubus/discussions). If a word sounds wrong in English or Slovenian, tell me the screen, the words you saw and how you would say it.

[Contributing](CONTRIBUTING.md) explains how to send a change to `dev`. [The map guide](docs/map-system.md) shows how Flutter and MapLibre share the work.

## About this version

0.8.10 is in alpha. Optional web3 features use Solana devnet only.

The client is licensed under [MPL 2.0](LICENSE). [Separate terms](docs/licensing.md) apply to branding, photographs, artwork, third-party code and explicitly marked API files.
