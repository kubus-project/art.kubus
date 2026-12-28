import 'package:flutter/material.dart';

import '../../../models/kubus_node_models.dart';
import '../../../services/kubus_node_service.dart';
import 'walk_viewport_stub.dart'
    if (dart.library.js_interop) 'walk_viewport_web.dart'
    if (dart.library.io) 'walk_viewport_native.dart' as implementation;

/// What the stage asks of the renderer. The stage decides which variant, when
/// to give up and what the visitor sees; a viewport only downloads the bytes,
/// hands them to the bundled viewer page and relays its messages.
class WalkViewportRequest {
  const WalkViewportRequest({
    required this.content,
    required this.variant,
    required this.load,
    required this.keepView,
    required this.look,
    required this.visible,
    required this.interactive,
    required this.commands,
    required this.nodeService,
    required this.onProgress,
    required this.onReady,
    required this.onError,
    required this.onEscape,
    required this.onMoved,
    this.source,
    this.onContextLost,
    this.mayTakeFocus = true,
  });

  /// The browser dropped the WebGL context: nothing on screen is left.
  final ValueChanged<int>? onContextLost;

  /// Whether the arriving scan may take the keyboard: not while the visitor is
  /// somewhere else on the page.
  final bool mayTakeFocus;

  /// Set when the bytes are private: they come from here, with the account's
  /// credential, and not from the public content route.
  final WalkSource? source;

  final SpatialContent content;
  final SpatialVariant variant;

  /// Increases with every load; a viewport reports results with the number it
  /// was asked for.
  final int load;

  /// A finer file for the scan already on screen: the camera stays.
  final bool keepView;
  final WalkLook look;

  /// The scan is ready to take the picture's place.
  final bool visible;

  /// The viewer takes gestures; otherwise they stay with the page.
  final bool interactive;
  final WalkCommands commands;
  final KubusNodeService? nodeService;
  final void Function(int load, int loaded, int total) onProgress;
  final ValueChanged<int> onReady;
  final ValueChanged<int> onError;
  final VoidCallback onEscape;
  final VoidCallback onMoved;
}

/// A private scan's bytes and placement.
@immutable
class WalkSource {
  const WalkSource({
    required this.url,
    required this.headers,
    this.transform,
    this.restore,
  });

  /// Brings an expired session back before a further file is asked for.
  final Future<void> Function()? restore;

  /// The route of one variant.
  final String? Function(SpatialVariant variant) url;

  /// Read at each request, so a changed credential is never held on to.
  final Map<String, String> Function() headers;
  final Map<String, dynamic>? transform;

  /// Https, or the local backend of a development build.
  static bool isSafe(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        (uri.scheme == 'https' ||
            (uri.scheme == 'http' &&
                (uri.host == 'localhost' || uri.host == '127.0.0.1')));
  }
}

/// How the viewer page draws itself: the page's own ground, ink and words.
@immutable
class WalkLook {
  const WalkLook({
    required this.ground,
    required this.ink,
    required this.reducedMotion,
    required this.constrained,
    required this.title,
    required this.left,
    required this.front,
    required this.right,
    this.sideInset = 0,
  });

  final Color ground;
  final Color ink;
  final bool reducedMotion;
  final bool constrained;

  /// The accessible name of the stage.
  final String title;
  final String left, front, right;

  /// The width at the right edge that the controls stand in; the opening view
  /// is fitted clear of it.
  final double sideInset;

  static String hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// The `walk` object of a load command.
  Map<String, Object?> options({required bool keepView}) => <String, Object?>{
        'ground': hex(ground),
        'ink': hex(ink),
        'reducedMotion': reducedMotion,
        'maxPixelRatio': constrained ? 1.25 : 1.5,
        'keepView': keepView,
        'sideInset': sideInset,
        'labels': <String, Object?>{
          'left': left,
          'front': front,
          'right': right,
        },
      };

  /// Everything an open viewer has to be told again when the page changes.
  Map<String, Object?> get themeCommand => <String, Object?>{
        ...options(keepView: true)
          ..remove('keepView')
          ..remove('maxPixelRatio'),
        'type': 'theme',
        'label': title,
      };

  @override
  bool operator ==(Object other) =>
      other is WalkLook &&
      other.ground == ground &&
      other.ink == ink &&
      other.title == title &&
      other.left == left &&
      other.front == front &&
      other.right == right &&
      other.sideInset == sideInset &&
      other.reducedMotion == reducedMotion;

  @override
  int get hashCode => Object.hash(ground, ink, title, reducedMotion, sideInset);
}

/// The stage's way to the loaded page (zoom, start again, keys).
class WalkCommands {
  void Function(Map<String, Object?> command)? send;

  /// Stops the load that is on its way, and keeps what is on screen.
  VoidCallback? cancel;

  void zoom(double factor) =>
      send?.call(<String, Object?>{'type': 'zoom', 'factor': factor});
  void startAgain() => send?.call(<String, Object?>{'type': 'reset'});
  void key(String name) =>
      send?.call(<String, Object?>{'type': 'key', 'key': name});
  void focus() => send?.call(<String, Object?>{'type': 'activate'});
}

typedef WalkViewportBuilder = Widget Function(WalkViewportRequest request);

/// The platform's viewer: a same-origin iframe on the web, a WebView on phones.
Widget buildWalkViewport(WalkViewportRequest request) =>
    implementation.buildWalkViewport(request);

/// Whether this platform can host the viewer page at all.
bool get walkViewportSupported => implementation.walkViewportSupported;
