import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart'
    as desktop;
import 'package:art_kubus/widgets/app_loading.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/profile_screen_harness.dart';

void main() {
  testWidgets('mobile public profile shows page loading until critical package',
      (tester) async {
    final pending =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();

    await tester.pumpWidget(
      _harness(
        mobile.UserProfileScreen(
          userId: 'ProfileLoadingWallet111111111111111111111',
          initialCriticalPackageFuture: pending.future,
        ),
      ),
    );

    // Plan venue-profile step 1 (X1, no splash): the first fetch is the
    // family page loading, never the brand splash.
    expect(find.byType(KubusPageLoading), findsOneWidget);
    expect(find.byType(AppLoading), findsNothing);
    expect(find.text('first_post'), findsNothing);
    expect(find.text('First Post'), findsNothing);

    pending.complete(const PublicEntityNotFound());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'desktop public profile shows page loading until critical package',
      (tester) async {
    final pending =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();

    await tester.pumpWidget(
      _harness(
        desktop.UserProfileScreen(
          userId: 'ProfileLoadingWallet111111111111111111111',
          initialCriticalPackageFuture: pending.future,
        ),
      ),
    );

    // Plan venue-profile step 1 (X1, no splash): the first fetch is the
    // family page loading, never the brand splash.
    expect(find.byType(KubusPageLoading), findsOneWidget);
    expect(find.byType(AppLoading), findsNothing);
    expect(find.text('first_post'), findsNothing);
    expect(find.text('First Post'), findsNothing);

    pending.complete(const PublicEntityNotFound());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final entry in _surfaces.entries) {
    testWidgets('${entry.key} keeps Back while a pushed profile loads',
        (tester) async {
      final pending =
          Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
      await _push(tester, entry.value(pending.future));

      expect(find.byType(KubusPageLoading), findsOneWidget);
      final back = find.byTooltip('Back');
      expect(back, findsOneWidget);
      await tester.tap(back);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('open'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('${entry.key} offers Retry, not "not found", after a failure',
        (tester) async {
      final pending =
          Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
      await _push(tester, entry.value(pending.future));

      pending.completeError(StateError('synthetic failure'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'the desktop shell profile is a page with one Back while loading',
    (tester) async {
      final pending =
          Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
      await pumpProfileSurface(
        tester,
        surface: ProfileSurface.desktopPublicInShellStack,
        size: const Size(1440, 900),
        loadOutcome: pending.future,
      );

      expect(find.byType(KubusPageLoading), findsOneWidget);
      expect(find.byKey(const Key('page_back')), findsOneWidget);
      expect(find.byTooltip('Close'), findsNothing);
      await tester.tap(find.byKey(const Key('page_back')));
      await tester.pump();
      expect(find.byType(desktop.UserProfileScreen), findsNothing);
      pending.complete(const PublicEntityNotFound());
    },
  );

  testWidgets('the desktop shell profile keeps Retry after a failed read', (
    tester,
  ) async {
    final pending =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.desktopPublicInShellStack,
      size: const Size(1440, 900),
      loadOutcome: pending.future,
    );

    pending.completeError(StateError('synthetic failure'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('focus returns to the page after Retry', (tester) async {
    final pending =
        Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
    await _push(tester, _surfaces['desktop']!(pending.future));
    pending.completeError(StateError('synthetic failure'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Retry'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused?.findAncestorWidgetOfExactType<desktop.UserProfileScreen>(),
        isNotNull,
        reason: 'focus stays on the profile page, not lost to the route scope');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

typedef _Load = Future<PublicEntityLoadOutcome<ProfileCriticalPackage>>;

final _surfaces = <String, Widget Function(_Load)>{
  'phone': (load) => mobile.UserProfileScreen(
        userId: 'ProfileLoadingWallet111111111111111111111',
        initialCriticalPackageFuture: load,
      ),
  'desktop': (load) => desktop.UserProfileScreen(
        userId: 'ProfileLoadingWallet111111111111111111111',
        initialCriticalPackageFuture: load,
      ),
};

Future<void> _push(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(
    _harness(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => page),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Widget _harness(Widget child) {
  return ChangeNotifierProvider(
    create: (_) => ThemeProvider(),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}
