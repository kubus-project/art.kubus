import 'dart:async';

import 'package:art_kubus/services/account_cache_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/notification_show_gate.dart';
import 'package:art_kubus/services/security/pin_auth_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/secure_storage_absent.dart';

// Widget and unit tests never open a real socket. Credential restoration now completes promptly, so screens that
// call SocketService.connect() in initState would otherwise leave a six second connect timer pending and fail
// the test-end invariant. Tests that exercise the connect path set the flag explicitly.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  SocketService.debugDisableConnect = true;
  // A previous test may have ended with account-cache IO pending in a zone that
  // no longer runs; that must not hold up this test's cache reads and writes.
  setUp(() {
    AccountCacheStore.discardQueueForTesting();
    // Nobody is signed in, and no clean-up of an earlier test is still owed.
    AccountIdentity.resetForTesting(startupDone: true);
    notificationShowGate.resetForTesting();
    PinAuthService.resetQueueForTesting();
    // Test-level teardowns run before a file's own tearDown callbacks. That tearDown may
    // await a cache write, which would otherwise queue behind IO the finished test left pending.
    addTearDown(AccountCacheStore.discardQueueForTesting);
    // Every authenticated request first reads the closure receipt. A file that brings its
    // own stand-in for the secure storage keeps it.
    if (BindingBase.debugBindingType() != null) {
      installEmptySecureStorageIfNone();
      BackendApiService().discardPendingSessionWorkForTesting();
    }
  });
  await testMain();
}
