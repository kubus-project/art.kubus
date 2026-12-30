import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/core/dialog_cover_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/widgets/analytics_consent_prompt.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Fault-inject the plugin's actual in-memory preferences implementation.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// Regression for 2026-11-05: optional app analytics became an explicit opt-in
/// (app release 012abe47) but nothing ever asked, so app telemetry stopped for
/// practically every visitor. The prompt must ask exactly when no choice is
/// recorded, record both answers through the single authority, never grant on
/// a failed write, and never block the app underneath.
class _FaultStore extends InMemorySharedPreferencesStore {
  _FaultStore(super.data) : super.withData();
  bool failWrites = false;
  Object? persistedChoice;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final isChoice = key.endsWith(OptionalAnalyticsConsent.prefsKey);
    if (failWrites && isChoice) return false;
    final ok = await super.setValue(valueType, key, value);
    if (ok && isChoice) persistedChoice = value;
    return ok;
  }
}

const _prompt = ValueKey('analytics-consent-prompt');
const _accept = ValueKey('analytics-consent-accept');
const _decline = ValueKey('analytics-consent-decline');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FaultStore store;
  late OptionalAnalyticsConsent consent;
  var mapTaps = 0;

  void install(Map<String, Object> data) {
    store = _FaultStore(
        {for (final e in data.entries) 'flutter.${e.key}': e.value});
    SharedPreferencesStorePlatform.instance = store;
    consent = OptionalAnalyticsConsent.forTesting(
      preferencesGetter: SharedPreferences.getInstance,
      familyContextGetter: () => null,
    );
  }

  setUp(() {
    mapTaps = 0;
    install({});
  });
  tearDown(() => consent.dispose());

  Future<void> pumpHost(WidgetTester tester,
      {Locale locale = const Locale('en'), bool possible = true}) async {
    await tester.pumpWidget(MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: AnalyticsConsentHost(
        consent: consent,
        collectionPossible: () => possible,
        child: Scaffold(
          // At the top: the question stands over the foot of the page.
          body: Align(
            alignment: Alignment.topCenter,
            child: TextButton(
              onPressed: () => mapTaps += 1,
              child: const Text('map'),
            ),
          ),
        ),
      ),
    ));
    await tester.runAsync(() => consent.refresh());
    await tester.pumpAndSettle();
  }

  testWidgets('on a phone the question waits for the introduction to end',
      (tester) async {
    final entry = ValueNotifier<bool>(true);
    addTearDown(entry.dispose);
    Future<void> pump(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AnalyticsConsentHost(
          consent: consent,
          collectionPossible: () => true,
          entryPage: entry,
          child: const Scaffold(),
        ),
      ));
      await tester.runAsync(() => consent.refresh());
      await tester.pumpAndSettle();
    }

    final decline = find.byKey(const ValueKey('analytics-consent-decline'));
    await pump(const Size(390, 844));
    expect(decline, findsNothing);
    entry.value = false;
    await tester.pumpAndSettle();
    expect(decline, findsOneWidget);

    entry.value = true;
    await pump(const Size(1440, 900));
    expect(decline, findsOneWidget, reason: 'beside the page, not over it');

    // On a very wide window it starts where the centred page reads.
    final card = find.byKey(_prompt);
    final drawn = tester.getRect(card);
    await pump(const Size(2560, 900));
    expect(tester.getRect(card).left, closeTo(drawn.left + 560, .6));
    expect(tester.getRect(card).width, closeTo(drawn.width, .6));
  });

  Map<String, dynamic>? storedReceipt() {
    final raw = store.persistedChoice;
    return raw is String ? jsonDecode(raw) as Map<String, dynamic> : null;
  }

  Future<void> tapAndSettle(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  testWidgets('a visitor with no recorded choice is asked, with nothing chosen',
      (tester) async {
    await pumpHost(tester);
    expect(find.byKey(_prompt), findsOneWidget);
    expect(
      AnalyticsConsentQuestionShown.isShowing(
        tester.element(find.byKey(_prompt)),
      ),
      isTrue,
    );
    expect(find.text('Allow optional analytics?'), findsOneWidget);
    expect(find.byKey(_accept), findsOneWidget);
    expect(find.byKey(_decline), findsOneWidget);
    expect(consent.granted, isFalse);
    expect(storedReceipt(), isNull);
  });

  testWidgets('the shared question flag clears after a choice is saved',
      (tester) async {
    await pumpHost(tester);
    final promptContext = tester.element(find.text('map'));
    expect(AnalyticsConsentQuestionShown.isShowing(promptContext), isTrue);

    await tapAndSettle(tester, _decline);

    expect(
      AnalyticsConsentQuestionShown.isShowing(
        tester.element(find.text('map')),
      ),
      isFalse,
    );
  });

  testWidgets('the app underneath stays usable while the question is open',
      (tester) async {
    await pumpHost(tester);
    await tester.tap(find.text('map'));
    await tester.pump();
    expect(mapTaps, 1);
    expect(find.byKey(_prompt), findsOneWidget);
    expect(consent.granted, isFalse);
  });

  testWidgets('Slovenian', (tester) async {
    await pumpHost(tester, locale: const Locale('sl'));
    expect(find.text('Dovoliš izbirno analitiko?'), findsOneWidget);
    expect(find.text('Sprejmi'), findsOneWidget);
    expect(find.text('Zavrni'), findsOneWidget);
  });

  testWidgets(
      'Decline is recorded, nothing is granted, and it is not asked again',
      (tester) async {
    await pumpHost(tester);
    await tapAndSettle(tester, _decline);
    expect(find.byKey(_prompt), findsNothing);
    expect(consent.granted, isFalse);
    expect(storedReceipt()?['granted'], isFalse);
    // A new process (reload, next launch) reads the recorded choice.
    consent.dispose();
    consent = OptionalAnalyticsConsent.forTesting(
      preferencesGetter: SharedPreferences.getInstance,
      familyContextGetter: () => null,
    );
    await pumpHost(tester);
    expect(find.byKey(_prompt), findsNothing);
  });

  testWidgets('Accept grants only after the choice is stored', (tester) async {
    await pumpHost(tester);
    await tapAndSettle(tester, _accept);
    expect(find.byKey(_prompt), findsNothing);
    expect(consent.granted, isTrue);
    expect(storedReceipt()?['granted'], isTrue);
  });

  testWidgets('a failed write grants nothing and keeps the question open',
      (tester) async {
    await pumpHost(tester);
    store.failWrites = true;
    await tapAndSettle(tester, _accept);
    expect(consent.granted, isFalse);
    expect(storedReceipt(), isNull);
    expect(find.byKey(_prompt), findsOneWidget);
  });

  for (final legacy in <Map<String, Object>>[
    {'enableAnalytics': true},
    {OptionalAnalyticsConsent.prefsKey: 'corrupt'},
    {OptionalAnalyticsConsent.prefsKey: '{"v":1,"granted":true}'},
  ]) {
    testWidgets('legacy or corrupt preferences are not a choice: $legacy',
        (tester) async {
      install(legacy);
      await pumpHost(tester);
      expect(consent.granted, isFalse);
      expect(find.byKey(_prompt), findsOneWidget);
    });
  }

  testWidgets('a returning visitor with a recorded choice is not asked',
      (tester) async {
    install({
      OptionalAnalyticsConsent.prefsKey:
          '{"v":2,"granted":true,"revision":"recorded-earlier"}',
    });
    await pumpHost(tester);
    expect(find.byKey(_prompt), findsNothing);
    expect(consent.granted, isTrue);
  });

  testWidgets(
      'not asked when collection cannot take effect (build flag off, DNT/GPC)',
      (tester) async {
    await pumpHost(tester, possible: false);
    expect(find.byKey(_prompt), findsNothing);
    expect(consent.granted, isFalse);
  });

  testWidgets('withdrawal elsewhere (Settings) takes effect without a prompt',
      (tester) async {
    await pumpHost(tester);
    await tapAndSettle(tester, _accept);
    expect(consent.granted, isTrue);
    unawaited(consent.setGranted(false));
    // Synchronous: in-flight optional work is invalidated before the write.
    expect(consent.granted, isFalse);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(storedReceipt()?['granted'], isFalse);
    expect(find.byKey(_prompt), findsNothing);
  });

  testWidgets('keyboard: Tab reaches both choices and Enter records it',
      (tester) async {
    await pumpHost(tester);
    Element? focusedButton() {
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus == null) return null;
      Element? found;
      (focus as Element).visitAncestorElements((e) {
        final key = e.widget.key;
        if (key == _accept || key == _decline) {
          found = e;
          return false;
        }
        return true;
      });
      return found;
    }

    var reachedAccept = false;
    var reachedDecline = false;
    for (var i = 0; i < 8 && !(reachedAccept && reachedDecline); i += 1) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final key = focusedButton()?.widget.key;
      if (key == _accept) reachedAccept = true;
      if (key == _decline) reachedDecline = true;
    }
    expect(reachedDecline, isTrue);
    expect(reachedAccept, isTrue);
    while (focusedButton()?.widget.key != _accept) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(consent.granted, isTrue);
  });

  // Review 4: the card gives way to a dialog or a sheet, as in the app, where
  // the host stands above the navigator.
  Future<BuildContext> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cover = DialogCoverObserver();
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      navigatorObservers: [cover],
      builder: (context, child) => AnalyticsConsentHost(
        consent: consent,
        collectionPossible: () => true,
        cover: cover.covered,
        child: child!,
      ),
      home: Builder(builder: (context) {
        page = context;
        return const Scaffold(body: TextField(autofocus: true));
      }),
    ));
    await tester.runAsync(() => consent.refresh());
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsOneWidget);
    return page;
  }

  void expectUnanswered() {
    expect(consent.granted, isFalse);
    expect(storedReceipt(), isNull);
  }

  testWidgets('the card leaves while a dialog is open and comes back',
      (tester) async {
    final page = await pumpApp(tester);
    var deleted = 0;
    unawaited(showKubusDialog<void>(
      context: page,
      builder: (context) => KubusAlertDialog(
        title: const Text('Delete?'),
        actions: [
          TextButton(
              onPressed: () {
                deleted++;
                Navigator.pop(context);
              },
              child: const Text('Delete'))
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsNothing);
    expectUnanswered();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(find.byKey(_prompt), findsOneWidget);
    expectUnanswered();
    // It does not take the focus back from the page.
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(focused.findAncestorWidgetOfExactType<TextField>(), isNotNull);
  });

  testWidgets('the card leaves while a bottom sheet is open', (tester) async {
    final page = await pumpApp(tester);
    unawaited(showModalBottomSheet<void>(
        context: page, builder: (_) => const Text('sheet')));
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsNothing);
    Navigator.of(page).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsOneWidget);
    expectUnanswered();
  });

  testWidgets('two dialogs: the card waits for both, a page keeps it',
      (tester) async {
    final page = await pumpApp(tester);
    final navigator = Navigator.of(page);
    for (final name in ['first', 'second']) {
      unawaited(showDialog<void>(context: page, builder: (_) => Text(name)));
      await tester.pumpAndSettle();
    }
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsNothing);
    // A full page over the dialog asks again: nothing covers it.
    unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('next page')))));
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsOneWidget);
    // A menu over a dialog does not bring the card back onto it.
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsNothing);
    unawaited(showMenu<void>(
        context: page,
        position: RelativeRect.fill,
        items: const [PopupMenuItem(child: Text('item'))]));
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsNothing);
    navigator.pop();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(_prompt), findsOneWidget);
    expectUnanswered();
  });
}
