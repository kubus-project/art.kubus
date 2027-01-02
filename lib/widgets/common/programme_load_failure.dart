import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';

/// A side part that did not load names itself in one line, with Retry.
class ProgrammeLoadFailure extends StatelessWidget {
  const ProgrammeLoadFailure(
      {super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final style = KubusFamilyType.of(context)
        .small
        .copyWith(fontSize: 15, height: 21 / 15, letterSpacing: 0);
    return Wrap(
      spacing: KubusSpace.s13,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(message, style: style),
        TextButton(
          onPressed: onRetry,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 48),
            textStyle: style.copyWith(
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.underline),
            foregroundColor: KubusFamilyColors.of(context).active,
          ),
          child: Text(AppLocalizations.of(context)!.commonRetry),
        ),
      ],
    );
  }
}
