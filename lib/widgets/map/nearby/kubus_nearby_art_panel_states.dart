import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../utils/kubus_family_tokens.dart';

class KubusNearbyArtLoadingState extends StatelessWidget {
  const KubusNearbyArtLoadingState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: '${l10n.commonLoading}: ${l10n.mapNearbyArtTitle}',
      child: ExcludeSemantics(
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 21),
              child: Text(l10n.commonLoading,
                  style: KubusFamilyType.of(context).body))),
    );
  }
}

class KubusNearbyArtEmptyState extends StatelessWidget {
  const KubusNearbyArtEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final t = KubusFamilyType.of(context);
    final semanticsLabel =
        '${l10n.mapEmptyNoArtworksTitle}. ${l10n.mapEmptyNoArtworksDescription}';

    return Semantics(
        container: true,
        explicitChildNodes: true,
        liveRegion: true,
        label: semanticsLabel,
        child: Padding(
            padding: const EdgeInsets.all(21),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l10n.mapEmptyNoArtworksTitle, style: t.rowTitle),
              Text(l10n.mapEmptyNoArtworksDescription, style: t.body)
            ])));
  }
}
