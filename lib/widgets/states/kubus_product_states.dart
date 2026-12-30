import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/kubus_failure.dart';
import '../detail/record_columns.dart';
import '../navigation/kubus_page.dart';
import '../common/kubus_square_button.dart';

export '../../utils/kubus_failure.dart'
    show KubusFailureKind, classifyKubusFailure;
import '../isometric_pulse.dart';
import '../common/kubus_family_brand.dart';
import '../inline_loading.dart';
import '../navigation/kubus_island.dart';

/// Keeps the final state action above the island while retaining the existing
/// bottom breathing room of each state layout.
double kubusStateScrollBottomClearance(
  BuildContext context, {
  double minimum = KubusSpace.s89,
}) =>
    math.max(minimum, KubusIslandMetrics.contentClearance(context)).toDouble();

/// PRODUCT v5 loading and error states.
///
/// Loading is classified by scope, never one full-screen spinner for all:
///
/// * page initial load → [KubusPageLoading] (compact indicator, stable slot)
/// * section load → [KubusSectionLoading] (static layout blocks, no shimmer)
/// * pagination → [KubusPaginationLoading] (one 48 px row at the list end)
/// * button/action → `KubusButton(isLoading: true)` (keeps its width)
/// * media → the image widget's own placeholder (`KubusCachedImage`)
///
/// Failures are classified with [classifyKubusFailure] and rendered by
/// [KubusStateView] (page or section) with a recovery action matching the
/// kind: retry for network/server, sign in for authentication, an
/// explanation for permission, a way back for not found, reconnect for
/// wallet. Field validation stays inline on the field; transient
/// confirmations stay in snackbars.

/// Localized title/description for a failure kind.
class KubusFailureCopy {
  const KubusFailureCopy(this.title, this.description);

  final String title;
  final String description;

  static KubusFailureCopy of(AppLocalizations l10n, KubusFailureKind kind) {
    return switch (kind) {
      KubusFailureKind.network =>
        KubusFailureCopy(l10n.stateNetworkTitle, l10n.stateNetworkDescription),
      KubusFailureKind.offline =>
        KubusFailureCopy(l10n.stateOfflineTitle, l10n.stateOfflineDescription),
      KubusFailureKind.server =>
        KubusFailureCopy(l10n.stateServerTitle, l10n.stateServerDescription),
      KubusFailureKind.authentication =>
        KubusFailureCopy(l10n.stateAuthTitle, l10n.stateAuthDescription),
      KubusFailureKind.permission => KubusFailureCopy(
          l10n.statePermissionTitle, l10n.statePermissionDescription),
      KubusFailureKind.notFound => KubusFailureCopy(
          l10n.stateNotFoundTitle, l10n.stateNotFoundDescription),
      KubusFailureKind.validation => KubusFailureCopy(
          l10n.stateValidationTitle, l10n.stateValidationDescription),
      KubusFailureKind.rateLimit => KubusFailureCopy(
          l10n.stateRateLimitTitle, l10n.stateRateLimitDescription),
      KubusFailureKind.wallet =>
        KubusFailureCopy(l10n.stateWalletTitle, l10n.stateWalletDescription),
      KubusFailureKind.unsupported => KubusFailureCopy(
          l10n.stateUnsupportedTitle, l10n.stateUnsupportedDescription),
      KubusFailureKind.unknown =>
        KubusFailureCopy(l10n.stateUnknownTitle, l10n.stateUnknownDescription),
    };
  }
}

/// Page-level or section-level failure with a kind-specific recovery.
///
/// Only actions whose callbacks are supplied are shown, so a screen never
/// offers a recovery it cannot perform. The primary action is chosen by kind:
/// retry (network, offline, server, rate limit, unknown), sign in
/// (authentication), reconnect (wallet). Permission, validation and
/// unsupported explain the restriction; not found offers the way back.
class KubusStateView extends StatelessWidget {
  const KubusStateView({
    super.key,
    required this.kind,
    this.onRetry,
    this.onSignIn,
    this.onBack,
    this.onReconnect,
    this.title,
    this.description,
    this.compact = false,
    this.scrolls = true,
  }) : reading = false;

