import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/design_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import 'home_parts.dart';
import '../common/kubus_reading_order.dart';

class HomePanels extends StatefulWidget {
  const HomePanels(
      {super.key,
      this.art,
      this.artists,
      this.platform,
      this.activity,
      this.initialReadsComplete = true,
      this.failed});

  /// A panel with nothing to show is left out.
  final Widget? art, artists, platform;
  final Widget? activity;

  /// Desktop Home holds the first panel paint until its reads settle, so an
  /// empty result is omitted before any panel position is shown.
  final bool initialReadsComplete;

  /// The one line for several panels that did not load.
  final Widget? failed;

  @override
  State<HomePanels> createState() => _HomePanelsState();
}

class _HomePanelsState extends State<HomePanels> {
  late bool _hasPresentedInitialLayout = widget.initialReadsComplete;

  @override
  void didUpdateWidget(covariant HomePanels oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialReadsComplete) _hasPresentedInitialLayout = true;
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasPresentedInitialLayout) {
      return Padding(
        padding: EdgeInsets.only(
            top: KubusGrid.of(context).isDesktop
                ? KubusSpace.s89
                : KubusSpace.s55),
        child: HomeMessage(AppLocalizations.of(context)!.commonLoading),
      );
    }
    final panels = [
      widget.art,
      widget.artists,
      widget.platform,
      widget.activity
    ].nonNulls.toList();
    if (panels.isEmpty && widget.failed == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(
          top: KubusGrid.of(context).isDesktop
              ? KubusSpace.s89
              : KubusSpace.s55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: KubusSpace.s55,
        children: [
          if (widget.failed != null) widget.failed!,
          for (var i = 0; i < panels.length; i += 2)
            HomePanelPair(
                panels[i], i + 1 < panels.length ? panels[i + 1] : null),
        ],
      ),
    );
  }
}

/// One pair on Home's reading grid. Enlarged text gets the stacked layout too.
class HomePanelPair extends StatelessWidget {
  const HomePanelPair(this.first, this.second, {super.key});

  final Widget first;

  /// Absent, the first keeps its half of a wide row.
  final Widget? second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => box.maxWidth <
                MediaQuery.textScalerOf(context).scale(610)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: KubusSpace.s55,
                children: [first, if (second != null) second!])
            : KubusReadingOrder(
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: KubusSpace.s21,
                    children: [
                    Expanded(
                        child: KubusReadingOrderPart(order: 0, child: first)),
                    Expanded(
                        child: second == null
                            ? const SizedBox.shrink()
                            : KubusReadingOrderPart(order: 1, child: second!))
                  ])),
      );
}

class HomeInfrastructure extends StatelessWidget {
  const HomeInfrastructure(
      {super.key, this.node, this.editions, this.governance});
  final VoidCallback? node, editions, governance;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = KubusFamilyColors.of(context);
    final t = KubusFamilyType.of(context);
    final children = <Widget>[
      if (node != null)
        KubusPressable(
            label: l.kubusNodeEntryTitle,
            onPressed: node,
            child: Container(
                color: c.ink,
                constraints: const BoxConstraints(minHeight: 89),
                padding: const EdgeInsets.symmetric(
                    horizontal: KubusSpace.s21, vertical: KubusSpace.s8),
                child: Row(children: [
                  KubusIcon(KubusGlyph.node, color: c.ground),
                  const SizedBox(width: KubusSpace.s21),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                        KubusFamilyBrandText(l.kubusNodeEntryTitle,
                            style: t.rowTitle.copyWith(color: c.ground)),
                        Text(l.homeBoardHardware,
                            style: t.small.copyWith(color: c.ground))
                      ]))
                ]))),
      if (editions != null || governance != null)
        DecoratedBox(
            decoration: BoxDecoration(border: KubusBorders.outline(c.offset)),
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
                child: Column(children: [
                  if (editions != null)
                    HomeRow(
                        HomeEntry(l.homeWeb3MarketplaceTitle, editions!,
                            detail: l.homeBoardLabsShort),
                        height: 44,
                        leastAir: KubusSpace.s8,
                        inset: true),
                  if (governance != null)
                    HomeRow(
                        HomeEntry(l.homeWeb3DaoTitle, governance!,
                            detail: l.homeBoardLabsShort),
                        height: 44,
                        leastAir: KubusSpace.s8,
                        inset: true),
                ])))
    ];
    return LayoutBuilder(builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      if (children.length < 2 ||
          box.maxWidth < 2 * scaler.scale(320) + KubusSpace.s21) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: KubusSpace.s21,
          children: children,
        );
      }
      // Side by side the two boxes are one height: the taller list decides it.
      final half = (box.maxWidth - KubusSpace.s21) / 2;
      return Stack(children: [
        Row(children: [
          const Spacer(),
          const SizedBox(width: KubusSpace.s21),
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: scaler.scale(89)),
              child: children.last,
            ),
          ),
        ]),
        Positioned.fill(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: half,
              height: double.infinity,
              child: children.first,
            ),
          ),
        ),
      ]);
    });
  }
}
