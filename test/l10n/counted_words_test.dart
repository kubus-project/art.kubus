import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:flutter_test/flutter_test.dart';

/// The forms of every counted sentence in [message], by name ("one", "other").
List<MapEntry<String, String>> _forms(String message) {
  final forms = <MapEntry<String, String>>[];
  for (final start
      in RegExp(r'\{\s*\w+\s*,\s*plural\s*,').allMatches(message)) {
    var at = start.end;
    while (true) {
      final name = RegExp(r'\s*(=?\w+)\s*\{').matchAsPrefix(message, at);
      if (name == null) break;
      var depth = 1;
      var end = name.end;
      while (depth > 0) {
        if (message[end] == '{') depth++;
        if (message[end] == '}') depth--;
        end++;
      }
      forms.add(MapEntry(name[1]!, message.substring(name.end, end - 1)));
      at = end;
    }
  }
  return forms;
}

void main() {
  for (final locale in ['en', 'sl']) {
    final texts = jsonDecode(
      File('lib/l10n/app_$locale.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    final counted = {
      for (final entry in texts.entries)
        if (!entry.key.startsWith('@') &&
            entry.value is String &&
            _forms(entry.value as String).isNotEmpty)
          entry.key: _forms(entry.value as String),
    };

    test('every counted $locale sentence shows its number', () {
      expect(counted, hasLength(greaterThan(90)));
      expect([
        for (final entry in counted.entries)
          // The generator does not know the "#" of the message format: it
          // would stand in the sentence as it is.
          if (entry.value.any((form) => form.value.contains('#'))) entry.key,
      ], isEmpty);
    });
  }

  test('a Slovene singular and dual carry the number', () {
    // 101 takes the form of 1 and 102 the form of 2: a written "1" would then
    // be a wrong number.
    final texts = jsonDecode(
      File('lib/l10n/app_sl.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    final wrong = RegExp(r'\d|\boba\b|\bobe\b', caseSensitive: false);
    expect([
      for (final entry in texts.entries)
        if (!entry.key.startsWith('@') &&
            entry.value is String &&
            _forms(entry.value as String).any((form) =>
                const {'one', 'two', '=1', '=2'}.contains(form.key) &&
                wrong.hasMatch(form.value)))
          entry.key,
    ], isEmpty);
  });

  test('the counts people meet most are said right', () {
    final sl = AppLocalizationsSl();
    final en = AppLocalizationsEn();
    expect([
      for (final n in [1, 2, 3, 5, 101, 102]) sl.commonMembersCount(n)
    ], [
      '1 član',
      '2 člana',
      '3 člani',
      '5 članov',
      '101 član',
      '102 člana',
    ]);
    expect([
      for (final n in [1, 20]) sl.eventDetailCapacity(n)
    ], [
      'Največ 1 oseba',
      'Največ 20 oseb'
    ]);
    expect([
      for (final n in [1, 20]) en.eventDetailCapacity(n)
    ], [
      'Up to 1 person',
      'Up to 20 people'
    ]);
  });
}