  /// The family's state in a page's reading column (see
  /// [KubusReadingColumn]): a sentence in 21 px bold that says what happened,
  /// one line that says what to do, then one square action. No icon, no box.
  /// Without a [description] the sentence and its action stand alone (R69).
  const KubusStateView.reading({
    super.key,
    required this.kind,
    required String this.title,
    this.description,
    this.onRetry,
    this.onBack,
    this.scrolls = true,
  })  : compact = false,
        reading = true,
        onSignIn = null,
        onReconnect = null;

  /// Convenience constructor that classifies a caught error.
  factory KubusStateView.fromError(
    Object? error, {
    Key? key,
    VoidCallback? onRetry,
    VoidCallback? onSignIn,
    VoidCallback? onBack,
    VoidCallback? onReconnect,
    bool compact = false,
    bool scrolls = true,
  }) {
    return KubusStateView(
      key: key,
      kind: classifyKubusFailure(error),
      onRetry: onRetry,
      onSignIn: onSignIn,
      onBack: onBack,
      onReconnect: onReconnect,
      compact: compact,
      scrolls: scrolls,
    );
  }

  final KubusFailureKind kind;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;
  final VoidCallback? onBack;
  final VoidCallback? onReconnect;

  /// Overrides for a screen that can be more specific than the kind copy.
  final String? title;
  final String? description;

  /// Section variant: a smaller heading, fits inside a list.
  final bool compact;
  final bool scrolls;
  final bool reading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // The rail's Back already leaves the page (R65).
    final onBack = KubusIslandScope.railHasBackOf(context) ? null : this.onBack;
    if (reading) return _buildReading(context, l10n);
    final copy = KubusFailureCopy.of(l10n, kind);
    final resolvedTitle = title ?? copy.title;
    final resolvedDescription = description ?? copy.description;

    final actions = <({String label, VoidCallback onPressed})>[];
    void add(String label, VoidCallback? onPressed) {
      if (onPressed != null) actions.add((label: label, onPressed: onPressed));
    }

    switch (kind) {
      case KubusFailureKind.authentication:
        add(l10n.commonSignIn, onSignIn);
        add(l10n.commonBack, onBack);
      case KubusFailureKind.wallet:
        add(l10n.commonReconnect, onReconnect);
        add(l10n.commonRetry, onRetry);
      case KubusFailureKind.notFound:
      case KubusFailureKind.permission:
      case KubusFailureKind.unsupported:
      case KubusFailureKind.validation:
        add(l10n.commonBack, onBack);
      case KubusFailureKind.network:
      case KubusFailureKind.offline:
      case KubusFailureKind.server:
      case KubusFailureKind.rateLimit:
      case KubusFailureKind.unknown:
        add(l10n.commonRetry, onRetry);
        add(l10n.commonBack, onBack);
    }

    final body = KubusStateBody(
      title: resolvedTitle,
      description: resolvedDescription,
      compact: compact,
      actions: [
        for (final (index, action) in actions.indexed)
          KubusStateAction(
            label: action.label,
            onPressed: action.onPressed,
            primary: index == 0,
          ),
      ],
    );

