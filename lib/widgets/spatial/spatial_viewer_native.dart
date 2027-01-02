import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../services/kubus_node_service.dart';
import '../../services/spatial_content_proxy.dart';
import '../../services/spatial_device_class.dart';
import '../../services/spatial_web_delivery.dart';
import '../../utils/node_state_presentation.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_account_watch.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_problem_line.dart';
import '../common/kubus_pressable.dart';
import '../home/home_parts.dart';
import '../inline_loading.dart';
import '../kubus_button.dart';
import '../glass_components.dart';
import '../common/kubus_whole_words.dart';

Widget buildSpatialViewer({
  required BuildContext context,
  required SpatialContent content,
  required KubusNodeService nodeService,
  String? posterUrl,
  VoidCallback? onEscape,
  Future<Uint8List> Function()? privateBytes,
  ValueChanged<bool>? onPrivatePreviewResult,
}) =>
    _NativeSpatialViewer(
      content: content,
      nodeService: nodeService,
      posterUrl: posterUrl,
      fullscreen: false,
    );

/// The variant the native viewer opens by itself: the first role of the
/// device-class tier order ([SpatialWebDelivery.defaultRoles], then the
/// archive last) that [content] has in a format the WebView viewer reads.
@visibleForTesting
SpatialVariant? nativePreferredVariant(
  SpatialContent content, {
  required bool constrained,
}) {
  final supported =
      content.variants.where(_isSplatVariant).toList(growable: false);
  final roles = <String>[
    ...SpatialWebDelivery.defaultRoles(constrained: constrained),
    'spatial_archive',
  ];
  for (final role in roles) {
    final match = supported.where((item) => item.role == role).firstOrNull;
    if (match != null) return match;
  }
  return null;
}

bool _isSplatVariant(SpatialVariant variant) {
  final format = variant.format.toLowerCase();
  final mimeType = variant.mimeType.toLowerCase();
  return const {'splat', 'ply', 'spz', 'ksplat', 'sog'}.any(
    (supported) =>
        format == supported ||
        format.endsWith('.$supported') ||
        mimeType.contains(supported),
  );
}

/// Widget tests only: the native viewer without a WebView, in the loaded
/// state ([loaded]) or opened on a given variant ([initialVariant]).
@visibleForTesting
Widget debugNativeSpatialViewer({
  Key? key,
  required SpatialContent content,
  required KubusNodeService nodeService,
  String? posterUrl,
  bool loaded = false,
  bool fullscreen = false,
  SpatialVariant? initialVariant,
  Future<SpatialContentProxy> Function(List<KubusContentCandidate>)?
      proxyStarter,
  SpatialContentProxy? existingProxy,
}) =>
    _NativeSpatialViewer(
      key: key,
      content: content,
      nodeService: nodeService,
      posterUrl: posterUrl,
      fullscreen: fullscreen,
      initialVariant: initialVariant,
      debugLoaded: loaded,
      proxyStarter: proxyStarter,
      debugExistingProxy: existingProxy,
    );

class _NativeSpatialViewer extends StatefulWidget {
  const _NativeSpatialViewer({
    super.key,
    required this.content,
    required this.nodeService,
    this.posterUrl,
    required this.fullscreen,
    this.initialVariant,
    this.debugLoaded = false,
    this.proxyStarter,
    this.debugExistingProxy,
  });
  final SpatialContent content;
  final KubusNodeService nodeService;
  final String? posterUrl;
  final bool fullscreen;

  /// The variant to open instead of choosing one. The fullscreen route is
  /// given the variant the visitor already has on screen, so it neither drops
  /// the quality they chose nor asks for the consent they already gave.
  final SpatialVariant? initialVariant;

  /// Widget tests only: start in the loaded state without a WebView.
  @visibleForTesting
  final bool debugLoaded;

  /// Widget tests only: stands in for [SpatialContentProxy.start].
  @visibleForTesting
  final Future<SpatialContentProxy> Function(List<KubusContentCandidate>)?
      proxyStarter;

  @visibleForTesting
  final SpatialContentProxy? debugExistingProxy;

