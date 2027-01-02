import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../services/kubus_node_service.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../kubus_button.dart';

Widget buildSpatialViewer({
  required BuildContext context,
  required SpatialContent content,
  required KubusNodeService nodeService,
  String? posterUrl,
  VoidCallback? onEscape,
  Future<Uint8List> Function()? privateBytes,
  ValueChanged<bool>? onPrivatePreviewResult,
}) {
  final variant = content.variants
          .where((item) => item.role == 'spatial_mobile')
          .firstOrNull ??
      content.variants
          .where((item) => item.role == 'spatial_preview')
          .firstOrNull ??
      content.variants
          .where((item) => item.role == 'spatial_archive')
          .firstOrNull;
  final scheme = Theme.of(context).colorScheme;
  final l10n = AppLocalizations.of(context)!;
  return ColoredBox(
    color: scheme.surfaceContainerHighest,
    child: DefaultTextStyle.merge(
      style: KubusFamilyType.of(context).body,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const KubusIcon(KubusGlyph.ar, size: 48),
              const SizedBox(height: 12),
              Text(l10n.spatialUploadWord,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                l10n.spatialViewerWebSafety,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              if (variant != null) ...[
                const SizedBox(height: 16),
                KubusButton(
                  form: true,
                  onPressed: () async {
                    final candidates =
                        await nodeService.resolveContentCandidates(
                      'ipfs://${variant.cid}',
                      localPath: variant.localPath,
                      allowPublic: !content.unpublished,
                    );
                    if (candidates.isNotEmpty) {
                      await launchUrl(candidates.first.uri,
                          mode: LaunchMode.externalApplication);
                    }
                  },
                  glyph: KubusGlyph.external,
                  label: variant.role == 'spatial_archive'
                      ? l10n.spatialLoadArchiveQuality
                      : l10n.spatialViewIn3d,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
