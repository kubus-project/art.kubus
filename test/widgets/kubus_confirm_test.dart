import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Profile extends ProfileProvider {
  bool signedOut = false;

  @override
  bool get isAccountProfileHydrationPending => false;

  @override
  UserProfile? get currentUser => signedOut
      ? null
      : UserProfile(
          id: 'me',
          userId: 'me',
          walletAddress: 'my-wallet',
          username: 'me',
          displayName: 'Me',
          bio: '',
          avatar: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );

  void leave() {
    signedOut = true;
    notifyListeners();
  }
}

void main() {
  late List<bool> answers;

  Future<_Profile> ask(WidgetTester tester, [String language = 'en']) async {
    answers = [];
    final profile = _Profile();
    await tester.pumpWidget(ChangeNotifierProvider<ProfileProvider>.value(
      value: profile,
      child: MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(await showKubusConfirm(context,
                title: 'Delete it?', body: 'It is gone then.', action: 'Go')),
            child: const Text('ask'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    expect(find.text('Delete it?'), findsOneWidget);
    expect(find.text('It is gone then.'), findsOneWidget);
    return profile;
  }

  testWidgets('the red action answers true', (tester) async {
    await ask(tester);
    final button = find.widgetWithText(FilledButton, 'Go');
    expect(
        tester.widget<FilledButton>(button).style?.backgroundColor?.resolve({}),
        KubusColorRoles.light.destructive);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(answers, [true]);
  });

  for (final language in ['en', 'sl']) {
    testWidgets('Cancel in $language answers false', (tester) async {
      await ask(tester, language);
      final l10n = lookupAppLocalizations(Locale(language));
      await tester.tap(find.widgetWithText(TextButton, l10n.commonCancel));
      await tester.pumpAndSettle();
      expect(answers, [false]);
    });
  }

  testWidgets('a tap beside keeps the question, Escape answers false',
      (tester) async {
    await ask(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(answers, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(answers, [false]);
  });

  testWidgets('it closes with its account and answers false', (tester) async {
    final profile = await ask(tester);
    profile.leave();
    await tester.pumpAndSettle();
    expect(find.text('Delete it?'), findsNothing);
    expect(answers, [false]);
  });
}
