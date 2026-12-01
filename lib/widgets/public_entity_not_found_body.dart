import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../utils/design_tokens.dart';
import 'detail/detail_shell_tokens.dart';

/// The body a public collection or post shows once the server has answered
/// that it is gone (contract 5.1, ruling 27). The owner's sentence replaces the
/// failed-to-load text, and there is no retry: a removed page does not load on
/// a second try. "kubus" and "kubusu" are bold italic (contract 1.10).
class PublicEntityNotFoundBody extends StatelessWidget {
  const PublicEntityNotFoundBody({super.key});

  static final RegExp _brandWord = RegExp(
    r'\bkubus(?:u)?\b',
    caseSensitive: false,
  );

  /// The message as spans: the brand word in bold italic, the rest plain.
  static TextSpan messageSpan(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _brandWord.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return TextSpan(style: style, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final style = KubusTypography.inter(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface.withValues(alpha: 0.75),
    );
    return Padding(
      padding: const EdgeInsets.all(DetailSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off_outlined,
            size: 56,
            color: scheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: DetailSpacing.lg),
          Text.rich(
            messageSpan(l10n.publicEntityNotFoundMessage, style),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
