import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../inline_loading.dart';
import 'kubus_general_search.dart';
import 'kubus_search_result.dart';
import 'kubus_search_result_row.dart';

/// The picture of a result in the dropdown and on the full search page.
const double kubusSearchDropdownPicture = 44;
const double kubusSearchPagePicture = 72;

/// The named groups of one search, as both the dropdown and the full page show
/// them. Kinds that share a name (institutions and map places) share a group,
/// and only such a group says each row's kind.
List<Widget> kubusSearchGroups(
  BuildContext context,
  List<KubusSearchResult> results, {
  required double pictureSize,
  required ValueChanged<KubusSearchResult> onTap,
}) {
  final l10n = AppLocalizations.of(context)!;
  final type = KubusFamilyType.of(context);
  final groups = <String, List<KubusSearchResult>>{};
  for (final group in groupSearchResults(results)) {
    (groups[searchGroupLabel(l10n, group.kind)] ??= []).addAll(group.results);
  }
  final children = <Widget>[];
  for (final group in groups.entries) {
    if (children.isNotEmpty) {
      children.add(const SizedBox(height: KubusSpace.s21));
    }
    children.add(Semantics(
      container: true,
      header: true,
      child: Text(group.key, style: type.subheading),
    ));
    final mixed = group.value.map((r) => r.kind).toSet().length > 1;
    for (final result in group.value) {
      children
        ..add(const SizedBox(height: KubusSpace.s13))
        ..add(KubusSearchResultRow(
          title: result.displayLabel(l10n),
          detail: mixed
              ? result.subtitleText(l10n)
              : KubusSearchResultsOverlay.resultDetailText(l10n, result),
          person: result.kind == KubusSearchResultKind.profile,
          size: pictureSize,
          leading: KubusSearchResultLeading(
              result: result, flat: true, size: pictureSize),
          onTap: () => onTap(result),
        ));
    }
  }
  return children;
}

/// One plain sentence of a search: the hint, or that nothing answers.
class KubusSearchSentence extends StatelessWidget {
  const KubusSearchSentence(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        liveRegion: true,
        child: Text(text,
            style: KubusFamilyType.of(context)
                .body
                .copyWith(color: KubusFamilyColors.of(context).secondary)),
      );
}

/// While a search runs: the family's square tiles.
class KubusSearchLoading extends StatelessWidget {
  const KubusSearchLoading({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        liveRegion: true,
        label: AppLocalizations.of(context)!.commonLoading,
        // At the left edge of the results, on the line of the first heading.
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 0,
              child: ExcludeSemantics(
                child: Text(' ', style: KubusFamilyType.of(context).subheading),
              ),
            ),
            InlineLoading.square(color: KubusFamilyColors.of(context).active),
          ]),
        ),
      );
}

/// A search that did not reach the server, with one action beside the sentence.
class KubusSearchFailure extends StatelessWidget {
  const KubusSearchFailure(
      {super.key, required this.retry, this.message, this.partly = false});

  /// Other parts of the search did answer and stand below.
  final bool partly;

  /// What did not arrive; a search unless said otherwise.
  final String? message;

  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return Wrap(
      spacing: KubusSpace.s13,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        KubusSearchSentence(
            message ?? (partly ? l10n.searchIncomplete : l10n.searchFailed)),
        TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 48),
            shape: const RoundedRectangleBorder(),
            foregroundColor: colors.active,
          ),
          onPressed: retry,
          child: Text(l10n.searchTryAgain,
              style: type.control.copyWith(color: colors.active)),
        ),
      ],
    );
  }
}
