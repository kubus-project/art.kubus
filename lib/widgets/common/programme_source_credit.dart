import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../utils/design_tokens.dart';

class ProgrammeSourceCredit extends StatelessWidget {
  const ProgrammeSourceCredit({super.key, required this.credit});

  final EventSourceAttribution? credit;

  @override
  Widget build(BuildContext context) {
    final source = credit;
    if (source == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final label =
        source.label ?? source.datasetUrl?.host ?? source.sourceUrl?.host;
    return Wrap(
      spacing: KubusSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (source.sourceUrl != null ||
            (source.datasetUrl == null && label != null))
          _entry(context, l10n.eventDetailOfficialSource(label!),
              source.sourceUrl),
        if (source.datasetUrl != null)
          _entry(context, label!, source.datasetUrl),
        if (source.license != null)
          _entry(context, source.license!, source.licenseUrl),
        if (source.adaptedToEventFacts)
          _entry(context, l10n.eventDataAdaptation, null),
      ],
    );
  }

  Widget _entry(BuildContext context, String label, Uri? uri) {
    final textStyle = Theme.of(context).textTheme.bodySmall;
    if (uri == null) return Text(label, style: textStyle);
    return Semantics(
      link: true,
      label: AppLocalizations.of(context)!
          .institutionDetailDataSourceLinkSemantics(label),
      child: TextButton(
        onPressed: () =>
            unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        style: TextButton.styleFrom(
          textStyle: textStyle,
          padding: const EdgeInsets.symmetric(horizontal: KubusSpacing.xxs),
          minimumSize: const Size(0, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(label),
      ),
    );
  }
}
