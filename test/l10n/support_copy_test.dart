// The Help and moderation pages speak to one person ("ti") and name the
// questions the way the page does (R57).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _arb(String code) =>
    jsonDecode(File('lib/l10n/app_$code.arb').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('Slovene Help and moderation strings say "ti"', () {
    final sl = _arb('sl');
    final formal = RegExp(
      r'raziskujete|Pišite|uporabite|izberite|Navedite|imate|potrebujete|'
      r'pošljite|vašim|preberete|prijavite|Poskusite|preverite|hranite|'
      r'shranite|Pojasnite',
      caseSensitive: false,
    );
    for (final key in const [
      'supportFaqAnswer2',
      'supportFaqAnswer6',
      'supportClosedHint',
      'supportSignInBody',
      'supportSignInRequired',
      'accountClosureStatusUnavailable',
      'accountClosureReceiptPrivacy',
      'moderationNoteRequired',
    ]) {
      final text = sl[key] as String;
      expect(formal.hasMatch(text), isFalse, reason: '$key: $text');
    }
  });

  test('the Slovene settings texts call the page by its name', () {
    final sl = _arb('sl');
    for (final key in const [
      'settingsOpeningFaqToast',
      'settingsViewFaqButton',
    ]) {
      expect(sl[key], isNot(contains('FAQ')), reason: key);
      expect(sl[key], contains('omoč'), reason: key);
    }
  });

  test('the questions are not called FAQ on the Help page', () {
    for (final (code, word) in [('en', 'Questions'), ('sl', 'Vprašanja')]) {
      final arb = _arb(code);
      for (final key in const ['supportUnavailable', 'supportSignInBody']) {
        expect(arb[key], isNot(contains('FAQ')), reason: '$code $key');
        expect(arb[key], contains(word), reason: '$code $key');
      }
    }
  });
}
