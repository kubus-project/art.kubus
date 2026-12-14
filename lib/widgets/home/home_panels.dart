import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/design_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';
import 'home_parts.dart';

class HomePanels extends StatelessWidget {
  const HomePanels(
      {super.key,
      required this.art,
      required this.artists,
      required this.platform,
      required this.activity});
  final Widget art, artists, platform, activity;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        Widget pair(Widget a, Widget b) =>
            box.maxWidth < MediaQuery.textScalerOf(context).scale(610)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: KubusSpace.s55,
                    children: [a, b])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: KubusSpace.s21,
                    children: [Expanded(child: a), Expanded(child: b)]);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: KubusSpace.s55,
            children: [pair(art, artists), pair(platform, activity)]);
      });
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
                        height: 44),
                  if (governance != null)
                    HomeRow(
                        HomeEntry(l.homeWeb3DaoTitle, governance!,
                            detail: l.homeBoardLabsShort),
                        height: 44),
                ])))
    ];
    return HomeGrid(
        count: children.length == 2 ? 2 : 1,
        minimum: 320,
        gap: KubusSpace.s21,
        children);
  }
}
