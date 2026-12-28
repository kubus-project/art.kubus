import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_sheet.dart';

/// Copies [text] and answers whether that worked. A browser may refuse the
/// clipboard: then the text is shown, to be selected and copied by hand.
Future<bool> copyOrShow(BuildContext context, String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    if (!context.mounted) return false;
    await showKubusSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.walletCopyUnavailableToast,
      builder: (context) => SelectableText(
        text,
        style: KubusFamilyType.of(context).body,
      ),
    );
    return false;
  }
}
