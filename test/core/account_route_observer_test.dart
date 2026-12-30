import 'dart:async';

import 'package:art_kubus/core/account_route_observer.dart';
import 'package:art_kubus/core/dialog_cover_observer.dart' show SignInStepRoute;
import 'package:art_kubus/services/account_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AccountRouteObserver observer;

  setUp(() {
    // A new account looks for records of the old layout on the device.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    observer = AccountRouteObserver();
  });

  tearDown(() {
    observer.dispose();
    AccountIdentity.resetForTesting();
  });

  test('another-account is synchronous and ignores same-account returns', () {
    final announced = <String>[];
    var sessionStarts = 0;
    void onAnotherAccount() => announced.add(AccountIdentity.accountKey);
    void onSessionStart() => sessionStarts++;
    AccountIdentity.addAnotherAccountListener(onAnotherAccount);
    AccountIdentity.addSessionStartListener(onSessionStart);
    addTearDown(() {
      AccountIdentity.removeAnotherAccountListener(onAnotherAccount);
      AccountIdentity.removeSessionStartListener(onSessionStart);
    });

    AccountIdentity.setAccountKey('account-a');
    expect(announced, isEmpty, reason: 'a guest signing in is the first run');
    expect(sessionStarts, 1);

    AccountIdentity.setAccountKey('account-a');
    expect(announced, isEmpty, reason: 'a same-account token exchange');

    AccountIdentity.setAccountKey('');
    AccountIdentity.setAccountKey('account-a');
    expect(announced, isEmpty, reason: 'the same account returned');

    AccountIdentity.setAccountKey('account-b');
    expect(announced, ['account-b'], reason: 'listeners run synchronously');

    AccountIdentity.setAccountKey('');
    AccountIdentity.setAccountKey('account-c');
    expect(announced, ['account-b', 'account-c'],
        reason: 'a different account after sign-out is another account');
  });

  testWidgets(
      'another account removes a creator under sign-in and lets its upload end without creating',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final navigatorKey = GlobalKey<NavigatorState>();
    await _mount(tester, navigatorKey, observer);
    final navigator = navigatorKey.currentState!;
    final upload = Completer<void>();
    final uploadStarted = Completer<void>();
    var creates = 0;
    var creatorFinished = false;
    Object? creatorResult = 'pending';

    final creator = navigator.push<int>(MaterialPageRoute<int>(
      settings: const RouteSettings(name: '/creator'),
      builder: (_) => PopScope<void>(
        canPop: false,
        child: _PendingUploadCreator(
          upload: upload.future,
          onUploadStarted: () => uploadStarted.complete(),
          onCreate: () => creates++,
        ),
      ),
    ));
    unawaited(creator.then((result) {
      creatorFinished = true;
      creatorResult = result;
    }));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start upload'));
    await tester.pump();
    await uploadStarted.future;

    var signInFinished = false;
    final signIn = navigator.pushNamed<void>('/sign-in');
    unawaited(signIn.then((_) => signInFinished = true));
    await tester.pumpAndSettle();
    final signInStep = navigator.push<void>(SignInStepRoute<void>(
      builder: (_) =>
          const Scaffold(body: Center(child: Text('Two-step code'))),
    ));
    await tester.pumpAndSettle();

    AccountIdentity.setAccountKey('account-b');
    await tester.pumpAndSettle();
    upload.complete();
    await tester.pump();
    await tester.pump();

    expect(creatorFinished, isTrue,
        reason: 'the removed creator route finishes with null');
    expect(creatorResult, isNull);
    expect(creates, 0, reason: 'a late upload cannot create from that page');
    expect(find.text('Start upload'), findsNothing);
    expect(find.text('Two-step code'), findsOneWidget,
        reason: 'the active second sign-in step remains');
    expect(signInFinished, isFalse,
        reason: 'the sign-in route under its second step remains');

    navigator.pop();
    await tester.pumpAndSettle();
    await signInStep;
    expect(find.text('Sign-in form'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(signInFinished, isTrue);
    expect(find.text('Application entry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'an open dialog and sheet leave with the account that opened them',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final navigatorKey = GlobalKey<NavigatorState>();
    await _mount(tester, navigatorKey, observer);
    final rootContext = tester.element(find.text('Application entry'));
    var dialogFinished = false;
    var sheetFinished = false;
    final dialog = showDialog<void>(
      context: rootContext,
      builder: (_) => const AlertDialog(content: Text('Account A dialog')),
    );
    unawaited(dialog.then((_) => dialogFinished = true));
    await tester.pumpAndSettle();
    final sheet = showModalBottomSheet<void>(
      context: rootContext,
      builder: (_) => const SizedBox(
        height: 120,
        child: Center(child: Text('Account A sheet')),
      ),
    );
    unawaited(sheet.then((_) => sheetFinished = true));
    await tester.pumpAndSettle();

    AccountIdentity.setAccountKey('account-b');
    await tester.pumpAndSettle();

    expect(dialogFinished, isTrue);
    expect(sheetFinished, isTrue);
    expect(find.text('Account A dialog'), findsNothing);
    expect(find.text('Account A sheet'), findsNothing);
    expect(find.text('Application entry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the same account return keeps its open form and entered text',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final navigatorKey = GlobalKey<NavigatorState>();
    await _mount(tester, navigatorKey, observer);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final form = navigatorKey.currentState!.push<void>(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/secure-account'),
      builder: (_) => Scaffold(
        body: TextField(
          key: const Key('account-form'),
          controller: controller,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('account-form')), 'kept text');

    AccountIdentity.setAccountKey('');
    AccountIdentity.setAccountKey('account-a');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account-form')), findsOneWidget);
    expect(controller.text, 'kept text');
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await form;
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a replacement route is tagged to the account that opened it',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final navigatorKey = GlobalKey<NavigatorState>();
    await _mount(tester, navigatorKey, observer);
    final navigator = navigatorKey.currentState!;
    final original = navigator.push<void>(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Original page')),
    ));
    await tester.pumpAndSettle();
    final replacement = navigator.pushReplacement<void, void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/replaced-account-page'),
        builder: (_) => const Scaffold(body: Text('Replacement page')),
      ),
    );
    var replacementFinished = false;
    unawaited(replacement.then((_) => replacementFinished = true));
    unawaited(original);
    await tester.pumpAndSettle();

    AccountIdentity.setAccountKey('account-b');
    await tester.pumpAndSettle();

    expect(find.text('Replacement page'), findsNothing);
    expect(find.text('Application entry'), findsOneWidget);
    expect(replacementFinished, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('guest pages join the first account and leave with the next',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await _mount(tester, navigatorKey, observer);
    var pageFinished = false;
    final page = navigatorKey.currentState!.push<void>(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/public-record'),
      builder: (_) => const Scaffold(body: Center(child: Text('Guest record'))),
    ));
    unawaited(page.then((_) => pageFinished = true));
    await tester.pumpAndSettle();

    AccountIdentity.setAccountKey('first-account');
    await tester.pumpAndSettle();
    expect(find.text('Guest record'), findsOneWidget,
        reason: 'the guest page belongs to its first signed-in account');
    expect(pageFinished, isFalse);

    AccountIdentity.setAccountKey('second-account');
    await tester.pumpAndSettle();
    expect(pageFinished, isTrue);
    expect(find.text('Guest record'), findsNothing);
    expect(find.text('Application entry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('onboarding finish remains open during account takeover',
      (tester) async {
    AccountIdentity.setAccountKey('account-a');
    final navigatorKey = GlobalKey<NavigatorState>();
    await _mount(tester, navigatorKey, observer);
    final onboarding =
        navigatorKey.currentState!.pushNamed<void>('/onboarding');
    await tester.pumpAndSettle();

    AccountIdentity.setAccountKey('account-b');
    await tester.pumpAndSettle();

    expect(find.text('Onboarding finish'), findsOneWidget);
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await onboarding;
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _mount(
  WidgetTester tester,
  GlobalKey<NavigatorState> navigatorKey,
  AccountRouteObserver observer,
) async {
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navigatorKey,
    navigatorObservers: <NavigatorObserver>[observer],
    home: const Scaffold(body: Center(child: Text('Application entry'))),
    routes: <String, WidgetBuilder>{
      '/sign-in': (_) => const Scaffold(
            body: Center(child: Text('Sign-in form')),
          ),
      '/onboarding': (_) => const Scaffold(
            body: Center(child: Text('Onboarding finish')),
          ),
    },
  ));
}

class _PendingUploadCreator extends StatefulWidget {
  const _PendingUploadCreator({
    required this.upload,
    required this.onUploadStarted,
    required this.onCreate,
  });

  final Future<void> upload;
  final VoidCallback onUploadStarted;
  final VoidCallback onCreate;

  @override
  State<_PendingUploadCreator> createState() => _PendingUploadCreatorState();
}

class _PendingUploadCreatorState extends State<_PendingUploadCreator> {
  Future<void> _upload() async {
    widget.onUploadStarted();
    await widget.upload;
    if (!mounted) return;
    widget.onCreate();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: _upload,
            child: const Text('Start upload'),
          ),
        ),
      );
}
