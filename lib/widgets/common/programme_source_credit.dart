import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../models/event.dart';
import '../../utils/kubus_family_tokens.dart';

class ProgrammeSourceCredit extends StatelessWidget {
  const ProgrammeSourceCredit({
    super.key,
    required this.credit,
    this.officialSourceKey,
  });

  final EventSourceAttribution? credit;
  final Key? officialSourceKey;

  static bool hasContent(EventSourceAttribution? source) =>
      source != null &&
      (source.label?.trim().isNotEmpty == true ||
          source.sourceUrl != null ||
          source.datasetUrl != null ||
          source.license?.trim().isNotEmpty == true ||
          source.adaptedToEventFacts);

  @override
  Widget build(BuildContext context) {
    final source = credit;
    if (source == null || !hasContent(source)) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final label =
        source.label ?? source.datasetUrl?.host ?? source.sourceUrl?.host;
    return Wrap(
      spacing: KubusSpace.s21,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (source.sourceUrl != null ||
            (source.datasetUrl == null && label != null))
          ProgrammeCreditEntry(
            label: l10n.eventDetailOfficialSource(label!),
            uri: source.sourceUrl,
            linkKey: officialSourceKey,
          ),
        // The publisher is named once; its data set then stands by its site.
        if (source.datasetUrl != null && source.datasetUrl != source.sourceUrl)
          ProgrammeCreditEntry(
            label: source.sourceUrl == null
                ? label!
                : source.datasetUrl!.host.replaceFirst(RegExp(r'^www\.'), ''),
            uri: source.datasetUrl,
          ),
        if (source.license != null)
          ProgrammeCreditEntry(label: source.license!, uri: source.licenseUrl),
        if (source.adaptedToEventFacts)
          ProgrammeCreditEntry(label: l10n.eventDataAdaptation),
      ],
    );
  }
}

/// One fact of a source line. A link is a 44 px target in the active colour;
/// plain text takes its own line. Long labels wrap.
class ProgrammeCreditEntry extends StatelessWidget {
  const ProgrammeCreditEntry(
      {super.key, required this.label, this.uri, this.linkKey});

  /// The map data's own credit, which the server sends in English with every
  /// record that has it.
  static const String mapDataCredit =
      'Data \u00a9 OpenStreetMap contributors (ODbL)';

  final String label;
  final Uri? uri;
  final Key? linkKey;

  @override
  Widget build(BuildContext context) {
    final style = KubusFamilyType.of(context).small.copyWith(
          fontSize: 15,
          height: 21 / 15,
          letterSpacing: 0,
        );
    final target = uri;
    final l10n = AppLocalizations.of(context)!;
    final label = this.label.trim() == mapDataCredit
        ? l10n.institutionDetailDataSourceOsm
        : this.label;
    final child = target == null
        ? Text(label, style: style)
        : Semantics(
            link: true,
            label: l10n.institutionDetailDataSourceLinkSemantics(label),
            child: TextButton(
              key: linkKey,
              onPressed: () => unawaited(
                  launchUrl(target, mode: LaunchMode.externalApplication)),
              style: TextButton.styleFrom(
                alignment: AlignmentDirectional.centerStart,
                textStyle: style.copyWith(decoration: TextDecoration.underline),
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.standard,
                foregroundColor: KubusFamilyColors.of(context).active,
              ),
              child: Text(label),
            ),
          );
    return ConstrainedBox(
      key: const ValueKey<String>('programme-credit-entry'),
      constraints: BoxConstraints(minHeight: target == null ? 0 : 44),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        heightFactor: 1,
        child: child,
      ),
    );
  }
}
