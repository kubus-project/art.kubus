import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// On a wide window a page opens inside the app, beside its menu. A page that
/// is not built on the common frame loses the menu when a plain route lays it
/// over the whole window, and connecting a wallet that way once replaced the
/// app and left an empty window behind.
void main() {
  final sources = {
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart')))
      if (!file.path.endsWith('api_keys.dart'))
        file.path.replaceAll('\\', '/'): file.readAsStringSync(),
  };

  Set<String> holding(RegExp pattern) => {
        for (final MapEntry(:key, :value) in sources.entries)
          if (pattern.hasMatch(value)) key,
      };

  test('connecting and importing a wallet go through one door', () {
    expect(
      holding(RegExp(
          r'''(push\w*Named|popAndPushNamed)(<[^>]*>)?\([^;]*['"]/(connect|import)-wallet''')),
      {'lib/screens/desktop/web3/desktop_connect_wallet_screen.dart'},
    );
  });

  test('a collection is laid over the window by the phone pages only', () {
    expect(
      holding(RegExp(
          r'MaterialPageRoute(<\w+>)?\(\s*builder:[^;]{0,80}CollectionDetailScreen\(')),
      {
        // The two profiles of a phone; a wide window has its own.
        'lib/screens/community/profile_screen.dart',
        'lib/screens/community/user_profile_screen.dart',
        // An address opened from outside, before there is a shell.
        'lib/utils/share_deep_link_navigation.dart',
      },
    );
  });
}