    return Semantics(
      container: true,
      liveRegion: true,
      child: KubusStateSlot(
        compact: compact,
        scrolls: scrolls,
        child: body,
      ),
    );
  }

  Widget _buildReading(BuildContext context, AppLocalizations l10n) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final action =
        onRetry ?? (KubusIslandScope.railHasBackOf(context) ? null : onBack);
    return KubusReadingColumn(
      scrolls: scrolls,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                title!,
                style: KubusTypography.content(
                  fontSize: 21,
                  height: 26 / 21,
                  fontWeight: FontWeight.w800,
                  color: colors.ink,
                ),
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: KubusSpace.s13),
              Text(description!, style: type.body),
            ],
            if (action != null) ...[
              const SizedBox(height: KubusSpace.s21),
              KubusSquareButton(
                label: onRetry != null ? l10n.commonRetry : l10n.commonBack,
                onPressed: action,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Heading, one sentence and at most a few actions, on the ground: no icon
/// tile, no box. Also the body of the other shared states.
class KubusStateBody extends StatelessWidget {
  const KubusStateBody({
    super.key,
    required this.title,
    required this.description,
    this.actions = const <Widget>[],
    this.compact = false,
    this.titleSemanticsLabel,
  });

  final String title;

  /// Left out when null.
  final String? description;
  final List<Widget> actions;

  /// A section inside a page: the heading is one step smaller.
  final bool compact;

  /// Set to `''` when the parent already speaks the words.
  final String? titleSemanticsLabel;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          // "art." regular and "kubus" bold italic, as the family writes it.
          child: Text.rich(
            KubusFamilyBrandText.span(title,
                style: compact ? type.rowTitle : type.heading),
            semanticsLabel: titleSemanticsLabel,
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(
            description!,
            semanticsLabel: titleSemanticsLabel,
            style: type.body,
          ),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: KubusSpace.s21),
          Wrap(
            spacing: KubusSpace.s13,
            runSpacing: KubusSpace.s8,
            children: actions,
          ),
        ],
      ],
    );
  }
}

/// One square 48 px action: ink when [primary], else plain text.
class KubusStateAction extends StatelessWidget {
  const KubusStateAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
  });

  final String label;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final focus = KubusColorRoles.of(context).focus;
    return TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        foregroundColor:
            WidgetStatePropertyAll(primary ? colors.ground : colors.ink),
        backgroundColor:
            WidgetStatePropertyAll(primary ? colors.ink : Colors.transparent),
        textStyle: WidgetStatePropertyAll(KubusFamilyType.of(context).control),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        // The plain action's words start on its edge, so that they line up
        // under the ink button when the two are stacked.
        alignment: primary ? null : AlignmentDirectional.centerStart,
        padding: WidgetStatePropertyAll(primary
            ? const EdgeInsets.symmetric(horizontal: KubusSpace.s21)
            : const EdgeInsetsDirectional.only(end: KubusSpace.s13)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
        side: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.focused)
                ? BorderSide(color: focus, width: 2)
                : null),
      ),
      child: Text(label),
    );
  }
}

/// Places a state: 21 from the edges, and on a wide page on the reading edge.
/// A page state starts at the top and scrolls when it must.
class KubusStateSlot extends StatelessWidget {
  const KubusStateSlot({
    super.key,
    required this.child,
    this.compact = false,
    this.scrolls = true,
  });

  final Widget child;
  final bool compact;
  final bool scrolls;

  static const double _measure = 532;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return LayoutBuilder(
        builder: (context, constraints) => Padding(
          // Placed edge to edge the section brings the gutter itself.
          padding: EdgeInsets.symmetric(
            vertical: KubusSpace.s13,
            horizontal: constraints.maxWidth >= MediaQuery.sizeOf(context).width
                ? KubusSpace.s21
                : 0,
          ),
          child: Align(
            alignment: Alignment.topLeft,
            heightFactor: 1,
            child: child,
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final recordEdge = RecordColumns.readingEdgeOf(context, width: width);
        final placedByPage = KubusPage.contains(context);
        final start = placedByPage
            ? 0.0
            : recordEdge == null
                ? KubusGrid.forWidth(width).readingX
                : KubusGrid.outside(width) + recordEdge;
        final content = Padding(
          padding: EdgeInsetsDirectional.only(
            start: start,
            end: KubusSpace.s21,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _measure),
            child: child,
          ),
        );
        if (!scrolls) return content;
        return SingleChildScrollView(
          padding: EdgeInsets.only(
            top: recordEdge == null ? KubusSpace.s21 : KubusSpace.s34,
            bottom: kubusStateScrollBottomClearance(context),
          ),
          child: content,
        );
      },
    );
  }
}

/// Where a page's reading text stands when there is nothing else on the page:
/// left aligned on the 21 px phone gutter, from the content column on wider
/// screens, at most 640 wide. Loading, failed and not found share it, so
/// nothing jumps between them.
class KubusReadingColumn extends StatelessWidget {
  const KubusReadingColumn({
    super.key,
    required this.child,
    this.scrolls = true,
  });

  final Widget child;
  final bool scrolls;

