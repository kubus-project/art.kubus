import 'package:url_launcher/url_launcher.dart';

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
