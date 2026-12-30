import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../providers/public_entity_takeover_provider.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';
import 'kubus_snackbar.dart';
import 'report_content_dialog.dart';

/// Reports an artwork, a place, an event, an exhibition or a collection from
/// its own page and says once the report was sent. A guest who signs in for
/// it comes back to that page.
Future<void> reportRecord(
  BuildContext context, {
  required ShareEntityType type,
  required String id,
  required String title,
}) async {
  final sent = await showReportContentDialog(
    context,
    targetType: type.analyticsTargetType,
    targetId: id,
    subject: title,
    detailsFallback: title,
    returnRoute: PublicEntityTakeoverProvider.returnRouteOr(
      context,
      type,
      id,
      const ShareDeepLinkCodec().canonicalPathFor(type, id),
    ),
  );
  if (sent != true || !context.mounted) return;
  ScaffoldMessenger.of(context).showKubusSnackBar(
    SnackBar(
      content:
          Text(AppLocalizations.of(context)!.userProfileReportSubmittedToast),
      duration: const Duration(seconds: 2),
    ),
  );
}
