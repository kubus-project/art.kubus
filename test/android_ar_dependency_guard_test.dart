import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android dependency manifests contain no replaced AR runtime', () async {
    final manifests = <File>[];
    final pending = <Directory>[Directory.current];
    const ignoredDirectories = <String>{
      '.git',
      '.dart_tool',
      '.gradle',
      'build',
      'node_modules',
      'Pods',
    };

    while (pending.isNotEmpty) {
      final directory = pending.removeLast();
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is Directory) {
          if (!ignoredDirectories.contains(entity.uri.pathSegments
              .where((segment) => segment.isNotEmpty)
              .last)) {
            pending.add(entity);
          }
          continue;
        }
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        // The store profile keeps its own pubspec, lock and shrinker rules.
        if (RegExp(r'^pubspec\.(store\.)?(yaml|lock)$').hasMatch(name) ||
            name == 'proguard-rules.pro' ||
            name.endsWith('.gradle') ||
            name.endsWith('.gradle.kts')) {
          manifests.add(entity);
        }
      }
    }

    final forbidden = RegExp(
      r'sceneform|1\.26\.0|arcore_flutter_plugin',
      caseSensitive: false,
    );
    final violations = <String>[];
    for (final manifest in manifests) {
      if (forbidden.hasMatch(await manifest.readAsString())) {
        violations.add(manifest.path);
      }
    }

    expect(violations, isEmpty,
        reason: 'Remove replaced Android AR artifacts from these manifests: '
            '${violations.join(', ')}');
  });
}
