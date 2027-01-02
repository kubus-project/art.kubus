import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/account_closure.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/account_closure_status_screen.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';
import '../support/account_session_fixture.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';

const _deviceId = '1234567890abcdef1234567890abcdef';

class _MemoryIdentityStorage extends FlutterSecureStorage {
  _MemoryIdentityStorage(String id)
      : values = <String, String>{DeviceIdentityService.storageKey: id};

  final Map<String, String> values;
  int deletes = 0;
  bool failNextWrite = false;
  Completer<void>? readStarted;
  Completer<void>? readRelease;

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    final gate = readRelease;
    if (key == DeviceIdentityService.storageKey && gate != null) {
      final started = readStarted;
      if (started != null && !started.isCompleted) started.complete();
      await gate.future;
    }
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('the device refused one write');
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deletes++;
    values.remove(key);
  }
}

Future<void> _withIosDeviceIdentity(
  _MemoryIdentityStorage storage,
  Future<void> Function() body,
) async {
  final previousPlatform = debugDefaultTargetPlatformOverride;
  final previousIdentity = DeviceIdentityService.instance;
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  DeviceIdentityService.instance = DeviceIdentityService(
    secureStorage: storage,
  );
  try {
    await body();
  } finally {
    DeviceIdentityService.instance = previousIdentity;
    debugDefaultTargetPlatformOverride = previousPlatform;
  }
}

final receipt = AccountClosureReceipt(
    operationId: '00000000-0000-4000-8000-000000000001',
    statusToken: 'a' * 64,
    accountId: 'synthetic-user');
