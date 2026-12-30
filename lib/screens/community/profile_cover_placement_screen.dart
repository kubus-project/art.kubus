import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../services/account_cache_store.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_check_square.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/common/kubus_square_button.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/profile/profile_cover_placement.dart';
import '../../widgets/profile/profile_opening_geometry.dart';

typedef ProfileCoverPlacementUpload = Future<bool> Function(
  Uint8List bytes,
  String fileName,
  bool Function() routeIsCurrent,
);

Rect _scaled(Rect rect, double scale) => Rect.fromLTWH(
      rect.left * scale,
      rect.top * scale,
      rect.width * scale,
      rect.height * scale,
    );

class ProfileCoverPlacementScreen extends StatefulWidget
    implements KubusIslandAware {
  const ProfileCoverPlacementScreen({
    super.key,
    required this.bytes,
    required this.fileName,
    required this.portraitBuilder,
    required this.onUseCover,
    this.portraitHasPhoto = false,
  });

  final Uint8List bytes;
  final String fileName;
  final Widget Function(double size) portraitBuilder;
  final ProfileCoverPlacementUpload onUseCover;
  final bool portraitHasPhoto;

  @override
  State<ProfileCoverPlacementScreen> createState() =>
      ProfileCoverPlacementScreenState();
}

class ProfileCoverPlacementScreenState
    extends State<ProfileCoverPlacementScreen> {
  late final AccountCacheScope _account;
  final ScrollController _scrollController = ScrollController();
  final FocusNode _phoneFocus = FocusNode(debugLabel: 'Phone cover view');
  final FocusNode _desktopFocus = FocusNode(debugLabel: 'Desktop cover view');

  ProfileCoverImageInfo? _info;
  ProfileCoverPlacement? _placement;
  Object? _loadError;
  String? _useError;
  bool _showSafeArea = false;
  bool _isSubmitting = false;
  int _inspectionAttempts = 0;
  int _submission = 0;
  double _scaleStartZoom = ProfileCoverPlacement.minimumZoom;

  @visibleForTesting
  Offset get debugFocus => _placement?.focus ?? Offset.zero;

  @visibleForTesting
  double get debugZoom => _placement?.zoom ?? 1;

  @visibleForTesting
  Rect get debugPhoneCrop => _cropFor(desktop: false);

  @visibleForTesting
  Rect get debugDesktopCrop => _cropFor(desktop: true);

  @visibleForTesting
  int get debugInspectionAttempts => _inspectionAttempts;

  bool get _hasPlacement => _info != null && _placement != null;

  bool get _canMove => _hasPlacement && !_info!.animated;

  bool get _dirty {
    if (!_hasPlacement) return false;
    final initial = ProfileCoverPlacement.initial(_info!.sourceSize);
    return _placement!.zoom != initial.zoom ||
        _placement!.focus != initial.focus;
  }

  double get _masterRatio {
    final size = _info?.sourceSize;
    if (size == null || size.height == 0) {
      return ProfileOpeningGeometry.widestRatio;
    }
    return ProfileOpeningGeometry.desktop(
      width: ProfileOpeningGeometry.maxPageWidth,
      coverRatio: size.width / size.height,
    ).masterRatio;
  }

  @override
  void initState() {
    super.initState();
    _account = AccountCacheScope.capture();
    unawaited(_inspectSource());
  }

  Future<void> _inspectSource() async {
    _inspectionAttempts++;
    try {
      final info = await ProfileCoverImageProcessor.inspect(
        bytes: widget.bytes,
      );
      if (!mounted || !_account.isCurrent) return;
      setState(() {
        _info = info;
        _placement = ProfileCoverPlacement.initial(info.sourceSize);
      });
    } catch (error) {
      if (!mounted || !_account.isCurrent) return;
      setState(() => _loadError = error);
    }
  }

  void _retryInspection() {
    setState(() => _loadError = null);
    unawaited(_inspectSource());
  }

  ProfileOpeningGeometry _geometry({required bool desktop}) => desktop
      ? ProfileOpeningGeometry.desktop(
          width: ProfileOpeningGeometry.maxPageWidth,
          coverRatio: _masterRatio,
        )
      : ProfileOpeningGeometry.phone(width: 390, coverRatio: _masterRatio);

  Rect _cropFor({required bool desktop}) {
    final source = _info?.sourceSize ?? Size.zero;
    final placement = _placement ??
        const ProfileCoverPlacement(zoom: 1, focus: Offset(0.5, 0.5));
    return _geometry(desktop: desktop).sourceCrop(
      source: source,
      zoom: placement.zoom,
      focus: placement.focus,
    );
  }

  void _move(Offset delta, ProfileOpeningGeometry geometry, double scale) {
    if (!_canMove) return;
    setState(() {
      _placement = _placement!.movedBy(
        delta,
        geometry: geometry,
        source: _info!.sourceSize,
        displayScale: scale,
      );
      _useError = null;
    });
  }

  void _setZoom(double value) {
    if (!_canMove) return;
    setState(() {
      _placement = _placement!.withZoom(value);
      _useError = null;
    });
  }

  void _reset() {
    if (!_hasPlacement) return;
    setState(() {
      _placement = ProfileCoverPlacement.initial(_info!.sourceSize);
      _useError = null;
    });
  }

  Future<void> _useCover() async {
    if (_isSubmitting || !_hasPlacement || !_account.isCurrent) return;
    final attempt = ++_submission;
    setState(() {
      _isSubmitting = true;
      _useError = null;
    });

    bool routeIsCurrent() =>
        mounted &&
        _account.isCurrent &&
        _isSubmitting &&
        attempt == _submission;

    try {
      final result = await ProfileCoverImageProcessor.crop(
        bytes: _info!.animated ? widget.bytes : _info!.previewBytes,
        fileName: widget.fileName,
        sourceSize: _info!.sourceSize,
        placement: _placement!,
        animated: _info!.animated,
      );
      if (!mounted || !routeIsCurrent()) return;
      final saved = await widget.onUseCover(
        result.bytes,
        result.fileName,
        routeIsCurrent,
      );
      if (!mounted || !routeIsCurrent()) return;
      if (saved) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _useError =
            AppLocalizations.of(context)!.profileEditCoverUploadFailedToast);
      }
    } catch (_) {
      if (!mounted || !routeIsCurrent()) return;
      setState(() => _useError =
          AppLocalizations.of(context)!.profileEditCoverUploadFailedToast);
    } finally {
      if (mounted && attempt == _submission) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _phoneFocus.dispose();
    _desktopFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final windowWidth = MediaQuery.sizeOf(context).width;
    final pageWidth =
        math.min(windowWidth, ProfileOpeningGeometry.maxPageWidth).toDouble();
    // KubusPage centres the page; everything here is measured inside it.
    final grid = KubusGrid.forWidth(pageWidth);
    final contentStart = (pageWidth - 40) * 144 / 1400;
    final contentReach = grid.isDesktop
        ? math.max(0, grid.readingX - contentStart).toDouble()
        : 0.0;
    return KubusAccountWatch(
      onChanged: (routeContext, _) => closeKubusRoute(routeContext),
      child: CreatorUnsavedGuard(
        dirty: _dirty,
        busy: _isSubmitting,
        child: KubusPage(
          title: l10n.commonEdit,
          place: KubusPlace.profile,
          onBack: () => Navigator.of(context).maybePop(),
          showBack: grid.isDesktop,
          showTitle: false,
          headTop: windowWidth < KubusIslandMetrics.uprightFrom ? 0 : 34,
          controller: _scrollController,
          contentReach: contentReach,
          slivers: [
            SliverToBoxAdapter(
              child: LayoutBuilder(
                builder: (context, constraints) => _content(
                  context,
                  math.max(0, constraints.maxWidth).toDouble(),
                  desktopLayout: windowWidth >= KubusGrid.desktopFrom,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    double width, {
    required bool desktopLayout,
  }) {
    if (_loadError != null) {
      final l10n = AppLocalizations.of(context)!;
      return Padding(
        padding: EdgeInsets.only(top: desktopLayout ? KubusSpace.s21 : 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!desktopLayout) ...[
              _phoneHeader(context, width, instruct: false),
              const SizedBox(height: KubusSpace.s34),
            ],
            Text(
              l10n.commonDidNotLoad,
              style: KubusFamilyType.of(context).body,
            ),
            const SizedBox(height: KubusSpace.s13),
            KubusSquareButton(
              key: const Key('profile_cover_inspect_retry'),
              label: l10n.commonRetry,
              onPressed: _retryInspection,
            ),
          ],
        ),
      );
    }
    if (!_hasPlacement) {
      return desktopLayout
          ? const SizedBox(height: 69)
          : _phoneHeader(context, width, instruct: false);
    }
    return desktopLayout
        ? _desktopContent(context, width)
        : _phoneContent(context, width);
  }

  Widget _desktopContent(BuildContext context, double width) {
    final l10n = AppLocalizations.of(context)!;
    final phoneWidth =
        math.min(390.0, math.max(254.0, (width - 34) * 0.32)).toDouble();
    final desktopWidth = math
        .min(
          ProfileOpeningGeometry.desktop(
            width: ProfileOpeningGeometry.maxPageWidth,
          ).coverWidth,
          math.max(254.0, width - phoneWidth - 34),
        )
        .toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 150,
              child: KubusSquareTitle(
                title: l10n.commonEdit,
                square: 10,
                maxWidth: 150,
                contentGap: 0,
              ),
            ),
            const SizedBox(width: KubusSpace.s34),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: KubusSpace.s21),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle(context, l10n),
                    const SizedBox(height: KubusSpace.s8),
                    _instruction(context, l10n),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s21),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: desktopWidth,
              child: _viewColumn(
                context,
                desktop: true,
                width: desktopWidth,
                label: l10n.profileCoverPlacementDesktop,
              ),
            ),
            const SizedBox(width: KubusSpace.s34),
            SizedBox(
              width: phoneWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _viewColumn(
                    context,
                    desktop: false,
                    width: phoneWidth,
                    label: l10n.profileCoverPlacementPhone,
                  ),
                  const SizedBox(height: KubusSpace.s13),
                  _adjustments(context),
                  const SizedBox(height: KubusSpace.s13),
                  Text(
                    l10n.profileCoverPlacementSharedHelp,
                    style: KubusFamilyType.of(context).small,
                  ),
                  const SizedBox(height: KubusSpace.s21),
                  _actions(context, width: phoneWidth),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s34),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, AppLocalizations l10n) =>
      Semantics(
        header: true,
        headingLevel: 2,
        child: Text(
          l10n.profileCoverPlacementTitle,
          style: KubusFamilyType.of(context).heading,
        ),
      );

  Widget _instruction(BuildContext context, AppLocalizations l10n) => Text(
        l10n.profileCoverPlacementInstruction,
        style: KubusFamilyType.of(context).body,
      );

  /// Back, the title and what to do. Without a picture there is nothing to
  /// place yet, so [instruct] leaves the instruction out; Back always stays.
  Widget _phoneHeader(
    BuildContext context,
    double width, {
    bool instruct = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final headingRoom = math.max(0.0, width - 195).toDouble();
    final headingMeasure = TextPainter(
      text: TextSpan(
        text: l10n.profileCoverPlacementTitle,
        style: type.heading,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 2,
    )..layout(maxWidth: headingRoom);
    final besideTitle = !headingMeasure.didExceedMaxLines;
    headingMeasure.dispose();
    final title = SizedBox(
      width: 121,
      child: KubusSquareTitle(
        title: l10n.commonEdit,
        square: 8,
        maxWidth: 121,
        contentGap: 0,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: KubusSpace.s8),
              child: KubusBackSquare(
                size: const Size(48, 48),
                onPressed: () => unawaited(Navigator.of(context).maybePop()),
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            title,
            if (besideTitle) ...[
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: KubusSpace.s21),
                  child: _sectionTitle(context, l10n),
                ),
              ),
            ],
          ],
        ),
        if (!besideTitle) ...[
          const SizedBox(height: KubusSpace.s21),
          _sectionTitle(context, l10n),
        ],
        if (instruct) ...[
          const SizedBox(height: KubusSpace.s13),
          _instruction(context, l10n),
        ],
      ],
    );
  }

  Widget _phoneContent(BuildContext context, double width) {
    final l10n = AppLocalizations.of(context)!;
    final phoneWidth = math.min(254.0, width).toDouble();
    final largeText = MediaQuery.textScalerOf(context).scale(17) >= 22;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _phoneHeader(context, width),
        const SizedBox(height: KubusSpace.s21),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(
            width: phoneWidth,
            child: _viewColumn(
              context,
              desktop: false,
              width: phoneWidth,
              label: l10n.profileCoverPlacementPhone,
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        _viewColumn(
          context,
          desktop: true,
          width: width,
          label: l10n.profileCoverPlacementDesktop,
        ),
        const SizedBox(height: KubusSpace.s13),
        _adjustments(context),
        const SizedBox(height: KubusSpace.s13),
        Text(
          l10n.profileCoverPlacementSharedHelp,
          style: KubusFamilyType.of(context).small,
        ),
        const SizedBox(height: KubusSpace.s21),
        _actions(context, width: width, stack: largeText || width < 310),
        const SizedBox(height: KubusSpace.s34),
      ],
    );
  }

  Widget _viewColumn(
    BuildContext context, {
    required bool desktop,
    required double width,
    required String label,
  }) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final glyph = desktop ? KubusGlyph.computer : KubusGlyph.phone;
    final geometry = _geometry(desktop: desktop);
    final scale = width / geometry.coverWidth;
    final keyName =
        desktop ? 'profile_cover_view_desktop' : 'profile_cover_view_phone';
    final key = Key(keyName);
    final focusNode = desktop ? _desktopFocus : _phoneFocus;
    final gestures = _canMove
        ? <Type, GestureRecognizerFactory>{
            _EagerScaleGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                _EagerScaleGestureRecognizer>(
              () => _EagerScaleGestureRecognizer(debugOwner: this),
              (recognizer) {
                recognizer
                  ..onStart = ((_) => _scaleStartZoom = _placement!.zoom)
                  ..onUpdate = (details) {
                    final zoom = _scaleStartZoom * details.scale;
                    if ((zoom - _placement!.zoom).abs() > 0.005) {
                      _setZoom(zoom);
                    }
                    _move(details.focalPointDelta, geometry, scale);
                  };
              },
            ),
          }
        : const <Type, GestureRecognizerFactory>{};
    return Semantics(
      container: true,
      slider: true,
      label: label,
      value: '${((_placement?.zoom ?? 1) * 100).round()}%',
      increasedValue: '${(((_placement?.zoom ?? 1) + 0.05) * 100).round()}%',
      decreasedValue: '${(((_placement?.zoom ?? 1) - 0.05) * 100).round()}%',
      onIncrease: _canMove ? () => _setZoom((_placement!.zoom + 0.05)) : null,
      onDecrease: _canMove ? () => _setZoom((_placement!.zoom - 0.05)) : null,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                KubusIcon(glyph, size: 20, color: colors.ink),
                const SizedBox(width: KubusSpace.s8),
                Flexible(child: Text(label, style: type.rowTitle)),
              ],
            ),
            const SizedBox(height: KubusSpace.s13),
            Focus(
              focusNode: focusNode,
              onKeyEvent: (node, event) => _handleKey(
                event,
                geometry: geometry,
                displayScale: scale,
              ),
              child: Listener(
                key: key,
                onPointerDown: (_) => focusNode.requestFocus(),
                onPointerSignal: (event) {
                  if (!_canMove || event is! PointerScrollEvent) return;
                  final delta = event.scrollDelta.dy;
                  if (delta == 0) return;
                  _setZoom(
                    _placement!.zoom + (delta < 0 ? 0.05 : -0.05),
                  );
                },
                child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: gestures,
                  child: SizedBox(
                    key: Key('${keyName}_surface'),
                    width: geometry.coverWidth * scale,
                    height: (geometry.coverHeight + geometry.plate / 2) * scale,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          top: 0,
                          width: geometry.coverWidth * scale,
                          height: geometry.coverHeight * scale,
                          child: ClipRect(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Positioned.fromRect(
                                  rect: _scaled(
                                    geometry.sourceRect(
                                      source: _info!.sourceSize,
                                      zoom: _placement!.zoom,
                                      focus: _placement!.focus,
                                    ),
                                    scale,
                                  ),
                                  child: Image.memory(
                                    _info!.previewBytes,
                                    fit: BoxFit.fill,
                                    gaplessPlayback: true,
                                    filterQuality: FilterQuality.medium,
                                    excludeFromSemantics: true,
                                    errorBuilder: (_, __, ___) => ColoredBox(
                                      color: colors.photo,
                                    ),
                                  ),
                                ),
                                if (_showSafeArea)
                                  Positioned.fill(
                                    child: CustomPaint(
                                      key: Key('${keyName}_safe_area'),
                                      painter: _DashedSafeAreaPainter(
                                        rect: _scaled(geometry.safeArea, scale),
                                        outerColor:
                                            KubusFamilyColors.light.ground,
                                        innerColor: KubusFamilyColors.light.ink,
                                      ),
                                    ),
                                  ),
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: ExcludeSemantics(
                                      child: _DeadPreviewControls(
                                        desktop: desktop,
                                        scale: scale,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: geometry.plateLeft * scale,
                          top: geometry.plateTop * scale,
                          width: geometry.plate * scale,
                          height: geometry.plate * scale,
                          child: CustomPaint(
                            foregroundPainter:
                                _PlateKeylinePainter(color: colors.ink),
                            child: ColoredBox(
                              color: colors.ground,
                              child: Padding(
                                padding: EdgeInsets.all(
                                  widget.portraitHasPhoto
                                      ? geometry.plate * scale * 8 / 254
                                      : 0,
                                ),
                                child: widget.portraitBuilder(
                                  geometry.plate *
                                      scale *
                                      (widget.portraitHasPhoto
                                          ? 1 - 16 / 254
                                          : 1),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  KeyEventResult _handleKey(
    KeyEvent event, {
    required ProfileOpeningGeometry geometry,
    required double displayScale,
  }) {
    if (!_canMove || (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => const Offset(-8, 0),
      LogicalKeyboardKey.arrowRight => const Offset(8, 0),
      LogicalKeyboardKey.arrowUp => const Offset(0, -8),
      LogicalKeyboardKey.arrowDown => const Offset(0, 8),
      _ => null,
    };
    if (delta == null) return KeyEventResult.ignored;
    _move(delta, geometry, displayScale);
    return KeyEventResult.handled;
  }

  Widget _adjustments(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(17) >= 22;
    final zoom = _placement?.zoom ?? 1;
    final zoomValue = Text('${(zoom * 100).round()}%', style: type.rowTitle);
    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: colors.active,
        inactiveTrackColor: colors.ground,
        thumbColor: colors.active,
        overlayColor: colors.active.withValues(alpha: 0.16),
        trackHeight: 2,
        trackShape: _ProfileCoverSliderTrackShape(colors.ink),
      ),
      child: Slider(
        key: const Key('profile_cover_zoom'),
        value: zoom.clamp(1.0, 3.0).toDouble(),
        min: ProfileCoverPlacement.minimumZoom,
        max: ProfileCoverPlacement.maximumZoom,
        label: '${(zoom * 100).round()}%',
        onChanged: _canMove ? _setZoom : null,
      ),
    );
    void toggleSafeArea() => setState(() => _showSafeArea = !_showSafeArea);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (largeText) ...[
          Text(l10n.profileCoverPlacementZoom, style: type.rowTitle),
          slider,
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: zoomValue,
          ),
        ] else
          Row(
            children: [
              Text(l10n.profileCoverPlacementZoom, style: type.rowTitle),
              const SizedBox(width: KubusSpace.s13),
              Expanded(child: slider),
              const SizedBox(width: KubusSpace.s8),
              zoomValue,
            ],
          ),
        Semantics(
          container: true,
          label: l10n.profileCoverPlacementShowSafeArea,
          checked: _showSafeArea,
          onTap: toggleSafeArea,
          child: InkWell(
            key: const Key('profile_cover_safe_area'),
            excludeFromSemantics: true,
            onTap: toggleSafeArea,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: KubusCheckSquare(
                      key: const Key('profile_cover_safe_area_square'),
                      value: _showSafeArea,
                    ),
                  ),
                  const SizedBox(width: KubusSpace.s8),
                  Flexible(
                    child: Text(
                      l10n.profileCoverPlacementShowSafeArea,
                      style: type.rowTitle.copyWith(color: colors.ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_info!.animated) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.profileCoverPlacementMoving,
            style: type.body,
          ),
        ],
        if (_info!.sourceSize.width < 899) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.profileCoverPlacementSmall,
            style: type.small,
          ),
        ],
        if (_useError != null) ...[
          const SizedBox(height: KubusSpace.s13),
          Semantics(
            liveRegion: true,
            child: Text(_useError!, style: type.body),
          ),
        ],
      ],
    );
  }

  Widget _actions(
    BuildContext context, {
    required double width,
    bool stack = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final largeText = MediaQuery.textScalerOf(context).scale(17) >= 26;
    final reset = KubusSquareButton(
      key: const Key('profile_cover_reset'),
      label: l10n.profileCoverPlacementReset,
      outlined: true,
      onPressed: _isSubmitting ? null : _reset,
    );
    final use = KubusSquareButton(
      key: Key(_useError == null ? 'profile_cover_use' : 'profile_cover_retry'),
      label: _useError == null
          ? l10n.profileCoverPlacementUseCover
          : l10n.commonRetry,
      isLoading: _isSubmitting,
      onPressed: _isSubmitting ? null : _useCover,
    );
    if (stack || largeText || width < 310) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          reset,
          const SizedBox(height: KubusSpace.s8),
          use,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: reset),
        const SizedBox(width: KubusSpace.s13),
        Expanded(child: use),
      ],
    );
  }
}

class _EagerScaleGestureRecognizer extends ScaleGestureRecognizer {
  _EagerScaleGestureRecognizer({super.debugOwner});

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _DeadPreviewControls extends StatelessWidget {
  const _DeadPreviewControls({required this.desktop, required this.scale});

  final bool desktop;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    Widget control(KubusGlyph glyph) => SizedBox(
          width: 48 * scale,
          height: 48 * scale,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 8 * scale,
                top: 8 * scale,
                child: ColoredBox(
                  color: colors.offset,
                  child: SizedBox.square(dimension: 48 * scale),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.ground,
                  border: KubusBorders.outline(colors.ink, width: 1),
                ),
                child: SizedBox.square(
                  dimension: 48 * scale,
                  child: Center(
                    child: KubusIcon(
                      glyph,
                      size: 22 * scale,
                      color: colors.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
    if (!desktop) {
      return Stack(
        children: [
          Positioned(
            left: 21 * scale,
            top: 21 * scale,
            child: control(KubusGlyph.back),
          ),
          Positioned(
            right: 90 * scale,
            top: 21 * scale,
            child: control(KubusGlyph.share),
          ),
          Positioned(
            right: 21 * scale,
            top: 21 * scale,
            child: control(KubusGlyph.more),
          ),
        ],
      );
    }
    final firstGroup = [
      KubusGlyph.map,
      KubusGlyph.ar,
      KubusGlyph.community,
      KubusGlyph.home,
      KubusGlyph.profile,
    ];
    final secondGroup = [
      KubusGlyph.bell,
      KubusGlyph.invite,
      KubusGlyph.save,
      KubusGlyph.settings,
      if (AppConfig.web3Enabled) KubusGlyph.wallet,
    ];
    Widget menuItem(KubusGlyph glyph, {bool selected = false}) {
      final icon = Center(
        child: KubusIcon(
          glyph,
          size: 22 * scale,
          color: selected ? colors.ink : colors.ground,
        ),
      );
      if (!selected) {
        return SizedBox(width: 48 * scale, height: 48 * scale, child: icon);
      }
      return SizedBox(
        width: 48 * scale,
        height: 48 * scale,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 8 * scale,
              top: 8 * scale,
              child: ColoredBox(
                color: colors.offset,
                child: SizedBox.square(dimension: 48 * scale),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.ground,
                border: KubusBorders.outline(colors.ink, width: 1),
              ),
              child: SizedBox.square(dimension: 48 * scale, child: icon),
            ),
          ],
        ),
      );
    }

    Widget menuGroup(
      List<KubusGlyph> glyphs, {
      bool highlightCommunity = false,
    }) =>
        Container(
          color: colors.ink,
          padding: EdgeInsets.all(4 * scale),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final glyph in glyphs)
                menuItem(
                  glyph,
                  selected: highlightCommunity && glyph == KubusGlyph.community,
                ),
            ],
          ),
        );
    return Stack(
      children: [
        Positioned(
          left: 40 * scale,
          top: 40 * scale,
          child: control(KubusGlyph.back),
        ),
        Positioned(
          left: 40 * scale,
          top: 195 * scale,
          child: menuGroup(firstGroup, highlightCommunity: true),
        ),
        Positioned(
          left: 40 * scale,
          top: 464 * scale,
          child: menuGroup(secondGroup),
        ),
      ],
    );
  }
}

