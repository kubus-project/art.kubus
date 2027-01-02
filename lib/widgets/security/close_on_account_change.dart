import 'package:flutter/material.dart';

import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';

/// A page about one account: when the session moves to another, or ends, what
/// it holds is dropped and it closes.
mixin CloseOnAccountChange<T extends StatefulWidget> on State<T> {
  late final String _boundAccount;

  /// An owned sign-in may advance its own epoch, including guest to account.
  AuthAttempt? get accountAttempt => null;
  bool get watchesAccount => true;

  /// True while the page's own request is changing the session.
  bool get holdsAccountChange => false;

  /// Drops codes, keys and typed values.
  void forgetSecrets() {}

  @override
  void initState() {
    super.initState();
    if (!watchesAccount) return;
    if (accountAttempt != null) {
      BackendApiService().authSessionChanges.addListener(_accountChanged);
    }
    _boundAccount = BackendApiService().pendingAuthAccountKey;
    AccountIdentity.addListener(_accountChanged);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_accountChanged);
    BackendApiService().authSessionChanges.removeListener(_accountChanged);
    super.dispose();
  }

  void _accountChanged() {
    if (!mounted || holdsAccountChange) return;
    if (accountAttempt?.current ??
        (BackendApiService().pendingAuthAccountKey == _boundAccount)) {
      return;
    }
    setState(forgetSecrets);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        if (accountAttempt?.current ??
            (BackendApiService().pendingAuthAccountKey == _boundAccount)) {
          return;
        }
        AccountIdentity.removeListener(_accountChanged);
        BackendApiService().authSessionChanges.removeListener(_accountChanged);
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          Navigator.of(context).removeRoute(route);
        }
      })
      ..scheduleFrame();
  }
}
