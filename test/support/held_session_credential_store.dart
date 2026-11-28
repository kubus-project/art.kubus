import 'dart:async';

import 'package:art_kubus/services/auth_credential_store.dart';

/// An in-memory credential store (the browser build's shape) that holds the
/// save of one access token until the test releases it.
///
/// Starting a commit of that token moves the credential target to its account
/// at once, while the live token still belongs to the previous session until
/// the save returns. [entered] completes when the save starts, so a test can
/// observe that switch in flight. [release] lets the commit finish.
class HeldSessionCredentialStore extends AuthCredentialStore {
  HeldSessionCredentialStore(this.heldAccess) : super(web: true);

  final String heldAccess;
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<bool> saveSession(String access, String? refresh) async {
    if (access == heldAccess && !entered.isCompleted) {
      entered.complete();
      await release.future;
    }
    return super.saveSession(access, refresh);
  }
}
