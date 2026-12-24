import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/place_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/navigation/kubus_island.dart';

/// The "Oops." page (R60) for this lane only: the shared
/// PublicEntityNotFoundBody takes its place at the merge.
class PreparedScanGone extends StatelessWidget {
  const PreparedScanGone({super.key});

  Widget _action(BuildContext context, String text, VoidCallback onPressed) =>
      KubusPressable(
        label: text,
        onPressed: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(text, style: KubusFamilyType.of(context).control),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final grid = KubusGrid.of(context);
    final message = l.publicEntityNotFoundMessage;
    final cut = message.indexOf('. ') + 1;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: KubusFamilyBrandText(message.substring(0, cut),
              style: type.heading),
        ),
        const SizedBox(height: 8),
        KubusFamilyBrandText(message.substring(cut + 1), style: type.lede),
        const SizedBox(height: 34),
        Wrap(
          spacing: 21,
          children: <Widget>[
            _action(context, l.commonOpenMap,
                () => unawaited(openPlaceOnPhone(context, KubusPlace.map))),
            // Beside the rail its Back leaves this page (R65).
            if (!KubusIslandScope.railHasBackOf(context) &&
                Navigator.of(context).canPop())
              _action(context, l.commonBack,
                  () => unawaited(Navigator.of(context).maybePop())),
          ],
        ),
      ],
    );
    final title = KubusSquareTitle(
      title: l.goneTitle,
      gutter: grid.isDesktop ? 0 : grid.gutter,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 89, bottom: 34),
      child: grid.isDesktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(width: grid.x(0)),
                SizedBox(width: grid.span(4), child: title),
                SizedBox(width: grid.x(4) - grid.x(0) - grid.span(4)),
                // The grid counts the window; beside the rail the page has less.
                Flexible(child: SizedBox(width: grid.span(8), child: words)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                title,
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: grid.gutter),
                  child: words,
                ),
              ],
            ),
    );
  }
}
