import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// The points of the independent review of 23 December.
class _Profile extends ProfileProvider {
  UserProfile? _user;
  bool _pending = false;

  @override
  UserProfile? get currentUser => _user;

  @override
  bool get isAccountProfileHydrationPending => _pending;

  void set({String? account, bool pending = false}) {
    _pending = pending;
    _user = account == null
        ? null
        : UserProfile(
            id: account,
            userId: account,
            walletAddress: 'wallet-$account',
            username: account,
            displayName: account,
            bio: '',
            avatar: '',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          );
    notifyListeners();
  }
}

Widget _app(Widget home, {_Profile? profile}) {
  final app = MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
  return profile == null
      ? app
      : ChangeNotifierProvider<ProfileProvider>.value(
          value: profile, child: app);
}

/// A page pushed over a first one, so that a stray pop has something to take.
Future<BuildContext> _page(WidgetTester tester, {_Profile? profile}) async {
  late BuildContext page;
  await tester
      .pumpWidget(_app(const Scaffold(body: Text('first')), profile: profile));
  Navigator.of(tester.element(find.text('first')))
      .push(MaterialPageRoute<void>(builder: (context) {
    page = context;
    return const Scaffold(body: Text('page'));
  }));
  await tester.pumpAndSettle();
  return page;
}

void main() {
  testWidgets('closing a progress dialog that already left keeps the page',
      (tester) async {
    final profile = _Profile()..set(account: 'x');
    addTearDown(profile.dispose);
    final page = await _page(tester, profile: profile);
    final close = showKubusProgressDialog(
        context: page,
        builder: (_) => const KubusAlertDialog(title: Text('working')));
    await tester.pumpAndSettle();
    profile.set();
    await tester.pumpAndSettle();
    expect(find.text('working'), findsNothing);
    close();
    await tester.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('a session whose profile still loads counts as signed in',
      (tester) async {
    final profile = _Profile()..set(pending: true);
    addTearDown(profile.dispose);
    final page = await _page(tester, profile: profile);
    showKubusDialog<void>(
        context: page,
        builder: (_) => const KubusAlertDialog(title: Text('dialog')));
    await tester.pumpAndSettle();
    profile.set();
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
  });

  testWidgets('the action of a notice takes the notice away', (tester) async {
    final page = await _page(tester);
    var pressed = 0;
    ScaffoldMessenger.of(page).showKubusSnackBar(
      SnackBar(
        content: const Text('signed out'),
        action: SnackBarAction(label: 'Sign in', onPressed: () => pressed++),
      ),
      persist: true,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(pressed, 1);
    expect(find.text('signed out'), findsNothing);
  });

  testWidgets('a standing notice makes room, returns, and leaves when untrue',
      (tester) async {
    final page = await _page(tester);
    final holds = ValueNotifier(true);
    addTearDown(holds.dispose);
    final messenger = ScaffoldMessenger.of(page);
    messenger.showKubusSnackBar(
      const SnackBar(content: Text('signed out')),
      standing: KubusNoticeCondition(changes: holds, holds: () => holds.value),
    );
    await tester.pumpAndSettle();

    Future<void> later(String text, {bool clear = true}) async {
      messenger.showKubusSnackBar(SnackBar(content: Text(text)),
          clearExisting: clear);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }

    await later('copied', clear: false);
    await later('saved');
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('saved'), findsNothing);
    expect(find.text('signed out'), findsOneWidget);

    holds.value = false;
    await tester.pumpAndSettle();
    expect(find.text('signed out'), findsNothing);
  });

  testWidgets('a standing notice that became untrue while away stays away',
      (tester) async {
    final page = await _page(tester);
    final holds = ValueNotifier(true);
    addTearDown(holds.dispose);
    final messenger = ScaffoldMessenger.of(page);
    messenger.showKubusSnackBar(
      const SnackBar(content: Text('signed out')),
      standing: KubusNoticeCondition(changes: holds, holds: () => holds.value),
    );
    await tester.pumpAndSettle();
    messenger.showKubusSnackBar(const SnackBar(content: Text('saved')));
    await tester.pumpAndSettle();
    holds.value = false;
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('signed out'), findsNothing);
    expect(find.text('saved'), findsNothing);
  });

  testWidgets('the wide sheet closes by its own button', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = await _page(tester);
    showKubusSheet<void>(
        context: page, title: 'Filters', builder: (_) => const Text('body'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('body'), findsNothing);
  });
}
