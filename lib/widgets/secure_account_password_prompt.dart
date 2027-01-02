import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/record_values.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';

bool shouldPromptForGooglePasswordUpgrade(Map<String, dynamic> payload) {
  final data = RecordValues.mapOrNull(payload['data']) ?? payload;
  final securityStatus = RecordValues.mapOrNull(data['securityStatus']) ??
      RecordValues.mapOrNull(payload['securityStatus']);
  if (securityStatus == null) return false;
  return data['isNewUser'] == true &&
      securityStatus['hasEmail'] == true &&
      securityStatus['hasPassword'] != true;
}

Future<void> maybeShowGooglePasswordUpgradePrompt(
  BuildContext context,
  Map<String, dynamic> payload,
) async {
  if (!AppConfig.isFeatureEnabled('emailAuth') ||
      !shouldPromptForGooglePasswordUpgrade(payload) ||
      !context.mounted) {
    return;
  }

  final l10n = AppLocalizations.of(context)!;
  final shouldOpen = await showKubusConfirm(
    context,
    title: l10n.authSecureAccountAddPasswordTitle,
    body: l10n.authSecureAccountPromptAddPasswordBody,
    action: l10n.commonContinue,
    cancel: l10n.commonSkipForNow,
    destructive: false,
  );

  if (!shouldOpen || !context.mounted) return;
  await Navigator.of(context).pushNamed('/secure-account');
}
