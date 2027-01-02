import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/map/marker_info_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../support/island_harness.dart' show islandReads;

ArtMarker _marker({LatLng position = const LatLng(46.0569, 14.5058)}) {
  return ArtMarker(
    id: 'marker-1',
    name: 'Cankarjev dom',
    description: 'A cultural centre.',
    position: position,
    type: ArtMarkerType.institution,
    createdAt: DateTime(2024),
    createdBy: 'uploader-wallet',
  );
}

Future<void> _pump(WidgetTester tester, ArtMarker marker) {
  // Tall enough that the action row is on screen without scrolling.
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ...islandReads(person: true),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MarkerInfoDetailScreen(marker: marker),
      ),
    ),
  );
}

// A map reference: a maps provider or library name, a map class from this app,
// or a variable named map. Not the Dart type (`Map<K, V>`, `is Map`) and not an
// iterable's `.map(...)` call, which any build method may contain.
final RegExp _mapReference = RegExp(
  r'\b(?:[Mm]aps|[Mm]ap[Ll]ibre|[Oo]pen[Ss]treet[Mm]ap)\b(?!\s*<)|'
  r'(?<![.\w])map\b(?!\s*[<(])|'
  r'[Mm]ap(?:Destination|Navigation|Screen|Marker|Overlay)',
);

// A class member or top-level function declaration line: a return type or
// modifier, then the name and its parameter list (dart format puts members at
// two spaces, top-level code at none). A statement in a top-level function body
// also sits at two spaces, so keyword statements and one-word calls are out.
final RegExp _memberDeclaration = RegExp(
  r'^ {0,2}(?!(?:return|if|for|while|switch|else|await|case|try|catch|final|'
  r'const|var|late|class|import|part|export|throw|yield|assert|new|do)\b)'
  r'(?:[A-Za-z_@][\w<>?,.\[\]]*\s+)+[A-Za-z_]\w*\s*\(',
);

/// [line] without string contents and the trailing line comment, so braces and
/// parentheses inside text do not count.
String _codeOnly(String line) {
  final out = StringBuffer();
  String? quote;
  for (var i = 0; i < line.length; i++) {
    final character = line[i];
    if (quote != null) {
      if (character == r'\') {
        i++;
      } else if (character == quote) {
        quote = null;
      }
      continue;
    }
    if (character == "'" || character == '"') {
      quote = character;
      continue;
    }
    if (character == '/' && i + 1 < line.length && line[i + 1] == '/') break;
    out.write(character);
  }
  return out.toString();
}

/// The last line of the member that starts at [start]: past its parameter list
/// (so `({ named })` is not taken for the body), then either a `{ }` block or
/// an `=>` expression that ends at its `;`. Null when no body is found.
int? _memberEnd(List<String> lines, int start) {
  var parenDepth = 0;
  var seenParen = false;
  var paramsDone = false;
  var bodyStarted = false;
  var isBlock = false;
  var depth = 0;
  for (var i = start; i < lines.length; i++) {
    final code = _codeOnly(lines[i]);
    for (var c = 0; c < code.length; c++) {
      final character = code[c];
      if (!paramsDone) {
        if (character == '(') {
          parenDepth++;
          seenParen = true;
        } else if (character == ')') {
          parenDepth--;
          if (seenParen && parenDepth == 0) paramsDone = true;
        }
      } else if (!bodyStarted) {
        if (character == '{') {
          bodyStarted = true;
          isBlock = true;
          depth = 1;
        } else if (character == '=' &&
            c + 1 < code.length &&
            code[c + 1] == '>') {
          bodyStarted = true;
          c++;
        } else if (character == ';') {
          return null;
        }
      } else if (isBlock) {
        if (character == '{') depth++;
        if (character == '}') {
          depth--;
          if (depth == 0) return i;
        }
      } else {
        if (character == '(' || character == '[' || character == '{') depth++;
        if (character == ')' || character == ']' || character == '}') depth--;
        if (character == ';' && depth == 0) return i;
      }
    }
  }
  return null;
}

