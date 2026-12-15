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
};

// homeNoSpacing is an explicit zero used where a composed block meets its neighbor.
const _approvedZeroSpacingConstants = <String>{'homeNoSpacing'};

// Badge placement is geometric, not a spacing step; it is valid only on a
// Positioned edge and its declaration must explain the alignment.
const _approvedPositionedGeometryConstants = <String>{
  '_homeUnreadDotOffset',
};

// No sub-8 optical insets remain in Home. Add a named constant here only when
// its declaration has the one-line optical alignment reason required by review.
const _approvedOpticalInsetConstants = <String>{};

void main() {
  test('Home layout spacing uses the family scale', () async {
    final paths = _homeSourcePaths().toList()..sort();
    final violations = <String>[];
    final combinedSource = StringBuffer();
    final combinedRawSource = StringBuffer();

    for (final path in paths) {
      final rawSource = await File(path).readAsString();
      final source = _maskDartNonCode(rawSource);
      combinedSource.writeln(source);
      combinedRawSource.writeln(rawSource);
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
    for (final name in _approvedPositionedGeometryConstants) {
      final declaration = RegExp(
        r'//[^\r\n]*[A-Za-z][^\r\n]*\r?\n[ \t]*const\s+(?:double\s+)?' +
            RegExp.escape(name) +
            r'\s*=\s*[^;]+;',
      );
      if (!declaration.hasMatch(combinedRawSource.toString())) {
        violations.add(
          'Home positioned geometry constant $name needs a one-line reason',
        );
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

  test(
      'spacing guard catches split constructors, Positioned, arithmetic, '
      'and local constants', () {
    const source = '''
const double localBadgeOffset = 17;
Padding(padding: EdgeInsets
    .only(top: 4));
Padding(padding: EdgeInsetsDirectional
    .symmetric(horizontal: KubusSpace.s8 + 4));
Padding(padding: EdgeInsets.fromLTRB(4, 8, 13, 21));
Positioned(
  top: localBadgeOffset,
  left: 8 + 8,
  right: KubusSpace.s21,
  bottom: 17,
);
SizedBox(height: KubusSpace.s8 + 8);
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);
    final report = violations.join('\n');

    expect(report, contains('EdgeInsets argument contains 4'));
    expect(report, contains('EdgeInsets argument contains 8'));
    expect(report,
        contains('Positioned.top uses raw numeric constant localBadgeOffset'));
    expect(report, contains('Positioned.left contains 8'));
    expect(report, contains('Positioned.bottom contains 17'));
    expect(report, contains('SizedBox.height contains 8'));
    expect(
        report, contains('off-scale spacing constant localBadgeOffset = 17'));
  });

  test('spacing guard rejects arithmetic spacing constants at their use sites',
      () {
    const source = '''
const double baseGap = 8;
const double panelGap = KubusSpace.s8 * 2;
Column(spacing: panelGap);
const double computedGap = baseGap * 2;
Row(gap: computedGap);
final trailingInset = index == items.length - 1 ? 0.0 : cardSpacing;
EdgeInsets.only(right: trailingInset);
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);

    expect(violations, hasLength(2));
    expect(violations.join('\n'), contains('arithmetic constant panelGap'));
    expect(violations.join('\n'), contains('arithmetic constant computedGap'));
  });

  test('spacing guard inspects alternate Positioned and grid gap spellings',
      () {
    const source = '''
PositionedDirectional(start: 17, bottom: 8);
Positioned.directional(
  textDirection: TextDirection.ltr,
  end: 4,
  top: KubusSpace.s8,
);
Positioned.fromRect(rect: Rect.fromLTWH(0, 4, 20, 20));
GridView(
  mainAxisSpacing: 4,
  crossAxisSpacing: 13,
);
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);
    final report = violations.join('\n');

    expect(report, contains('PositionedDirectional.start contains 17'));
    expect(report, contains('Positioned.directional.end contains 4'));
    expect(report, contains('Positioned.fromRect.rect contains 4'));
    expect(report, contains('mainAxisSpacing contains 4'));
    expect(report, contains('crossAxisSpacing contains 13'));
  });

  test('spacing guard checks square boxes used as spacers', () {
    const source = '''
Row(children: [first, SizedBox.square(dimension: 17), last]);
Row(children: [first, SizedBox.square(dimension: KubusSpace.s8), last]);
Row(children: [first, SizedBox.square(dimension: 17, child: SizedBox.shrink()), last]);
Row(children: [first, SizedBox.square(dimension: 48, child: icon), last]);
ColoredBox(color: color, child: SizedBox.square(dimension: 13));
Positioned(child: SizedBox.square(dimension: 9));
SizedBox(height: 17, child: icon);
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);

    expect(violations, hasLength(2));
    expect(
      violations.every(
        (violation) =>
            violation.contains('SizedBox.square.dimension contains 17'),
      ),
      isTrue,
    );
  });

  test('spacing guard checks Container dimensions used as spacers', () {
    const source = '''
Column(children: [first, Container(height: 17), last]);
Column(children: [first, Container(height: KubusSpace.s8), last]);
Column(children: [Container(height: 17, child: Text('content'))]);
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);

    expect(violations, hasLength(1));
    expect(violations.single, contains('Container.height contains 17'));
  });

  test('spacing guard treats an empty SizedBox child as a spacer', () {
    const source = '''
Column(children: [first, Container(height: 17, child: SizedBox()), last]);
Row(children: [first, SizedBox.square(dimension: 17, child: const SizedBox()), last]);
Column(children: [Container(height: 17, child: SizedBox(child: Text('content')))]);
Row(children: [SizedBox.square(dimension: 17, child: SizedBox(child: Text('content')))]);
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);

    expect(violations, hasLength(2));
    expect(
      violations.join('\n'),
      contains('Container.height contains 17'),
    );
    expect(
      violations.join('\n'),
      contains('SizedBox.square.dimension contains 17'),
    );
  });

  test('the unread badge geometry is allowed only as a Positioned offset', () {
    const source = '''
Positioned(top: _homeUnreadDotOffset);
Padding(padding: EdgeInsets.only(top: _homeUnreadDotOffset));
''';
    final violations = <String>[];
    _inspectFile('fixture.dart', _maskDartNonCode(source), violations);

    expect(violations, hasLength(1));
    expect(violations.single, contains('unapproved positioned geometry'));
  });
}

Set<String> _homeSourcePaths() => <String>{
      ...Directory('lib/widgets/home')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .map((file) => file.path.replaceAll('\\', '/')),
      for (final path in <String>[
        'lib/screens/home_updates_screen.dart',
        'lib/screens/home_metrics.dart',
        'lib/screens/home_screen.dart',
        'lib/screens/desktop/desktop_home_screen.dart',
      ])
        if (File(path).existsSync()) path,
    };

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

    final arguments = _topLevelArguments(source, open + 1, close);
    final hasChild = !inspectAllArguments &&
        arguments.any((argument) {
          final colon = _topLevelColon(source, argument.$1, argument.$2);
          return colon != null &&
              source.substring(argument.$1, colon).trim() == 'child';
        });
    for (final (start, end) in arguments) {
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
      if (hasChild) continue;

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
    RegExp(r'\bEdgeInsets(?:Directional)?\s*(?:\.\s*[A-Za-z_]\w*)?\s*\('),
    inspectAllArguments: true,
    violations: violations,
  );
  _inspectCalls(
    path,
    source,
    RegExp(r'\bSizedBox\s*(?:\.\s*[A-Za-z_]\w*)?\s*\('),
    inspectAllArguments: false,
    violations: violations,
  );
  _inspectContainerSpacers(path, source, violations);
  _inspectSquareSpacers(path, source, violations);
  _inspectPositionedOffsets(path, source, violations);
  _inspectGapArguments(path, source, violations);
  _inspectLocalSpacingConstants(path, source, violations);
}

void _inspectContainerSpacers(
  String path,
  String source,
  List<String> violations,
) {
  final pattern = RegExp(r'\bContainer\s*\(');
  for (final call in pattern.allMatches(source)) {
    final open = source.indexOf('(', call.start);
    final close = _matchingClose(source, open);
    if (close == null) continue;
    final arguments = _topLevelArguments(source, open + 1, close);
    final childArguments = arguments.where((argument) {
      final colon = _topLevelColon(source, argument.$1, argument.$2);
      return colon != null &&
          source.substring(argument.$1, colon).trim() == 'child';
    }).toList();
    final childArgument = childArguments.isEmpty ? null : childArguments.first;
    final childColon = childArgument == null
        ? null
        : _topLevelColon(source, childArgument.$1, childArgument.$2);
    final childIsSpacer = childArgument == null ||
        _isEmptySpacerChild(
          source.substring(childColon! + 1, childArgument.$2).trim(),
        );
    if (!childIsSpacer) continue;
    for (final (start, end) in arguments) {
      final colon = _topLevelColon(source, start, end);
      if (colon == null) continue;
      final name = source.substring(start, colon).trim();
      if (name != 'width' && name != 'height') continue;
      _inspectExpression(
        path,
        source,
        colon + 1,
        end,
        'Container.$name',
        violations,
      );
    }
  }
}

void _inspectPositionedOffsets(
  String path,
  String source,
  List<String> violations,
) {
  final pattern = RegExp(
    r'\b(PositionedDirectional|Positioned)\s*'
    r'(?:\.\s*(directional|fromRect))?\s*\(',
  );
  for (final call in pattern.allMatches(source)) {
    final open = source.indexOf('(', call.start);
    final close = _matchingClose(source, open);
    if (close == null) continue;
    final className = call[1]!;
    final constructor = call[2];
    final offsets =
        className == 'PositionedDirectional' || constructor == 'directional'
            ? const <String>{'top', 'start', 'end', 'bottom'}
            : const <String>{'top', 'left', 'right', 'bottom'};
    for (final (start, end) in _topLevelArguments(source, open + 1, close)) {
      final colon = _topLevelColon(source, start, end);
      if (colon == null) continue;
      final name = source.substring(start, colon).trim();
      if (constructor == 'fromRect' && name == 'rect') {
        _inspectExpression(
          path,
          source,
          colon + 1,
          end,
          'Positioned.fromRect.rect',
          violations,
        );
        continue;
      }
      if (!offsets.contains(name)) continue;
      _inspectExpression(
        path,
        source,
        colon + 1,
        end,
        '$className${constructor == null ? '' : '.$constructor'}.$name',
        violations,
      );
    }
  }
}

void _inspectSquareSpacers(
  String path,
  String source,
  List<String> violations,
) {
  final pattern = RegExp(r'\bSizedBox\s*\.\s*square\s*\(');
  for (final call in pattern.allMatches(source)) {
    if (_insideNonSpacingGeometry(source, call.start)) continue;
    final open = source.indexOf('(', call.start);
    final close = _matchingClose(source, open);
    if (close == null) continue;
    final arguments = _topLevelArguments(source, open + 1, close);
    final childArguments = arguments.where((argument) {
      final colon = _topLevelColon(source, argument.$1, argument.$2);
      return colon != null &&
          source.substring(argument.$1, colon).trim() == 'child';
    }).toList();
    final childArgument = childArguments.isEmpty ? null : childArguments.first;
    final childColon = childArgument == null
        ? null
        : _topLevelColon(source, childArgument.$1, childArgument.$2);
    final childIsSpacer = childArgument == null ||
        _isEmptySpacerChild(
          source.substring(childColon! + 1, childArgument.$2).trim(),
        );
    if (!childIsSpacer) continue;
    for (final (start, end) in arguments) {
      final colon = _topLevelColon(source, start, end);
      if (colon == null ||
          source.substring(start, colon).trim() != 'dimension') {
        continue;
      }
      _inspectExpression(
        path,
        source,
        colon + 1,
        end,
        'SizedBox.square.dimension',
        violations,
      );
    }
  }
}

bool _isEmptySpacerChild(String expression) =>
    RegExp(r'^(?:const\s+)?SizedBox\s*\.\s*shrink\s*\(\s*\)$')
        .hasMatch(expression) ||
    RegExp(r'^(?:const\s+)?SizedBox\s*\(\s*\)$').hasMatch(expression);

bool _insideNonSpacingGeometry(String source, int offset) {
  final pattern = RegExp(
    r'\b(PositionedDirectional|Positioned|ColoredBox)\s*'
    r'(?:\.\s*(?:directional|fromRect))?\s*\(',
  );
  for (final call in pattern.allMatches(source)) {
    if (call.start >= offset) break;
    final open = source.indexOf('(', call.start);
    final close = _matchingClose(source, open);
    if (close != null && offset < close) return true;
  }
  return false;
}

void _inspectGapArguments(
  String path,
  String source,
  List<String> violations,
) {
  final pattern = RegExp(
    r'(?<![\w.])\b(gap|gutter|mainAxisSpacing|crossAxisSpacing|'
    r'[A-Za-z_]\w*(?:Gap|Inset)|(?:run)?[Ss]pacing)\s*:',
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
  for (final declaration in _constantInitializers(source)) {
    final name = declaration.$1;
    final initializer = declaration.$2;
    final approvedPositionedGeometry =
        _approvedPositionedGeometryConstants.contains(name) &&
            kind.startsWith('Positioned.');
    if (!_hasArithmeticInitializer(initializer) ||
        approvedPositionedGeometry ||
        !RegExp(r'\b' + RegExp.escape(name) + r'\b').hasMatch(expression)) {
      continue;
    }
    violations.add(
      '${_location(path, source, start)}: $kind uses arithmetic constant $name',
    );
  }
  for (final name in _approvedPositionedGeometryConstants) {
    if (RegExp(r'\b' + RegExp.escape(name) + r'\b').hasMatch(expression) &&
        !kind.startsWith('Positioned.')) {
      violations.add(
        '${_location(path, source, start)}: $kind uses unapproved positioned geometry $name',
      );
    }
  }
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
        _approvedStairGeometryConstants.contains(name) ||
        _approvedZeroSpacingConstants.contains(name)) {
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
      for (final declaration in _constantInitializers(source))
        if (num.tryParse(declaration.$2) case final num value)
          (declaration.$1, value, declaration.$3),
    ];

List<(String, String, int)> _constantInitializers(String source) =>
    <(String, String, int)>[
      for (final declaration in RegExp(
        r'\b(?:const|final)\s+(?:(?:double|int|num)\s+)?'
        r'([A-Za-z_]\w*)\s*=\s*([^;]+);',
      ).allMatches(source))
        (declaration[1]!, declaration[2]!.trim(), declaration.start),
    ];

bool _hasArithmeticInitializer(String initializer) {
  if (RegExp(r'[?:=!<>]').hasMatch(initializer) ||
      !RegExp(r'^[A-Za-z0-9_$.()+\-*/%~\s]+$').hasMatch(initializer)) {
    return false;
  }
  return RegExp(
    r'(?:[A-Za-z_]\w*(?:\s*\.\s*[A-Za-z_]\w*)*|'
    r'(?:\d+(?:\.\d*)?|\.\d+))\s*'
    r'(?:\+|-|\*|/|%|~/)\s*'
    r'(?:[A-Za-z_]\w*(?:\s*\.\s*[A-Za-z_]\w*)*|'
    r'(?:\d+(?:\.\d*)?|\.\d+))',
  ).hasMatch(initializer);
}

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
