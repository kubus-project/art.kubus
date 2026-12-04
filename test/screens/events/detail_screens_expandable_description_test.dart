import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/widgets/detail/expandable_detail_text.dart';
import 'package:art_kubus/widgets/detail/detail_shell_primitives.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCollaborationApi implements CollaborationApi {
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

final String _longDescription = List.generate(
  40,
  (i) => 'Paragraph $i of a long curatorial description outlining the themes, '
      'artists, and program of this presentation in considerable depth.',
).join('\n');

Widget _wrap({
  required Widget child,
  List<SingleChildWidget> extraProviders = const <SingleChildWidget>[],
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ExhibitionsProvider()),
      ChangeNotifierProvider(create: (_) => EventsProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
      ChangeNotifierProvider(create: (_) => WalletProvider(deferInit: true)),
      ChangeNotifierProvider(create: (_) => ArtworkProvider()),
      ChangeNotifierProvider(
          create: (_) => CollabProvider(api: _FakeCollaborationApi())),
      ...extraProviders,
    ],
    child: MaterialApp(
      // InkSparkle's fragment shader cannot load in the widget-test
      // environment.
      theme: ThemeData(splashFactory: InkSplash.splashFactory),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

/// Pump enough fake time for post-frame loads to run their course. Each
/// BackendApiService call chains several 800ms secure-storage timeouts in the
/// fake-async zone, so the window must cover all of them or the test fails
/// with pending timers.
Future<void> _settleNetwork(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 850));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('ExhibitionDetailScreen clamps a long description and expands it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final exhibition = Exhibition(
      id: 'ex-1',
      title: 'Long Form Exhibition',
      description: _longDescription,
    );

    await tester.pumpWidget(
      _wrap(
        child: ExhibitionDetailScreen(
          exhibitionId: 'ex-1',
          initialExhibition: exhibition,
          embedded: true,
        ),
      ),
    );
    await _settleNetwork(tester);

    final l10n = AppLocalizations.of(
        tester.element(find.byType(ExhibitionDetailScreen)))!;

    expect(find.byType(ExpandableDetailText), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(l10n.detailShowMore),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(l10n.detailShowMore), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l10n.detailShowLess), findsOneWidget);
    await _settleNetwork(tester);
  });

  testWidgets(
      'compact canonical exhibition leads with its media before identity',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const title = 'Shared Currents';
    const location = 'City Gallery';
    const description =
        'An exhibition about water, memory and collective cultural infrastructure.';
    final exhibition = Exhibition(
      id: 'ex-public',
      title: title,
      description: description,
      locationName: location,
      coverUrl: 'https://example.test/shared-currents.jpg',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isCanonicalPublicEntry: true,
          child: ExhibitionDetailScreen(
            exhibitionId: exhibition.id,
            initialExhibition: exhibition,
            embedded: true,
          ),
        ),
      ),
    );
    await _settleNetwork(tester);

    final media = find.byKey(const ValueKey<String>('public-exhibition-cover'));
    expect(find.text(title), findsOneWidget);
    expect(find.text(location), findsOneWidget);
    expect(find.text(description), findsOneWidget);
    expect(find.text('Social'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(media, findsOneWidget);
    expect(tester.getTopLeft(media).dy,
        lessThan(tester.getTopLeft(find.text(title)).dy));
    expect(tester.getTopLeft(media).dy,
        lessThan(tester.getTopLeft(find.text(description)).dy));
    expect(tester.widget<Text>(find.text(title)).style?.fontSize,
        greaterThanOrEqualTo(32));
  });

  testWidgets('desktop canonical exhibition keeps media beside identity',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final exhibition = Exhibition(
      id: 'ex-desktop-public',
      title: 'Shared Currents',
      coverUrl: 'https://example.test/shared-currents.jpg',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isCanonicalPublicEntry: true,
          child: ExhibitionDetailScreen(
            exhibitionId: exhibition.id,
            initialExhibition: exhibition,
            embedded: true,
          ),
        ),
      ),
    );
    await _settleNetwork(tester);

    final media = find.byKey(const ValueKey<String>('public-exhibition-cover'));
    final title = find.text('Shared Currents');
    expect(media, findsOneWidget);
    expect(
        tester.getTopLeft(media).dx, greaterThan(tester.getTopLeft(title).dx));
    expect(tester.getTopLeft(media).dy,
        lessThanOrEqualTo(tester.getTopLeft(title).dy));
  });

  testWidgets('EventDetailScreen clamps a long description and expands it',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final event = KubusEvent(
      id: 'ev-1',
      title: 'Long Form Event',
      description: _longDescription,
    );

    await tester.pumpWidget(
      _wrap(
        child: EventDetailScreen(eventId: 'ev-1', initialEvent: event),
      ),
    );
    await _settleNetwork(tester);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventDetailScreen)))!;

    expect(find.byType(ExpandableDetailText), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(l10n.detailShowMore),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(l10n.detailShowMore), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(l10n.detailShowLess), findsOneWidget);
    await _settleNetwork(tester);
  });

  testWidgets('compact canonical event leads with its media before identity',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const title = 'Art by the River';
    const description =
        'A public walk connecting artworks, artists and river landscapes.';
    final event = KubusEvent(
      id: 'ev-public',
      title: title,
      description: description,
      coverUrl: 'https://example.test/event-cover.jpg',
      locationName: 'Špica',
      city: 'Ljubljana',
      lat: 46.05,
      lng: 14.5,
      startsAt: DateTime.utc(2026, 9, 12),
      status: 'published',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isCanonicalPublicEntry: true,
          child: EventDetailScreen(eventId: event.id, initialEvent: event),
        ),
      ),
    );
    await _settleNetwork(tester);

    final cover = find.byKey(const ValueKey<String>('public-event-cover'));
    expect(find.text(title), findsOneWidget);
    expect(find.text(description), findsOneWidget);
    expect(find.text('Social'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(tester.widget<Text>(find.text(title)).style?.fontSize,
        greaterThanOrEqualTo(32));
    expect(cover, findsOneWidget);
    final mapAction = find.text(
      AppLocalizations.of(tester.element(find.byType(EventDetailScreen)))!
          .commonOpenOnMap,
    );
    expect(mapAction, findsOneWidget);
    expect(tester.getTopLeft(cover).dy,
        lessThan(tester.getTopLeft(find.text(title)).dy));
    expect(tester.getTopLeft(cover).dy,
        lessThan(tester.getTopLeft(find.text(description)).dy));
    expect(
        tester.getTopLeft(cover).dy, lessThan(tester.getTopLeft(mapAction).dy));
  });

  testWidgets('ordinary compact event retains its existing media-first order',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final event = KubusEvent(
      id: 'ev-in-app',
      title: 'In-app Event',
      coverUrl: 'https://example.test/event-cover.jpg',
    );

    await tester.pumpWidget(
      _wrap(
        child: EventDetailScreen(eventId: event.id, initialEvent: event),
      ),
    );
    await _settleNetwork(tester);

    final cover = find.byKey(const ValueKey<String>('public-event-cover'));
    expect(cover, findsOneWidget);
    expect(tester.getTopLeft(cover).dy,
        lessThan(tester.getTopLeft(find.byType(DetailIdentityBlock)).dy));
  });

  testWidgets('desktop canonical event keeps media beside identity',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final event = KubusEvent(
      id: 'ev-desktop-public',
      title: 'Art by the River',
      coverUrl: 'https://example.test/event-cover.jpg',
      status: 'published',
    );

    await tester.pumpWidget(
      _wrap(
        child: DesktopShellScope(
          pushScreen: (_) {},
          popScreen: () {},
          navigateToRoute: (_) {},
          openNotifications: () {},
          openFunctionsPanel: (_, {content}) {},
          setFunctionsPanelContent: (_) {},
          closeFunctionsPanel: () {},
          canPop: false,
          isCanonicalPublicEntry: true,
          child: EventDetailScreen(eventId: event.id, initialEvent: event),
        ),
      ),
    );
    await _settleNetwork(tester);

    final media = find.byKey(const ValueKey<String>('public-event-cover'));
    final title = find.text('Art by the River');
    expect(media, findsOneWidget);
    expect(
        tester.getTopLeft(media).dx, greaterThan(tester.getTopLeft(title).dx));
    expect(tester.getTopLeft(media).dy,
        lessThanOrEqualTo(tester.getTopLeft(title).dy));
  });

  testWidgets('ExhibitionListScreen create header uses a LiquidGlass surface',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        extraProviders: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: const ExhibitionListScreen(embedded: true, canCreate: true),
      ),
    );
    await _settleNetwork(tester);

    expect(find.byType(LiquidGlassCard), findsWidgets);
  });
}
