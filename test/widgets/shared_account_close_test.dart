import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Ruling R55.4: what was opened for an account leaves with it.
class _Profile extends ProfileProvider {
  UserProfile? _user;

  @override
  UserProfile? get currentUser => _user;

  void become(String? account) {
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

Widget _app(_Profile profile, Widget home) =>
    ChangeNotifierProvider<ProfileProvider>.value(
      value: profile,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );

class _Opener extends StatelessWidget {
  const _Opener(this.answers);

  final List<Object?> answers;

  Future<void> _dialog(BuildContext context) async {
    answers.add(await showKubusDialog<String>(
          context: context,
          builder: (_) => const KubusAlertDialog(title: Text('dialog')),
        ) ??
        'cancelled');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(
          children: [
            TextButton(
                onPressed: () => _dialog(context), child: const Text('open')),
            TextButton(
              onPressed: () async {
                answers.add(await showModalBottomSheet<String>(
                      context: context,
                      builder: (sheet) => BackdropGlassSheet(
                        child: TextButton(
                          onPressed: () => _dialog(sheet),
                          child: const Text('sheet'),
                        ),
                      ),
                    ) ??
                    'sheet cancelled');
              },
              child: const Text('open sheet'),
            ),
          ],
        ),
      );
}

void main() {
  Future<(_Profile, List<Object?>)> opened(
      WidgetTester tester, String? account) async {
    final profile = _Profile()..become(account);
    addTearDown(profile.dispose);
    final answers = <Object?>[];
    await tester.pumpWidget(_app(profile, _Opener(answers)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return (profile, answers);
  }

  testWidgets('a dialog of X closes when Y takes its place', (tester) async {
    final (profile, answers) = await opened(tester, 'x');
    profile.become('y');
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
    expect(answers, ['cancelled']);
  });

  testWidgets('a dialog of X closes when X signs out', (tester) async {
    final (profile, answers) = await opened(tester, 'x');
    profile.become(null);
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
    expect(answers, ['cancelled']);
  });

  testWidgets('the same account told again keeps it', (tester) async {
    final (profile, answers) = await opened(tester, 'x');
    profile.become('x');
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);
    expect(answers, isEmpty);
  });

  testWidgets('a guest\'s dialog stays through signing in', (tester) async {
    final (profile, answers) = await opened(tester, null);
    profile.become('x');
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);
    expect(answers, isEmpty);
  });

  testWidgets('a dialog above a sheet leaves together with the sheet',
      (tester) async {
    final profile = _Profile()..become('x');
    addTearDown(profile.dispose);
    final answers = <Object?>[];
    await tester.pumpWidget(_app(profile, _Opener(answers)));
    await tester.tap(find.text('open sheet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('sheet'));
    await tester.pumpAndSettle();
    profile.become(null);
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
    expect(find.text('sheet'), findsNothing);
    expect(find.text('open sheet'), findsOneWidget);
    expect(answers, unorderedEquals(<Object>['cancelled', 'sheet cancelled']));
  });

  testWidgets('a gone page reads again once when the account changes',
      (tester) async {
    final profile = _Profile()..become(null);
    addTearDown(profile.dispose);
    var reads = 0;
    await tester.pumpWidget(_app(
        profile,
        UnavailableEntityScaffold(
          reason: UnavailableEntityReason.notFound,
          place: KubusPlace.map,
          onRetry: () => reads++,
        )));
    await tester.pumpAndSettle();
    expect(reads, 0);
    profile.become('x');
    await tester.pumpAndSettle();
    expect(reads, 1);
    profile.become('x');
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a failed read says so, and art.kubus keeps its setting',
      (tester) async {
    final profile = _Profile();
    addTearDown(profile.dispose);
    await tester.pumpWidget(_app(
        profile,
        UnavailableEntityScaffold(
          reason: UnavailableEntityReason.loadFailed,
          place: KubusPlace.map,
          onRetry: () {},
        )));
    await tester.pumpAndSettle();
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.textContaining('having trouble'), findsNothing);
  });
}
