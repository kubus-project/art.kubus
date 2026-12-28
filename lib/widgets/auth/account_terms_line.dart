import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../auth_entry_controls.dart';
import '../legal_document_link_action.dart';

/// The account-creation sentence, with keyboard accessible links to both
/// published legal documents.
class AccountTermsLine extends StatelessWidget {
  const AccountTermsLine({super.key});

  static const _termsMarker = '\uE000';
  static const _privacyMarker = '\uE001';
  static const _hitHeight = 44.0;
  static const _verticalInset = 13.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final terms = l10n.accountTermsTerms;
    final privacy = l10n.accountTermsPrivacy;
    final sentence = l10n.accountTermsSentence(_termsMarker, _privacyMarker);
    final familyType = KubusFamilyType.of(context);
    final textStyle = familyType.small.copyWith(
      color: KubusFamilyColors.of(context).secondary,
    );
    final houseLinkStyle = authTextActionStyle(
      context,
      text: familyType.link,
    );
    final visibleLinkStyle = (houseLinkStyle.textStyle?.resolve(
              const <WidgetState>{},
            ) ??
            familyType.link)
        .copyWith(
      color: houseLinkStyle.foregroundColor?.resolve(const <WidgetState>{}),
    );
    final parts = _splitSentence(sentence, terms, privacy, visibleLinkStyle);
    final spokenSentence = l10n.accountTermsSentence(terms, privacy);

    return LayoutBuilder(
      builder: (context, constraints) {
        final direction = Directionality.of(context);
        final textScaler = MediaQuery.textScalerOf(context);
        final painter = TextPainter(
          text: TextSpan(style: textStyle, children: parts.spans),
          textDirection: direction,
          textScaler: textScaler,
          locale: Localizations.localeOf(context),
        );
        if (constraints.maxWidth.isFinite) {
          painter.layout(maxWidth: constraints.maxWidth);
        } else {
          painter.layout();
        }
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : painter.width;
        final height = (_verticalInset + painter.height + _verticalInset)
            .clamp(_hitHeight, double.infinity)
            .toDouble();

        List<TextBox> linkBoxes(_AccountTermsRange range) =>
            painter.getBoxesForSelection(
              TextSelection(baseOffset: range.start, extentOffset: range.end),
            );

        double targetWidthFor(double painted) => width <= _hitHeight
            ? width
            : painted.clamp(_hitHeight, width).toDouble();

        // Every line a link stands on answers for that link. The 44 px targets
        // reach over the neighbouring lines, so the words themselves go first.
        List<Widget> wordTargets() {
          final links = <(TextBox, LegalDocument)>[
            for (final box in linkBoxes(parts.terms))
              (box, LegalDocument.termsOfUse),
            for (final box in linkBoxes(parts.privacy))
              (box, LegalDocument.privacyPolicy),
          ];
          final lines = <int>{for (final link in links) link.$1.top.round()};
          if (lines.length < 2) return const <Widget>[];
          return <Widget>[
            for (final (box, document) in links)
              Positioned(
                left: ((box.left +
                            box.right -
                            targetWidthFor(box.right - box.left)) /
                        2)
                    .clamp(0.0, width - targetWidthFor(box.right - box.left))
                    .toDouble(),
                top: (_verticalInset + (box.top + box.bottom - _hitHeight) / 2)
                    .clamp(0.0, height - _hitHeight)
                    .toDouble(),
                width: targetWidthFor(box.right - box.left),
                height: _hitHeight,
                child: ExcludeSemantics(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => openLegalDocument(context, document),
                    ),
                  ),
                ),
              ),
          ];
        }

