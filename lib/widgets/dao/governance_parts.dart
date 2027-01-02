import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/dao_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_problem_line.dart';
import '../home/home_parts.dart';
import '../inline_loading.dart';

/// The thin rule between entries.
class GovernanceRule extends StatelessWidget {
  const GovernanceRule({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusFamilyColors.of(context).offset,
        child: const SizedBox(height: 1, width: double.infinity),
      );
}

/// A list of the DAO: still being read, not read, empty or there. A failed
/// read is never shown as an empty list; what was read before stays under it.
class GovernanceRead extends StatelessWidget {
  const GovernanceRead({
    super.key,
    required this.dao,
    required this.list,
    required this.isEmpty,
    required this.empty,
    required this.builder,
  });

  final DAOProvider dao;
  final DaoList list;
  final bool isEmpty;
  final Widget empty;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (isEmpty && dao.isLoading) {
      return const InlineLoading(height: 4, borderRadius: BorderRadius.zero);
    }
    if (dao.readFailed(list)) {
      final problem = KubusProblemLine(
        l10n.commonDidNotLoad,
        retryLabel: l10n.commonRetry,
        onRetry: () => dao.refreshData(force: true),
      );
      if (isEmpty) return problem;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          problem,
          const SizedBox(height: KubusSpace.s13),
          builder(context),
        ],
      );
    }
    return isEmpty ? empty : builder(context);
  }
}

/// One plain sentence for a list with nothing in it.
class GovernanceSentence extends StatelessWidget {
  const GovernanceSentence(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      KubusFamilyBrandText(text, style: KubusFamilyType.of(context).body);
}

/// A heading inside a section.
class GovernanceHeading extends StatelessWidget {
  const GovernanceHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(
          top: KubusSpace.s34,
          bottom: KubusSpace.s13,
        ),
        child: HomeHeading(title),
      );
}

Widget governanceRuledRow(List<Widget> children) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GovernanceRule(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );

/// A label and its number, between thin rules.
class GovernanceFigureRow extends StatelessWidget {
  const GovernanceFigureRow({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return MergeSemantics(
      child: Column(
        children: [
          const GovernanceRule(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: Text(label, style: type.body)),
                const SizedBox(width: KubusSpace.s13),
                Text(value, style: type.subheading),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
