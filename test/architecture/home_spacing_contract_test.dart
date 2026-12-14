import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _familySpacingSteps = <num>{0, 8, 13, 21, 34, 55, 89, 144};

// The gallery stagger is measured as one family stair step per column.
const _approvedStairGeometryConstants = <String>{'_homeGalleryStairStep'};

// These named values express structural columns and identity widths, not gaps.
const _approvedStructuralLayoutConstants = <String>{
  '_homeHeaderCompactIdentityWidth',
  '_homeHeaderSeparateIdentityWidth',
  '_homeTitleColumnSpan',
  'homeNoSpacing',
};

// No sub-8 optical insets remain in Home. Add a named constant here only when
// its declaration has the one-line optical alignment reason required by review.
const _approvedOpticalInsetConstants = <String>{};

void main() {
  test('Home layout spacing uses the family scale', () async {
    final paths = <String>{
      ...Directory('lib/widgets/home')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .map((file) => file.path.replaceAll('\\', '/')),
      'lib/screens/home_metrics.dart',
    }.toList()
      ..sort();
    final violations = <String>[];
    final combinedSource = StringBuffer();

    for (final path in paths) {
      final source = _maskDartNonCode(await File(path).readAsString());
      combinedSource.writeln(source);
      _inspectFile(path, source, violations);
    }

    for (final name in _approvedStairGeometryConstants) {
      final declaration = RegExp(
        r'\bconst\s+(?:double\s+)?' +
            RegExp.escape(name) +
            r'\s*=\s*KubusSpace\.s34\s*;',
      );
      if (!declaration.hasMatch(combinedSource.toString())) {
        violations
            .add('Home gallery stair constant $name must use KubusSpace.s34');
      }
    }

    expect(
      violations,
      isEmpty,
      reason: 'Use KubusSpace steps in Home layout arguments:\n'
          '${violations.join('\n')}',
    );
  });
  test('spacing guard rejects directional literals and raw spacing constants',
      () {
    const source = '''
const double offScaleGap = 17;
const double hiddenInset = 21;
Padding(padding: EdgeInsetsDirectional.only(start: 8));
SizedBox(height: 8 + 8);
Column(spacing: offScaleGap);
Row(gap: hiddenInset);
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);

    expect(violations, hasLength(6));
    expect(violations.join('\n'), contains('EdgeInsets argument contains 8'));
    expect(
      violations.join('\n'),
      contains('off-scale spacing constant offScaleGap = 17'),
    );
    expect(violations.join('\n'),
        contains('off-scale spacing constant offScaleGap'));
    expect(violations.join('\n'), contains('raw numeric constant hiddenInset'));
  });
}

void _inspectCalls(
  String path,
  String source,
  RegExp callPattern, {
  required bool inspectAllArguments,
  required List<String> violations,
}) {
  for (final call in callPattern.allMatches(source)) {
    final open = source.indexOf('(', call.start);
    final close = _matchingClose(source, open);
    if (close == null) continue;

    for (final (start, end) in _topLevelArguments(source, open + 1, close)) {
      if (inspectAllArguments) {
        _inspectExpression(
          path,
          source,
          start,
          end,
          'EdgeInsets argument',
          violations,
        );
        continue;
      }

      final colon = _topLevelColon(source, start, end);
      if (colon == null) continue;
      final name = source.substring(start, colon).trim();
      if (name == 'width' || name == 'height') {
        _inspectExpression(
          path,
          source,
          colon + 1,
          end,
          'SizedBox.$name',
          violations,
        );
      }
    }
  }
}

void _inspectFile(String path, String source, List<String> violations) {
  _inspectCalls(
    path,
    source,
    RegExp(r'\bEdgeInsets(?:Directional)?(?:\.[A-Za-z_]\w*)?\s*\('),
    inspectAllArguments: true,
    violations: violations,
  );
  _inspectCalls(
    path,
    source,
    RegExp(r'\bSizedBox\s*\('),
    inspectAllArguments: false,
    violations: violations,
  );
  _inspectGapArguments(path, source, violations);
  _inspectLocalSpacingConstants(path, source, violations);
}

void _inspectGapArguments(
  String path,
  String source,
  List<String> violations,
) {
  final pattern = RegExp(
    r'(?<![\w.])\b(gap|gutter|[A-Za-z_]\w*(?:Gap|Inset)|(?:run)?[Ss]pacing)\s*:',
  );
  for (final match in pattern.allMatches(source)) {
    final end = _topLevelArgumentEnd(source, match.end);
    _inspectExpression(
      path,
      source,
      match.end,
      end,
      match[1]!,
      violations,
    );
  }
}

void _inspectExpression(
  String path,
  String source,
  int start,
  int end,
  String kind,
  List<String> violations,
) {
  final expression = source.substring(start, end);
  for (final optical
      in RegExp(r'\b[A-Za-z_]\w*OpticalInset\b').allMatches(expression)) {
    final name = optical[0]!;
    if (!_approvedOpticalInsetConstants.contains(name) ||
        kind != 'EdgeInsets argument') {
      violations.add(
        '${_location(path, source, start + optical.start)}: '
        '$kind uses unapproved optical inset $name',
      );
    }
  }

  for (final literal in RegExp(
    r'(?<![A-Za-z0-9_$])[-+]?(?:\d+(?:\.\d*)?|\.\d+)(?![A-Za-z0-9_$])',
  ).allMatches(expression)) {
    violations.add(
      '${_location(path, source, start + literal.start)}: '
      '$kind contains ${literal[0]}',
    );
  }

  for (final declaration in _numericConstantDeclarations(source)) {
    final name = declaration.$1;
    if (!RegExp(r'\b' + RegExp.escape(name) + r'\b').hasMatch(expression)) {
      continue;
    }
    if (_approvedStructuralLayoutConstants.contains(name) ||
        _approvedStairGeometryConstants.contains(name)) {
      continue;
    }
    violations.add(
      '${_location(path, source, start)}: $kind uses raw numeric constant $name',
    );
  }
}

void _inspectLocalSpacingConstants(
  String path,
  String source,
  List<String> violations,
) {
  for (final declaration in _numericConstantDeclarations(source)) {
    final name = declaration.$1;
    final value = declaration.$2;
    if (_approvedStructuralLayoutConstants.contains(name) ||
        _approvedStairGeometryConstants.contains(name) ||
        !_looksLikeSpacingName(name) ||
        _familySpacingSteps.contains(value)) {
      continue;
    }
    violations.add(
      '${_location(path, source, declaration.$3)}: '
      'off-scale spacing constant $name = $value',
    );
  }
}

List<(String, num, int)> _numericConstantDeclarations(String source) =>
    <(String, num, int)>[
      for (final declaration in RegExp(
        r'\b(?:const|final)\s+(?:(?:double|int|num)\s+)?'
        r'([A-Za-z_]\w*)\s*=\s*([-+]?(?:\d+(?:\.\d*)?|\.\d+))\s*;',
      ).allMatches(source))
        if (num.tryParse(declaration[2]!) case final num value)
          (declaration[1]!, value, declaration.start),
    ];

bool _looksLikeSpacingName(String name) => RegExp(
      r'(?:space|spacing|gap|padding|inset|stagger|step|offset)',
      caseSensitive: false,
    ).hasMatch(name);

List<(int, int)> _topLevelArguments(String source, int start, int end) {
  final arguments = <(int, int)>[];
  var argumentStart = start;
  var depth = 0;
  for (var index = start; index < end; index++) {
    final character = source[index];
    if (_isOpening(character)) {
      depth++;
    } else if (_isClosing(character)) {
      depth--;
    } else if (character == ',' && depth == 0) {
      if (source.substring(argumentStart, index).trim().isNotEmpty) {
        arguments.add((argumentStart, index));
      }
      argumentStart = index + 1;
    }
  }
  if (source.substring(argumentStart, end).trim().isNotEmpty) {
    arguments.add((argumentStart, end));
  }
  return arguments;
}

int? _topLevelColon(String source, int start, int end) {
  var depth = 0;
  for (var index = start; index < end; index++) {
    final character = source[index];
    if (_isOpening(character)) {
      depth++;
    } else if (_isClosing(character)) {
      depth--;
    } else if (character == ':' && depth == 0) {
      return index;
    }
  }
  return null;
}

int _topLevelArgumentEnd(String source, int start) {
  var depth = 0;
  for (var index = start; index < source.length; index++) {
    final character = source[index];
    if (_isOpening(character)) {
      depth++;
    } else if (_isClosing(character)) {
      if (depth == 0) return index;
      depth--;
    } else if (character == ',' && depth == 0) {
      return index;
    }
  }
  return source.length;
}

int? _matchingClose(String source, int openingIndex) {
  final closings = <String>[];
  for (var index = openingIndex; index < source.length; index++) {
    final character = source[index];
    if (character == '(') {
      closings.add(')');
    } else if (character == '[') {
      closings.add(']');
    } else if (character == '{') {
      closings.add('}');
    } else if (_isClosing(character)) {
      if (closings.isEmpty || closings.removeLast() != character) return null;
      if (closings.isEmpty) return index;
    }
  }
  return null;
}

bool _isOpening(String character) =>
    character == '(' || character == '[' || character == '{';

bool _isClosing(String character) =>
    character == ')' || character == ']' || character == '}';

String _location(String path, String source, int offset) =>
    '$path:${'\n'.allMatches(source.substring(0, offset)).length + 1}';

String _maskDartNonCode(String source) {
  final characters = source.codeUnits.toList();
  void blank(int start, int end) {
    for (var index = start; index < end; index++) {
      if (characters[index] != 10 && characters[index] != 13) {
        characters[index] = 32;
      }
    }
  }

  var index = 0;
  while (index < characters.length) {
    if (characters[index] == 47 &&
        index + 1 < characters.length &&
        characters[index + 1] == 47) {
      final start = index;
      while (index < characters.length &&
          characters[index] != 10 &&
          characters[index] != 13) {
        index++;
      }
      blank(start, index);
      continue;
    }
    if (characters[index] == 47 &&
        index + 1 < characters.length &&
        characters[index + 1] == 42) {
      final start = index;
      index += 2;
      while (index + 1 < characters.length &&
          !(characters[index] == 42 && characters[index + 1] == 47)) {
        index++;
      }
      index = index + 1 < characters.length ? index + 2 : characters.length;
      blank(start, index);
      continue;
    }
    final quote = characters[index];
    if (quote != 39 && quote != 34) {
      index++;
      continue;
    }

    final start = index;
    final triple = index + 2 < characters.length &&
        characters[index + 1] == quote &&
        characters[index + 2] == quote;
    final delimiterLength = triple ? 3 : 1;
    final raw = index > 0 &&
        (characters[index - 1] == 114 || characters[index - 1] == 82) &&
        (index < 2 || !_isIdentifierCharacter(characters[index - 2]));
    index += delimiterLength;
    while (index < characters.length) {
      if (!triple && !raw && characters[index] == 92) {
        index += index + 1 < characters.length ? 2 : 1;
        continue;
      }
      if (characters[index] == quote &&
          (!triple ||
              (index + 2 < characters.length &&
                  characters[index + 1] == quote &&
                  characters[index + 2] == quote))) {
        index += delimiterLength;
        break;
      }
      index++;
    }
    blank(start, index);
  }
  return String.fromCharCodes(characters);
}

bool _isIdentifierCharacter(int character) =>
    (character >= 48 && character <= 57) ||
    (character >= 65 && character <= 90) ||
    (character >= 97 && character <= 122) ||
    character == 95 ||
    character == 36;
