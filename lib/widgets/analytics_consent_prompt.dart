import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../l10n/app_localizations.dart';
import '../services/telemetry/optional_analytics_consent.dart';
import '../services/telemetry/telemetry_service.dart';
import '../utils/kubus_family_tokens.dart';
import 'common/kubus_offset_block.dart';
import 'map_overlay_blocker.dart';
import 'navigation/kubus_island.dart';

/// Shares whether the consent question is covering the current page.
class AnalyticsConsentQuestionShown extends InheritedWidget {
  const AnalyticsConsentQuestionShown({
    super.key,
    required this.showing,
    this.reservedHeight = 0,
    required super.child,
  });

  final bool showing;
  final double reservedHeight;

  static bool isShowing(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AnalyticsConsentQuestionShown>()
          ?.showing ??
      false;

  static double reservedHeightOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AnalyticsConsentQuestionShown>()
          ?.reservedHeight ??
      0;

  @override
  bool updateShouldNotify(AnalyticsConsentQuestionShown oldWidget) =>
      showing != oldWidget.showing ||
      reservedHeight != oldWidget.reservedHeight;
}

/// Asks for the optional analytics choice when none is recorded.
///
/// Since 2026-11-05 optional app analytics is an explicit, persisted opt-in
/// ([OptionalAnalyticsConsent]), but nothing ever asked: the only way to opt in
/// was a Settings toggle, so app telemetry (sessions, retention, campaign and
/// activation funnels) stopped for practically everyone. This is that question.
///
/// - Shown only while there is no recorded choice for this device and family
///   consent context, and only when optional collection could take effect
///   (build flag on, no DNT/GPC, no failed privacy cleanup).
/// - Accept and Decline are equal, nothing is preselected, and both are stored
///   through [OptionalAnalyticsConsent.setGranted], the single authority: a
///   recorded Decline is never asked again, and a write that fails leaves the
///   question open rather than granting anything.
/// - Non-modal: no barrier, the map and every route stay usable underneath.
///   Ignoring it is the same as declining (nothing is collected).
/// - It steps aside while a dialog or bottom sheet is open ([cover]), and on a
///   phone also while the introduction or sign-in is on show ([entryPage]): there
///   it would lie over the very button the person came for.
class AnalyticsConsentHost extends StatefulWidget {
  const AnalyticsConsentHost({
    super.key,
    required this.child,
    this.consent,
    this.collectionPossible,
    this.cover,
    this.entryPage,
  });

  final Widget child;

  /// True while a dialog or bottom sheet is open.
  final ValueListenable<bool>? cover;

  /// True while a page for getting in is on top.
  final ValueListenable<bool>? entryPage;

  /// Test seams. Production uses the shared instances.
  final OptionalAnalyticsConsent? consent;
  final bool Function()? collectionPossible;

  @override
  State<AnalyticsConsentHost> createState() => _AnalyticsConsentHostState();
}

class _AnalyticsConsentHostState extends State<AnalyticsConsentHost> {
  late final OptionalAnalyticsConsent _consent =
      widget.consent ?? OptionalAnalyticsConsent.instance;
  bool _saving = false;
  double _reservedHeight = 0;

  bool get _collectionPossible => (widget.collectionPossible ??
      () => TelemetryService().optionalCollectionPossible)();

  @override
  void initState() {
    super.initState();
    _consent.addListener(_changed);
    widget.cover?.addListener(_changed);
    widget.entryPage?.addListener(_changed);
    // The durable choice resolves asynchronously and a "nothing stored" result
    // changes no value (so it notifies nobody): read it here explicitly.
    unawaited(_consent.refresh().then((_) => _changed()));
  }

