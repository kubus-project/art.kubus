import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<(String, String)> _sources() sync* {
  // Every system lists a folder in its own order.
  final entities = Directory('lib').listSync(recursive: true)
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final entity in entities) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (path.startsWith('lib/l10n/')) continue;
    // Keys are nobody's surface, and a test has no business reading them.
    if (path == 'lib/config/api_keys.dart') {
      continue;
    }
    yield (path, entity.readAsStringSync());
  }
}

/// The text of the call whose opening bracket is at [open].
String _call(String source, int open) {
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    if (source[i] == '(') depth++;
    if (source[i] == ')' && --depth == 0) return source.substring(open, i + 1);
  }
  return source.substring(open);
}

int _line(String source, int at) =>
    '\n'.allMatches(source.substring(0, at)).length + 1;

void main() {
  test('a value on the right of a row reaches the right edge', () {
    // A loose Flexible beside an Expanded keeps its half of the row and leaves
    // what the value does not need empty, so the values of a list end anywhere.
    // It fits only in a row that is as wide as its parts.
    final loose = RegExp(r'\bFlexible\(');
    expect([
      for (final (path, source) in _sources())
        for (final match in loose.allMatches(source))
          if (_call(source, match.end - 1)
                  .contains(RegExp(r'textAlign:\s*TextAlign\.(end|right)')) &&
              !source
                  .substring(
                      source.lastIndexOf('Row(', match.start), match.start)
                  .contains('MainAxisSize.min'))
            '$path:${_line(source, match.start)}'
    ], isEmpty);
  });

  test('a window that asks keeps the title of KubusAlertDialog', () {
    // N327: 17 px, 800. Only a window that shows something has a heading.
    expect([
      for (final (path, source) in _sources())
        for (final match in RegExp(r'\bKubusAlertDialog\(').allMatches(source))
          if (RegExp(r'\btitle:\s*(const )?(Text|KubusFamilyBrandText|KubusWholeWords)\(')
                  .firstMatch(_call(source, match.end - 1))
              case final title?
              when _call(_call(source, match.end - 1), title.end - 1)
                  .contains('style:'))
            '$path:${_line(source, match.start)}',
    ], [
      startsWith('lib/screens/home_metrics.dart:'),
      // The words of a new wallet, and what a wallet is.
      startsWith('lib/screens/onboarding/onboarding_flow_screen.dart:'),
      startsWith('lib/screens/web3/wallet/connectwallet_screen.dart:'),
    ]);
  });

  test('a dialog that asks has one filled button beside its plain words', () {
    // R55, R60.4: the act asked about is the filled one, red when it deletes
    // or discards; Cancel is plain text.
    final dialog = RegExp(r'\bKubusAlertDialog\(');
    final button = RegExp(r'\b(TextButton|KubusFlatLink|HomeLink)\(');
    final filled = RegExp(r'\b(FilledButton|ElevatedButton|KubusButton|'
        r'KubusSquareButton)(\.\w+)?\(');
    expect([
      for (final (path, source) in _sources())
        for (final match in dialog.allMatches(source))
          if (_call(source, match.end - 1).split('actions:') case [_, final all]
              when button.allMatches(all).length > 1 && !filled.hasMatch(all))
            '$path:${_line(source, match.start)}',
    ], [
      // Figures to read: one word closes them, one leads to more.
      startsWith('lib/screens/home_metrics.dart:'),
    ]);
  });

  test('every asking window and every tick is the family one', () {
    // KubusAlertDialog and KubusCheckSquare; Flutter's own look like neither.
    final raw = RegExp(r'\b(AlertDialog|SimpleDialog|Checkbox|CheckboxListTile|'
        r'SwitchListTile|RadioListTile)\(');
    expect([
      for (final (path, source) in _sources())
        for (final match in raw.allMatches(source))
          '$path:${_line(source, match.start)}'
    ], isEmpty);
  });

  test('every sheet knows a wide window', () {
    // showKubusSheet and showAccountModalBottomSheet open the family panel in
    // the middle of a window wider than a phone; the raw one hangs at its foot.
    final raw = RegExp(r'\bshowModalBottomSheet(<[^(]*>)?\(');
    expect([
      for (final (path, source) in _sources())
        if (path != 'lib/widgets/common/kubus_sheet.dart' &&
            path != 'lib/widgets/common/kubus_account_watch.dart')
          for (final match in raw.allMatches(source))
            '$path:${_line(source, match.start)}'
    ], isEmpty);
  });

  test('every notice goes through showKubusSnackBar', () {
    final raw = RegExp(r'\bshowSnackBar\(');
    expect([
      for (final (path, source) in _sources())
        if (path != 'lib/widgets/kubus_snackbar.dart')
          for (final match in raw.allMatches(source))
            '$path:${_line(source, match.start)}',
    ], isEmpty);
  });

  test('the theme error colour, which is ink, says nothing destructive', () {
    // A destructive act is drawn with KubusColorRoles.destructive (R60.4).
    // Each use of the error colour is counted here with what it says, so a new
    // one has to be read before the count moves.
    const stated = <String, (int, String)>{
      'lib/screens/art/ar_screen.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/community/group_feed_screen.dart': (
        1,
        'toast tone: the notice maps this background to its error square; text or mark of a failed or invalid state'
      ),
      'lib/screens/community/profile_edit_screen.dart': (
        8,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/community/user_profile_screen.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/community/community_screen_parts/community_screen_p4.dart': (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/desktop/community/desktop_profile_edit_screen.dart': (
        8,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/desktop/community/desktop_user_profile_screen.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p5.dart':
          (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p6.dart':
          (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/events/exhibition_detail_screen.dart': (
        5,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/node/kubus_node_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/node/node_pairing_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/settings/settings_preferences.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/settings_screen_parts/settings_screen_p2.dart': (
        2,
        'warning sign, not a destructive act: recovery phrase export and wallet import'
      ),
      'lib/screens/settings_screen_parts/settings_screen_p3.dart': (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/spatial/artwork_spatial_mask_review_screen.dart': (
        1,
        'mark of a mask not yet decided'
      ),
      'lib/screens/web3/institution/institution_detail_screen.dart': (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/web3/marketplace/marketplace.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/web3/wallet/qr_scanner_screen.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/web3/wallet/receive_token_screen.dart': (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/web3/wallet/send_token_screen.dart': (
        6,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/web3/wallet/token_swap.dart': (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/widgets/auth_entry_shell.dart': (1, 'text of a field in error'),
      'lib/widgets/kubus_snackbar.dart': (
        1,
        'reads the tone from the background a caller gave'
      ),
      'lib/widgets/community/community_composer_character_counter.dart': (
        1,
        'character count over the limit'
      ),
      'lib/widgets/community/community_composer_media_tray.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/detail/detail_shell_header.dart': (
        1,
        'default accent of a pressed action, not a destructive one'
      ),
    };
    final error = RegExp(r'\b(colorScheme|scheme|cs)\s*\.\s*(error|onError)\b');
    expect({
      for (final (path, source) in _sources())
        if (path.startsWith('lib/screens/') || path.startsWith('lib/widgets/'))
          if (error.allMatches(source).isNotEmpty)
            path: error.allMatches(source).length,
    }, {
      for (final entry in stated.entries) entry.key: entry.value.$1,
    });
  });

  test('a raw dialog or sheet leaves with its account', () {
    // Public reading, the guest and sign-in gates, and surfaces that already
    // close themselves with the session: how many, and why.
    const open = <String, (int, String)>{
      'lib/widgets/artwork_gallery_view.dart': (
        1,
        'public pictures of an artwork'
      ),
      'lib/widgets/settings_confirmation.dart': (
        1,
        'the opener of the confirmation, which closes with its session itself'
      ),
      'lib/widgets/support/support_section.dart': (
        1,
        'public ways to support kubus'
      ),
    };
    final call = RegExp(
        r'\b(showDialog|showModalBottomSheet|showGeneralDialog)\b\s*(<[^(;]*>)?\(');
    final bound =
        RegExp(r'KubusAccountBound\(|BackdropGlassSheet\(|KubusAlertDialog\(');
    final counts = <String, int>{};
    for (final (path, source) in _sources()) {
      for (final match in call.allMatches(source)) {
        final body = _call(source, match.end - 1);
        if (!bound.hasMatch(body)) {
          counts[path] = (counts[path] ?? 0) + 1;
        }
      }
    }
    expect(counts, {
      for (final entry in open.entries) entry.key: entry.value.$1,
    });
  });

  test('a dialog that stays through an account change says why', () {
    const stays = <String, (int, String)>{
      'lib/providers/security_gate_provider.dart': (
        1,
        'the suspended notice is part of signing out'
      ),
      'lib/screens/settings_screen_parts/settings_screen_p1.dart': (
        1,
        'disconnecting the wallet is part of signing out'
      ),
      'lib/widgets/auth/contextual_activation_sheet.dart': (
        1,
        'the guest gate, it belongs to signing in'
      ),
      'lib/widgets/security/recent_sign_in_sheet.dart': (
        1,
        'it signs in again, and watches the account by itself'
      ),
    };
    final optOut = RegExp(r'closesWithAccount:\s*false');
    expect({
      for (final (path, source) in _sources())
        if (optOut.hasMatch(source)) path: optOut.allMatches(source).length,
    }, {
      for (final entry in stays.entries) entry.key: entry.value.$1,
    });
  });
}
