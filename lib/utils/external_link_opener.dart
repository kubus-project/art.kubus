import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../widgets/kubus_snackbar.dart';

/// Opens a web link outside the app and answers whether it opened. When it does
/// not, [failure] is said, or that the action failed.
Future<bool> openExternalLink(
  BuildContext context,
  Uri? uri, {
  String? failure,
  LaunchMode mode = LaunchMode.externalApplication,
  KubusSnackBarTone? tone,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final said = failure ?? AppLocalizations.of(context)!.commonActionFailedToast;
  var opened = false;
  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
    try {
      opened = await launchUrl(uri, mode: mode);
    } catch (_) {
      // Said below, like a link the platform would not open.
    }
  }
  if (!opened && messenger != null && messenger.mounted) {
    messenger.showKubusSnackBar(SnackBar(content: Text(said)), tone: tone);
  }
  return opened;
}

/// Opens an https link in the system browser. Returns false, never throws,
/// when the link is not https or the platform cannot open it, so a broken link
/// cannot disturb the screen that shows it.
Future<bool> openExternalHttpsLink(Uri uri) async {
  if (uri.scheme != 'https') return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