  @override
  void didUpdateWidget(AnalyticsConsentHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cover != widget.cover) {
      oldWidget.cover?.removeListener(_changed);
      widget.cover?.addListener(_changed);
    }
    if (oldWidget.entryPage != widget.entryPage) {
      oldWidget.entryPage?.removeListener(_changed);
      widget.entryPage?.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _consent.removeListener(_changed);
    widget.cover?.removeListener(_changed);
    widget.entryPage?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _choose(bool granted) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _consent.setGranted(granted);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A dialog or sheet has its buttons at the foot: the question waits.
    final phone = (MediaQuery.maybeSizeOf(context)?.width ?? 0) <
        KubusIslandMetrics.uprightFrom;
    final gettingIn = phone && (widget.entryPage?.value ?? false);
    final visible = _consent.needsChoice &&
        !gettingIn &&
        _collectionPossible &&
        !(widget.cover?.value ?? false);
    return AnalyticsConsentQuestionShown(
      showing: visible,
      reservedHeight: visible ? _reservedHeight : 0,
      child: Stack(
        children: [
          widget.child,
          if (visible)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                bottom: false,
                child: _AnalyticsConsentCard(
                  saving: _saving,
                  onAccept: () => unawaited(_choose(true)),
                  onDecline: () => unawaited(_choose(false)),
                  onSize: (height) {
                    if (!mounted || (_reservedHeight - height).abs() < 0.5) {
                      return;
                    }
                    setState(() => _reservedHeight = height);
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AnalyticsConsentCard extends StatelessWidget {
  const _AnalyticsConsentCard({
    required this.saving,
    required this.onAccept,
    required this.onDecline,
    required this.onSize,
  });

  final bool saving;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final ValueChanged<double> onSize;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return const SizedBox.shrink();
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final media = MediaQuery.of(context);
    final width = media.size.width;
    // Below this the island lies along the foot: stand above it.
    final upright = width >= KubusIslandMetrics.uprightFrom;
    final bottomInset = upright
        ? KubusSpace.s21 + media.viewPadding.bottom
        : KubusIslandMetrics.slot(context);
    final left = width < KubusGrid.tabletFrom
        ? KubusSpace.s21
        : KubusGrid.outside(width) + KubusGrid.forWidth(width).readingX;
    final depth = KubusOffsetBlock.depthOf(context);
    final stacked = media.textScaler.scale(10) > 13;
    // Accept and Decline look the same: neither is the suggested one.
    final style = OutlinedButton.styleFrom(
      foregroundColor: colors.ink,
      textStyle: type.control,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s8),
      shape: const RoundedRectangleBorder(),
      side: BorderSide(color: colors.ink, width: 2),
    );
    final decline = OutlinedButton(
      key: const ValueKey('analytics-consent-decline'),
      style: style,
      onPressed: saving ? null : onDecline,
      child:
          Text(l10n.analyticsConsentPromptDecline, textAlign: TextAlign.center),
    );
    final accept = OutlinedButton(
      key: const ValueKey('analytics-consent-accept'),
      style: style,
      onPressed: saving ? null : onAccept,
      child:
          Text(l10n.analyticsConsentPromptAccept, textAlign: TextAlign.center),
    );
    return _MeasuredHeight(
      key: const ValueKey<String>('analytics-consent-measured-overlay'),
      onSize: onSize,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            left, KubusSpace.s21, KubusSpace.s21, bottomInset),
        child: Align(
          alignment: Alignment.bottomLeft,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: (media.size.height -
                      media.padding.vertical -
                      bottomInset -
                      KubusSpace.s55)
                  .clamp(144.0, double.infinity),
            ),
            child: Semantics(
              container: true,
              liveRegion: true,
              label: l10n.analyticsConsentPromptSemanticsLabel,
              // The card stands over the map, which would take the tap as well.
              child: MapOverlayBlocker(
                  child: DecoratedBox(
                decoration: BoxDecoration(boxShadow: [
                  BoxShadow(offset: Offset(depth, depth), color: colors.offset),
                ]),
                child: Material(
                  key: const ValueKey('analytics-consent-prompt'),
                  color: colors.ground,
                  child: Padding(
                    padding: const EdgeInsets.all(KubusSpace.s21),
                    child: FocusTraversalGroup(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(l10n.analyticsConsentPromptTitle,
                                      style: type.rowTitle),
                                  const SizedBox(height: KubusSpace.s8),
                                  Text(l10n.analyticsConsentPromptBody,
                                      style: type.small
                                          .copyWith(color: colors.ink)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: KubusSpace.s21),
                          if (stacked) ...[
                            decline,
                            const SizedBox(height: KubusSpace.s8),
                            accept,
                          ] else
                            Row(
                              children: [
                                Expanded(child: decline),
                                const SizedBox(width: KubusSpace.s13),
                                Expanded(child: accept),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              )),
            ),
          ),
        ),
      ),
    );
  }
}

class _MeasuredHeight extends SingleChildRenderObjectWidget {
  const _MeasuredHeight({
    super.key,
    required this.onSize,
    required super.child,
  });

  final ValueChanged<double> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _MeasuredHeightRenderBox(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _MeasuredHeightRenderBox renderObject,
  ) {
    renderObject.onSize = onSize;
  }
}

class _MeasuredHeightRenderBox extends RenderProxyBox {
  _MeasuredHeightRenderBox(this.onSize);

  ValueChanged<double> onSize;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (_reported != null && (_reported! - height).abs() < 0.5) return;
    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(height));
  }
}
