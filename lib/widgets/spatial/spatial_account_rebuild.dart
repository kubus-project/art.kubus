import 'package:flutter/widgets.dart';

import '../../services/account_identity.dart';

/// Rebuilds a spatial screen when the account identity changes, so that its
/// session check takes effect on what is already on screen.
///
/// A spatial screen checks its session before every request and every send,
/// but that check alone removes nothing. A review image, a preview or a file
/// name of the account that opened the screen stays painted until something
/// rebuilds the screen. The identity is announced when another account's
/// sign-in starts (its credential becomes the commit target), when that switch
/// is superseded by a commit for the account the session already belongs to,
/// when another account's credential has been stored, and when the session
/// ends, and when a session starts again from none (a sign-in after a sign-out).
/// The screen rebuilds on each of them: its build shows the unavailable
/// state in place of the previous account's content while a switch is pending,
/// and the content again once the session is the screen's own.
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
    // A sign-in from no session is a session start, which AccountIdentity reports
    // only to its session-start listeners. A screen left without a session by a
    // sign-out would otherwise never hear the sign-in that brings its account
    // back: the identity listeners are not told of a start.
    AccountIdentity.addSessionStartListener(_rebuildOnAccountChange);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_rebuildOnAccountChange);
    AccountIdentity.removeSessionStartListener(_rebuildOnAccountChange);
    super.dispose();
  }

  void _rebuildOnAccountChange() {
    if (!mounted) return;
    setState(() {});
    onAccountIdentityChanged();
  }

  /// Runs after each rebuild for an announced identity change, whichever way
  /// the session went. A rebuild restores what is on screen, but not a timer
  /// that the screen stopped while the session was not its own: a poll that
  /// finds no session returns without scheduling the next pass. A screen with
  /// such work overrides this to restart it, and checks its own session there.
  @protected
  void onAccountIdentityChanged() {}
}