/// True when the `launchUrl(` on [launchLine] sits in a member that also
/// mentions a map, or when its member cannot be found: the guard fails closed.
bool _launchSharesMethodWithMapReference(
  List<String> lines,
  int launchLine,
  RegExp mapReference,
) {
  var start = -1;
  for (var i = launchLine; i >= 0; i--) {
    if (_memberDeclaration.hasMatch(lines[i])) {
      start = i;
      break;
    }
  }
  if (start < 0) return true;
  final end = _memberEnd(lines, start);
  if (end == null || end < launchLine) return true;
  return mapReference.hasMatch(lines.sublist(start, end + 1).join('\n'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('a located marker offers directions next to open-on-map',
      (tester) async {
    await _pump(tester, _marker());
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byTooltip('Get directions'), findsOneWidget);
    expect(find.byTooltip('Share'), findsOneWidget);
  });

  testWidgets('no directions without a usable coordinate', (tester) async {
    await _pump(tester, _marker(position: const LatLng(0, 0)));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byTooltip('Get directions'), findsNothing);
    expect(find.byTooltip('Share'), findsOneWidget);
  });

  testWidgets('directions open the shared navigation sheet, not one provider',
      (tester) async {
    await _pump(tester, _marker());
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.byTooltip('Get directions'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Navigate to Cankarjev dom'), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-option-googleMaps')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-option-openStreetMap')),
        findsOneWidget);
  });

  test('every directions link is built in MapDestination, nowhere else', () {
    // One navigation path. Across all of lib/, only map_destination_actions.dart
    // may name a maps provider scheme, host or directions form, construct a
    // geo: URI, or launch a URL from a method containing map code. The desktop
    // panel and walking route once launched Google Maps URLs directly, bypassing
    // the provider choice, the coordinate rule and the web fallbacks.
    const allowed = 'lib/utils/map_destination_actions.dart';
    const providerTokens = <String>[
      'maps/dir',
      'google.navigation',
      'comgooglemaps',
      'maps.apple.com',
      'google.com/maps',
      "'geo'",
      'geo:',
    ];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList(growable: false);
    expect(files, isNotEmpty);

    final offenders = <String>[];
    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');
      if (path.endsWith(allowed)) continue;
      final source = file.readAsStringSync();
      for (final token in providerTokens) {
        if (source.contains(token)) {
          offenders.add('$path names "$token"');
        }
      }
      final lines = source.split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains(RegExp(r'launchUrl\(|openExternalLink\('))) {
          continue;
        }
        if (_launchSharesMethodWithMapReference(lines, i, _mapReference)) {
          offenders.add('$path:${i + 1} launches a URL near map code');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('directions scanner scopes launches to their containing method', () {
    const externalLinkBesideMapMethod = <String>[
      'void _openExternal(Uri uri) {',
      '  launchUrl(uri);',
      '}',
      'void _openInstitutionOnMap(LatLng position) {',
      '  MapNavigation.open(position);',
      '}',
    ];
    const rawDirectionsLaunch = <String>[
      'void _openDirections(LatLng position) {',
      "  final uri = Uri.https('maps.example', '/directions');",
      '  MapNavigation.open(position);',
      '  launchUrl(uri);',
      '}',
    ];
    const lowercaseMapLaunch = <String>[
      'void _openDestination(LatLng position) {',
      '  final map = buildDirectionsUri(position);',
      '  launchUrl(map);',
      '}',
    ];
    const dartMapTypeExternalLaunch = <String>[
      'void _openClaim(Uri uri) {',
      '  final Map<String, dynamic> metadata = <String, dynamic>{};',
      '  launchUrl(uri);',
      '}',
    ];
    // The shapes the old scanner mis-scoped: a named-parameter signature, a
    // static member, an expression body, and braces inside a string.
    const namedParametersMapLaunch = <String>[
      '  Future<void> _confirm({',
      '    required String id,',
      '  }) async {',
      "    final route = 'https://example.com/{id}';",
      '    launchUrl(Uri.parse(route));',
      '    MapNavigation.open(id);',
      '  }',
    ];
    const staticExternalAfterMapMember = <String>[
      '  static void _show(LatLng position) {',
      '    MapNavigation.open(position);',
      '  }',
      '',
      '  static Future<bool> _openLink(Uri uri) async {',
      '    return launchUrl(uri);',
      '  }',
    ];
    const expressionBodyLaunch = <String>[
      '  Future<bool> _open(Uri uri) => launchUrl(uri);',
      '  void _showMap() => MapNavigation.open(null);',
    ];
    const namedParametersExternalLaunch = <String>[
      '  Future<void> _openLink({',
      '    required Uri uri,',
      '  }) async {',
      '    await launchUrl(uri);',
      '  }',
      '  void _openOnMap() {',
      '    MapNavigation.open(null);',
      '  }',
    ];
    const iterableAndTypeCheckExternalLaunch = <String>[
      '  Widget _poap(Object? raw, List<String> lines) {',
      '    if (raw is! Map) return const SizedBox.shrink();',
      '    final rows = lines.map((line) => Text(line)).toList();',
      '    return TextButton(onPressed: () => launchUrl(uri), child: rows[0]);',
      '  }',
    ];
    const unscopedLaunch = <String>[
      '  final opened = launchUrl(uri);',
    ];

    expect(
      _launchSharesMethodWithMapReference(
        externalLinkBesideMapMethod,
        1,
        _mapReference,
      ),
      isFalse,
    );
    expect(
      _launchSharesMethodWithMapReference(
        rawDirectionsLaunch,
        3,
        _mapReference,
      ),
      isTrue,
    );
    expect(
      _launchSharesMethodWithMapReference(
        lowercaseMapLaunch,
        2,
        _mapReference,
      ),
      isTrue,
    );
    expect(
      _launchSharesMethodWithMapReference(
        dartMapTypeExternalLaunch,
        2,
        _mapReference,
      ),
      isFalse,
    );
    expect(
      _launchSharesMethodWithMapReference(
        namedParametersMapLaunch,
        4,
        _mapReference,
      ),
      isTrue,
    );
    expect(
      _launchSharesMethodWithMapReference(
        staticExternalAfterMapMember,
        5,
        _mapReference,
      ),
      isFalse,
    );
    expect(
      _launchSharesMethodWithMapReference(
        expressionBodyLaunch,
        0,
        _mapReference,
      ),
      isFalse,
    );
    expect(
      _launchSharesMethodWithMapReference(
        namedParametersExternalLaunch,
        3,
        _mapReference,
      ),
      isFalse,
    );
    expect(
      _launchSharesMethodWithMapReference(
        iterableAndTypeCheckExternalLaunch,
        3,
        _mapReference,
      ),
      isFalse,
    );
    expect(
      _launchSharesMethodWithMapReference(
        unscopedLaunch,
        0,
        _mapReference,
      ),
      isTrue,
      reason: 'a launch outside any member cannot be scoped, so it is flagged',
    );
  });
}
