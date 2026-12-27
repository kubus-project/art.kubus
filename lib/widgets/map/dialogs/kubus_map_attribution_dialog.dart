import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../glass_components.dart';

Future<void> showKubusMapAttributionDialog(BuildContext context) async {
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context)!;

  await showKubusDialog<void>(
    context: context,
    builder: (dialogContext) {
      final type = KubusFamilyType.of(dialogContext);
      final colors = KubusFamilyColors.of(dialogContext);

      // A ruled row per source.
      Widget item(String title, String subtitle) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.offset, width: 2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: type.rowTitle),
              Text(
                subtitle,
                style: type.small.copyWith(color: colors.secondary),
              ),
            ],
          ),
        );
      }

      return KubusAlertDialog(
        title: Text(l10n.mapAttributionsTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            item('MapLibre', 'Map rendering engine'),
            item('OpenFreeMap', 'Basemap vector tiles and fonts'),
            item('OpenMapTiles', 'Basemap tile schema'),
            item('OpenStreetMap', 'Map data contributors'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonClose),
          ),
        ],
      );
    },
  );
}
