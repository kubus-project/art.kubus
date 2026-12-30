import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/config.dart';
import 'map_world_style.dart';

class MapStyleService {
  MapStyleService._();

  static const Duration styleLoadTimeout = Duration(seconds: 8);

  /// Dev-only fallback style (public demo tiles; do not rely on this for prod).
  static const String devFallbackStyleUrl =
      'https://demotiles.maplibre.org/style.json';

  /// Production-safe fallback styles bundled with the app.
  static const String bundledLightStyleAsset =
      'assets/map_styles/kubus_light.json';
  static const String bundledDarkStyleAsset =
      'assets/map_styles/kubus_dark.json';

  static bool get devFallbackEnabled =>
      AppConfig.isDevelopment && kDebugMode && !kIsWeb;

  static String primaryStyleRef({required bool isDarkMode}) {
    return isDarkMode
        ? AppConfig.mapStyleDarkAsset
        : AppConfig.mapStyleLightAsset;
  }

  static String fallbackStyleRef({required bool isDarkMode}) {
    return isDarkMode ? bundledDarkStyleAsset : bundledLightStyleAsset;
  }

  /// Resolves a map style reference into a `styleString` compatible with `maplibre_gl`.
  ///
  /// Supported inputs:
  /// - `http(s)://...` URLs
  /// - Raw style JSON (`{...}` / `[...]`)
  /// - Asset paths (e.g. `assets/map_styles/kubus_light.json`)
  /// - Local file paths (absolute paths)
  ///
  /// Notes:
  /// - On **web** we return the plain Flutter *asset key* (a single `assets/`
  ///   segment), NOT a pre-resolved `assets/assets/...` HTTP path. Since
  ///   `maplibre_gl_web` 0.26.2 the web plugin resolves style strings that
  ///   start with `assets/` through `rootBundle` itself, and Flutter's web
  ///   engine adds the served `assets/` directory on top. See
  ///   [_toWebAssetKey] for the full explanation.
  /// - On **native**, prefer passing asset/file paths. Raw JSON is only
  ///   supported on Android in `maplibre_gl`.
  static Future<String> resolveStyleString(
    String styleRef, {
    bool globe = false,
    bool isDarkMode = false,
    required String groundColorHex,
  }) {
    final trimmed = styleRef.trimLeft();
    if (trimmed.isEmpty) return Future<String>.value(styleRef);

    if (globe && kIsWeb) {
      // Globe is a style-level property (the plugin has no projection API), so
      // the bundled style is loaded and stamped here. Remote style URLs are
      // left untouched: they keep whatever projection their owner defined.
      if (trimmed.startsWith('{')) {
        return Future<String>.value(
          withGlobeProjection(
            styleRef,
            isDarkMode: isDarkMode,
            groundColorHex: groundColorHex,
          ),
        );
      }
      final lower = trimmed.toLowerCase();
      final isRemote = lower.startsWith('http://') ||
          lower.startsWith('https://') ||
          lower.startsWith('mapbox://') ||
          lower.startsWith('file://');
      if (!isRemote && !trimmed.startsWith('[')) {
        return rootBundle
            .loadString(_toWebAssetKey(trimmed), cache: false)
            .then(
              (styleJson) => withGlobeProjection(
                styleJson,
                isDarkMode: isDarkMode,
                groundColorHex: groundColorHex,
              ),
            );
      }
    }

    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      // Raw JSON styles are only supported on Android by `maplibre_gl`.
      // Keep as-is so Android continues to work; other platforms should pass a
      // URL/asset/file style reference instead.
      if (kDebugMode && defaultTargetPlatform != TargetPlatform.android) {
        AppConfig.debugPrint(
          'MapStyleService: raw JSON styleString is not supported on '
          '${defaultTargetPlatform.name}; prefer an asset path or URL.',
        );
      }
      return Future<String>.value(styleRef);
    }

    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('mapbox://') ||
        lower.startsWith('file://')) {
      return Future<String>.value(styleRef);
    }

    if (kIsWeb) {
      return Future<String>.value(_toWebAssetKey(trimmed));
    }

    // Native platforms: pass asset path or file path directly.
    // This is the most compatible option across Android/iOS/desktop.
    return Future<String>.value(trimmed);
  }

  /// Normalizes a bundled-style reference into a plain Flutter **asset key**
  /// with exactly one leading `assets/` segment.
  ///
  /// Why this must NOT pre-apply the web `assets/` prefix
  /// ----------------------------------------------------
  /// Flutter web serves bundled assets from `<base href>assets/<assetKey>`, so
  /// the asset declared in `pubspec.yaml` as `assets/map_styles/kubus_light.json`
  /// is fetched over HTTP from `/assets/assets/map_styles/kubus_light.json`.
  ///
  /// This used to return that doubled HTTP path, because `maplibre_gl_web`
  /// handed the `styleString` straight to MapLibre GL JS, which fetched it as a
  /// plain URL. As of `maplibre_gl_web` 0.26.2 that is no longer true: its
  /// `_sanitizeStyleObject` intercepts any style string starting with `assets/`
  /// and loads it through `rootBundle.loadString(styleString)` instead (so that
  /// styles keep working under a non-root `<base href>`). Flutter's web engine
  /// then resolves that asset *key* to `<base href>assets/<key>`.
  ///
  /// Passing the already-doubled path therefore produced a third prefix:
  /// `rootBundle.loadString('assets/assets/map_styles/kubus_light.json')`
  ///   -> GET `/assets/assets/assets/map_styles/kubus_light.json` -> 404,
  /// which left the map as a permanently blank canvas.
  ///
  /// The plugin now expects the same value web and native do: the asset key.
  static String _toWebAssetKey(String styleRef) {
    var normalized = styleRef.trim();
    if (normalized.isEmpty) return normalized;

    normalized = normalized.replaceAll('\\', '/');
    if (normalized.startsWith('./')) {
      normalized = normalized.substring(2);
    }
    while (normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }

    // Collapse any historically/accidentally doubled `assets/` prefixes (e.g. a
    // stale `--dart-define=MAP_STYLE_LIGHT_ASSET=assets/assets/...`) back to the
    // single-segment asset key the plugin and `rootBundle` expect.
    while (normalized.startsWith('assets/assets/')) {
      normalized = normalized.substring('assets/'.length);
    }

    // Every bundled style asset lives under `assets/` in `pubspec.yaml`, and the
    // plugin only routes strings starting with `assets/` through `rootBundle`.
    if (!normalized.startsWith('assets/')) {
      normalized = 'assets/$normalized';
    }

    return normalized;
  }

  /// Stamps `projection: globe` onto a style document.
  ///
  /// A style that already declares a projection is left as its owner wrote it,
  /// and anything that is not a JSON object is returned unchanged, so a bad
  /// document still fails in MapLibre with its own error rather than here.
  static String withGlobeProjection(
    String styleJson, {
    required bool isDarkMode,
    required String groundColorHex,
  }) {
    try {
      final decoded = jsonDecode(styleJson);
      if (decoded is! Map<String, dynamic>) return styleJson;
      if (decoded.containsKey('projection')) return styleJson;
      decoded['projection'] = const <String, Object>{'type': 'globe'};
      final layers = decoded['layers'];
      String? background;
      if (layers is List) {
        for (final layer in layers.whereType<Map>()) {
          if (layer['type'] != 'background') continue;
          // A background layer may omit `paint` or `background-color` and rely
          // on the MapLibre default, which is black.
          final paint = layer['paint'];
          background =
              (paint is Map ? paint['background-color']?.toString() : null) ??
                  '#000000';
          break;
        }
      }
      final hex = background?.replaceFirst('#', '');
      final value = hex?.length == 6 ? int.tryParse(hex!, radix: 16) : null;
      final dark = value != null &&
          (((value >> 16) & 255) + ((value >> 8) & 255) + (value & 255)) < 384;
      final ground = dark ? '#000000' : '#ffffff';
      final themeGroundHex = groundColorHex;
      if (layers is List) {
        for (final layer in layers.whereType<Map>()) {
          if (layer['type'] != 'background') continue;
          final paint = layer['paint'];
          if (paint is Map) {
            paint['background-color'] = ground;
          } else {
            layer['paint'] = <String, Object>{'background-color': ground};
          }
        }
      }
      applyMapWorldStyle(
        decoded,
        dark: dark,
        groundColorHex: themeGroundHex,
      );
      // The globe's sky otherwise paints over the page ground. Keep the
      // existing world layers and solar treatment, and match the current theme.
      decoded['sky'] = <String, Object>{
        'sky-color': themeGroundHex,
        'horizon-color': themeGroundHex,
        'fog-color': themeGroundHex,
        'sky-horizon-blend': 0,
        'horizon-fog-blend': 0,
        'atmosphere-blend': 0,
      };
      return jsonEncode(decoded);
    } on FormatException {
      return styleJson;
    }
  }

  @visibleForTesting
  static String normalizeWebAssetKeyForTest(String styleRef) {
    return _toWebAssetKey(styleRef);
  }
}