  @override
  State<_NativeSpatialViewer> createState() => _NativeSpatialViewerState();
}

class _NativeSpatialViewerState extends State<_NativeSpatialViewer> {
  WebViewController? _controller;
  SpatialContentProxy? _proxy;
  String? _error;
  bool _ready = false;
  SpatialVariant? _selectedVariant;

  /// Nothing is loaded yet and the opening variant waits for the visitor.
  bool _awaitingConsent = false;

  bool _confirmingQuality = false;

  /// Counts the loads begun, so only the newest one keeps its proxy.
  int _loadGeneration = 0;
  late final bool _constrained = SpatialDeviceClass.constrained;

  @override
  void initState() {
    super.initState();
    final given = widget.initialVariant;
    if (given != null) {
      unawaited(_initialize(given));
      return;
    }
    final preferred = _preferredVariant();
    if (widget.debugLoaded) {
      _selectedVariant = preferred;
      _ready = true;
      _proxy = widget.debugExistingProxy;
    } else if (preferred != null && _needsConsent(preferred)) {
      _selectedVariant = preferred;
      _awaitingConsent = true;
    } else {
      unawaited(_initialize(preferred));
    }
  }

  List<SpatialVariant> get _supportedVariants =>
      widget.content.variants.where(_isSplatVariant).toList(growable: false);

  /// The archive always waits for the visitor; so does a large optimised model
  /// on a constrained device.
  bool _needsConsent(SpatialVariant variant) =>
      variant.role == 'spatial_archive' ||
      SpatialWebDelivery.needsConfirmation(variant, constrained: _constrained);

  SpatialVariant? _preferredVariant() =>
      nativePreferredVariant(widget.content, constrained: _constrained);

