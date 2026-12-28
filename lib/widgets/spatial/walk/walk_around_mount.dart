import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/artwork.dart';
import '../../../models/kubus_node_models.dart';
import '../../../providers/artwork_provider.dart';
import '../../../services/spatial_web_delivery.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_pressable.dart';
import 'walk_stage.dart';
import 'walk_viewport.dart';

/// The artwork's picture, which can give way to a walk around its 3D scan.
///
/// It adds one ink control to the picture's lower corner when the record holds
/// a variant this device can show, and hosts the stage in the picture's place.
/// The archive section on the same page opens the same stage ([openerFor]).
class WalkAroundHost extends StatefulWidget {
  const WalkAroundHost({
    required this.artwork,
    required this.child,
    this.words = EdgeInsets.zero,
    this.rail = 0,
    this.beside = 0,
    super.key,
  });

  final Artwork artwork;

  /// See [WalkStageFrame.words] and [WalkStageFrame.rail].
  final EdgeInsets words;
  final double rail;

  /// See [WalkStageFrame.beside].
  final double beside;

  /// The picture.
  final Widget child;

  /// Replaces the platform renderer, and counts as a device that can show one.
  @visibleForTesting
  static WalkViewportBuilder? debugViewport;

  @visibleForTesting
  static WalkViewportRequest? debugLastRequest;

  /// The visitor has walked in this visit, so the hint does not come back.
  static bool hasWalked = false;

  @visibleForTesting
  static void debugForgetMovement() => hasWalked = false;

  static final Map<String, List<_WalkAroundHostState>> _hosts =
      <String, List<_WalkAroundHostState>>{};

  /// The renderer for one request of the stage.
  static Widget render(WalkViewportRequest request) {
    debugLastRequest = request;
    return (debugViewport ?? buildWalkViewport)(request);
  }

  /// Whether this device can show any variant of [content].
  static bool canShow(SpatialContent? content) =>
      content != null &&
      (debugViewport != null || walkViewportSupported) &&
      (SpatialWebDelivery.defaultVariant(content) != null ||
          SpatialWebDelivery.archiveVariant(content) != null);

  /// Opens the stage on the artwork's picture, when this page has one that can.
  static VoidCallback? openerFor(String artworkId, SpatialContent? content) {
    final hosts = _hosts[artworkId];
    if (hosts == null || hosts.isEmpty || !canShow(content)) return null;
    return hosts.last.open;
  }

  @override
  State<WalkAroundHost> createState() => _WalkAroundHostState();
}

class _WalkAroundHostState extends State<WalkAroundHost> {
  final FocusNode _control = FocusNode(debugLabel: 'walk-around');
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _register(widget.artwork.id);
  }

  @override
  void didUpdateWidget(covariant WalkAroundHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artwork.id == widget.artwork.id) return;
    _unregister(oldWidget.artwork.id);
    _register(widget.artwork.id);
    _open = false;
  }

  @override
  void dispose() {
    _unregister(widget.artwork.id);
    _control.dispose();
    super.dispose();
  }

  void _register(String id) =>
      WalkAroundHost._hosts.putIfAbsent(id, () => []).add(this);

  void _unregister(String id) {
    final hosts = WalkAroundHost._hosts[id];
    hosts?.remove(this);
    if (hosts != null && hosts.isEmpty) WalkAroundHost._hosts.remove(id);
  }

  void open() {
    if (!mounted) return;
    setState(() => _open = true);
    Scrollable.ensureVisible(
      context,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
    );
  }

  void _close() {
    setState(() => _open = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _control.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final history = context.select<ArtworkProvider, ArtworkSpatialHistory?>(
        (provider) => provider.spatialHistoryFor(widget.artwork.id));
    final current = history?.current;
    final available = WalkAroundHost.canShow(current?.content);
    // A stage whose record left does not come back by itself when it returns.
    if (!available) _open = false;
    final open = _open;
    return WalkStageFrame(
      picture: widget.child,
      words: widget.words,
      rail: widget.rail,
      beside: widget.beside,
      history: open ? history : null,
      title: widget.artwork.title,
      onClose: _close,
      // A later stage took over: close quietly, focus stays with that one.
      onSuperseded: () => setState(() => _open = false),
      control: available && !open
          ? _WalkControl(focusNode: _control, onPressed: this.open)
          : null,
    );
  }
}

/// One square ink block on the picture's lower corner.
class _WalkControl extends StatelessWidget {
  const _WalkControl({required this.focusNode, required this.onPressed});

  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final words = AppLocalizations.of(context)!.walkAroundAction;
    return KubusPressable(
      key: const Key('walk-open'),
      label: words,
      focusNode: focusNode,
      onPressed: onPressed,
      child: ColoredBox(
        color: colors.ink,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KubusIcon(KubusGlyph.ar, size: 24, color: colors.ground),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    words,
                    style: type.control.copyWith(color: colors.ground),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