const proofKey = Key('closure-proof');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  late BackendApiService api;
  setUp(() {
    api = BackendApiService();
    SharedPreferences.setMockInitialValues({});
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    api.setAuthTokenForTesting(null);
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  Future<void> show(
    WidgetTester tester,
    String locale, {
    Size size = const Size(360, 900),
    bool settle = true,
    AccountClosureStatusRoute? operation,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await tester.pumpWidget(RepaintBoundary(
        key: proofKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme.lightTheme,
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routes: {
            '/onboarding': (_) => const Scaffold(body: Text('Onboarding')),
          },
          home: AccountClosureStatusScreen(operation: operation),
        )));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  for (final locale in ['en', 'sl']) {
    final l10n = locale == 'sl' ? AppLocalizationsSl() : AppLocalizationsEn();
    for (final state in [
      'received',
      'processing',
      'review_required',
      'completed_managed'
    ]) {
      testWidgets(
          '$locale renders confirmed $state after logout without overflow',
          (tester) async {
        await api.saveAccountClosureReceipt(receipt);
        api.setHttpClient(MockClient((request) async {
          expect(request.headers['Authorization'],
              'Bearer ${receipt.statusToken}');
          return http.Response(
              '{"data":{"state":"$state","lawfulRetention":true}}', 200);
        }));
        await show(tester, locale);
        final label = switch (state) {
          'received' => l10n.accountClosureReceived,
          'processing' => l10n.accountClosureProcessing,
          'review_required' => l10n.accountClosureReviewRequired,
          _ => l10n.accountClosureCompletedManaged,
        };
        expect(find.text(label), findsOneWidget);
        expect(find.text(l10n.accountClosureLawfulRetention), findsOneWidget);
        expect(find.text(l10n.accountClosureLimitations), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('missing receipt offers private import without issuing a request',
      (tester) async {
    var requests = 0;
    api.setHttpClient(MockClient((_) async {
      requests++;
      return http.Response('{}', 500);
    }));
    await show(tester, 'en');
    expect(find.text(AppLocalizationsEn().accountClosurePasteReceipt),
        findsOneWidget);
    expect(requests, 0);
  });

  testWidgets('unavailable status never displays completed', (tester) async {
    await api.saveAccountClosureReceipt(receipt);
    api.setHttpClient(
        MockClient((_) async => http.Response('{"error":"unavailable"}', 503)));
    await show(tester, 'en');
    expect(find.text(AppLocalizationsEn().accountClosureStatusUnavailable),
        findsOneWidget);
    expect(find.text(AppLocalizationsEn().accountClosureCompletedManaged),
        findsNothing);
  });

  testWidgets('a deliberate missing status releases sign-in and keeps actions',
      (tester) async {
    await api.saveAccountClosureReceipt(receipt);
    var statusReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/status')) {
        statusReads++;
        return http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
      }
      return http.Response('{}', 500);
    }));
    await show(tester, 'en');
    final l10n = AppLocalizationsEn();
    expect(statusReads, 1);
    expect(await api.loadAccountClosureReceipt(), isNotNull,
        reason: 'the first automatic read can race a slow DELETE');

    await tester.tap(find.text(l10n.accountClosureRefresh));
    await tester.pumpAndSettle();

    expect(
        find.text(l10n.accountClosureRequestNotReceivedNotice), findsOneWidget);
    expect(find.text(l10n.accountClosureStatusUnavailable), findsNothing);
    expect(await api.loadAccountClosureReceipt(), isNull);
    expect(statusReads, 2);
    expect(find.text(l10n.accountClosureRefresh), findsOneWidget);
    expect(find.text(l10n.accountClosureCopyReceipt), findsOneWidget);
  });

  testWidgets('an operation page keeps its own receipt after the slot changes',
      (tester) async {
    final olderReceipt = AccountClosureReceipt(
      operationId: '00000000-0000-4000-8000-000000000002',
      statusToken: 'b' * 64,
      accountId: 'older-account',
    );
    final operationReceipt = AccountClosureReceipt(
      operationId: '00000000-0000-4000-8000-000000000003',
      statusToken: 'c' * 64,
      accountId: 'operation-account',
    );
    await api.saveAccountClosureReceipt(olderReceipt);
    final clipboard = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'].toString());
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ));
    var statusReads = 0;
    api.setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/status')) {
        statusReads++;
        expect(jsonDecode(request.body)['operationId'],
            operationReceipt.operationId);
        return statusReads == 1
            ? http.Response('{}', 503)
            : http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404);
      }
      return http.Response('{}', 500);
    }));
    await show(
      tester,
      'en',
      operation: AccountClosureStatusRoute(
        receipt: operationReceipt,
        replacedReceipt: olderReceipt,
        sessionEpoch: 0,
      ),
    );
    final l10n = AppLocalizationsEn();

    expect((await api.loadAccountClosureReceipt())?.operationId,
        olderReceipt.operationId);
    await tester.tap(find.text(l10n.accountClosureCopyReceipt));
    await tester.pump();
    expect(clipboard, [operationReceipt.encode()]);

    await tester.tap(find.text(l10n.accountClosureRefresh));
    await tester.pumpAndSettle();

    expect(
        find.text(l10n.accountClosureRequestNotReceivedNotice), findsOneWidget);
    expect(find.text(l10n.accountClosureRefresh), findsOneWidget);
    expect(find.text(l10n.accountClosureCopyReceipt), findsOneWidget);
    expect((await api.loadAccountClosureReceipt())?.operationId,
        olderReceipt.operationId);
    expect(statusReads, 2);
  });

  testWidgets('confirmed local closure forgets its iOS id once',
      (tester) async {
    final identityStorage = _MemoryIdentityStorage(_deviceId);
    await _withIosDeviceIdentity(identityStorage, () async {
      api.setHttpClient(MockClient((_) async => http.Response(
          '{"data":{"state":"processing","lawfulRetention":false}}', 200)));
      await show(
        tester,
        'en',
        operation: AccountClosureStatusRoute(
          receipt: receipt,
          sessionEpoch: api.authSessionEpoch,
          deviceIdentityId: _deviceId,
        ),
      );
      await tester.pump(Duration.zero);

      expect(identityStorage.deletes, 1);
      expect(identityStorage.values[DeviceIdentityService.storageKey], isNull);
      await tester.tap(find.text(AppLocalizationsEn().accountClosureRefresh));
      await tester.pumpAndSettle();
      await tester.pump(Duration.zero);
      expect(identityStorage.deletes, 1);
    });
  });

  testWidgets('generic receipt recovery never forgets the device id',
      (tester) async {
    final identityStorage = _MemoryIdentityStorage(_deviceId);
    await _withIosDeviceIdentity(identityStorage, () async {
      await api.saveAccountClosureReceipt(receipt);
      api.setHttpClient(MockClient((_) async => http.Response(
          '{"data":{"state":"completed_managed","lawfulRetention":false}}',
          200)));

      await show(tester, 'en');
      await tester.pump(Duration.zero);

      expect(identityStorage.deletes, 0);
      expect(
        identityStorage.values[DeviceIdentityService.storageKey],
        _deviceId,
      );
    });
  });

  testWidgets('a pasted receipt cannot claim the local id from this closure',
      (tester) async {
    final identityStorage = _MemoryIdentityStorage(_deviceId);
    final imported = AccountClosureReceipt(
      operationId: '00000000-0000-4000-8000-000000000099',
      statusToken: 'b' * 64,
      accountId: 'imported-account',
    );
    await _withIosDeviceIdentity(identityStorage, () async {
      api.setHttpClient(MockClient((request) async {
        final operationId =
            (jsonDecode(request.body) as Map<String, dynamic>)['operationId'];
        if (operationId == receipt.operationId) {
          return http.Response('{"error":"not available yet"}', 503);
        }
        return http.Response(
          jsonEncode({
            'data': {
              'state': 'completed_managed',
              'lawfulRetention': false,
            },
          }),
          200,
        );
      }));
      await show(
        tester,
        'en',
        operation: AccountClosureStatusRoute(
          receipt: receipt,
          sessionEpoch: api.authSessionEpoch,
          deviceIdentityId: _deviceId,
        ),
      );
      await tester.enterText(
        find.bySemanticsLabel(AppLocalizationsEn().accountClosurePasteReceipt),
        imported.encode(),
      );
      await tester
          .tap(find.text(AppLocalizationsEn().accountClosureCheckReceipt));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppLocalizationsEn().accountClosureRefresh));
      await tester.pumpAndSettle();
      await tester.pump(Duration.zero);

      expect(find.text(AppLocalizationsEn().accountClosureCompletedManaged),
          findsOneWidget);
      expect(identityStorage.deletes, 0);
      expect(
          identityStorage.values[DeviceIdentityService.storageKey], _deviceId);
    });
  });

  testWidgets('a refusal keeps the iOS device id', (tester) async {
    final identityStorage = _MemoryIdentityStorage(_deviceId);
    await _withIosDeviceIdentity(identityStorage, () async {
      api.setHttpClient(MockClient((_) async =>
          http.Response('{"errorCode":"CLOSURE_NOT_FOUND"}', 404)));

      await show(
        tester,
        'en',
        operation: AccountClosureStatusRoute(
          receipt: receipt,
          sessionEpoch: api.authSessionEpoch,
          deviceIdentityId: _deviceId,
        ),
      );

      expect(identityStorage.deletes, 0);
      expect(
        identityStorage.values[DeviceIdentityService.storageKey],
        _deviceId,
      );
    });
  });

  testWidgets('import stores and copies the accepted receipt without downgrade',
      (tester) async {
    final secure = _MemoryIdentityStorage(_deviceId);
    api.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: false, secureStorage: secure),
    );
    api.setAuthTokenForTesting(null);
    final imported = AccountClosureReceipt(
      operationId: '00000000-0000-4000-8000-000000000099',
      statusToken: 'b' * 64,
      accountId: 'imported-account',
    );
    api.setHttpClient(MockClient((_) async => http.Response(
          '{"data":{"state":"processing","lawfulRetention":false}}',
          200,
        )));
    // No platform answers the clipboard in a test: a read would never return.
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await show(tester, 'en');

    final input = find.bySemanticsLabel(
      AppLocalizationsEn().accountClosurePasteReceipt,
    );
    final check = find.text(AppLocalizationsEn().accountClosureCheckReceipt);
    await tester.enterText(input, imported.encode());
    await tester.tap(check);
    await tester.pumpAndSettle();

    final stored = await api.loadAccountClosureReceipt();
    expect(stored?.sameStatusCapability(imported), isTrue);
    expect(stored?.accepted, isTrue);
    await tester.tap(find.text(AppLocalizationsEn().accountClosureCopyReceipt));
    await tester.pump();
    expect(
      AccountClosureReceipt.fromJson(
        Map<String, dynamic>.from(jsonDecode(clipboard!) as Map),
      ).accepted,
      isTrue,
    );

    api.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: false, secureStorage: secure),
    );
    api.setAuthTokenForTesting(null);
    expect((await api.loadAccountClosureReceipt())?.accepted, isTrue);
    await show(tester, 'en');
    await tester.tap(find.text(AppLocalizationsEn().accountClosureRefresh));
    await tester.pumpAndSettle();
    expect((await api.loadAccountClosureReceipt())?.accepted, isTrue);

    // The same receipt again, from an older copy without the acceptance: the
    // device already holds it, so nothing is written that could fail and take
    // the kept receipt with it.
    secure.failNextWrite = true;
    await tester.enterText(input, imported.encode());
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(secure.failNextWrite, isTrue, reason: 'nothing was written');
    expect((await api.loadAccountClosureReceipt())?.accepted, isTrue);
    expect(find.text(AppLocalizationsEn().accountClosureStatusUnavailable),
        findsNothing);
    api.resetCredentialStoreForTesting(
      store: AuthCredentialStore(web: false, secureStorage: secure),
    );
    api.setAuthTokenForTesting(null);
    final kept = await api.loadAccountClosureReceipt();
    expect(kept?.sameStatusCapability(imported), isTrue);
    expect(kept?.accepted, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a newer account session keeps its iOS device id',
      (tester) async {
    final identityStorage = _MemoryIdentityStorage(_deviceId);
    await _withIosDeviceIdentity(identityStorage, () async {
      final oldEpoch = api.authSessionEpoch;
      api.setAuthTokenForTesting(AccountSessionFixture.jwt(
        accountId: 'later-account',
      ));
      api.setHttpClient(MockClient((_) async => http.Response(
          '{"data":{"state":"completed_managed","lawfulRetention":false}}',
          200)));

      await show(
        tester,
        'en',
        operation: AccountClosureStatusRoute(
          receipt: receipt,
          sessionEpoch: oldEpoch,
          deviceIdentityId: _deviceId,
        ),
      );
      await tester.pump(Duration.zero);

      expect(identityStorage.deletes, 0);
      expect(
        identityStorage.values[DeviceIdentityService.storageKey],
        _deviceId,
      );
    });
  });

  testWidgets('a session change during device id read keeps that id',
      (tester) async {
    final identityStorage = _MemoryIdentityStorage(_deviceId)
      ..readStarted = Completer<void>()
      ..readRelease = Completer<void>();
    await _withIosDeviceIdentity(identityStorage, () async {
      api.setHttpClient(MockClient((_) async => http.Response(
          '{"data":{"state":"completed_managed","lawfulRetention":false}}',
          200)));
      await show(
        tester,
        'en',
        operation: AccountClosureStatusRoute(
          receipt: receipt,
          sessionEpoch: api.authSessionEpoch,
          deviceIdentityId: _deviceId,
        ),
      );
      try {
        expect(identityStorage.readStarted!.isCompleted, isTrue);
        api.setAuthTokenForTesting(AccountSessionFixture.jwt(
          accountId: 'later-account',
        ));
        identityStorage.readRelease!.complete();
        await tester.pump(Duration.zero);

        expect(identityStorage.deletes, 0);
        expect(
          identityStorage.values[DeviceIdentityService.storageKey],
          _deviceId,
        );
      } finally {
        if (!identityStorage.readRelease!.isCompleted) {
          identityStorage.readRelease!.complete();
        }
      }
    });
  });

  testWidgets('the person can leave while the status answer is pending',
      (tester) async {
    await api.saveAccountClosureReceipt(receipt);
    final answer = Completer<http.Response>();
    api.setHttpClient(MockClient((_) => answer.future));
    await show(tester, 'en', settle: false);

    final continueLabel = AppLocalizationsEn().accountClosureContinue;
    expect(find.text(continueLabel), findsOneWidget);
    await tester.tap(find.text(continueLabel));
    await tester.pumpAndSettle();

    expect(find.text('Onboarding'), findsOneWidget);
    answer.complete(http.Response(
      '{"data":{"state":"processing","lawfulRetention":false}}',
      200,
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // R68: a failed check is said directly above what was pressed; a failed
  // load keeps its place at the top.
  for (final stored in [false, true]) {
    testWidgets(
        'a refused receipt is said above Check receipt'
        '${stored ? ' beside a stored one' : ''}', (tester) async {
      if (stored) await api.saveAccountClosureReceipt(receipt);
      api.setHttpClient(MockClient(
          (_) async => http.Response('{"data":{"state":"processing"}}', 200)));
      await show(tester, 'en');
      final l10n = AppLocalizationsEn();
      await tester.enterText(find.byType(TextField), 'not a receipt');
      final check = find.ancestor(
          of: find.text(l10n.accountClosureCheckReceipt),
          matching: find.byType(stored ? KubusFlatLink : FilledButton));
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();

      final problem = find.ancestor(
          of: find.text(l10n.accountClosureStatusUnavailable),
          matching: find.byType(KubusProblemLine));
      expect(problem, findsOneWidget);
      final above = tester.getRect(problem);
      expect(above.top,
          greaterThan(tester.getRect(find.byType(TextField)).bottom));
      expect(tester.getRect(check).top - above.bottom, inInclusiveRange(0, 34));
    });
  }

  testWidgets('a failed load is said at the top', (tester) async {
    await api.saveAccountClosureReceipt(receipt);
    api.setHttpClient(
        MockClient((_) async => http.Response('{"error":"unavailable"}', 503)));
    await show(tester, 'en');
    expect(
        tester
            .getRect(
                find.text(AppLocalizationsEn().accountClosureStatusUnavailable))
            .bottom,
        lessThan(tester
            .getRect(find.text(AppLocalizationsEn().accountClosureRefresh))
            .top));
  });

  for (final size in [const Size(360, 1000), const Size(1200, 900)]) {
    testWidgets('responsive visual proof ${size.width}', (tester) async {
      await api.saveAccountClosureReceipt(receipt);
      api.setHttpClient(MockClient((_) async => http.Response(
          '{"data":{"state":"review_required","lawfulRetention":true}}', 200)));
      await show(tester, 'sl', size: size);
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('B03_VISUAL_PROOF')) {
        final boundary =
            tester.renderObject<RenderRepaintBoundary>(find.byKey(proofKey));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final directory = Directory(
              'G:/WorkingDATA/art.kubus/output/compliance-completion-20261027/B03-FINAL');
          await directory.create(recursive: true);
          await File(
                  '${directory.path}/flutter-status-${size.width.toInt()}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    });
  }
}
