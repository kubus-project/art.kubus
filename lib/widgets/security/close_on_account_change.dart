import 'package:flutter/material.dart';

import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';

/// A page about one account: when the session moves to another, or ends, what
/// it holds is dropped and it closes.
mixin CloseOnAccountChange<T extends StatefulWidget> on State<T> {
  late final String _boundAccount;

  /// True while the page's own request is changing the session.
  bool get holdsAccountChange => false;

  /// Drops codes, keys and typed values.
  void forgetSecrets() {}

  @override
  void initState() {
    super.initState();
    _boundAccount = BackendApiService().pendingAuthAccountKey;
    AccountIdentity.addListener(_accountChanged);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_accountChanged);
    super.dispose();
  }

  void _accountChanged() {
    if (!mounted || holdsAccountChange) return;
    if (BackendApiService().pendingAuthAccountKey == _boundAccount) return;
    AccountIdentity.removeListener(_accountChanged);
    setState(forgetSecrets);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null) Navigator.of(context).removeRoute(route);
      })
      ..scheduleFrame();
  }
}
