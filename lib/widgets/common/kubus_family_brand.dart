import 'package:flutter/material.dart';

/// Styles the letters of the kubus family name wherever they are displayed.
///
/// The text remains byte for byte the same for selection, copy and assistive
/// technology. URLs, e-mail addresses and handles stay as written; a tag such as
/// #art.kubus wears the name's letters like any other mention.
class KubusFamilyBrandText extends StatelessWidget {
  const KubusFamilyBrandText(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.textAlign,
    this.textDirection,
    this.semanticsLabel,
    this.selectable = false,
  }) : richText = null;

  const KubusFamilyBrandText.rich(
    this.richText, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.textAlign,
    this.textDirection,
    this.semanticsLabel,
    this.selectable = false,
  }) : data = '';

  final String data;
  final TextSpan? richText;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final String? semanticsLabel;
  final bool selectable;

  static final RegExp _brandToken = RegExp(
    RegExp.escape('kubus'),
    caseSensitive: false,
  );
  static final RegExp _nodeSuffix = RegExp(
    r'\s+Node(?![A-Za-z0-9_-])',
    caseSensitive: false,
  );
  static const Set<String> _slovenianCases = <String>{
    'a',
    'u',
    'om',
    'i',
    'ov',
    'e',
    'ih',
  };

  /// The single source of truth for which exact letters receive wordmark style.
  static List<TextRange> styledRanges(String text) {
    final ranges = <TextRange>[];
    for (final match in _brandToken.allMatches(text)) {
      if (_isBrandWord(text, match)) {
        ranges.add(TextRange(start: match.start, end: match.end));
      }
    }
    return List<TextRange>.unmodifiable(ranges);
  }

  static bool containsBrandToken(String text) => styledRanges(text).isNotEmpty;

  static TextSpan span(String text, {TextStyle? style}) =>
      _spanForRanges(text, styledRanges(text), style);

  static TextSpan _spanForRanges(
    String text,
    List<TextRange> ranges,
    TextStyle? style,
  ) {
    if (ranges.isEmpty) return TextSpan(text: text, style: style);

    final children = <InlineSpan>[];
    var cursor = 0;
    for (final range in ranges) {
      final start = range.start;
      final end = range.end;
      final prefixStart = _wordmarkPrefixStart(text, start);
      if (prefixStart != null && prefixStart >= cursor) {
        if (cursor < prefixStart) {
          children.add(TextSpan(text: text.substring(cursor, prefixStart)));
        }
        children.add(
          TextSpan(
            text: text.substring(prefixStart, start),
            style: _regularRunStyle(style),
          ),
        );
      } else if (cursor < start) {
        children.add(TextSpan(text: text.substring(cursor, start)));
      }

      children.add(
        TextSpan(
          text: text.substring(start, end),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
      cursor = end;

      final suffix = _nodeSuffix.matchAsPrefix(text, end);
      if (suffix != null) {
        children.add(
          TextSpan(
            text: text.substring(end, suffix.end),
            style: _regularRunStyle(style),
          ),
        );
        cursor = suffix.end;
      }
    }
    if (cursor < text.length) {
      children.add(TextSpan(text: text.substring(cursor)));
    }
    return TextSpan(style: style, children: children);
  }

  static TextSpan _styleRichSpan(TextSpan root) {
    final children = <InlineSpan>[];
    final text = root.text;
    if (text != null) {
      final ranges = styledRanges(text);
      if (ranges.isEmpty) {
        children.add(_richTextRun(root, text, style: root.style));
      } else {
        var cursor = 0;
        for (final range in ranges) {
          final prefixStart = _wordmarkPrefixStart(text, range.start);
          if (prefixStart != null && prefixStart >= cursor) {
            if (cursor < prefixStart) {
              children.add(
                _richTextRun(root, text.substring(cursor, prefixStart)),
              );
            }
            children.add(
              _richTextRun(
                root,
                text.substring(prefixStart, range.start),
                style: _regularRunStyle(root.style),
              ),
            );
          } else if (cursor < range.start) {
            children.add(
              _richTextRun(root, text.substring(cursor, range.start)),
            );
          }
          children.add(
            _richTextRun(
              root,
              text.substring(range.start, range.end),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
              ),
            ),
          );
          cursor = range.end;

          final suffix = _nodeSuffix.matchAsPrefix(text, range.end);
          if (suffix != null) {
            children.add(
              _richTextRun(
                root,
                text.substring(range.end, suffix.end),
                style: _regularRunStyle(root.style),
              ),
            );
            cursor = suffix.end;
          }
        }
        if (cursor < text.length) {
          children.add(_richTextRun(root, text.substring(cursor)));
        }
      }
    }
    for (final child in root.children ?? const <InlineSpan>[]) {
      children.add(child is TextSpan ? _styleRichSpan(child) : child);
    }

    return TextSpan(
      style: root.style,
      children: children.isEmpty ? null : children,
      recognizer: root.recognizer,
      semanticsLabel: root.semanticsLabel,
      mouseCursor: root.mouseCursor,
      onEnter: root.onEnter,
      onExit: root.onExit,
      locale: root.locale,
      spellOut: root.spellOut,
    );
  }

  static TextSpan _richTextRun(
    TextSpan source,
    String text, {
    TextStyle? style,
  }) =>
      TextSpan(
        text: text,
        style: style,
        recognizer: source.recognizer,
        mouseCursor: source.mouseCursor,
        onEnter: source.onEnter,
        onExit: source.onExit,
      );

  static final RegExp _wordCharacter = RegExp(r'[A-Za-z0-9_-]');
  static final RegExp _domainEnding = RegExp(r'\.[A-Za-z0-9-]');

  static bool _isWordCharacter(String character) =>
      _wordCharacter.hasMatch(character) ||
      character.toLowerCase() != character.toUpperCase();

  static bool _isBrandWord(String text, Match match) {
    final start = match.start;
    final end = match.end;
    final prefixStart = _wordmarkPrefixStart(text, start);

    if (start > 0) {
      final previous = text[start - 1];
      if (_isWordCharacter(previous) || previous == '@') {
        return false;
      }
      if (previous == '/' || previous == r'\') return false;
      if (previous == '.' && prefixStart == null) return false;
    }

    if (end < text.length) {
      final next = text[end];
      if (next == '@' || next == '#' || next == '/' || next == r'\') {
        return false;
      }
      if (_isWordCharacter(next)) {
        var wordEnd = end;
        while (wordEnd < text.length && _isWordCharacter(text[wordEnd])) {
          wordEnd += 1;
        }
        final suffix = text.substring(end, wordEnd).toLowerCase();
        if (!_slovenianCases.contains(suffix)) return false;
      }
      if (next == '.' &&
          end + 1 < text.length &&
          _isWordCharacter(text[end + 1])) {
        return false;
      }
    }

    return !_isAddressOrTag(text, start, end, prefixStart);
  }

  static bool _isAddressOrTag(
    String text,
    int start,
    int end,
    int? prefixStart,
  ) {
    var chunkStart = start;
    while (chunkStart > 0 && _isIdentifierCharacter(text[chunkStart - 1])) {
      chunkStart -= 1;
    }
    var chunkEnd = end;
    while (chunkEnd < text.length && _isIdentifierCharacter(text[chunkEnd])) {
      chunkEnd += 1;
    }
    while (chunkEnd > end && text[chunkEnd - 1] == '.') {
      chunkEnd -= 1;
    }

    final chunk = text.substring(chunkStart, chunkEnd);
    if (chunk.contains('@') ||
        chunk.lastIndexOf('#') > 0 ||
        chunk.contains('/') ||
        chunk.contains(r'\') ||
        chunk.contains('://')) {
      return true;
    }
    if (chunk.contains('.')) {
      if (prefixStart == null) return true;
      final trailingName = text.substring(end, chunkEnd);
      if (_domainEnding.hasMatch(trailingName)) return true;
    }
    return false;
  }

  static bool _isIdentifierCharacter(String character) =>
      _isWordCharacter(character) ||
      const <String>{'@', '#', '.', '/', r'\', ':', '?', '&', '=', '+'}
          .contains(character);

  static int? _wordmarkPrefixStart(String text, int kubusStart) {
    for (final prefix in const <String>['art.', 'node.']) {
      final start = kubusStart - prefix.length;
      if (start < 0 ||
          text.substring(start, kubusStart).toLowerCase() != prefix) {
        continue;
      }
      if (start > 0 &&
          (_isWordCharacter(text[start - 1]) ||
              const <String>{'.', '/', r'\', '@', ':'}
                  .contains(text[start - 1]))) {
        continue;
      }
      return start;
    }
    return null;
  }

  static TextStyle _regularRunStyle(TextStyle? baseStyle) =>
      (baseStyle ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w400,
        fontStyle: FontStyle.normal,
      );

  @override
  Widget build(BuildContext context) {
    final source = richText;
    final Widget text;
    if (source != null) {
      // No label of its own: one label over the whole text would hide its links
      // from a screen reader.
      text = Text.rich(
        _styleRichSpan(source),
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        softWrap: softWrap,
        textAlign: textAlign,
        textDirection: textDirection,
        semanticsLabel: semanticsLabel,
      );
    } else {
      final ranges = styledRanges(data);
      if (ranges.isEmpty) {
        text = Text(
          data,
          style: style,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap,
          textAlign: textAlign,
          textDirection: textDirection,
          semanticsLabel: semanticsLabel,
        );
      } else {
        text = Text.rich(
          _spanForRanges(data, ranges, style),
          style: style,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap,
          textAlign: textAlign,
          textDirection: textDirection,
          semanticsLabel: semanticsLabel ?? data,
        );
      }
    }

    return selectable ? SelectionArea(child: text) : text;
  }
}