  Future<void> _initialize([SpatialVariant? requested]) async {
    final generation = ++_loadGeneration;
    bool stale() => !mounted || generation != _loadGeneration;
    try {
      final variant = requested ?? _preferredVariant();
      if (variant == null) {
        throw StateError('No viewable spatial variant is available.');
      }
      final previous = _proxy;
      _proxy = null;
      await previous?.close();
      if (stale()) return;
      setState(() {
        _selectedVariant = variant;
        _awaitingConsent = false;
        _error = null;
        _ready = false;
        _controller = null;
      });
      final candidates = await widget.nodeService.resolveContentCandidates(
        'ipfs://${variant.cid}',
        localPath: variant.localPath,
        allowPublic: !widget.content.unpublished,
      );
      if (stale()) return;
      if (candidates.isEmpty) {
        throw StateError('No content route is available.');
      }
      final proxy = await (widget.proxyStarter ?? SpatialContentProxy.start)(
        candidates,
      );
      // A viewer that has gone, or has moved on, never closes this one later.
      if (stale()) {
        await proxy.close();
        return;
      }
      _proxy = proxy;
      late final WebViewController controller;
      controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.transparent)
        ..addJavaScriptChannel(
          'SpatialViewer',
          onMessageReceived: (message) {
            if (!mounted) return;
            if (message.message == 'viewer-ready') {
              unawaited(_loadInto(controller, variant));
            } else if (message.message == 'ready') {
              setState(() => _ready = true);
            } else if (message.message.startsWith('error:')) {
              setState(
                  () => _error = 'This spatial archive could not be loaded.');
            }
          },
        )
        ..loadFlutterAsset('assets/spatial_viewer/index.html');
      setState(() => _controller = controller);
    } catch (error) {
      if (stale()) return;
      setState(() => _error = error.toString());
    }
  }

  /// Hands the page the proxied bytes together with what the web host also
  /// passes: the Spark file type (a raw `.splat` has no magic number) and the
  /// placement (the published manifest's, or the local manifest's for content
  /// not yet published), so a piece the Node placed opens upright here too.
  /// The transform read is best effort and bounded, and never blocks the load
  /// beyond its own timeout.
  Future<void> _loadInto(
    WebViewController controller,
    SpatialVariant variant,
  ) async {
    final proxy = _proxy;
    if (proxy == null) return;
    final plan = SpatialWebDelivery.plan(widget.content, variant);
    final transform =
        await SpatialWebDelivery.resolveTransform(widget.content, plan);
    if (!mounted || !identical(proxy, _proxy)) return;
    final args = <String>[
      _jsString(proxy.uri.toString()),
      jsonEncode(transform),
      jsonEncode(plan.fileType),
    ].join(', ');
    await controller.runJavaScript('window.loadSpatial($args)');
  }

  static String _jsString(String value) =>
      "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";

  @override
  void dispose() {
    unawaited(_proxy?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_awaitingConsent) {
      final waiting = _selectedVariant;
      return DefaultTextStyle.merge(
        style: KubusFamilyType.of(context).body,
        child: _PosterBackdrop(
          poster: widget.posterUrl,
          child: _loadButton(l10n, waiting, () => _initialize(waiting)),
        ),
      );
    }
    if (_error != null) {
      return _PosterBackdrop(
        poster: widget.posterUrl,
        child: ColoredBox(
          color: KubusFamilyColors.of(context).ground,
          child: Padding(
            padding: const EdgeInsets.all(KubusSpace.s21),
            child: KubusProblemLine(
              l10n.commonDidNotLoad,
              retryLabel: l10n.commonRetry,
              onRetry: () => unawaited(_initialize(_selectedVariant)),
            ),
          ),
        ),
      );
    }
    return DefaultTextStyle.merge(
      style: KubusFamilyType.of(context).body,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_controller != null) WebViewWidget(controller: _controller!),
          if (!_ready)
            _PosterBackdrop(
              poster: widget.posterUrl,
              child: const InlineLoading(width: 64, height: 64),
            ),
          if (_ready)
            Positioned(
              top: 12,
              right: 12,
              child: ColoredBox(
                color: KubusFamilyColors.of(context).ground,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ViewerPlateButton(
                      label: l10n.spatialViewerReset,
                      glyph: KubusGlyph.refresh,
                      onPressed: () => _controller?.runJavaScript(
                        'window.resetSpatialView?.()',
                      ),
                    ),
                    if (!widget.fullscreen)
                      _ViewerPlateButton(
                        label: l10n.spatialViewerFullscreen,
                        glyph: KubusGlyph.fullscreen,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                automaticallyImplyLeading: false,
                                backgroundColor:
                                    KubusFamilyColors.of(context).ground,
                                foregroundColor:
                                    KubusFamilyColors.of(context).ink,
                                surfaceTintColor: Colors.transparent,
                                leading: IconButton(
                                  tooltip: l10n.commonBack,
                                  onPressed: () => unawaited(
                                    Navigator.of(context).maybePop(),
                                  ),
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size.square(48),
                                    backgroundColor:
                                        KubusFamilyColors.of(context).ground,
                                    foregroundColor:
                                        KubusFamilyColors.of(context).ink,
                                    shape: const RoundedRectangleBorder(),
                                  ),
                                  icon: KubusIcon(
                                    KubusGlyph.back,
                                    color: KubusFamilyColors.of(context).ink,
                                  ),
                                ),
                                title: Text(l10n.spatialUploadWord),
                              ),
                              body: _NativeSpatialViewer(
                                content: widget.content,
                                nodeService: widget.nodeService,
                                posterUrl: widget.posterUrl,
                                fullscreen: true,
                                initialVariant: _selectedVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (_ready && _supportedVariants.length > 1)
            Positioned(
              left: 12,
              // Over the whole window it stays clear of the system's line.
              bottom: 12 +
                  (widget.fullscreen
                      ? MediaQuery.paddingOf(context).bottom
                      : 0),
              child: MenuAnchor(
                menuChildren: [
                  for (final variant in _supportedVariants)
                    MenuItemButton(
                      onPressed: variant.cid == _selectedVariant?.cid
                          ? null
                          : () => _selectQuality(variant),
                      child: Text(_qualityLabel(l10n, variant.role),
                          style: KubusFamilyType.of(context).body),
                    ),
                ],
                // The model fills the canvas: the word stands on its own plate.
                builder: (context, controller, _) => Material(
                  color: KubusFamilyColors.of(context).ground,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KubusSpace.s13,
                    ),
                    child: HomeLink(
                      _qualityLabel(l10n, _selectedVariant?.role ?? ''),
                      () => controller.isOpen
                          ? controller.close()
                          : controller.open(),
                      start: true,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The opt-in button for a model that is large or of unknown size.
  Widget _loadButton(
    AppLocalizations l10n,
    SpatialVariant? variant,
    Future<void> Function() load,
  ) =>
      KubusButton(
        form: true,
        glyph: KubusGlyph.download,
        onPressed: () => unawaited(load()),
        label: variant?.role == 'spatial_archive'
            ? ((variant?.sizeBytes ?? 0) > 0
                ? l10n.spatialLoadArchiveQualityWithSize(
                    NodeStatePresentation.formatBytes(variant!.sizeBytes))
                : l10n.spatialLoadArchiveQuality)
            : (variant?.sizeBytes ?? 0) > 0
                ? l10n.spatialLoadFullQualityWithSize(
                    NodeStatePresentation.formatBytes(variant!.sizeBytes))
                : l10n.spatialLoadFullQuality,
      );

  /// Picking a quality from the menu follows the web rule: the archive when it
  /// is 50 MiB or larger or of unknown size, and a large optimised model on a
  /// constrained device, are offered with a button while the current variant
  /// stays on screen, so declining costs the visitor nothing.
  void _selectQuality(SpatialVariant variant) {
    if (SpatialWebDelivery.needsConfirmation(variant,
        constrained: _constrained)) {
      unawaited(_confirmQuality(variant));
      return;
    }
    unawaited(_initialize(variant));
  }

  Future<void> _confirmQuality(SpatialVariant variant) async {
    if (_confirmingQuality) return;
    _confirmingQuality = true;
    try {
      final l10n = AppLocalizations.of(context)!;
      final archive = variant.role == 'spatial_archive';
      final confirmed = await showAccountDialog<bool>(
        context: context,
        builder: (dialogContext) => KubusAlertDialog(
          title: KubusWholeWords(
            child: Text(archive
                ? l10n.spatialArchiveConfirmTitle
                : l10n.spatialFullConfirmTitle),
          ),
          content: Text(
            variant.sizeBytes > 0
                ? l10n.spatialArchiveConfirmBody(
                    NodeStatePresentation.formatBytes(variant.sizeBytes))
                : l10n.spatialArchiveConfirmBodyUnknownSize,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              child: Text(l10n.commonContinue),
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) await _initialize(variant);
    } finally {
      _confirmingQuality = false;
    }
  }

  String _qualityLabel(AppLocalizations l10n, String role) => switch (role) {
        'spatial_archive' => l10n.spatialQualityArchive,
        'spatial_preview' => l10n.spatialQualityPreview,
        _ => l10n.spatialQualityMobile,
      };
}

class _ViewerPlateButton extends StatelessWidget {
  const _ViewerPlateButton({
    required this.label,
    required this.glyph,
    required this.onPressed,
  });

  final String label;
  final KubusGlyph glyph;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => KubusPressable(
        label: label,
        tooltip: label,
        onPressed: onPressed,
        child: SizedBox.square(
          dimension: 48,
          child: ColoredBox(
            color: KubusFamilyColors.of(context).ground,
            child: Center(
              child: KubusIcon(
                glyph,
                color: KubusFamilyColors.of(context).ink,
              ),
            ),
          ),
        ),
      );
}

/// The artwork's poster behind a centred [child]: the surface the viewer shows
/// while it loads, while it waits for the visitor, and when nothing can be
/// shown. Without a poster, or when the poster itself fails, it is the plain
/// surface.
class _PosterBackdrop extends StatelessWidget {
  const _PosterBackdrop({required this.child, this.poster});

  final String? poster;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = poster;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url != null && url.isNotEmpty)
            Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          Center(child: child),
        ],
      ),
    );
  }
}
