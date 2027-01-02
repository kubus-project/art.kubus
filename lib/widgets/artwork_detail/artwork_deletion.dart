import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../common/kubus_family_brand.dart';
import '../glass_components.dart';
import '../kubus_snackbar.dart';

/// The question before an artwork is deleted.
Future<bool> confirmArtworkDeletion(
  BuildContext context,
  String title, {
  ValueChanged<ModalRoute<Object?>?>? onShown,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showKubusConfirm(
    context,
    title: l10n.artistGalleryDeleteArtworkTitle,
    body: l10n.artistGalleryDeleteConfirmBody(title),
    action: l10n.commonDelete,
    onShown: onShown,
  );
}

void showArtworkDeletedNotice(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  String title,
) =>
    messenger.showKubusSnackBar(
      SnackBar(
        content: KubusFamilyBrandText(l10n.artistGalleryDeletedToast(title)),
      ),
    );
