import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/profile/profile_people_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const _ana = ProfilePersonEntry(
  wallet: 'AnaWallet1111111111111111111111111111111111',
  primary: 'Ana Kovač',
  secondary: '@ana_kovac',
  isArtist: true,
  isVerified: true,
);
const _gallery = ProfilePersonEntry(
  wallet: 'GalleryWallet22222222222222222222222222222',
  primary: 'Galerija Vžigalica',
  secondary: '@vzigalica',
  isInstitution: true,
);
const _both = ProfilePersonEntry(
  wallet: 'BothWallet44444444444444444444444444444444444',
  primary: 'Atelier Rok',
  secondary: '@atelier',
  isArtist: true,
  isInstitution: true,
);
const _unknown = ProfilePersonEntry(
  wallet: 'PlainWallet333333333333333333333333333333333',
  primary: 'Maja',
  secondary: '@maja',
);

Future<void> _pump(
  WidgetTester tester, {
  required List<ProfilePersonEntry>? entries,
  Future<Set<String>?> Function()? loader,
  String? viewerWallet,
  bool isLoading = false,
  Object? error,
  Locale locale = const Locale('en'),
  Size size = const Size(390, 700),
  double textScale = 1.0,
  CommunityHubProvider? owner,
  bool provideHub = true,
  Future<UserFollowMutationResult> Function(
    ProfilePersonEntry entry,
    bool shouldFollow,
  )? followMutation,
}) async {
  final hub = owner ?? (provideHub ? CommunityHubProvider() : null);
  if (hub != null) addTearDown(hub.dispose);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final app = MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ThemeProvider().lightTheme,
    home: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: ProfilePeopleList(
          entries: entries,
          isLoading: isLoading,
          error: error,
          onRetry: () {},
          onOpen: (_) {},
          emptyTitle: 'No followers yet',
          emptyDescription: 'People who follow this profile appear here.',
          viewerWallet: viewerWallet,
          viewerFollowingLoader: loader ?? () async => null,
          viewerFollowMutation: followMutation,
        ),
      ),
    ),
  );
  await tester.pumpWidget(
    hub == null
        ? app
        : ChangeNotifierProvider<CommunityHubProvider>.value(
            value: hub,
            child: app,
          ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _waitForStart(
  WidgetTester tester,
  Completer<void> started,
) async {
  await tester.runAsync(
    () => started.future.timeout(const Duration(seconds: 3)),
  );
}

void main() {
  testWidgets('a late following read is discarded after account reset',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('people-follow-read-A');
    AccountIdentity.notifyListenersChanged();
    addTearDown(() {
      AccountIdentity.resetForTesting();
    });
    final hub = CommunityHubProvider();
    final oldReadStarted = Completer<void>();
    final oldRead = Completer<Set<String>?>();
    final newReadStarted = Completer<void>();
    final newRead = Completer<Set<String>?>();
    var reads = 0;
    await _pump(
      tester,
      entries: const [_ana],
      viewerWallet: _unknown.wallet,
      owner: hub,
      loader: () {
        reads++;
        if (reads == 1) {
          oldReadStarted.complete();
          return oldRead.future;
        }
        newReadStarted.complete();
        return newRead.future;
      },
    );
    await _waitForStart(tester, oldReadStarted);

    final previousSession = hub.session;
    AccountIdentity.setAccountKey('people-follow-read-B');
    AccountIdentity.notifyListenersChanged();
    expect(hub.session, previousSession + 1);
    await _waitForStart(tester, newReadStarted);
    newRead.complete(<String>{});
    await tester.pump();
    await tester.pump();
    expect(find.text('Follow'), findsOneWidget);
    oldRead.complete({_ana.wallet});
    await tester.pump();
    await tester.pump();

    expect(find.text('Follow'), findsOneWidget);
    expect(find.text('Following'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a late follow mutation cannot update the next account row',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('people-follow-write-A');
    AccountIdentity.notifyListenersChanged();
    addTearDown(() {
      AccountIdentity.resetForTesting();
    });
    final hub = CommunityHubProvider();
    final initialRead = Completer<Set<String>?>();
    final newReadStarted = Completer<void>();
    final newRead = Completer<Set<String>?>();
    var reads = 0;
    final mutation = Completer<UserFollowMutationResult>();
    await _pump(
      tester,
      entries: const [_ana],
      viewerWallet: _unknown.wallet,
      owner: hub,
      loader: () {
        reads++;
        if (reads == 1) return initialRead.future;
        newReadStarted.complete();
        return newRead.future;
      },
      followMutation: (_, __) => mutation.future,
    );

    initialRead.complete(<String>{});
    await tester.pump();
    await tester.pump();
    expect(find.text('Follow'), findsOneWidget);
    await tester.tap(find.text('Follow'));
    await tester.pump();
    final previousSession = hub.session;
    AccountIdentity.setAccountKey('people-follow-write-B');
    AccountIdentity.notifyListenersChanged();
    expect(hub.session, previousSession + 1);
    await _waitForStart(tester, newReadStarted);
    newRead.complete(<String>{});
    await tester.pump();
    await tester.pump();
    mutation.complete(
      UserFollowMutationResult(
        isFollowing: true,
        targetWallet: _ana.wallet,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Follow'), findsOneWidget);
    expect(find.text('Following'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an unbound profile people list keeps its follow state fenced',
      (tester) async {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('people-follow-unbound-A');
    AccountIdentity.notifyListenersChanged();
    addTearDown(AccountIdentity.resetForTesting);
    final oldReadStarted = Completer<void>();
    final oldRead = Completer<Set<String>?>();
    final newReadStarted = Completer<void>();
    final newRead = Completer<Set<String>?>();
    var reads = 0;

    await _pump(
      tester,
      entries: const [_ana],
      viewerWallet: _unknown.wallet,
      provideHub: false,
      loader: () {
        reads++;
        if (reads == 1) {
          oldReadStarted.complete();
          return oldRead.future;
        }
        newReadStarted.complete();
        return newRead.future;
      },
    );
    await _waitForStart(tester, oldReadStarted);

    AccountIdentity.setAccountKey('people-follow-unbound-B');
    AccountIdentity.notifyListenersChanged();
    await _waitForStart(tester, newReadStarted);
    newRead.complete(<String>{});
    await tester.pump();
    oldRead.complete({_ana.wallet});
    await tester.pump();

    expect(find.text('Follow'), findsOneWidget);
    expect(find.text('Following'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('guest viewer: identity rows, no follow toggles', (tester) async {
    await _pump(tester, entries: const [_ana, _unknown]);
    expect(find.text('Ana Kovač'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
    expect(find.text('Following'), findsNothing);
  });

  testWidgets(
      'signed-in viewer: toggle state comes from the real following set; '
      'own row has no toggle', (tester) async {
    await _pump(
      tester,
      entries: const [_ana, _gallery, _unknown],
      viewerWallet: _unknown.wallet,
      loader: () async => {_ana.wallet},
    );
    // Ana is followed, the gallery is not, the viewer's own row has none.
    expect(find.text('Following'), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Maja'),
          matching: find.byType(ProfilePersonRow),
        ),
        matching: find.byType(HomeLink),
      ),
      findsNothing,
    );
  });

  testWidgets(
      'unavailable follow set (loader null for a signed-in viewer) shows no '
      'toggles, never "Follow" on every row', (tester) async {
    await _pump(
      tester,
      entries: const [_ana, _gallery],
      viewerWallet: _unknown.wallet,
      // What the default loader returns when the backend fails and no
      // following set was ever cached (UserService.getKnownFollowingUsers).
      loader: () async => null,
    );
    expect(find.text('Ana Kovač'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
    expect(find.text('Following'), findsNothing);
  });

  testWidgets('toggle exposes button + toggled semantics and 44 px targets',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      entries: const [_ana],
      loader: () async => {_ana.wallet},
    );
    final toggle = find.widgetWithText(HomeLink, 'Following');
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(44));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Follow Ana Kovač')),
      isSemantics(
        label: 'Follow Ana Kovač',
        isButton: true,
        hasToggledState: true,
        isToggled: true,
      ),
    );
    expect(tester.getSize(find.byType(ProfilePersonRow)).height,
        greaterThanOrEqualTo(64));
    handle.dispose();
  });

  testWidgets('role context only when known; no wallet data or stats',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, entries: const [_ana, _gallery, _unknown]);
    // Roles are marks on the avatar (two known roles, none for the unknown
    // account) with a spoken label, not extra text in the row.
    expect(find.byKey(const ValueKey<String>('profile-avatar-role-badge')),
        findsNWidgets(2));
    expect(find.bySemanticsLabel(RegExp('Artist', caseSensitive: false)),
        findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Institution', caseSensitive: false)),
        findsOneWidget);
    expect(find.textContaining('ARTIST'), findsNothing);
    expect(find.textContaining('INSTITUTION'), findsNothing);
    expect(find.textContaining('KUB8'), findsNothing);
    expect(find.textContaining('SOL'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a dual-role person shows both marks in one spoken label',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, entries: const [_both]);
    expect(find.byKey(const ValueKey<String>('profile-avatar-role-badge')),
        findsOneWidget);
    expect(find.byIcon(Icons.brush_rounded), findsOneWidget);
    expect(find.byIcon(Icons.account_balance_rounded), findsOneWidget);
    expect(
        find.bySemanticsLabel(
            RegExp('Artist.*Institution', caseSensitive: false)),
        findsOneWidget);
    semantics.dispose();
  });

  testWidgets('empty, loading and error states use the shared patterns',
      (tester) async {
    await _pump(tester, entries: const []);
    expect(find.text('No followers yet'), findsOneWidget);

    await _pump(tester, entries: null, isLoading: true);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);

    await _pump(tester, entries: const [], error: Exception('boom'));
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing);
  });

  testWidgets('SL at 320 px with 2x text does not overflow', (tester) async {
    await _pump(
      tester,
      entries: const [_ana, _gallery],
      loader: () async => {_ana.wallet},
      locale: const Locale('sl'),
      size: const Size(320, 700),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Sledim'), findsNothing,
        reason: 'uses the shared commonFollowing copy');
  });
}
