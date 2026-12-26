import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/secret_clipboard.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/account_session_fixture.dart';

/// Made-up value only.
const _secret = 'MADEUPSECRETAAAA';

void _session(String? accountId) {
  accountId == null
      ? AccountSessionFixture.end()
      : AccountSessionFixture.start(accountId: accountId);
  AccountIdentity.notifyListenersChanged();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('art.kubus/clipboard');
  late String clip;
  late List<String> calls;

  setUp(() {
    clip = '';
    calls = [];
    AccountSessionFixture.start(accountId: 'sample');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      calls.add(call.method);
      if (call.method == 'copySensitive') clip = call.arguments as String;
      return null;
    });
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clip = (call.arguments as Map)['text'] as String;
      }
      if (call.method == 'Clipboard.getData') {
        calls.add(call.method);
        return {'text': clip};
      }
      return null;
    });
  });

  tearDown(() {
    AccountSessionFixture.end();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  for (final (name, next) in <(String, String?)>[
    ('sign-out', null),
    ('another account', 'other'),
  ]) {
    testWidgets('a copied secret goes at once on $name', (tester) async {
      await copySecret(_secret);
      _session(next);
      await tester.pump();

      expect(clip, isEmpty);
      await tester.pump(const Duration(seconds: 61));
    });
  }

  testWidgets('a renewed bearer leaves it, the minute takes it',
      (tester) async {
    await copySecret(_secret);
    _session('sample');
    await tester.pump();
    expect(clip, _secret);

    await tester.pump(const Duration(seconds: 61));
    expect(clip, isEmpty);
  });

  testWidgets('what somebody copied since is left alone', (tester) async {
    await copySecret(_secret);
    clip = 'an address';
    _session(null);
    await tester.pump();

    expect(clip, 'an address');
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('behind another app it is cleared when this one is back',
      (tester) async {
    await copySecret(_secret);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    _session(null);
    await tester.pump();
    expect(clip, _secret);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(clip, isEmpty);
  });

  testWidgets('on iOS it is written and cleared natively, never read',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await copySecret(_secret);
      expect(calls, ['copySensitive']);

      _session(null);
      await tester.pump();
      expect(calls, ['copySensitive', 'clearSensitive']);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final (name, error) in <(String, Object)>[
    ('has no protected copy', MissingPluginException()),
    ('refuses the protected copy', PlatformException(code: 'unavailable')),
  ]) {
    testWidgets('an iPhone that $name copies nothing and says so',
        (tester) async {
      binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => throw error);
      await tester.pumpWidget(MaterialApp(
        navigatorKey: appNavigatorKey,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(),
      ));
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await expectLater(copySecret(_secret), throwsA(isA<SecretNotCopied>()));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      await tester.pump();

      expect(clip, isEmpty);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text(l10n.twoStepClipboardUnavailable), findsOneWidget);
    });
  }
}
