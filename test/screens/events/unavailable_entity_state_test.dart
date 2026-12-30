import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/services/public_fallback_service.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCollabApi implements CollabApi {
  @override
  String? getAuthToken() => null;

  @override
  Future<List<CollabMember>> listCollaborators(
          String entityType, String entityId) async =>
      const <CollabMember>[];

  @override
  Future<List<CollabInvite>> listMyCollabInvites() async =>
      const <CollabInvite>[];

  @override
  Future<CollabInvite?> inviteCollaborator(String entityType, String entityId,
      String invitedIdentifier, String role) {
    throw UnimplementedError();
  }

  @override
  Future<void> acceptInvite(String inviteId) {
    throw UnimplementedError();
  }

  @override
  Future<void> declineInvite(String inviteId) {
    throw UnimplementedError();
  }

  @override
  Future<void> updateCollaboratorRole(
      String entityType, String entityId, String memberUserId, String role) {
    throw UnimplementedError();
  }

  @override
  Future<void> removeCollaborator(
      String entityType, String entityId, String memberUserId) {
    throw UnimplementedError();
  }
}

Widget _wrap(
  Widget child, {
  Locale locale = const Locale('en'),
  double textScale = 1,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ExhibitionsProvider()),
      ChangeNotifierProvider(create: (_) => EventsProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider(deferInit: true)),
      ChangeNotifierProvider(create: (_) => ArtworkProvider()),
      ChangeNotifierProvider(
          create: (_) => CollabProvider(api: _FakeCollabApi())),
    ],
    child: MaterialApp(
      theme: ThemeData(splashFactory: InkSplash.splashFactory),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: child,
    ),
  );
}

/// Each BackendApiService call chains several 800ms secure-storage timeouts in
/// the fake-async zone; the window must cover all of them.
Future<void> _settleNetwork(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 850));
  }
}

void main() {
  setUp(() async {
    await PublicFallbackService().resetForTesting();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    BackendApiService().setHttpClient(http.Client());
    await PublicFallbackService().resetForTesting();
  });

  testWidgets('an authoritative not-found says removed, a failure does not',
      (tester) async {
    Widget scaffold(UnavailableEntityReason reason) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: UnavailableEntityScaffold(
            reason: reason,
            onRetry: () {},
          ),
        );

    await tester.pumpWidget(scaffold(UnavailableEntityReason.notFound));
    final title = tester.widget<KubusSquareTitle>(
      find.byType(KubusSquareTitle),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(UnavailableEntityScaffold)),
    )!;
    expect(
      title.title,
      AppLocalizations.of(tester.element(find.byType(KubusSquareTitle)))!
          .goneTitle,
    );
    expect(find.text('Retry'), findsNothing);
    expect(
        find.text(l10n.activationActionTargetUnavailableToast), findsOneWidget);
    expect(find.text('Event'), findsNothing);
    expect(find.text(l10n.commonOpenMap), findsOneWidget);

    await tester.pumpWidget(scaffold(UnavailableEntityReason.loadFailed));
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('The page may be available in a moment.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets(
      'a missing event is reported as unavailable, not as an empty page',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(const EventDetailScreen(eventId: 'does-not-exist')),
    );
    await _settleNetwork(tester);

    expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    // A failed request is not proof the event is gone: it must not be reported
    // as removed or made private.
    final l10n = AppLocalizations.of(
      tester.element(find.byType(UnavailableEntityScaffold)),
    )!;
    expect(find.text(l10n.stateReadFailedTitle), findsOneWidget);
    expect(find.text(l10n.stateReadFailedSentence), findsOneWidget);
    expect(
      tester.getRect(find.text(l10n.stateReadFailedSentence)).left,
      closeTo(21, 1),
    );
    expect(
      find.descendant(
        of: find.byType(UnavailableEntityScaffold),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('removed'), findsNothing);
    // The live-looking actions of a real event must not be offered.
    expect(find.text('Save'), findsNothing);
    expect(find.text('Share'), findsNothing);
  });

  testWidgets('an embedded unavailable body shares its host scroll',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SingleChildScrollView(
        child: UnavailableEntityScaffold(
          reason: UnavailableEntityReason.loadFailed,
          embedded: true,
          scrolls: false,
          onRetry: () {},
        ),
      ),
    ));

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(UnavailableEntityScaffold),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    expect(find.text('Retry').hitTestable(), findsOneWidget);
  });

  testWidgets('a missing exhibition is reported as unavailable',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(const ExhibitionDetailScreen(exhibitionId: 'does-not-exist')),
    );
    await _settleNetwork(tester);

    expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(UnavailableEntityScaffold)),
    )!;
    expect(
      tester.getRect(find.text(l10n.stateReadFailedSentence)).left,
      closeTo(21, 1),
    );
    expect(
      find.descendant(
        of: find.byType(UnavailableEntityScaffold),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
  });

  for (final (label, size) in const <(String, Size)>[
    ('320 square', Size(320, 320)),
    ('390 phone', Size(390, 320)),
    ('1440 short desktop', Size(1440, 400)),
  ]) {
    for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
      for (final status in const <int>[404, 503]) {
        for (final host in const <String>['event', 'exhibition']) {
          testWidgets(
              '$host $status action survives drag at $label in ${locale.languageCode} with large text',
              (tester) async {
            await tester.binding.setSurfaceSize(size);
            addTearDown(() => tester.binding.setSurfaceSize(null));
            var reads = 0;
            BackendApiService().setHttpClient(MockClient((_) async {
              reads++;
              return http.Response('{}', status);
            }));
            final places = <KubusPlace>[];
            final screen = host == 'event'
                ? const EventDetailScreen(eventId: 'missing')
                : const ExhibitionDetailScreen(exhibitionId: 'missing');
            final route = DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openPlace: places.add,
              openNotifications: () {},
              openFunctionsPanel: (_, {Widget? content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: true,
              child: screen,
            );
            await tester.pumpWidget(_wrap(
              route,
              locale: locale,
              textScale: 2,
            ));
            await _settleNetwork(tester);
            final l10n = AppLocalizations.of(
              tester.element(find.byType(UnavailableEntityScaffold)),
            )!;
            final action = find.text(
              status == 404 ? l10n.commonOpenMap : l10n.commonRetry,
            );
            expect(action, findsOneWidget);
            final scrollable = find
                .ancestor(of: action, matching: find.byType(Scrollable))
                .first;
            await tester.dragUntilVisible(
              action,
              scrollable,
              const Offset(0, -80),
            );
            await tester.pumpAndSettle();
            expect(action.hitTestable(), findsOneWidget);
            await tester.tap(action.hitTestable());
            await _settleNetwork(tester);
            if (status == 404) {
              expect(places, contains(KubusPlace.map));
            } else {
              expect(reads, greaterThan(1));
            }
            expect(tester.takeException(), isNull);
            // An answered 503 starts the health timer of the public snapshot.
            await PublicFallbackService().resetForTesting();
          });
        }
      }
    }
  }
}
