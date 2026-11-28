import 'package:flutter/widgets.dart';

import '../../services/account_identity.dart';

/// Rebuilds a spatial screen when the account identity changes, so that its
/// session check takes effect on what is already on screen.
///
/// A spatial screen checks its session before every request and every send,
/// but that check alone removes nothing. A review image, a preview or a file
/// name of the account that opened the screen stays painted until something
/// rebuilds the screen. The identity is announced when another account's
/// credential has been stored, or when the session ends, so the screen
/// rebuilds then, and its build shows the unavailable state in place of the
/// previous account's content.
///
/// The profile provider is not used for this. It announces a change only when
/// it holds a profile to clear, or when the signed-in state flips, so a switch
/// between two signed-in accounts with no profile held would not reach a
/// screen that watches it. [AccountIdentity] announces every identity change.
mixin SpatialAccountRebuild<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_rebuildOnAccountChange);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_rebuildOnAccountChange);
    super.dispose();
  }

  void _rebuildOnAccountChange() {
    if (mounted) setState(() {});
  }
}
