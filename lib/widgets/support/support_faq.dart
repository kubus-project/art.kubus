import 'package:flutter/material.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../legal_document_link_action.dart';

/// The questions: rows without lines, one answer open at a time, and the
/// opened question stays where it is on screen.
class SupportFaq extends StatefulWidget {
  const SupportFaq({super.key, required this.controller});

  /// The page's scroll position.
  final ScrollController controller;

  @override
  State<SupportFaq> createState() => _SupportFaqState();
}

class _SupportFaqState extends State<SupportFaq> {
  final _rows = <int, GlobalKey>{};
  int? _open;

  double? _top(int index) {
    final box = _rows[index]?.currentContext?.findRenderObject();
    return box is RenderBox && box.attached
        ? box.localToGlobal(Offset.zero).dy
        : null;
  }

  void _toggle(int index) {
    final before = _top(index);
    setState(() => _open = _open == index ? null : index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || before == null || !widget.controller.hasClients) return;
      final after = _top(index);
      if (after == null || after == before) return;
      final position = widget.controller.position;
      position.jumpTo((position.pixels + after - before)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final entries = <(String, String)>[
      (l10n.supportFaqQuestion1, l10n.supportFaqAnswer1),
      (l10n.supportFaqQuestion2, l10n.supportFaqAnswer2),
      if (AppConfig.web3Enabled)
        (l10n.supportFaqQuestion3, l10n.supportFaqAnswer3),
      (l10n.supportFaqQuestion4, l10n.supportFaqAnswer4),
      (l10n.supportFaqQuestion5, l10n.supportFaqAnswer5),
      (l10n.supportFaqQuestion6, l10n.supportFaqAnswer6),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: KubusSpace.s21),
          MergeSemantics(
            key: _rows.putIfAbsent(i, GlobalKey.new),
            child: Semantics(
              button: true,
              expanded: _open == i,
              child: InkWell(
                key: ValueKey<String>('support_faq_$i'),
                onTap: () => _toggle(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    children: [
                      Expanded(
                        child: KubusFamilyBrandText(entries[i].$1,
                            style: type.rowTitle),
                      ),
                      const SizedBox(width: KubusSpace.s13),
                      KubusIcon(KubusGlyph.chevron,
                          size: 16, quarterTurns: _open == i ? 2 : 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_open == i)
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: still ? 0 : KubusSpace.s8, end: 0),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              builder: (context, rise, child) =>
                  Transform.translate(offset: Offset(0, rise), child: child),
              child: Padding(
                padding: const EdgeInsets.only(top: KubusSpace.s13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KubusFamilyBrandText(entries[i].$2, style: type.body),
                    // The rights-holder entry, always last, points at the
                    // Terms section on notice and takedown.
                    if (i == entries.length - 1)
                      const _Underlined(
                          child: LegalDocumentLinkAction(
                              document: LegalDocument.takedownNotice)),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Underlines the text action below, as the other actions of the page are.
class _Underlined extends StatelessWidget {
  const _Underlined({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textButtonTheme.style ?? const ButtonStyle();
    return TextButtonTheme(
      data: TextButtonThemeData(
        style: base.copyWith(
          textStyle: WidgetStatePropertyAll(
            KubusTypography.content(fontSize: 15, fontWeight: FontWeight.w600)
                .copyWith(decoration: TextDecoration.underline),
          ),
        ),
      ),
      child: child,
    );
  }
}