  static const double maxWidth = 640;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final window = MediaQuery.sizeOf(context).width;
          final width =
              constraints.hasBoundedWidth ? constraints.maxWidth : window;
          final pane = KubusGrid.forWidth(width);
          final recordEdge = RecordColumns.readingEdgeOf(context, width: width);
          final placedByPage = KubusPage.contains(context);
          var left = placedByPage
              ? 0.0
              : recordEdge == null
                  ? pane.gutter
                  : KubusGrid.outside(width) + recordEdge;
          if (!placedByPage && recordEdge == null && !pane.isPhone) {
            // The column is measured on the window: a shell's island beside
            // the pane is already part of the distance.
            final column = KubusGrid.forWidth(window).readingX +
                KubusIslandMetrics.pageShift(
                  window: window,
                  room: width,
                  inShell: KubusIslandScope.maybeOf(context) != null,
                );
            if (column > left) left = column;
          }
          final content = Padding(
            padding: EdgeInsetsDirectional.only(start: left, end: pane.gutter),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: maxWidth),
                child: child,
              ),
            ),
          );
          if (!scrolls) return content;
          return SingleChildScrollView(
            padding: EdgeInsets.only(
              top: KubusSpace.s34,
              bottom: kubusStateScrollBottomClearance(context),
            ),
            child: content,
          );
        },
      );
}

/// Page initial load: a compact indicator in a stable slot (no splash art,
/// no full-bleed spinner) with a spoken "Loading" label.
class KubusPageLoading extends StatelessWidget {
  const KubusPageLoading({super.key, this.label})
      : reading = false,
        placed = false;

  /// The mark at the head of the [KubusReadingColumn], at full strength, so
  /// it is readable on dark and the content arrives where it stood.
  const KubusPageLoading.reading({super.key, this.label})
      : reading = true,
        placed = false;

  /// The same mark for a page that puts it on its own edge.
  const KubusPageLoading.mark({super.key, this.label})
      : reading = true,
        placed = true;

  final String? label;
  final bool reading;
  final bool placed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    final text = label ?? l10n.commonLoading;
    if (reading) {
      final mark = SizedBox(
        width: 34,
        height: 34,
        child: IsometricPulse(
          tileSize: 6,
          fullStrength: true,
          color: KubusFamilyColors.of(context).active,
        ),
      );
      return Semantics(
        liveRegion: true,
        label: text,
        child: ExcludeSemantics(
          child: placed ? mark : KubusReadingColumn(child: mark),
        ),
      );
    }
    return Semantics(
      liveRegion: true,
      label: text,
      child: ExcludeSemantics(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(KubusSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: InlineLoading(
                    expand: true,
                    shape: BoxShape.circle,
                    tileSize: 4,
                  ),
                ),
                if (label != null) ...[
                  const SizedBox(height: KubusSpacing.sm),
                  Text(
                    label!,
                    style: KubusTextStyles.detailCaption.copyWith(
                      color: roles.foregroundMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Section load: static placeholder blocks shaped like the content, so the
/// layout does not jump when data arrives. No shimmer (reduced-motion safe).
class KubusSectionLoading extends StatelessWidget {
  const KubusSectionLoading({super.key, this.rows = 3, this.rowHeight = 56});

  final int rows;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    return Semantics(
      label: l10n.commonLoading,
      liveRegion: true,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < rows; i++)
              Container(
                height: rowHeight,
                margin: const EdgeInsets.only(bottom: KubusSpace.s8),
                color: colors.panel,
              ),
          ],
        ),
      ),
    );
  }
}

/// Pagination / infinite-list tail: one 48 px row, announced once.
class KubusPaginationLoading extends StatelessWidget {
  const KubusPaginationLoading({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roles = KubusColorRoles.of(context);
    return Semantics(
      liveRegion: true,
      label: l10n.stateLoadingMore,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: InlineLoading(
                  expand: true,
                  shape: BoxShape.circle,
                  tileSize: 3,
                ),
              ),
              const SizedBox(width: KubusSpacing.sm),
              Text(
                l10n.stateLoadingMore,
                style: KubusTextStyles.detailCaption.copyWith(
                  color: roles.foregroundMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