        Widget linkTarget({
          required _AccountTermsRange range,
          required String label,
          required LegalDocument document,
        }) {
          final boxes = linkBoxes(range);
          if (boxes.isEmpty) return const SizedBox.shrink();
          var left = boxes.first.left;
          var right = boxes.first.right;
          // The button stands on the link's first line; [wordTargets] answer
          // for the others, and the sentence beside them opens nothing.
          for (final box in boxes.skip(1)) {
            if (box.top.round() != boxes.first.top.round()) break;
            if (box.left < left) left = box.left;
            if (box.right > right) right = box.right;
          }
          final first = boxes.first;
          final centerY = _verticalInset + (first.top + first.bottom) / 2;
          final top = (centerY - _hitHeight / 2)
              .clamp(0.0, height - _hitHeight)
              .toDouble();
          final targetWidth = targetWidthFor(right - left);
          final targetLeft = ((left + right - targetWidth) / 2)
              .clamp(0.0, width - targetWidth)
              .toDouble();
          return Positioned(
            left: targetLeft,
            top: top,
            width: targetWidth,
            height: _hitHeight,
            child: Semantics(
              link: true,
              label: label,
              onTap: () => openLegalDocument(context, document),
              child: ExcludeSemantics(
                child: TextButton(
                  key: ValueKey<String>('account-terms-link-$label'),
                  style: ButtonStyle(
                    minimumSize: WidgetStatePropertyAll<Size>(
                      Size(targetWidth, _hitHeight),
                    ),
                    fixedSize: WidgetStatePropertyAll<Size>(
                      Size(targetWidth, _hitHeight),
                    ),
                    padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
                      EdgeInsets.zero,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    alignment: Alignment.center,
                    visualDensity: VisualDensity.standard,
                  ),
                  onPressed: () => openLegalDocument(context, document),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          );
        }

        return Semantics(
          container: true,
          label: spokenSentence,
          explicitChildNodes: true,
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: _verticalInset,
                  width: width,
                  child: ExcludeSemantics(
                    child: Text.rich(
                      TextSpan(style: textStyle, children: parts.spans),
                      key: const ValueKey<String>('account-terms-sentence'),
                      textAlign: TextAlign.start,
                      textWidthBasis: TextWidthBasis.parent,
                      softWrap: true,
                      overflow: TextOverflow.visible,
                    ),
                  ),
                ),
                linkTarget(
                  range: parts.terms,
                  label: terms,
                  document: LegalDocument.termsOfUse,
                ),
                linkTarget(
                  range: parts.privacy,
                  label: privacy,
                  document: LegalDocument.privacyPolicy,
                ),
                ...wordTargets(),
              ],
            ),
          ),
        );
      },
    );
  }

  static _AccountTermsParts _splitSentence(
    String sentence,
    String termsLabel,
    String privacyLabel,
    TextStyle linkStyle,
  ) {
    final spans = <InlineSpan>[];
    final visible = StringBuffer();
    _AccountTermsRange? terms;
    _AccountTermsRange? privacy;
    var cursor = 0;

    while (cursor < sentence.length) {
      final termsAt = sentence.indexOf(_termsMarker, cursor);
      final privacyAt = sentence.indexOf(_privacyMarker, cursor);
      final nextAt = termsAt < 0
          ? privacyAt
          : privacyAt < 0
              ? termsAt
              : (termsAt < privacyAt ? termsAt : privacyAt);
      if (nextAt < 0) {
        final plain = sentence.substring(cursor);
        spans.add(TextSpan(text: plain));
        visible.write(plain);
        break;
      }
      if (nextAt > cursor) {
        final plain = sentence.substring(cursor, nextAt);
        spans.add(TextSpan(text: plain));
        visible.write(plain);
      }

      final isTerms = nextAt == termsAt;
      final marker = isTerms ? _termsMarker : _privacyMarker;
      final label = isTerms ? termsLabel : privacyLabel;
      final start = visible.length;
      visible.write(label);
      spans.add(TextSpan(text: label, style: linkStyle));
      final range = _AccountTermsRange(start, visible.length);
      if (isTerms) {
        terms = range;
      } else {
        privacy = range;
      }
      cursor = nextAt + marker.length;
    }

    return _AccountTermsParts(
      spans: spans,
      terms: terms ?? const _AccountTermsRange(0, 0),
      privacy: privacy ?? const _AccountTermsRange(0, 0),
    );
  }
}

class _AccountTermsRange {
  const _AccountTermsRange(this.start, this.end);

  final int start;
  final int end;
}

class _AccountTermsParts {
  const _AccountTermsParts({
    required this.spans,
    required this.terms,
    required this.privacy,
  });

  final List<InlineSpan> spans;
  final _AccountTermsRange terms;
  final _AccountTermsRange privacy;
}