class _DashedSafeAreaPainter extends CustomPainter {
  const _DashedSafeAreaPainter({
    required this.rect,
    required this.outerColor,
    required this.innerColor,
  });

  final Rect rect;
  final Color outerColor;
  final Color innerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final innerPaint = Paint()
      ..color = innerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(rect.deflate(2), innerPaint);

    final outerPaint = Paint()
      ..color = outerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    _dash(canvas, outerPaint, rect.topLeft, rect.topRight);
    _dash(canvas, outerPaint, rect.topRight, rect.bottomRight);
    _dash(canvas, outerPaint, rect.bottomRight, rect.bottomLeft);
    _dash(canvas, outerPaint, rect.bottomLeft, rect.topLeft);
  }

  void _dash(Canvas canvas, Paint paint, Offset start, Offset end) {
    final vector = end - start;
    final length = vector.distance;
    if (length == 0) return;
    final direction = vector / length;
    var distance = 0.0;
    while (distance < length) {
      final next = math.min(distance + 7, length).toDouble();
      canvas.drawLine(
        start + direction * distance,
        start + direction * next,
        paint,
      );
      distance += 12;
    }
  }

  @override
  bool shouldRepaint(_DashedSafeAreaPainter oldDelegate) =>
      oldDelegate.rect != rect ||
      oldDelegate.outerColor != outerColor ||
      oldDelegate.innerColor != innerColor;
}

class _PlateKeylinePainter extends CustomPainter {
  const _PlateKeylinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    canvas.drawLine(
        const Offset(0.5, 0.5), Offset(size.width - 0.5, 0.5), paint);
    canvas.drawLine(
      const Offset(0.5, 0.5),
      Offset(0.5, size.height / 2),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - 0.5, 0.5),
      Offset(size.width - 0.5, size.height / 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(_PlateKeylinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ProfileCoverSliderTrackShape extends RoundedRectSliderTrackShape {
  const _ProfileCoverSliderTrackShape(this.outlineColor);

  final Color outlineColor;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
      textDirection: textDirection,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(track, Radius.circular(track.height / 2)),
      Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }
}
